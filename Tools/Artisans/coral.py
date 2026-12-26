"""A reef in a tall block of clear resin, cut with a few large faces."""
import math

import numpy as np
from mathutils import Vector

from common import *  # noqa: F403


CUTS = [
    # The corners cut off.
    [((0, 0, 10.0), (0, 0.04, 1)), ((0.7, 0.7, 7.6), (1, 1, 0.75)), ((-0.72, 0.66, 8.2), (-1, 0.9, 0.7)), ((-0.68, -0.72, 7.8), (-0.9, -1, 0.8)), ((0.74, -0.68, 8.3), (1, -0.9, 0.7))],
    # Two long faces that meet over the middle.
    [((0.1, 0, 10.4), (0.42, 0.02, 1)), ((0.1, 0, 10.4), (-0.34, 0.06, 1)), ((0, -0.66, 8.6), (0.1, -1, 0.8)), ((0, 0.78, 8.8), (-0.1, 1, 0.8))],
    # A small table with a slope to each side.
    [((0, 0.05, 10.1), (0.03, 0.05, 1)), ((0.58, 0, 9.6), (1, 0.1, 1.2)), ((-0.6, 0, 9.4), (-1, -0.12, 1.2)), ((0, -0.62, 9.5), (0.15, -1, 1.1)), ((0, 0.72, 9.4), (-0.1, 1, 1.1))],
]


def coral(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    half, deep = cap.width / 2 - 1.5, DEPTH / 2 - 1.7
    cut_stone(cap, CUTS[look["cut"]], tint=look["resin"], ior=1.4, bright=(1, 3, 1)[look["cut"]])

    cap_body(cap, plastic("base", look["ground"][1], 0.6, shine=0.1), inset=0.12, bottom=0.05, height=1.5, bevel=0.3, dish=0)

    def hill(x, y):
        """A mound with bumps, highest at the back."""
        r = (np.abs(x / half) ** 3 + np.abs((y - 0.4) / deep) ** 3) ** (1 / 3)
        return 0.6 + (4.4 - 0.3 * np.asarray(y) / deep) * np.clip(1 - r**2.4, 0, None) ** 0.5 + 0.8 * noise(np.asarray(x) * 0.4, np.asarray(y) * 0.4, 2)

    def standing(x, y):
        e = 0.15
        n = np.array([hill(x - e, y) - hill(x + e, y), hill(x, y - e) - hill(x, y + e), 2 * e])
        return Vector(n / np.linalg.norm(n))

    xs, ys = np.linspace(-half, half, 150), np.linspace(-deep, deep, 190)
    x, y = np.meshgrid(xs, ys)
    z = hill(x, y)
    ground, keep = surface("ground", xs, ys, z, z > 0.55, painted("ground", rough=0.6))
    mix = smooth(-0.35, 0.35, noise(x * 0.35 + 9, y * 0.35, 3))[keep][:, None]
    paint(ground.data, np.array(rgb(look["ground"][0])[:3]) * (1 - mix) + np.array(rgb(look["ground"][1])[:3]) * mix)

    def somewhere(most):
        while True:
            x, y = chance.uniform(-half, half), chance.uniform(-deep, deep)
            if (abs(x / half) ** 3 + abs((y - 0.4) / deep) ** 3) ** (1 / 3) < most:
                return x, y

    beads = [primitive("ball", "bead", plastic("bead", c, 0.4, 0.3, 0.15, glow=0.12), detail=2) for c in look["beads"]]
    for _ in range(int(1100 * cap.width / 12.5)):
        x, y = somewhere(0.99)
        size = chance.uniform(0.26, 0.55)
        # Neighbors are mostly alike.
        kind = (float(noise(x * 0.3 + 40, y * 0.3, 2)) + 0.5) * len(beads) + chance.normal(0, 0.45)
        n = standing(x, y)
        put(beads[int(np.clip(kind, 0, len(beads) - 1))], Vector((x, y, float(hill(x, y)))) + n * chance.uniform(0, 0.4), size, n)

    # Tubes with an open mouth, in bunches, as tall as there is room.
    taken = []
    for _ in range(3000):
        if len(taken) >= round(17 * cap.width / 12.5):
            break
        x, y = somewhere(0.93)
        if any((x - a) ** 2 + (y - b) ** 2 < 2.35**2 for a, b in taken):
            continue
        taken.append((x, y))
        n = (standing(x, y) * 0.7 + Vector((chance.normal(0, 0.2), -0.25 + chance.normal(0, 0.15), 0.55))).normalized()
        size, long = chance.uniform(0.85, 1.35), chance.uniform(0.4, 1.5)
        rim, heart = look["cups"][chance.integers(len(look["cups"]))]
        root = Vector((x, y, float(hill(x, y)) - 0.4))
        tip = root + n * (long + 0.4)
        side = plastic("side", rim, 0.4, 0.3, 0.2, glow=0.08)
        cord([root, root.lerp(tip, 0.5), tip], size * 0.86, side)
        put(primitive("ring", "rim", side, major=0.74, minor=0.27, squash=1.2), tip, size, n)
        put(primitive("ball", "heart", plastic("heart", heart, 0.45, 0.2, 0.2, glow=0.4)), tip, (size * 0.6, size * 0.6, size * 0.2), n)

    # Fans that branch, behind them.
    twig = plastic("twig", look["fan"], 0.45, 0.2, 0.2, glow=0.2)

    def branch(root, way, long, thick, left):
        tip = root + way * long
        cord([root, root.lerp(tip, 0.5) + Vector((chance.normal(0, 0.1), 0, 0)), tip], thick, twig, 0.3)
        for turn in (-1, 1) if left else ():
            branch(tip, (way + Vector((turn * chance.uniform(0.35, 0.7), chance.normal(0, 0.1), 0.05))).normalized(), long * 0.72, thick * 0.74, left - 1)

    for share in look["fans"]:
        x = share * half * 0.75
        branch(Vector((x, deep * 0.4, float(hill(x, deep * 0.4)) - 0.4)), Vector((0.2 * share, 0.75, 0.8)).normalized(), 1.7, 0.36, 3)
    # Air that stayed in it.
    air = primitive("ball", "air", plastic("air", 0xFFFFFF, 0.1, 1.0, glow=0.6))
    for _ in range(int(12 * cap.width / 12.5)):
        x, y = somewhere(0.7)
        put(air, (x, y, float(hill(x, y)) + chance.uniform(0.9, 2.4)), chance.uniform(0.09, 0.2))
