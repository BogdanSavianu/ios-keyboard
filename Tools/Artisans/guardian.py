"""A lion that guards the board, lacquered red, with a mane of golden curls. Our own, after none in particular."""
import math

import numpy as np
from mathutils import Vector

from common import *  # noqa: F403


def guardian(cap, look):
    share = 0.9  # it is drawn larger than it is, and has to stay on its key
    half = cap.width / 2 / share
    wide = min((half - 1.75) / 6.7, 1.25)
    red = plastic("red", look["skin"], 0.3, 0.6, 0.05)
    gold = plastic("gold", look["mane"], 0.32, 0.3, metal=0.55)
    bone = plastic("bone", look["bone"], 0.35, 0.3, 0.15)
    dark = plastic("dark", look["eye"], 0.12, 0.8)
    seat = cap_body(cap, plastic("seat", look["seat"], 0.35, 0.4), height=4.0, bevel=1.1, dish=0.3)
    low, high = (-half - 4, -14, 1), (half + 4, 13, 21)

    def spot(u, v, z):
        return tuple(at(u * wide, v, z))

    # The mane: curls along the edge of the key, and on a wide one more of them inside.
    def round_the_edge(inset):
        """Evenly along a rounded box, the same on both sides, from the top."""
        w, top, foot, r = half - 1.8 - inset, 8.8 - inset * 0.9, -6.8 + inset * 0.9, 2.6
        if w < 3:
            return []
        way = [(0, top), (w - r, top)] + [(w - r + r * math.sin(t), top - r + r * math.cos(t)) for t in np.linspace(0, math.pi / 2, 9)[1:]]
        way += [(w - r + r * math.cos(t), foot + r - r * math.sin(t)) for t in np.linspace(0, math.pi / 2, 9)] + [(0, foot)]
        way = np.array(way)
        far = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(way, axis=0).T))])
        steps = np.linspace(0, far[-1], round(far[-1] / 3.05) + 1)
        return list(zip(np.interp(steps, far, way[:, 0]), np.interp(steps, far, way[:, 1])))

    curls = []
    for ring in range(4):
        spots = round_the_edge(3.0 * ring)
        # Inside, only beside the head.
        curls += [(u, v, 7.0 + 0.5 * ring, 1.75) for u, v in spots if ring == 0 or u > 5.6 * wide]
    mane = Clay(low, high)
    mane.block((-half + 1.4, -6.6, 1.5), (half - 1.4, 5.6, 5.6), 2.0, 0)
    mane.ball(spot(0, 1.8, 6.4), (6.0 * wide, 6.4, 3.4), 0.5, turn=TURN)
    for u, v, z, size in curls:
        for side in (-1, 1) if u > 0.1 else (1,):
            mane.ball(tuple(at(side * u, v, z)), (size, size, size * 0.95), 0.2, turn=TURN)
    for u, v, z, size in curls:
        for side in (-1, 1) if u > 0.1 else (1,):
            middle, line = at(side * u, v, z), []
            for k in range(34):
                t = k / 33
                a, r = side * (0.6 + 1.75 * math.tau * t), size * 0.92 * (1 - t) ** 0.8
                line.append((*(middle + FACING @ Vector((r * math.cos(a), r * math.sin(a), size * 0.95 * math.sqrt(max(1 - (r / size) ** 2, 0))))), 0.17))
            mane.cord(line, 0.12, cut=True)
    mane.mesh("mane", gold)

    # The head.
    head = Clay(low, high)
    head.ball(spot(0, 2.6, 9.0), (4.9 * wide, 5.0, 4.4), 0, turn=TURN)
    head.ball(spot(0, 5.4, 9.8), (3.9 * wide, 2.9, 3.7), 1.0, turn=TURN)
    for side in (-1, 1):
        head.ball(spot(side * 2.0, 0.9, 12.4), (2.2 * wide, 1.45, 1.6), 0.7, turn=TURN)  # the upper lip
        head.ball(spot(side * 3.9, 1.9, 11.0), (1.35 * wide, 1.6, 1.4), 0.6, turn=TURN)  # cheeks
        head.ball(spot(side * 2.15, 4.5, 13.3), (1.35 * wide, 1.05, 0.9), 0.15, cut=True, turn=TURN)  # sockets
    head.ball(spot(0, -3.0, 11.0), (3.3 * wide, 1.5, 2.1), 0.8, turn=TURN)  # the jaw
    head.ball(spot(0, 2.6, 13.6), (1.75 * wide, 1.0, 1.3), 0.5, turn=TURN)  # the nose
    head.ball(spot(0, 4.4, 12.8), (0.85 * wide, 1.7, 1.1), 0.5, turn=TURN)
    for side in (-1, 1):
        head.ball(spot(side * 0.78, 2.2, 14.8), (0.42, 0.34, 0.6), 0.15, cut=True, turn=TURN)
        # Ears, out through the mane.
        root, tip = at(side * 3.9 * wide, 7.4, 10.2), at(side * 6.4 * wide, 11.0, 11.0)
        head.cord([(*root, 1.55), (*root.lerp(tip, 0.55), 1.15), (*tip, 0.25)], 0.5)
        head.cord([(*(root.lerp(tip, 0.1) + 1.25 * Vector(TOWARD)), 0.75), (*(root.lerp(tip, 0.7) + 0.8 * Vector(TOWARD)), 0.35)], 0.2, cut=True)
    # Its grin.
    head.ball(spot(0, -1.0, 12.6), (3.55 * wide, 1.25, 2.6), 0.25, cut=True, turn=TURN)
    skin = head.mesh("head", painted("lacquer", rough=0.28, coat=0.6))
    points = np.empty(len(skin.data.vertices) * 3, dtype=np.float32)
    skin.data.vertices.foreach_get("co", points)
    u, v = seen(points.reshape(-1, 3))
    inside = (((u / (3.6 * wide)) ** 2 + ((v + 1.0) / 1.3) ** 2) < 1) & (points.reshape(-1, 3)[:, 2] < 12.2)
    colors = np.where(inside[:, None], np.array(rgb(0x3A0610)[:3]), np.array(rgb(look["skin"])[:3]))
    paint(skin.data, colors)

    def on(u, v):
        found = head.hit(u * wide, v)
        return (Vector(found[0]), Vector(found[1])) if found else (at(u * wide, v, 12), Vector(TOWARD))

    # Teeth, and four fangs.
    teeth = Clay(low, high, 0.07)
    for k in range(-2, 3):
        teeth.ball(spot(k * 0.98, -0.35 - 0.05 * k * k, 13.0), (0.5 * wide, 0.62, 0.45), 0.02, turn=TURN)
        teeth.ball(spot(k * 0.92, -1.85 - 0.02 * k * k, 12.6), (0.46 * wide, 0.5, 0.45), 0.02, turn=TURN)
    for side in (-1, 1):
        teeth.cord([(*at(side * 2.85 * wide, 0.1, 13.6), 0.62), (*at(side * 2.95 * wide, -1.3, 13.9), 0.4), (*at(side * 2.8 * wide, -2.3, 13.9), 0.08)], 0.1)
        teeth.cord([(*at(side * 2.1 * wide, -2.4, 12.9), 0.5), (*at(side * 2.2 * wide, -1.3, 13.4), 0.32), (*at(side * 2.15 * wide, -0.6, 13.6), 0.06)], 0.1)
    # Brows and a moustache of the same.
    for side in (-1, 1):
        brow = [(0.75, 5.1, 0.55), (1.7, 6.0, 0.72), (2.9, 6.2, 0.72), (3.9, 5.6, 0.55), (4.2, 4.7, 0.42), (3.7, 4.2, 0.3)]
        teeth.cord([(*(on(side * u, v)[0] + 0.25 * Vector(TOWARD)), r) for u, v, r in brow], 0.2)
        lip = [(0.5, 1.25, 0.34), (1.9, 0.55, 0.42), (3.4, 0.7, 0.4), (4.5, 1.6, 0.36), (4.6, 2.6, 0.28), (3.9, 2.9, 0.2)]
        teeth.cord([(*(on(side * u, v)[0] + 0.15 * Vector(TOWARD)), r) for u, v, r in lip], 0.15)
        beard = [(0.55 + 0.9 * 1.2, -3.3, 0.5), (2.1, -4.4, 0.55), (1.6, -5.4, 0.42), (0.9, -5.2, 0.28)]
        teeth.cord([(*(on(side * u, max(v, -4.2))[0] + 0.3 * Vector(TOWARD) + FACING @ Vector((0, min(v + 4.2, 0), 0))), r) for u, v, r in beard], 0.2)
    teeth.mesh("bone", bone)

    ball = {name: primitive("ball", name, material) for name, material in dict(
        white=plastic("white", 0xFFD75A, 0.2, 0.8, glow=0.35), dark=dark, shine=plastic("shine", 0xFFFFFF, 0.2, glow=1.4), gem=plastic("gem", look["gem"], 0.08, 1.0, glow=0.35),
        gold=gold).items()}
    for side in (-1, 1):
        eye = at(side * 2.15 * wide, 4.35, 12.2)
        put(ball["white"], eye, (1.05, 0.95, 0.95), TOWARD)
        put(ball["dark"], eye + FACING @ Vector((-side * 0.12, -0.05, 0.72)), (0.5, 0.56, 0.36), TOWARD)
        put(ball["shine"], eye + FACING @ Vector((-0.2, 0.28, 1.05)), 0.19, TOWARD)
    # A jewel on its forehead.
    spot_, way = on(0, 7.0)
    put(ball["gold"], spot_, (1.35, 1.35, 0.6), way)
    put(ball["gem"], spot_ + way * 0.35, (0.95, 0.95, 0.85), way)
    fit(share, tuple(at(0, -9.0, 2.0)), [seat])
