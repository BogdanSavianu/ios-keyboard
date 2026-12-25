"""Writes the sentence model for the keyboard: one file it maps into memory and never copies, so its weights cost the keyboard
no memory of its own. Each matrix is kept in whole numbers from -127 to 127, one scale for each of its rows; norms as they are.

    build/model/.venv/bin/python Tools/model/export.py [name] [layers]    writes build/model/<name>.model

The layout, all little-endian, every part starting on 16 bytes (SentenceModel.swift reads it the same way):
    "SNTM", version, pieces, width, layers, heads, inner, readings' features; rope base and norm epsilon (float32)
    the pieces' table (matrix), its norm
    each layer: attention norm (ones for the first, which has none), qkv, out, MLP norm, in (input then gate), out
    final norm, the head's dense matrix and norm, each piece's bias, the matrix that makes a word's vector, the features' weights
    then how words are cut: the merges as (left << 32 | right, rank, result) sorted by pair, each piece's place among those kept
    (-1 if not), the two it was made of (-1 if none), and the single letters as (unicode scalar, piece)
A matrix is its rows' scales (float32) then its values (int8), rows × columns.
"""

import os
import struct
import sys

import numpy as np
import torch

sys.path.insert(0, os.path.dirname(__file__))
import train  # noqa: E402,F401  (the model's class, for loading)
from vocab import Vocab  # noqa: E402

BUILD = os.path.join(os.path.dirname(__file__), "../../build/model")
# train.py saves its model as run by itself, so pickles name it from __main__.
Reranker = train.Reranker


class Writer:
    def __init__(self, path):
        # Written beside it and renamed over it: a keyboard reading the old file by mmap keeps its copy whole.
        self.path = path
        self.file = open(path + ".part", "wb")

    def close(self):
        self.file.close()
        os.replace(self.path + ".part", self.path)

    def align(self):
        while self.file.tell() % 16:
            self.file.write(b"\0")

    def floats(self, values):
        self.align()
        if isinstance(values, torch.Tensor):
            values = values.detach().float().cpu().numpy()
        self.file.write(np.ascontiguousarray(values, dtype="<f4").tobytes())

    def ints(self, values, kind="<i4"):
        self.align()
        self.file.write(np.ascontiguousarray(values, dtype=kind).tobytes())

    def matrix(self, weight):
        w = weight.detach().float().cpu().numpy()
        scales = np.abs(w).max(axis=1) / 127
        scales[scales == 0] = 1
        values = np.clip(np.round(w / scales[:, None]), -127, 127).astype(np.int8)
        self.floats(scales)
        self.align()
        self.file.write(values.tobytes())
        return values.astype(np.float32) * scales[:, None]


def quantized(weight):
    w = weight.detach().float()
    scales = w.abs().amax(dim=1, keepdim=True) / 127
    scales[scales == 0] = 1
    return (w / scales).round().clamp(-127, 127) * scales


def export(name, layers=None):
    model = torch.load(f"{BUILD}/{name}.pt", weights_only=False, map_location="cpu")["model"].float().eval()
    if layers:
        model.bert.layers = model.bert.layers[:layers]
    bert, config = model.bert, model.bert.config
    vocab = Vocab.load()
    out = Writer(f"{BUILD}/{name}.model")
    width = config.hidden_size
    theta = config.rope_parameters["full_attention"]["rope_theta"] if hasattr(config, "rope_parameters") else config.global_rope_theta
    out.file.write(b"SNTM")
    out.file.write(struct.pack("<7I", 1, len(vocab.tokens), width, len(bert.layers), config.num_attention_heads, config.intermediate_size, 3))
    out.file.write(struct.pack("<2f", theta, config.norm_eps))
    out.matrix(bert.embeddings.tok_embeddings.weight)
    out.floats(bert.embeddings.norm.weight)
    for layer in bert.layers:
        out.floats(layer.attn_norm.weight if hasattr(layer.attn_norm, "weight") else torch.ones(width))
        out.matrix(layer.attn.Wqkv.weight)
        out.matrix(layer.attn.Wo.weight)
        out.floats(layer.mlp_norm.weight)
        out.matrix(layer.mlp.Wi.weight)
        out.matrix(layer.mlp.Wo.weight)
    out.floats(bert.final_norm.weight)
    out.matrix(model.head.dense.weight)
    out.floats(model.head.norm.weight)
    out.floats(model.bias)
    out.matrix(model.mix.weight)
    out.floats(model.weigh)
    # How words are cut, in numbers.
    closed = sorted({part for pair in vocab.ranks for part in pair} | {a + b for a, b in vocab.ranks} | set(vocab.tokens))
    number = {token: i for i, token in enumerate(closed)}
    merges = sorted(((number[a] << 32) | number[b], rank, number[a + b]) for (a, b), rank in vocab.ranks.items())
    out.ints([len(closed), len(merges)], "<u4")
    table = np.zeros(len(merges), dtype=[("pair", "<u8"), ("rank", "<u4"), ("made", "<u4")])
    table["pair"] = [m[0] for m in merges]
    table["rank"] = [m[1] for m in merges]
    table["made"] = [m[2] for m in merges]
    out.align()
    out.file.write(table.tobytes())
    out.ints([vocab.ids.get(token, -1) for token in closed])
    parts = []
    for token in closed:
        a, b = vocab.made.get(token, (None, None))
        parts += [number[a], number[b]] if a is not None else [-1, -1]
    out.ints(parts)
    letters = [(ord(token), number[token]) for token in closed if len(token) == 1]
    out.ints([len(letters)], "<u4")
    out.ints([value for pair in letters for value in pair], "<u4")
    size = out.file.tell()
    out.close()
    print(f"{name}.model {size / 1e6:.1f} MB, {len(bert.layers)} layers, {len(closed)} pieces to cut with, {len(merges)} merges")


if __name__ == "__main__":
    export(sys.argv[1] if len(sys.argv) > 1 else "sentence", int(sys.argv[2]) if len(sys.argv) > 2 else None)
