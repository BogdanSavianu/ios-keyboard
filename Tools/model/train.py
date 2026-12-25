"""Teaches the sentence model: it looks again at a word already written, with the whole sentence around it, and weighs what else
the taps could have meant. It never makes words up: it only chooses among the readings the keyboard found.

    build/model/.venv/bin/python Tools/model/train.py prepare           vocabulary and starting weights, from mmBERT-small
    build/model/.venv/bin/python Tools/model/train.py train [name]      teaches on build/model/emit/*.tsv, checks on valid/
    build/model/.venv/bin/python Tools/model/train.py check [name]      how it does on valid/, beside the keyboard alone

Each line of the emitted files is one sentence typed with a real person's taps by Tools/bench emit. The word looked at is hidden
(one <mask>), the sentence as the keyboard wrote it is read on both sides, and each reading gets the hidden word's vector times
the reading's own (from its pieces), plus how well the taps fit it and the keyboard's score for it, each weighed as learned.
"""

import glob
import gzip
import math
import os
import random
import re
import sys
import time

import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

sys.path.insert(0, os.path.dirname(__file__))
from vocab import BOS, EOS, MASK, PAD, Vocab, build, pieces  # noqa: E402

BUILD = os.path.join(os.path.dirname(__file__), "../../build/model")
WORD = re.compile(r"[\w']+")
# In lines emitted with `joined`, "s-au" is one word.
JOINED = re.compile(r"[\w']+(?:-[\w']+)*")
LENGTH = 40
READINGS = 8
WORD_PIECES = 6
FEATURES = 3


def parse(line):
    fields = line.rstrip("\n").split("\t")
    if len(fields) < 4:
        return "", "", []
    truth, written = fields[0], fields[1]
    readings = []
    for field in fields[3:]:
        some = []
        for reading in field.split(";") if field else []:
            word, taps, score = reading.rsplit(",", 2)
            some.append((word.lower(), float(taps), float(score)))
        readings.append(some)
    return truth, written, readings


def spans_of(text, vocab, joined):
    """The pieces of a text, and which of them each word is."""
    ids, spans, before = [], [], []
    for piece, spaced in pieces(text):
        start = len(ids)
        ids.extend(vocab.cut(piece, spaced))
        if WORD.fullmatch(piece):
            if joined and not spaced and before[-2:] == ["word", "-"]:
                spans[-1] = (spans[-1][0], len(ids))
            else:
                spans.append((start, len(ids)))
            before.append("word")
        else:
            before.append(piece if not spaced else " ")
    return ids, spans


class Example:
    """One sentence: its pieces as the keyboard wrote it, which pieces each word is, and the words that can be looked at."""

    def __init__(self, line, vocab):
        truth, written, readings = parse(line)
        self.ok = False
        for pattern in (WORD, JOINED):
            meant, words = pattern.findall(truth), pattern.findall(written)
            if len(meant) == len(words) == len(readings):
                break
        else:
            return
        ids, spans = spans_of(written, vocab, pattern is JOINED)
        if len(spans) != len(words):
            return
        self.ids, self.spans, self.ok = ids, spans, True
        self.targets = []
        for at, (want, came, some) in enumerate(zip(meant, words, readings)):
            if len(some) < 2:
                continue
            names = [word for word, _, _ in some]
            want, came = want.lower(), came.lower()
            if came not in names:
                some = some[:READINGS - 1] + [(came, min(t for _, t, _ in some) - 5, min(s for _, _, s in some) - 5)]
                names = [word for word, _, _ in some]
            if want not in names:
                continue
            self.targets.append((at, some[:READINGS], names.index(want), came))


def features(some, came):
    taps = max(t for _, t, _ in some)
    score = max(s for _, _, s in some)
    return [[(t - taps) / 10, (s - score) / 10, float(word == came)] for word, t, s in some]


AFTER = [(1, 0.35), (2, 0.25), (3, 0.15), (None, 0.25)]


def batch(examples, vocab, cuts, every=False, after="random"):
    """Inputs for a list of examples. Training hides one to three words near each other; checking hides each word alone.
    `after`: how many words follow the last hidden one, as when the keyboard looks back while you type; None for all."""
    rows = []
    for example in examples:
        if every:
            rows.extend((example, [target]) for target in example.targets)
        elif example.targets:
            # Words near each other, so all fit the window.
            first = random.choice(example.targets)
            near = [t for t in example.targets if t is not first and abs(t[0] - first[0]) <= 6]
            rows.append((example, [first] + random.sample(near, min(len(near), random.randint(0, 2)))))
    if not rows:
        return None
    ids = torch.full((len(rows), LENGTH), PAD, dtype=torch.long)
    places, pieces_, feats, labels, valid, came = [], [], [], [], [], []
    for row, (example, targets) in enumerate(rows):
        following = random.choices([a for a, _ in AFTER], [w for _, w in AFTER])[0] if after == "random" else after
        spans = example.spans
        last = len(spans) - 1 if following is None else min(len(spans) - 1, max(t[0] for t in targets) + following)
        hidden = {t[0] for t in targets}
        out, where = [BOS], {}
        for at in range(last + 1):
            start, end = spans[at]
            out.extend(example.ids[spans[at - 1][1] if at else 0 : start])
            if at in hidden:
                where[at] = len(out)
                out.append(MASK)
            else:
                out.extend(example.ids[start:end])
        if last == len(spans) - 1:
            out.extend(example.ids[spans[-1][1]:])
        out.append(EOS)
        if len(out) > LENGTH:
            # Keep a window around the hidden words, all of what follows them if it fits.
            start = max(0, min(max(where.values()) + 1 - LENGTH // 2, len(out) - LENGTH))
            start = min(start, min(where.values()))
            out = out[start : start + LENGTH]
            where = {at: place - start for at, place in where.items() if 0 <= place - start < LENGTH}
            targets = [t for t in targets if t[0] in where]
        ids[row, : len(out)] = torch.tensor(out)
        for at, some, label, written in targets:
            places.append((row, where[at]))
            cut = torch.full((READINGS, WORD_PIECES), PAD, dtype=torch.long)
            for i, (word, _, _) in enumerate(some):
                if word not in cuts:
                    cuts[word] = vocab.cut(word)[:WORD_PIECES]
                cut[i, : len(cuts[word])] = torch.tensor(cuts[word])
            pieces_.append(cut)
            f = torch.zeros(READINGS, FEATURES)
            f[: len(some)] = torch.tensor(features(some, written))
            feats.append(f)
            v = torch.zeros(READINGS, dtype=torch.bool)
            v[: len(some)] = True
            valid.append(v)
            labels.append(label)
            came.append([word for word, _, _ in some].index(written))
    if not labels:
        return None
    return {
        "ids": ids,
        "places": torch.tensor(places),
        "pieces": torch.stack(pieces_),
        "features": torch.stack(feats),
        "valid": torch.stack(valid),
        "labels": torch.tensor(labels),
        "came": torch.tensor(came),
    }


class Reranker(nn.Module):
    def __init__(self, bert, head, bias, layers=None):
        super().__init__()
        self.bert, self.head = bert, head
        if layers:
            self.bert.layers = self.bert.layers[:layers]
        self.bias = nn.Parameter(bias)
        size = bert.config.hidden_size
        self.mix = nn.Linear(3 * size, size, bias=False)
        with torch.no_grad():
            self.mix.weight.zero_()
            self.mix.weight[:, :size] = torch.eye(size)
        self.weigh = nn.Parameter(torch.tensor([1.0, 1.0, 0.0]))

    def word_vectors(self, cut):
        table = self.bert.embeddings.tok_embeddings.weight
        e = table[cut]
        present = (cut != PAD).unsqueeze(-1).to(e.dtype)
        count = present.sum(-2).clamp(min=1)
        last = (cut != PAD).sum(-1).clamp(min=1) - 1
        first = e[..., 0, :]
        mean = (e * present).sum(-2) / count
        final = e.gather(-2, last[..., None, None].expand(*last.shape, 1, e.shape[-1])).squeeze(-2)
        return self.mix(torch.cat([first, mean, final], -1)), self.bias[cut[..., 0]]

    def forward(self, b):
        attention = (b["ids"] != PAD).long()
        hidden = self.bert(input_ids=b["ids"], attention_mask=attention).last_hidden_state
        h = self.head(hidden[b["places"][:, 0], b["places"][:, 1]])
        vectors, bias = self.word_vectors(b["pieces"])
        words = (h[:, None, :] * vectors).sum(-1) + bias
        words = words.float().masked_fill(~b["valid"], -1e4)
        both = words.log_softmax(-1) + (b["features"] * self.weigh).sum(-1)
        return both.masked_fill(~b["valid"], -1e4), words


def prepare():
    from transformers import AutoModelForMaskedLM, AutoTokenizer

    tokenizer = AutoTokenizer.from_pretrained(f"{BUILD}/mmbert-small")
    kept = build(tokenizer)
    base = AutoModelForMaskedLM.from_pretrained(f"{BUILD}/mmbert-small")
    index = torch.tensor(kept)
    table = base.model.embeddings.tok_embeddings.weight.data[index].clone()
    base.model.embeddings.tok_embeddings = nn.Embedding(len(kept), table.shape[1], padding_idx=PAD)
    base.model.embeddings.tok_embeddings.weight.data = table
    base.model.config.vocab_size = len(kept)
    model = Reranker(base.model, base.head, base.decoder.bias.data[index].clone())
    torch.save({"model": model, "step": 0}, f"{BUILD}/start.pt")
    print("pieces", len(kept), "weights", sum(p.numel() for p in model.parameters()))


def lines(paths):
    for path in paths:
        with (gzip.open(path, "rt", encoding="utf-8") if path.endswith(".gz") else open(path, encoding="utf-8")) as file:
            yield from file


def examples(paths, vocab, shuffle=10000):
    pool = []
    for line in lines(paths):
        example = Example(line, vocab)
        if example.ok and example.targets:
            pool.append(example)
        if len(pool) >= shuffle:
            random.shuffle(pool)
            yield from pool[: shuffle // 2]
            pool = pool[shuffle // 2 :]
    random.shuffle(pool)
    yield from pool


def to(b, device):
    return {k: v.to(device) for k, v in b.items()}


def evaluate(model, valid, vocab, cuts, device, margins=(0, 1, 2, 3, 4, 6), after=1):
    """On sentences never taught on: how often the word meant wins, against what the keyboard wrote."""
    model.eval()
    kept = right_alone = 0
    right = {m: 0 for m in margins}
    fixed = {m: 0 for m in margins}
    broken = {m: 0 for m in margins}
    loss = 0.0
    with torch.no_grad():
        for at in range(0, len(valid), 64):
            b = batch(valid[at : at + 64], vocab, cuts, every=True, after=after)
            if b is None:
                continue
            b = to(b, device)
            with torch.autocast(device.type, dtype=torch.bfloat16, enabled=device.type != "cpu"):
                both, _ = model(b)
            loss += F.cross_entropy(both, b["labels"], reduction="sum").item()
            best = both.argmax(-1)
            gain = both.gather(1, best[:, None])[:, 0] - both.gather(1, b["came"][:, None])[:, 0]
            kept += len(best)
            was = b["came"] == b["labels"]
            right_alone += was.sum().item()
            for m in margins:
                chosen = torch.where(gain > m, best, b["came"])
                ok = chosen == b["labels"]
                right[m] += ok.sum().item()
                fixed[m] += (ok & ~was).sum().item()
                broken[m] += (~ok & was).sum().item()
    model.train()
    out = f"words {kept}  keyboard {right_alone / kept:.2%}  loss {loss / kept:.3f}"
    for m in margins:
        out += f"  | >{m}: {right[m] / kept:.2%} +{fixed[m]} -{broken[m]}"
    return out


def train(name):
    device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    vocab = Vocab.load()
    saved = torch.load(f"{BUILD}/{name}.pt" if os.path.exists(f"{BUILD}/{name}.pt") else f"{BUILD}/start.pt", weights_only=False)
    model, step = saved["model"].to(device), saved["step"]
    layers = int(os.environ.get("LAYERS", "0"))
    if layers and len(model.bert.layers) > layers:
        model.bert.layers = model.bert.layers[:layers]
    steps = int(os.environ.get("STEPS", "40000"))
    size = int(os.environ.get("BATCH", "64"))
    rate = float(os.environ.get("RATE", "5e-5"))
    # To teach something new later on: BEGIN=<the step it goes on from>, with a smaller RATE. The rate then rises and falls anew.
    begin = int(os.environ.get("BEGIN", "0"))
    head = [p for n, p in model.named_parameters() if n.startswith(("mix", "weigh", "bias"))]
    body = [p for n, p in model.named_parameters() if not n.startswith(("mix", "weigh", "bias"))]
    optimizer = torch.optim.AdamW([{"params": body, "lr": rate}, {"params": head, "lr": rate * 20}], weight_decay=0.01)
    if "optimizer" in saved:
        optimizer.load_state_dict(saved["optimizer"])
    cuts = {}
    valid = [e for path in sorted(glob.glob(f"{BUILD}/valid/*.tsv")) for e in list(examples([path], vocab, shuffle=1))[:750]]
    print("checking on", sum(len(e.targets) for e in valid), "words", flush=True)
    # Apostrophes and hyphens left out, told apart from the others so that the checks stay comparable.
    left_out = [e for path in sorted(glob.glob(f"{BUILD}/valid-bare/*.tsv")) for e in list(examples([path], vocab, shuffle=1))[:750]]

    def rate_at(s):
        warm = 500
        done, whole = min(s, steps) - begin, steps - begin
        return min(1.0, (done + 1) / warm) * max(0.05, 0.5 * (1 + math.cos(math.pi * done / whole)))

    started, seen = time.time(), 0
    while step < steps:
        paths = sorted(glob.glob(f"{BUILD}/emit/*.tsv.gz"))
        random.shuffle(paths)
        group = []
        for example in examples(paths, vocab):
            group.append(example)
            if len(group) < size:
                continue
            b = batch(group, vocab, cuts)
            group = []
            if b is None:
                continue
            for g, base in zip(optimizer.param_groups, (rate, rate * 20)):
                g["lr"] = base * rate_at(step)
            b = to(b, device)
            with torch.autocast(device.type, dtype=torch.bfloat16, enabled=device.type != "cpu"):
                both, words = model(b)
            loss = F.cross_entropy(both, b["labels"]) + 0.5 * F.cross_entropy(words, b["labels"])
            optimizer.zero_grad(set_to_none=True)
            loss.backward()
            torch.nn.utils.clip_grad_norm_(model.parameters(), 1.0)
            optimizer.step()
            step += 1
            seen += len(b["labels"])
            if step % 100 == 0:
                print(f"step {step} loss {loss.item():.3f} words/s {seen / (time.time() - started):.0f} weigh {model.weigh.data.tolist()}", flush=True)
            if step % 2000 == 0 or step == steps:
                print("check", step, evaluate(model, valid, vocab, cuts, device), flush=True)
                if left_out:
                    print("left out", step, evaluate(model, left_out, vocab, cuts, device), flush=True)
                torch.save({"model": model, "step": step, "optimizer": optimizer.state_dict()}, f"{BUILD}/{name}.pt.part")
                os.replace(f"{BUILD}/{name}.pt.part", f"{BUILD}/{name}.pt")
            if step >= steps:
                break


def check(name):
    device = torch.device("mps" if torch.backends.mps.is_available() else "cpu")
    vocab = Vocab.load()
    model = torch.load(f"{BUILD}/{name}.pt", weights_only=False)["model"].to(device)
    for path in sorted(glob.glob(f"{BUILD}/valid/*.tsv")):
        valid = list(examples([path], vocab, shuffle=1))
        for after in (1, 2, None):
            print(os.path.basename(path), "words after:", after or "all", evaluate(model, valid, vocab, {}, device, after=after), flush=True)


if __name__ == "__main__":
    random.seed(1)
    torch.manual_seed(1)
    command = sys.argv[1]
    name = sys.argv[2] if len(sys.argv) > 2 else "sentence"
    {"prepare": prepare, "train": lambda: train(name), "check": lambda: check(name)}[command]()
