"""A reef in a tall block of clear resin: branches, tubes, brain corals and fans that grow in groups, with fish above it on longer keys."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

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
    half, deep = cap.width / 2 - 0.9, DEPTH / 2 - 1.2
    isLong = cap.width > 17
    cut_stone(cap, CUTS[look["cut"]], tint=look["resin"], ior=1.4, bright=(1, 3, 1)[look["cut"]], haze=0.22 if isLong else 0.8)
    cap_body(cap, plastic("base", look["ground"][1], 0.6, shine=0.1), inset=0.12, bottom=0.05, height=1.5, bevel=0.3, dish=0)

    def edge(x, y):
        """0 in the middle, 1 at the wall. The ends are the same however long it is."""
        side = np.clip(np.abs(x) - (half - 5.2), 0, None) / 5.2
        return (side**3 + np.abs((np.asarray(y) - 0.2) / deep) ** 3) ** (1 / 3)

    def sand(x, y):
        """On a longer key a path of sand winds between the corals: how far a place is inside it."""
        if not isLong:
            return np.full(np.broadcast(x, y).shape, -9.0)
        middle = 1.9 * np.sin(np.asarray(x) * 0.27 + look["seed"]) + 0.8 * noise(np.asarray(x) * 0.2, 7.0, 1) - 0.2
        return 1.5 + 0.7 * noise(np.asarray(x) * 0.3 + 20, 3.0, 1) + 0.3 * noise(np.asarray(x) * 0.9, np.asarray(y) * 0.9, 1) - np.abs(np.asarray(y) - middle)

    def hill(x, y):
        x, y = np.asarray(x, dtype=float), np.asarray(y, dtype=float)
        swell = 1 + 0.35 * noise(x * 0.13 + 50, y * 0.1, 2) * min(cap.width / 25, 1)
        return 0.7 + (3.5 - 0.5 * y / deep) * swell * np.clip(1 - edge(x, y) ** 3, 0, None) ** 0.5 + 0.7 * noise(x * 0.35, y * 0.35, 2) - 1.1 * smooth(-0.8, 0.5, sand(x, y))

    def standing(x, y):
        e = 0.2
        n = np.array([float(hill(x - e, y) - hill(x + e, y)), float(hill(x, y - e) - hill(x, y + e)), 2 * e])
        return Vector(n / np.linalg.norm(n))

    xs, ys = np.linspace(-half, half, int(150 * cap.width / 13)), np.linspace(-deep, deep, 190)
    x, y = np.meshgrid(xs, ys)
    z = hill(x, y)
    ground, keep = surface("ground", xs, ys, z, edge(x, y) < 1, painted("ground", rough=0.6, glow=0.16))
    mix = smooth(-0.35, 0.35, noise(x * 0.35 + 9, y * 0.35, 3))[keep][:, None]
    color = np.array(rgb(look["ground"][0])[:3]) * (1 - mix) + np.array(rgb(look["ground"][1])[:3]) * mix
    ripple = 0.88 + 0.12 * np.sin(x * 2.2 + 4 * noise(x * 0.3, y * 0.3, 2) + y * 1.1)
    dry = smooth(-0.35, 0.15, sand(x, y))
    paint(ground.data, color * (1 - dry[keep][:, None]) + (np.array(rgb(look["sand"])[:3]) * ripple[..., None])[keep] * dry[keep][:, None])

    taken = []

    def spots(count, room, most=0.66, tries=60, onSand=False):
        """Places with nothing else on them."""
        found = 0
        for _ in range(count * tries):
            if found >= count:
                return
            x, y = chance.uniform(-half, half), chance.uniform(-deep, deep)
            if edge(x, y) > most or (float(sand(x, y)) > (0.6 - room * 0.75)) != onSand or any((x - a) ** 2 + (y - b) ** 2 < (0.86 * (room + r)) ** 2 for a, b, r in taken):
                continue
            taken.append((x, y, room))
            found += 1
            yield x, y, Vector((x, y, float(hill(x, y)))), standing(x, y)

    area = cap.width / 12.5
    up = Vector((0, -0.28, 0.96))
    colors = look["corals"]

    def lean(n, much=0.5):
        """Upward, and never out through the walls."""
        return (Vector((n.x * 0.3, n.y * 0.3, n.z)) * (1 - much) + up * much + Vector((chance.normal(0, 0.12), chance.normal(0, 0.1), 0))).normalized()

    # Brain corals: round, with winding valleys.
    for x, y, foot, n in spots(round(1.1 * area + 0.3), 2.3, 0.6):
        size, (dark, bright) = chance.uniform(2.1, 2.9), colors[chance.integers(len(colors))]
        brain(foot + n * size * 0.15, n, size, dark, bright, Noise(int(chance.integers(1e6))))
    # Tubes with an open mouth, in bunches of one color.
    for x, y, foot, n in spots(round(2.3 * area + 0.4), 2.0):
        rim, heart = look["cups"][chance.integers(len(look["cups"]))]
        side, inside = plastic("side", rim, 0.4, 0.3, 0.2, glow=0.1), plastic("heart", heart, 0.45, 0.2, 0.2, glow=0.35)
        for k in range(chance.integers(3, 6)):
            a = math.tau * k / 4.6 + chance.uniform(0, 0.6)
            r = 0 if k == 0 else 1.45
            size, long = chance.uniform(0.8, 1.15) * (1.15 if k == 0 else 1), chance.uniform(1.2, 2.4)
            root = foot + Vector((r * 0.6 * math.cos(a), r * 0.6 * math.sin(a), -0.4))
            way = (lean(n) + Vector((0.42 * r * math.cos(a), 0.42 * r * math.sin(a), 0))).normalized()
            tip = root + way * (long + 0.4)
            # Not through the wall.
            if abs(tip.x) + size > half - 0.2:
                continue
            cord([root, root.lerp(tip, 0.5), tip], size * 0.8, side)
            put(primitive("ring", "rim", side, major=0.74, minor=0.27, squash=1.2), tip, size, way)
            put(primitive("ball", "heart", inside), tip - way * 0.12, (size * 0.62, size * 0.62, size * 0.2), way)
    # Anemones: many soft arms with light tips.
    for x, y, foot, n in spots(round(2.2 * area + 0.4), 2.0):
        dark, bright = colors[chance.integers(len(colors))]
        pale = tuple(0.45 + 0.55 * c for c in rgb(bright)[:3]) + (1,)
        arm, tips = plastic("arm", bright, 0.45, 0.25, 0.3, glow=0.1), primitive("ball", "tip", plastic("tip", pale, 0.4, 0.3, 0.3, glow=0.3), detail=2)
        size, way, bend = chance.uniform(0.9, 1.15), lean(n, 0.7), Vector((chance.normal(0, 0.25), chance.normal(0, 0.25), 0))
        put(primitive("ball", "heap", plastic("heap", dark, 0.6), detail=2), foot, (1.5 * size, 1.5 * size, 1.1 * size), way)
        turn = way.to_track_quat("Z", "Y")
        for k in range(46):
            high = 1 - 0.86 * (k + 0.5) / 46
            flat = math.sqrt(1 - high**2)
            out = turn @ Vector((flat * math.cos(2.4 * k), flat * math.sin(2.4 * k), high))
            tip = foot + out * chance.uniform(1.95, 2.25) * size + bend * high
            cord([foot + out * 0.8 * size, foot + out * 1.5 * size + bend * 0.3, tip], 0.2 * size, arm, 0.15)
            put(tips, tip, 0.27 * size)
    # Fans that branch, along the back.
    twig = plastic("twig", look["fan"], 0.45, 0.2, 0.2, glow=0.25)

    def branch(root, way, long, thick, left):
        tip = root + way * long
        cord([root, root.lerp(tip, 0.5) + Vector((chance.normal(0, 0.1), 0, 0)), tip], thick, twig, 0.3)
        for turn in (-1, 1) if left else ():
            branch(tip, (way + Vector((turn * chance.uniform(0.35, 0.7), chance.normal(0, 0.1), 0.05))).normalized(), long * 0.74, thick * 0.74, left - 1)

    places = [share * (half - 1) * 0.75 for share in look["fans"]] if not isLong else list(np.arange(-half + 4 + 3 * chance.random(), half - 3, 13.5))
    for x in places:
        branch(Vector((x, deep * 0.45, float(hill(x, deep * 0.45)) - 0.4)), Vector((0.1 * chance.normal(), 0.6, 0.8)).normalized(), 1.9, 0.36, 3)
    # Small round ones cover what is left, in patches of a color.
    beads = [primitive("ball", "bead", plastic("bead", c, 0.4, 0.3, 0.15, glow=0.1), detail=2) for c in look["beads"]]
    for _ in range(int(900 * area)):
        x, y = chance.uniform(-half, half), chance.uniform(-deep, deep)
        if edge(x, y) > 0.97 or float(sand(x, y)) > -0.1 or any((x - a) ** 2 + (y - b) ** 2 < (0.62 * r) ** 2 for a, b, r in taken):
            continue
        size = chance.uniform(0.24, 0.5)
        kind = (float(noise(x * 0.24 + 40, y * 0.24, 2)) * 1.15 + 0.5) * len(beads) + chance.normal(0, 0.18)
        n = standing(x, y)
        put(beads[int(np.clip(kind, 0, len(beads) - 1))], Vector((x, y, float(hill(x, y)))) + n * chance.uniform(0, 0.25), size, n)

    # Starfish on the sand.
    for k, (x, y, foot, n) in enumerate(spots(round(cap.width / 15) if isLong else 0, 1.3, 0.6, onSand=True)):
        star = plastic("star", look["stars"][k % len(look["stars"])], 0.55, 0.15, 0.2, glow=0.12)
        for arm in range(5):
            a = math.tau * arm / 5 + 0.4 * k
            way = Vector((math.cos(a), math.sin(a), 0))
            cord([foot + n * 0.15, foot + n * 0.2 + way * 0.8, foot + n * 0.05 + way * 1.55 + Vector((-way.y, way.x, 0)) * 0.2], 0.52, star, 0.68)
    if isLong:
        # A few fish, each group on its own way.
        for k, x in enumerate(np.arange(-half + 6 + 4 * chance.random(), half - 5, 17)):
            body, stripe = look["fish"][k % len(look["fish"])]
            way, y = chance.choice((-1, 1)), chance.uniform(-3.5, 2.5)
            for a, b, size in ((0, 0, 1.0), (-3.5 * way, 1.7, 0.62), (-3.7 * way, -1.2, 0.55))[: 3 if k % 2 == 0 else 1]:
                fish(Vector((x + a, y + b, 7.6 - 0.12 * (y + b))), way, size * 1.75, body, stripe, chance.normal(0, 0.16))
    # Air that stayed in it.
    air = primitive("ball", "air", plastic("air", 0xFFFFFF, 0.1, 1.0, glow=0.6))
    for _ in range(int(9 * area)):
        x, y = chance.uniform(-half + 2, half - 2), chance.uniform(-deep + 2, deep - 2)
        put(air, (x, y, float(hill(x, y)) + chance.uniform(1.4, 3.2)), chance.uniform(0.08, 0.17))


def brain(at_, n, size, dark, bright, noise):
    """A ball whose skin folds into winding ridges."""
    mesh = primitive("ball", "brain", painted("brain", rough=0.45, coat=0.25, glow=0.08), detail=6)
    count = len(mesh.vertices)
    p = np.empty(count * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    # Lines of equal height of some hills are winding valleys.
    around = np.arctan2(p[:, 1], p[:, 0])
    flat = np.stack([p[:, 0], p[:, 1]], axis=1) * (np.arccos(np.clip(p[:, 2], -1, 1)) / np.maximum(np.hypot(p[:, 0], p[:, 1]), 1e-4))[:, None]
    value = noise(flat[:, 0] * 1.5 + 5, flat[:, 1] * 1.5 + 5, 2) * 5.5 + 0.2 * np.sin(3 * around)
    fold = np.abs(value - np.round(value)) * 2
    ridge = smooth(0.15, 0.6, fold)
    p = p * (1 + 0.075 * (ridge - 1))[:, None]
    mesh.vertices.foreach_set("co", p.ravel())
    mesh.update()
    ridge = ridge[:, None]
    paint(mesh, np.array(rgb(dark)[:3]) * (1 - ridge) + np.array(rgb(bright)[:3]) * ridge)
    put(mesh, at_, (size, size, size * 0.8), n)


def fish(place, way, size, body, stripe, turn):
    """Seen from the side, as whoever looks down on the key sees it."""
    skin, band = painted("fish", rough=0.3, coat=0.6, glow=0.25), plastic("fin", stripe, 0.35, 0.4, 0.2, glow=0.25)
    mesh = primitive("ball", "fish", skin, detail=5)
    count = len(mesh.vertices)
    p = np.empty(count * 3, dtype=np.float32)
    mesh.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3)
    white = (smooth(0.13, 0.09, np.abs(p[:, 0] - 0.42)) + smooth(0.13, 0.09, np.abs(p[:, 0] + 0.22)))[:, None]
    paint(mesh, np.array(rgb(body)[:3]) * (1 - white) + np.array(rgb(stripe)[:3]) * white)
    face = FACING.to_4x4() @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Diagonal((way, 1, 1, 1))
    whole = Matrix.Translation(place) @ face @ Matrix.Scale(size, 4)

    def on(thing, matrix):
        thing.matrix_world = whole @ matrix

    on(add(mesh), Matrix.Diagonal((1.05, 0.62, 0.34, 1)))
    for points in ([(-0.85, 0, 0), (-1.65, 0.62, 0), (-1.45, 0, 0), (-1.65, -0.62, 0)], [(0.35, 0.5, 0), (-0.15, 0.98, 0), (-0.6, 0.78, 0), (-0.55, 0.35, 0)], [(0.05, -0.5, 0), (-0.35, -0.9, 0), (-0.55, -0.4, 0)]):
        flat = bpy.data.meshes.new("fin")
        flat.from_pydata(points, [], [tuple(range(len(points)))])
        thing = add(flat, band)
        thick = thing.modifiers.new("thick", "SOLIDIFY")
        (thick.thickness, thick.offset) = (0.12, 0)
        on(thing, Matrix.Identity(4))
    for color, r, more in ((0xFFFFFF, 0.17, 0), (0x120A18, 0.1, 0.1)):
        on(add(primitive("ball", "eye", plastic("eye", color, 0.2, 0.8, glow=0.2 if more == 0 else 0))), Matrix.Translation((0.66 + more * 0.3, 0.12, 0.24 + more)) @ Matrix.Scale(r, 4))
