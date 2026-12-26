"""An evening in a cut stone: mountains and pines that stand in it, one behind the other, and a moon. On a longer key also a cabin and birds."""
import math

import bpy
import numpy as np
from mathutils import Vector

from common import *  # noqa: F403


def dusk(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    half, isLong = cap.width / 2, cap.width > 17
    # Half of a letter's width, by which the ends are measured.
    end = min(half, 6.9)
    # A key with six faces cut into it, that come together off the middle.
    cut_stone(cap, [
        ((0.1, 0.1, 10.2), (0.1, 0.12, 1)), ((0.62, 0.3, 9.2), (1, 0.35, 1.15)), ((-0.66, 0.35, 8.8), (-1, 0.45, 1.0)), ((-0.35, -0.6, 8.8), (-0.55, -1, 1.25)),
        ((0.45, -0.66, 8.4), (0.4, -1, 0.95)), ((0.1, 0.82, 8.6), (0.1, 1, 0.95))], ior=1.4, bright=1, haze=0.12 if isLong else 1)
    cap_body(cap, plastic("base", 0x130A26, 0.6, shine=0.1), inset=0.12, bottom=0.05, height=1.3, bevel=0.2, dish=0)

    # What stands in it is flat and faces whoever looks. Its sides follow the stone.
    def sheet(name, foot, v_, paint_it, material):
        """- foot: how high it stands at the front. - paint_it: takes places in the picture, gives their colors, and where there is something."""
        a, v = np.meshgrid(np.linspace(-1, 1, int(300 * half / end)), v_)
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
        return half - end + end * np.interp(v, [-8.4, -7.6, -6.6, -4, 2.0, 6.0, 8.0, 8.6], [0.5, 0.82, 0.92, 0.9, 0.84, 0.76, 0.7, 0.66])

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
        u_ = np.linspace(-half, half, int(300 * half / end))
        peaks = [(-0.42, 1.0, 0.36), (0.18, 0.62, 0.3), (0.72, 0.85, 0.3)] if number == 0 else [(-0.8, 0.8, 0.4), (0.4, 0.9, 0.42)] if number == 1 else [(-0.3, 0.6, 0.6), (0.85, 0.9, 0.45)]
        if isLong:
            # As many as there is room for, none like the other. In shares of a letter, as above.
            apart = (0.62, 1.05, 1.3)[number]
            tops = [(c + chance.normal(0, 0.13), chance.uniform(0.4, 1.0) ** 1.4 * 1.25) for c in np.arange(-half / end - 0.2, half / end + 0.3, apart)]
            peaks = [(c, h, (0.26 + 0.34 * h) * (1, 1.3, 1.8)[number]) for c, h in tops]
        ridge = np.max([h * np.clip(1 - np.abs(u_ / end - c) / w, 0, None) for c, h, w in peaks], axis=0) * tall
        ridge = line + ridge + 0.45 * noise(u_ * 0.9 + 9 * number, u_ * 0 + number, 3)
        if number == 2:
            # Pines on the last one, and none where the cabin is.
            home = -half * 0.34
            floor = ridge
            for _ in range(int(15 * cap.width / 12.5)):
                c, size = chance.uniform(-half, half), chance.uniform(1.8, 4.2 if isLong else 3.2)
                if isLong and abs(c - home) < 2.6:
                    continue
                base = np.interp(c, u_, floor)
                t = np.clip(1 - np.abs(u_ - c) / (0.3 * size), 0, None)
                saw = np.where(t > 0, base - 0.3 + size * (0.75 * t + 0.25 * np.floor(t * 4) / 4), -99)
                ridge = np.maximum(ridge, saw)
        v_ = np.linspace(-7.9, line + tall + 5.4, 320)
        slope = np.gradient(ridge, u_)

        def mountain(u, v):
            line_, turn = np.interp(u, u_, ridge), np.interp(u, u_, slope)
            side = smooth(-0.4, 0.5, turn + 0.8 * noise(u * 0.8, v * 0.8, 2))
            snow = (smooth(1.5, 0.2, line_ - v + 0.8 * noise(u * 1.4, v * 1.4, 2)) * (0.35 + 0.65 * side))[..., None]
            color = np.array(rgb(dark_)[:3]) * (0.7 + 0.6 * side[..., None])
            return color * (1 - snow) + np.array(rgb(lit)[:3]) * snow, v < line_

        sheet("ridge", foot, v_, mountain, painted("ridge", rough=0.8, glow=0.5))
        if number == 2 and isLong:
            cabin(home, float(np.interp(home, u_, ridge)) + 1.7, foot, v_[0])
    if isLong:
        birds = plastic("bird", 0x2A1440, 0.6)
        for k in range(5):
            u, v, size = half * 0.02 + 1.7 * k + chance.normal(0, 0.3), 4.6 + 0.55 * abs(k - 1.4) + chance.normal(0, 0.25), chance.uniform(0.55, 0.8)
            for side in (-1, 1):
                cord([at(u, v, 7.4), at(u + side * 0.5 * size, v + 0.42 * size, 7.4), at(u + side * 1.15 * size, v + 0.12 * size, 7.4)], 0.13, birds, 0.7)
        # A falling star.
        cord([at(-half * 0.62 + 5.2 * t, 6.9 - 2.0 * t, 7.0) for t in (1, 0.5, 0)], 0.17, plastic("star", 0xFFF6E0, 0.5, glow=2.2), 0.96)


def cabin(u, line, foot, lowest):
    """Dark against the woods, with light in its windows."""

    def shape(points, color, glow, nearer):
        verts = []
        for a, b in points:
            v = line + b
            verts.append(tuple(at(u + a, v, foot + 0.36 * (v - lowest) + nearer)))
        mesh = bpy.data.meshes.new("cabin")
        mesh.from_pydata(verts, [], [tuple(range(len(verts)))])
        add(mesh, plastic("cabin", color, 0.7, glow=glow))

    shape([(-1.7, -2.4), (1.7, -2.4), (1.7, 1.0), (0, 2.3), (-1.7, 1.0)], 0x5A3350, 0.5, 0.12)
    shape([(-2.15, 0.7), (0, 2.35), (2.15, 0.7), (2.15, 1.15), (0, 2.85), (-2.15, 1.15)], 0x1D0F2E, 0.4, 0.2)
    shape([(0.9, 1.9), (1.4, 1.5), (1.4, 2.9), (0.9, 2.9)], 0x1D0F2E, 0.4, 0.16)
    for a, b, w, h in ((-0.95, -0.35, 0.42, 0.45), (0.95, -0.35, 0.42, 0.45), (0, -0.75, 0.36, 0.7)):
        shape([(a - w, b - h), (a + w, b - h), (a + w, b + h), (a - w, b + h)], 0xFFC45A, 1.8, 0.3)
