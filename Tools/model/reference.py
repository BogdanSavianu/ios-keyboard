"""Scores a few sentences the way the keyboard will, with the weights rounded as export.py writes them, so the Swift reading
can be checked against it: `Tools/bench sentence-check build/model/check.json` says how far apart the two are.

    build/model/.venv/bin/python Tools/model/reference.py [name] [layers]    writes build/model/check.json
"""

import copy
import glob
import json
import os
import random
import sys

import torch

sys.path.insert(0, os.path.dirname(__file__))
import train  # noqa: E402
from export import quantized  # noqa: E402
from vocab import BOS, EOS, MASK, Vocab  # noqa: E402

BUILD = os.path.join(os.path.dirname(__file__), "../../build/model")
# train.py saves its model as run by itself, so pickles name it from __main__.
Reranker = train.Reranker


def rounded(model):
    model = copy.deepcopy(model)
    with torch.no_grad():
        bert = model.bert
        bert.embeddings.tok_embeddings.weight.copy_(quantized(bert.embeddings.tok_embeddings.weight))
        for layer in bert.layers:
            for linear in (layer.attn.Wqkv, layer.attn.Wo, layer.mlp.Wi, layer.mlp.Wo):
                linear.weight.copy_(quantized(linear.weight))
        model.head.dense.weight.copy_(quantized(model.head.dense.weight))
        model.mix.weight.copy_(quantized(model.mix.weight))
    return model


def ids_for(sentence, hidden, vocab, joined=False):
    all_ids, spans = train.spans_of(sentence, vocab, joined)
    start, end = spans[hidden]
    place = start + 1
    ids = [BOS] + all_ids[:start] + [MASK] + all_ids[end:] + [EOS]
    if len(ids) > train.LENGTH:
        start = min(max(0, min(place + 1 - train.LENGTH // 2, len(ids) - train.LENGTH)), place)
        ids, place = ids[start : start + train.LENGTH], place - start
    return ids, place


def scores(model, vocab, sentence, hidden, readings, written, joined=False):
    ids, place = ids_for(sentence, hidden, vocab, joined)
    with torch.no_grad():
        states = model.bert(input_ids=torch.tensor([ids])).last_hidden_state[0]
        h = model.head(states[place])
        cut = torch.zeros(len(readings), train.WORD_PIECES, dtype=torch.long)
        for i, (word, _, _) in enumerate(readings):
            pieces_ = vocab.cut(word.lower())[: train.WORD_PIECES]
            cut[i, : len(pieces_)] = torch.tensor(pieces_)
        vectors, bias = model.word_vectors(cut)
        words = (vectors @ h) + bias
        feats = torch.tensor(train.features([(w.lower(), t, s) for w, t, s in readings], written.lower()))
        return (words.log_softmax(-1) + (feats * model.weigh).sum(-1)).tolist()


def main():
    name = sys.argv[1] if len(sys.argv) > 1 else "sentence"
    layers = int(sys.argv[2]) if len(sys.argv) > 2 else None
    model = torch.load(f"{BUILD}/{name}.pt", weights_only=False, map_location="cpu")["model"].float().eval()
    if layers:
        model.bert.layers = model.bert.layers[:layers]
    model = rounded(model)
    vocab = Vocab.load()
    random.seed(3)
    cases = []
    for path in sorted(glob.glob(f"{BUILD}/valid/*.tsv") + glob.glob(f"{BUILD}/valid-bare/*.tsv")):
        lines = open(path, encoding="utf-8").read().splitlines()[:400]
        for line in random.sample(lines, 40):
            truth, written, readings = train.parse(line)
            for pattern in (train.WORD, train.JOINED):
                words = pattern.findall(written)
                if len(words) == len(readings):
                    break
            else:
                continue
            some = [k for k, r in enumerate(readings) if len(r) > 1]
            if not some:
                continue
            k = random.choice(some)
            # The sentence as the keyboard sees it one word later: cut after the next word.
            spans = [m.span() for m in pattern.finditer(written)]
            end = spans[min(k + 1, len(spans) - 1)][1]
            sentence = written[:end]
            got = scores(model, vocab, sentence, k, readings[k], words[k], pattern is train.JOINED)
            cases.append({"sentence": sentence, "hidden": spans[k], "written": words[k], "readings": readings[k], "scores": got})
    json.dump(cases, open(f"{BUILD}/check.json", "w", encoding="utf-8"), ensure_ascii=False)
    print(len(cases), "cases")


if __name__ == "__main__":
    main()
