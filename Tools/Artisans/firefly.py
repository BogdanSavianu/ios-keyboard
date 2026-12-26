"""A firefly that sits on its key: our own creature, after which the keyboard is named."""
import math

import bpy
import numpy as np
from mathutils import Vector

from common import *  # noqa: F403


def firefly(cap, look):
    half = cap.width / 2
    wide = min(half / 6.9, 1.3)
    skin = plastic("skin", look["skin"], 0.4, 0.25, 0.2)
    dark = plastic("dark", look["dark"], 0.38, 0.3, 0.1)
    glow = plastic("glow", look["glow"], 0.35, 0.3, 0.3, glow=0.75)
    # It fills its key, whose foot is all one sees of it.
    cap_body(cap, plastic("seat", look["seat"], 0.42, 0.2, 0.1), height=2.6, bevel=0.9, dish=0.2)

    head = Clay((-half - 2, -12, 1), (half + 2, 12, 20))
    middle = at(0, 4.2, 7.4)
    head.ball(tuple(middle), (5.9 * wide, 4.3, 4.2), 0, turn=TURN)
    head.ball(tuple(at(0, 2.7, 7.3)), (6.2 * wide, 3.4, 4.0), 1.2, turn=TURN)
    head.mesh("head", skin)

    def on(u, v):
        found = head.hit(u, v)
        return (Vector(found[0]), Vector(found[1])) if found else (middle, Vector(TOWARD))

    # Its belly is the lantern, in rings.
    belly = Clay((-half - 1, -13, 1), (half + 1, 6, 14))
    below = at(0, -2.7, 4.6)
    belly.ball(tuple(below), (5.3 * wide, 5.0, 4.0), 0, turn=TURN)
    lit = belly.mesh("belly", painted("belly", rough=0.35, coat=0.3, glow=0.45))
    points = np.empty(len(lit.data.vertices) * 3, dtype=np.float32)
    lit.data.vertices.foreach_get("co", points)
    u, v = seen(points.reshape(-1, 3))
    # The rings hang a little, as on something round. Between them it is brightest.
    v = v + 2.9 - 0.035 * u**2
    ring = np.max([smooth(0.62, 0.42, np.abs(v - high)) for high in (1.6, -1.1, -3.8)], axis=0)[:, None]
    warm = np.clip(np.abs((v + 1.1) % 2.7 - 1.35) / 1.35, 0, 1)[:, None]
    light_, deep = np.array(rgb(look["glow"])[:3]), np.array(rgb(look["deep"])[:3])
    paint(lit.data, (light_ * (1 - warm * 0.7) + deep * warm * 0.7) * (1 - ring) + np.array(rgb(look["dark"])[:3]) * ring)

    ball = {name: primitive("ball", name, material) for name, material in dict(
        eye=plastic("eye", 0x160C22, 0.06, 1.0), iris=plastic("iris", look["glow"], 0.3, 0.4, glow=0.35), shine=plastic("shine", 0xFFFFFF, 0.2, glow=1.4),
        cheek=plastic("cheek", look["cheek"], 0.5, 0.1, 0.2), tip=glow, dark=dark, skin=skin).items()}
    for side in (-1, 1):
        u = side * 2.8 * wide
        spot, way = on(u, 3.9)
        put(ball["eye"], spot - way * 0.45, (1.75, 2.1, 1.05), way)
        # The lantern shines into its eyes from below.
        put(ball["iris"], spot + FACING @ Vector((0, -0.85, 0.12)) + way * 0.2, (0.95, 0.62, 0.36), way)
        put(ball["shine"], spot + FACING @ Vector((-0.42, 0.72, 0)) + way * 0.5, (0.52, 0.58, 0.2), way)
        spot, way = on(side * 4.7 * wide, 1.5)
        put(ball["cheek"], spot - way * 0.08, (0.85, 0.5, 0.2), way)
    cord([spot + way * 0.05 for spot, way in (on(u * wide, v) for u, v in ((-0.95, 1.65), (0, 1.05), (0.95, 1.65)))], 0.19, dark)

    # Antennae with lit tips.
    for side in (-1, 1):
        root, _ = on(side * 2.0 * wide, 7.5)
        line = [root + FACING @ Vector((side * u * wide, v, w)) for u, v, w in ((0, -0.4, -0.3), (0.2, 0.8, 0.7), (0.9, 1.5, 1.1), (2.0, 1.4, 1.2))]
        cord(line, 0.33, dark, 0.3)
        put(ball["tip"], line[-1], 1.0)

    # Arms on its belly, and feet over the edge.
    for side in (-1, 1):
        limb = Clay((-half - 3, -16, -2), (half + 3, 4, 14))
        limb.cord([(*at(side * 5.3 * wide, 0.2, 6.0), 1.05), (*at(side * 6.0 * wide, -2.7, 5.4), 1.05), (*at(side * 4.0 * wide, -4.3, 7.4), 1.1)], 0.4)
        limb.ball(tuple(at(side * 3.7 * wide, -4.4, 7.6)), 1.3, 0.3)
        limb.mesh("arm", skin)
        foot = Clay((-half - 3, -17, -3), (half + 3, 0, 9))
        foot.ball(tuple(at(side * 3.0 * wide, -6.7, 3.0)), (1.9, 1.7, 2.0), 0, turn=TURN)
        foot.ball(tuple(at(side * 3.2 * wide, -7.0, 4.0)), (1.9, 1.6, 1.3), 0.6, turn=TURN)
        foot.mesh("foot", dark)

    # Wings behind it, thin and clear.
    glass = plastic("wing", look["wing"], 0.15, 0.7, glow=0.15)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.78
    vein = plastic("vein", 0xFFFFFF, 0.3, glow=0.4)
    for side in (-1, 1):
        for (u, v, z), long, a in (((4.0, 3.2, 3.8), 4.3, 28), ((4.0, 1.4, 3.4), 3.7, -8)):
            root = at(side * u * wide, v, z)
            a = math.radians(a)
            way, across = FACING @ Vector((side * math.cos(a), math.sin(a), 0)), FACING @ Vector((-side * math.sin(a), math.cos(a), 0))
            face, count, verts = Vector(TOWARD), 32, [root]
            for k in range(count):
                b = math.tau * k / count
                along = 0.5 - 0.5 * math.cos(b)
                verts.append(root + way * long * along + across * math.sin(b) * 0.33 * long * (0.35 + 0.65 * along) + face * 0.5 * math.sin(math.pi * along))
            mesh = bpy.data.meshes.new("wing")
            mesh.from_pydata([tuple(p) for p in verts], [], [(0, k, k + 1) for k in range(1, count)] + [(0, count, 1)])
            thick = add(mesh, glass).modifiers.new("thick", "SOLIDIFY")
            (thick.thickness, thick.offset) = (0.35, 0)
            for off in (-0.4, 0.4):
                cord([root + face * 0.4, root + way * long * 0.5 + across * off + face * 0.75, root + way * long * 0.85 + across * off * 2 + face * 0.5], 0.11, vein, 0.6)
