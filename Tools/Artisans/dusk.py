"""An evening in a cut stone: mountains and pines that stand in it, one behind the other, and a moon."""
import math

import bpy
import numpy as np
from mathutils import Vector

from common import *  # noqa: F403


def dusk(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    half = cap.width / 2
    # A key with six faces cut into it, that come together off the middle.
    cut_stone(cap, [
        ((0.1, 0.1, 10.2), (0.1, 0.12, 1)), ((0.62, 0.3, 9.2), (1, 0.35, 1.15)), ((-0.66, 0.35, 8.8), (-1, 0.45, 1.0)), ((-0.35, -0.6, 8.8), (-0.55, -1, 1.25)),
        ((0.45, -0.66, 8.4), (0.4, -1, 0.95)), ((0.1, 0.82, 8.6), (0.1, 1, 0.95))], ior=1.4, bright=1)
    cap_body(cap, plastic("base", 0x130A26, 0.6, shine=0.1), inset=0.12, bottom=0.05, height=1.3, bevel=0.2, dish=0)

    # What stands in it is flat and faces whoever looks. Its sides follow the stone.
    def sheet(name, foot, v_, paint_it, material):
        """- foot: how high it stands at the front. - paint_it: takes places in the picture, gives their colors, and where there is something."""
        a, v = np.meshgrid(np.linspace(-1, 1, 300), v_)
        u = a * width_at(v)
        color, keep = paint_it(u, v)
        z = foot + 0.36 * (v - v_[0])
        w = (z - v * UP[2]) / TOWARD[2]
        verts = np.stack([u, v * UP[1] + w * TOWARD[1], z], axis=2)
        number = -np.ones(v.shape, dtype=int)
        number[keep] = np.arange(keep.sum())
        a, b, c, d = number[:-1, :-1], number[:-1, 1:], number[1:, 1:], number[1:, :-1]
        whole = (a >= 0) & (b >= 0) & (c >= 0) & (d >= 0)
        mesh = bpy.data.meshes.new(name)
        mesh.from_pydata(verts[keep].tolist(), [], np.stack([a[whole], b[whole], c[whole], d[whole]], axis=1).tolist())
        mesh.update()
        add(mesh, material)
        paint(mesh, color[keep])

    def width_at(v):
        """How wide the stone is there, a little less."""
        return half * np.interp(v, [-8.4, -7.6, -6.6, -4, 2.0, 6.0, 8.0, 8.6], [0.5, 0.82, 0.92, 0.9, 0.84, 0.76, 0.7, 0.66])

    stops = [(-6.5, 0xFFB25A), (-2.6, 0xFF8A4A), (-0.4, 0xF2508F), (2.0, 0x9A45D0), (4.8, 0x3E4FB5), (8.6, 0x0F6E8C)]

    def sky(u, v):
        high = v + 0.9 * noise(u * 0.25, v * 0.25, 2)
        color = np.stack([np.interp(high, [s[0] for s in stops], [rgb(s[1])[k] for s in stops]) for k in range(3)], axis=2)
        below = smooth(-2.0, -3.4, v)[..., None]
        color = color * (1 - below) + np.array(rgb(0x1B1035)[:3]) * below
        mist = (np.clip(1 - np.abs(noise(u * 0.16 + 3, v * 0.42, 3)) / 0.16, 0, 1) * smooth(7, 1, v) * 0.35)[..., None]
        color = color * (1 - mist) + np.array([1.0, 0.8, 0.9]) * mist
        stars = (chance.random(u.shape) > 0.9985) & (v > 3.0)
        return np.where(stars[..., None], 2.5, color), np.ones(u.shape, bool)

    sheet("sky", 1.4, np.linspace(-7.9, 8.2, 340), sky, painted("sky", rough=0.6, glow=0.85))
    put(primitive("ball", "moon", plastic("moon", 0xFFF3D0, 0.5, glow=1.6)), at(half * 0.36, 4.3, 7.0), 1.15)

    # Mountains, each nearer one darker, the first with snow that takes the evening's color.
    for number, (foot, line, tall, dark_, lit) in enumerate([(2.0, -1.0, 3.6, 0x6B3A8F, 0xFFB2C4), (2.7, -3.0, 2.6, 0x35205C, 0xC96BB0), (3.4, -5.6, 1.4, 0x130A26, 0x2C1747)]):
        u_ = np.linspace(-half, half, 300)
        peaks = [(-0.42, 1.0, 0.36), (0.18, 0.62, 0.3), (0.72, 0.85, 0.3)] if number == 0 else [(-0.8, 0.8, 0.4), (0.4, 0.9, 0.42)] if number == 1 else [(-0.3, 0.6, 0.6), (0.85, 0.9, 0.45)]
        ridge = np.max([h * np.clip(1 - np.abs(u_ / half - c) / w, 0, None) for c, h, w in peaks], axis=0) * tall
        ridge = line + ridge + 0.45 * noise(u_ * 0.9 + 9 * number, u_ * 0 + number, 3)
        if number == 2:
            # Pines on the last one.
            for _ in range(int(15 * cap.width / 12.5)):
                c, size = chance.uniform(-half, half), chance.uniform(1.8, 3.2)
                base = np.interp(c, u_, ridge)
                t = np.clip(1 - np.abs(u_ - c) / (0.3 * size), 0, None)
                saw = np.where(t > 0, base - 0.3 + size * (0.75 * t + 0.25 * np.floor(t * 4) / 4), -99)
                ridge = np.maximum(ridge, saw)
        v_ = np.linspace(-7.9, line + tall + 3.2, 260)
        slope = np.gradient(ridge, u_)

        def mountain(u, v):
            line_, turn = np.interp(u, u_, ridge), np.interp(u, u_, slope)
            side = smooth(-0.4, 0.5, turn + 0.8 * noise(u * 0.8, v * 0.8, 2))
            snow = (smooth(1.5, 0.2, line_ - v + 0.8 * noise(u * 1.4, v * 1.4, 2)) * (0.35 + 0.65 * side))[..., None]
            color = np.array(rgb(dark_)[:3]) * (0.7 + 0.6 * side[..., None])
            return color * (1 - snow) + np.array(rgb(lit)[:3]) * snow, v < line_

        sheet("ridge", foot, v_, mountain, painted("ridge", rough=0.8, glow=0.5))
