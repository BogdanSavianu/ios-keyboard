"""The sentence model's pieces of words: mmBERT's own, only those Romanian and English use, cut by mmBERT's own merges, which the
keyboard repeats the same way. Run by train.py; writes build/model/vocab.txt and merges.txt.

mmBERT (MIT) cuts words with byte-pair merges over 256,000 pieces. Here it keeps the 48,000 that come most often in our sentences
and every letter, and only the merges that lead to them. A word cut only into kept pieces is cut exactly as mmBERT cuts it; a
piece made on the way that isn't kept is cut back into the two it was made of. `python Tools/model/vocab.py check` says how often
that happens.
"""

import collections
import itertools
import json
import os
import re
import sys

ROOT = os.path.join(os.path.dirname(__file__), "../..")
BUILD = f"{ROOT}/build/model"
SIZE = 48000
SPECIAL = ["<pad>", "<eos>", "<bos>", "<unk>", "<mask>"]
PAD, EOS, BOS, UNK, MASK = range(5)
# A word as the keyboard reads one: letters, digits and apostrophes. Anything else is a piece on its own.
PIECE = re.compile(r"[\w']+|[^\w\s]", re.UNICODE)
LETTERS = "abcdefghijklmnopqrstuvwxyzăâîșțABCDEFGHIJKLMNOPQRSTUVWXYZĂÂÎȘȚ0123456789'"


def pieces(text):
    """Each word or sign with whether a space came before it."""
    out = []
    for match in PIECE.finditer(text):
        start = match.start()
        out.append((match.group(), start == 0 or text[start - 1].isspace()))
    return out


class Vocab:
    def __init__(self, tokens, merges):
        self.tokens = tokens
        self.ids = {token: i for i, token in enumerate(tokens)}
        self.ranks = {pair: rank for rank, pair in enumerate(merges)}
        self.made = {}
        for a, b in merges:
            self.made.setdefault(a + b, (a, b))
        self.cache = {}

    @classmethod
    def load(cls):
        tokens = [line.rstrip("\n") for line in open(f"{BUILD}/vocab.txt", encoding="utf-8")]
        merges = [tuple(line.rstrip("\n").split("\t")) for line in open(f"{BUILD}/merges.txt", encoding="utf-8")]
        return cls(tokens, merges)

    def back(self, piece):
        if piece in self.ids:
            return [self.ids[piece]]
        if piece in self.made:
            a, b = self.made[piece]
            return self.back(a) + self.back(b)
        return [UNK]

    def cut(self, word, spaced=True):
        """The ids of a word: its letters, merged pair by pair, the pair merged earliest by mmBERT first."""
        text = ("▁" if spaced else "") + word
        if text in self.cache:
            return self.cache[text]
        parts = list(text)
        while len(parts) > 1:
            best = None
            for at in range(len(parts) - 1):
                rank = self.ranks.get((parts[at], parts[at + 1]))
                if rank is not None and (best is None or rank < best[0]):
                    best = (rank, at)
            if best is None:
                break
            at = best[1]
            parts[at : at + 2] = [parts[at] + parts[at + 1]]
        out = [i for part in parts for i in self.back(part)]
        if len(self.cache) < 500_000:
            self.cache[text] = out
        return out


def build(tokenizer):
    counts = collections.Counter()
    for name in ("ro-sentences.txt", "en-sentences.txt"):
        lines = [line.strip() for line in itertools.islice(open(f"{BUILD}/{name}", encoding="utf-8"), 400_000)]
        for at in range(0, len(lines), 2000):
            for ids in tokenizer(lines[at : at + 2000], add_special_tokens=False).input_ids:
                counts.update(ids)
    old = tokenizer.convert_ids_to_tokens(list(range(len(tokenizer))))
    keep = [i for i, _ in counts.most_common() if old[i] not in SPECIAL and "\t" not in old[i] and "\n" not in old[i]][:SIZE]
    tokens = SPECIAL + [old[i] for i in keep]
    have = set(tokens)
    for letter in LETTERS + ".,?!:;-\"()":
        for token in (letter, "▁" + letter):
            if token not in have and token in tokenizer.get_vocab():
                tokens.append(token)
                have.add(token)
    model = json.load(open(f"{BUILD}/mmbert-small/tokenizer.json", encoding="utf-8"))["model"]
    merges = [tuple(m.split(" ", 1)) if isinstance(m, str) else tuple(m) for m in model["merges"]]
    makers = collections.defaultdict(list)
    for a, b in merges:
        makers[a + b].append((a, b))
    # Every piece a kept piece can be made from, on any way there.
    closed, stack = set(have), list(have)
    while stack:
        for a, b in makers.get(stack.pop(), []):
            for part in (a, b):
                if part not in closed:
                    closed.add(part)
                    stack.append(part)
    used = [(a, b) for a, b in merges if a + b in closed and a in closed and b in closed and "\t" not in a + b and "\n" not in a + b]
    with open(f"{BUILD}/vocab.txt", "w", encoding="utf-8") as file:
        file.write("\n".join(tokens) + "\n")
    with open(f"{BUILD}/merges.txt", "w", encoding="utf-8") as file:
        file.write("\n".join(f"{a}\t{b}" for a, b in used) + "\n")
    print("pieces", len(tokens), "merges", len(used))
    # Where each kept piece was in mmBERT, to take its weights.
    return [tokenizer.convert_tokens_to_ids(token) for token in tokens]


def check(tokenizer):
    vocab = Vocab.load()
    same = total = 0
    for name in ("ro-valid.txt", "en-valid.txt"):
        for line in itertools.islice(open(f"{BUILD}/{name}", encoding="utf-8"), 3000):
            for word, spaced in pieces(line.strip()):
                if not spaced:
                    continue
                total += 1
                same += [vocab.tokens[i] for i in vocab.cut(word)] == tokenizer.tokenize(word)
    print(f"cut as mmBERT cuts: {same / total:.2%} of {total} words")


if __name__ == "__main__" and sys.argv[1:] == ["check"]:
    from transformers import AutoTokenizer

    check(AutoTokenizer.from_pretrained(f"{BUILD}/mmbert-small"))
