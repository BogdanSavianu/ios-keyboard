"""A dragon in red lacquer, cast in clear resin. On a letter one sees its head, on longer keys it winds along among clouds, down to its tail. Our own."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403
from coral import CUTS


FRONT_OF = 4.0  # how high the seat is that it lies on


def dragon(cap, look):
    chance = np.random.default_rng(look["seed"])
    # It is made as large as an open key, and then set into the resin: smaller, and flat enough to be covered. As one looks along the direction
    # in which it is flattened, that only shows in the shading.
    size = 0.85 if cap.width > 16 else 0.8
    half = (cap.width / 2 - 0.85) / size
    wide = 2 * half
    red = np.array(rgb(look["skin"])[:3])
    gold = plastic("gold", look["mane"], 0.3, 0.35, metal=0.5)
    bone = plastic("bone", look["bone"], 0.32, 0.4, 0.15)

    # Its head is always as large, and on a longer key it is at the left.
    left = -half + 7.6 if wide > 21 else 0.0
    head(left, look, gold, bone)

    # Its body, as a line through the places of the picture.
    if wide <= 21:
        side = half - 1.9
        way = [(-side + 0.5, 1.5), (-side, -2.0), (-side + 1.3, -4.6), (0, -5.6), (side - 1.3, -4.6), (side, -2.0), (side - 0.5, 1.0)]
        thick, tail = 1.75, None
    elif wide <= 31:
        way = [(left - 5.0, -2.0), (left - 3.5, -4.9), (left + 1.5, -5.4), (left + 7.0, -4.4), (half - 3.0, -1.4), (half - 4.0, 2.6), (half - 5.0, 4.6)]
        thick, tail = 2.1, 1
    else:
        begin, end = left + 1.0, half - 6.0
        turns = max(round((end - begin) / 10.6), 1)
        u = np.linspace(0, 1, 12 * turns + 1)
        way = [(begin + (end - begin) * t, 0.9 - 4.1 * math.sin(math.pi * turns * t) * min(t * turns * 3, 1)) for t in u]
        rise = 1 if turns % 2 else -1
        way += [(end + 1.9, 0.9 + rise * 1.9), (end + 2.9, 0.9 + rise * 3.6)]
        thick, tail = 2.75, rise
    line = Body([at(u, v, FRONT_OF + 1.9 + 0.35 * math.sin(u * 0.5)) for u, v in way], thick, tail is not None)
    line.mesh(red, look)
    line.fins(gold, 0.9 if wide <= 31 else 1.15)
    if tail is not None:
        tuft(line, gold)
    if wide > 31:
        surroundings(look, begin, end, turns, chance, gold, bone)
    cast(cap, look, size, chance)


def cast(cap, look, size, chance):
    """Sets what there is into a block of resin, with leaves of gold around it."""
    flat = FACING.to_4x4() @ Matrix.Diagonal((size, size, 0.42, 1)) @ FACING.to_4x4().inverted()
    move = Matrix.Translation(at(0, 0.55, 2.2)) @ flat @ Matrix.Translation(-at(0, 0.6, FRONT_OF))
    bpy.context.view_layer.update()
    ready = bpy.context.evaluated_depsgraph_get()
    for thing in list(bpy.context.scene.objects):
        # Flattened askew, which only the points themselves can be.
        mesh = bpy.data.meshes.new_from_object(thing.evaluated_get(ready))
        mesh.transform(move @ thing.matrix_world)
        bpy.data.objects.remove(thing)
        add(mesh)
    cap_body(cap, plastic("seat", look["seat"], 0.6, shine=0.1), inset=0.12, bottom=0.05, height=1.7, bevel=0.3, dish=0)
    cut_stone(cap, CUTS[0], tint=0xF4F6FF, ior=1.06, bright=1, haze=0.1)
    leaf = plastic("leaf", 0xFFCB52, 0.25, 0.2, glow=0.15, metal=0.7)
    for _ in range(int(16 * cap.width / 12.5)):
        points = [(chance.uniform(0.14, 0.34) * math.cos(a), chance.uniform(0.14, 0.34) * math.sin(a), chance.normal(0, 0.05)) for a in np.linspace(0, math.tau, 6)[:-1]]
        mesh = bpy.data.meshes.new("leaf")
        mesh.from_pydata(points, [], [(0, 1, 2, 3, 4)])
        thing = add(mesh, leaf)
        thing.location = (chance.uniform(-1, 1) * (cap.width / 2 - 2.6), chance.uniform(-5.6, 5.6), chance.uniform(2.2, 8.4))
        thing.rotation_euler = (chance.uniform(-0.8, 0.8), chance.uniform(-0.8, 0.8), chance.uniform(0, 6))


def surroundings(look, begin, end, turns, chance, gold, bone):
    # Clouds behind it and in front of it, legs under it, and the pearl it plays with.
    paw = plastic("paw", look["skin"], 0.28, 0.6, 0.05)
    clouds = [plastic("cloud", c, 0.38, 0.3, 0.1, glow=0.08) for c in look["clouds"]]
    step = (end - begin) / turns
    for k in range(turns):
        u, low = begin + step * (k + 0.5), k % 2 == 1
        if k == 1 or k > 4 and k % 6 == 1:
            pearl(u, -3.6 if low else 4.7, look, gold)
        elif low:
            cloud(u + chance.uniform(-0.8, 0.8), -3.4, chance, clouds, 0.95, 0.4)
        else:
            cloud(u + chance.uniform(-0.8, 0.8), 5.6, chance, clouds, 1.0, 0)
        if not low:
            # In front of the bend that comes down.
            cloud(u + step * 0.42 + chance.uniform(-0.5, 0.5), -5.9, chance, clouds, 0.8, 1.6)
        elif k < turns - 1:
            cloud(u + step * 0.1, 7.6, chance, clouds, 0.62, 0)
    for k in range(0, turns if turns < 4 else turns - 1, 2):
        leg(begin + step * (k + 0.5) - 2.6, chance, paw, gold, bone)
    if turns % 2 == 0:
        cloud(end + 1.0, -5.2, chance, clouds, 0.9, 0.6)


class Body:
    """A long round body that gets thinner toward its end."""

    def __init__(self, points, thick, ends):
        p = np.array([tuple(q) for q in points])
        # Through all the points, softly.
        fine = []
        padded = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
        for a, b, c, d in zip(padded, padded[1:], padded[2:], padded[3:]):
            t = np.linspace(0, 1, 60, endpoint=False)[:, None]
            fine.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
        fine = np.vstack([*fine, p[-1:]])
        far = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))])
        self.long = far[-1]
        self.s = np.arange(0, self.long, 0.1)
        self.line = np.stack([np.interp(self.s, far, fine[:, k]) for k in range(3)], axis=1)
        self.along = np.gradient(self.line, axis=0)
        self.along /= np.linalg.norm(self.along, axis=1)[:, None]
        self.front = TOWARD - (self.along @ TOWARD)[:, None] * self.along
        self.front /= np.linalg.norm(self.front, axis=1)[:, None]
        self.under = np.cross(self.along, self.front)
        left = (self.long - self.s) / min(self.long * 0.6, 30)
        self.thick = thick * (np.clip(left, 0, 1) ** 0.7 * 0.8 + 0.2 if ends else np.ones_like(self.s))
        self.row = np.cumsum(0.1 / (0.46 * self.thick))

    def on(self, k, turn, more=0.0):
        """A place on its skin, and which way is out."""
        out = math.cos(turn) * self.front[k] + math.sin(turn) * self.under[k]
        return Vector(self.line[k] + out * (self.thick[k] + more)), Vector(out)

    def mesh(self, red, look):
        count, around = len(self.s), 132
        a = np.linspace(-math.pi, math.pi, around, endpoint=False)
        p, a = np.meshgrid(self.row, a, indexing="ij")
        across = a / (math.tau / 14)
        relief, edge = np.zeros_like(p), np.full_like(p, 9.0)
        found = np.zeros(p.shape, bool)
        # Scales lie on each other like tiles, their round ends toward the tail. The first that reaches here is on top.
        for back in (1, 0, -1):
            i = np.floor(p) - back
            y = across - 0.5 * (i % 2)
            y = y - np.round(y)
            tip = i + 1.6 - 1.05 * np.abs(2 * y) ** 2.2
            here = ~found & (p <= tip)
            edge[here] = (tip - p)[here]
            found |= here
        relief = 0.2 * np.clip(1 - edge / 1.5, 0, 1) * smooth(0, 0.07, edge) + 0.03
        light_, deep, rim = red * 1.25, red * 0.4, np.array(rgb(look["rim"])[:3])
        shade = np.clip(1 - edge / 1.1, 0, 1)[..., None]
        color = deep * (1 - shade) + light_ * shade
        band = smooth(0.22, 0.1, edge)[..., None]
        color = color * (1 - band) + rim * band
        # Its belly has wide plates.
        middle, wide = 0.56 * math.pi, 0.27 * math.pi
        inside = np.abs(a - middle)
        plate = p * 0.8 - np.floor(p * 0.8)
        belly = smooth(wide, wide - 0.1, inside)
        relief = relief * (1 - belly) + belly * 0.17 * plate * smooth(1, 0.86, plate)
        cream = np.array(rgb(look["belly"])[:3])
        plates = cream * (0.55 + 0.45 * smooth(0, 0.5, plate))[..., None] * (1 - 0.6 * smooth(0.9, 1, plate))[..., None]
        color = color * (1 - belly[..., None]) + plates * belly[..., None]
        line = smooth(0.12, 0.05, np.abs(inside - wide))[..., None]
        color = color * (1 - line) + rim * line
        size = self.thick[:, None] * (1 + relief * 0.75)
        places = self.line[:, None] + size[..., None] * (np.cos(a)[..., None] * self.front[:, None] + np.sin(a)[..., None] * self.under[:, None])
        number = np.arange(count * around).reshape(count, around)
        near, next_ = number, np.roll(number, -1, axis=1)
        faces = np.stack([near[:-1], near[1:], next_[1:], next_[:-1]], axis=2).reshape(-1, 4).tolist()
        faces += [number[0][::-1].tolist(), number[-1].tolist()]
        mesh = bpy.data.meshes.new("body")
        mesh.from_pydata(places.reshape(-1, 3).tolist(), [], faces)
        mesh.update()
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        add(mesh, painted("scales", rough=0.28, coat=0.55))
        paint(mesh, color.reshape(-1, 3))

    def fins(self, gold, size):
        """Flames along its back."""
        far = 1.2
        while far < self.long - 1.0:
            k = int(far / 0.1)
            root, out = self.on(k, -0.42 * math.pi, -0.25)
            along = Vector(self.along[k])
            long = size * (0.45 + 0.55 * self.thick[k] / self.thick[0])
            cord([root, root + out * 0.9 * long + along * 0.35 * long, root + out * 1.45 * long + along * 1.35 * long], 0.52 * long, gold, 0.93)
            far += 0.95 * long


def tuft(line, gold):
    """Its tail ends in flames."""
    end, along, side = Vector(line.line[-1]), Vector(line.along[-1]), Vector(line.under[-1])
    for turn, long, thick in ((0, 3.4, 0.75), (-0.5, 2.9, 0.68), (0.5, 2.9, 0.68), (-1.0, 2.2, 0.6), (1.0, 2.2, 0.6)):
        way = along * math.cos(turn) + side * math.sin(turn)
        bend = side * math.copysign(0.35, turn if turn else 1)
        cord([end - along * 0.8, end + way * long * 0.45 + bend * 0.8, end + way * long * 0.8 + bend * 0.5, end + way * long - bend * 0.9], thick, gold, 0.95)


def flames(u0, spots, gold):
    """Locks of a mane, each from where it grows to its tip, with a bend."""
    for (a, b, z), (c, d, y), bend, thick in spots:
        root, tip = at(u0 + a, b, z), at(u0 + c, d, y)
        side = (tip - root).cross(Vector(TOWARD)).normalized() * bend
        cord([root, root.lerp(tip, 0.4) + side, root.lerp(tip, 0.75) + side * 0.5, tip - side * 0.6], thick, gold, 0.94)


def head(u0, look, gold, bone):
    low, high = (u0 - 9, -14, 1), (u0 + 9, 13, 21)

    def spot(u, v, z):
        return tuple(at(u0 + u, v, z))

    # The mane.
    locks = []
    for k, turn in enumerate(np.linspace(-0.62 * math.pi, 0.62 * math.pi, 13)):
        s, c = math.sin(turn), math.cos(turn)
        long = 1.0 + 0.12 * (-1) ** k
        locks.append(((3.4 * s, 2.0 + 3.6 * c, 8.0), (min(max(6.9 * s * long, -6.9), 6.9), 1.4 + 6.7 * c * long, 6.2), 0.75 * (1 if s >= 0 else -1), 1.25))
    flames(u0, locks, gold)
    inner = [((side * 3.6, v, 9.6), (side * 6.2, v + rise, 8.6), side * 0.6, 0.95) for side in (-1, 1) for v, rise in ((4.6, 1.6), (2.8, 0.5), (1.0, -0.8), (-0.6, -1.9))]
    flames(u0, inner, gold)

    skull = Clay(low, high)
    skull.ball(spot(0, 3.0, 9.2), (4.1, 4.3, 4.2), 0, turn=TURN)
    skull.ball(spot(0, 5.4, 10.0), (3.3, 2.4, 3.4), 1.0, turn=TURN)
    skull.ball(spot(0, 0.9, 12.0), (2.9, 1.9, 3.2), 1.0, turn=TURN)  # the snout
    for side in (-1, 1):
        skull.ball(spot(side * 1.25, 1.7, 14.6), (1.15, 0.85, 1.0), 0.5, turn=TURN)  # nostrils
        skull.ball(spot(side * 1.35, 1.55, 15.75), (0.42, 0.34, 0.6), 0.15, cut=True, turn=TURN)
        skull.ball(spot(side * 2.3, 0.1, 12.6), (1.5, 1.0, 1.7), 0.6, turn=TURN)  # the upper lip
        skull.ball(spot(side * 3.2, 2.2, 10.9), (1.3, 1.5, 1.4), 0.6, turn=TURN)
        skull.ball(spot(side * 2.05, 4.35, 13.2), (1.3, 1.0, 0.9), 0.15, cut=True, turn=TURN)
        root, tip = at(u0 + side * 3.5, 5.0, 10.4), at(u0 + side * 5.9, 6.4, 10.4)  # ears
        skull.cord([(*root, 0.95), (*root.lerp(tip, 0.55), 0.85), (*tip, 0.15)], 0.4)
        skull.cord([(*(root.lerp(tip, 0.25) + 0.75 * Vector(TOWARD)), 0.42), (*(root.lerp(tip, 0.75) + 0.5 * Vector(TOWARD)), 0.2)], 0.15, cut=True)
    skull.ball(spot(0, 3.3, 13.6), (0.9, 1.5, 1.3), 0.5, turn=TURN)  # the bridge
    skull.ball(spot(0, -3.1, 11.0), (2.75, 1.35, 2.4), 0.7, turn=TURN)  # the jaw
    skull.ball(spot(0, -1.35, 12.9), (2.95, 0.95, 2.6), 0.25, cut=True, turn=TURN)
    skin = skull.mesh("head", painted("lacquer", rough=0.26, coat=0.6))
    points = np.empty(len(skin.data.vertices) * 3, dtype=np.float32)
    skin.data.vertices.foreach_get("co", points)
    points = points.reshape(-1, 3)
    u, v = seen(points)
    u = u - u0
    red = np.array(rgb(look["skin"])[:3])
    inside = (((u / 3.0) ** 2 + ((v + 1.35) / 1.05) ** 2) < 1) & (points[:, 2] < 12.6)
    # Darker toward the mane.
    away = smooth(3.0, 5.4, np.hypot(u, v - 2.5))[:, None]
    colors = red * (1.12 - 0.62 * away)
    paint(skin.data, np.where(inside[:, None], np.array(rgb(0x3A0610)[:3]), colors))

    def on(u, v):
        found = skull.hit(u0 + u, v)
        return (Vector(found[0]), Vector(found[1])) if found else (at(u0 + u, v, 12), Vector(TOWARD))

    up = Vector(TOWARD)
    teeth = Clay(low, high, 0.07)
    for k in range(-2, 3):
        teeth.ball(spot(k * 0.8, -0.78 - 0.03 * k * k, 13.3), (0.42, 0.5, 0.4), 0.02, turn=TURN)
        teeth.ball(spot(k * 0.75, -2.05 + 0.03 * k * k, 12.9), (0.38, 0.42, 0.4), 0.02, turn=TURN)
    for side in (-1, 1):
        teeth.cord([(*at(u0 + side * 2.35, -0.4, 13.9), 0.55), (*at(u0 + side * 2.5, -1.7, 14.2), 0.36), (*at(u0 + side * 2.3, -2.7, 14.2), 0.06)], 0.1)
    teeth.mesh("teeth", bone)
    # Antlers.
    antlers = Clay(low, high, 0.08)
    for side in (-1, 1):
        points = [(1.7, 6.6, 11.6, 0.72), (2.5, 8.2, 11.4, 0.62), (4.0, 9.4, 10.8, 0.5), (5.6, 9.7, 10.2, 0.16)]
        antlers.cord([(*at(u0 + side * a, b, c), r) for a, b, c, r in points], 0.2)
        antlers.cord([(*at(u0 + side * a, b, c), r) for a, b, c, r in ((2.4, 8.0, 11.4, 0.5), (2.1, 9.4, 11.6, 0.38), (2.6, 10.6, 11.4, 0.1))], 0.25)
        antlers.cord([(*at(u0 + side * a, b, c), r) for a, b, c, r in ((4.0, 9.4, 10.8, 0.4), (4.3, 10.4, 10.8, 0.08))], 0.2)
    antlers.mesh("antlers", bone)
    # Brows like flames, and long whiskers.
    for side in (-1, 1):
        for points, thick in (
            (((0.55, 5.0), (1.7, 5.85), (3.0, 5.9), (4.5, 7.1)), 0.68), (((2.2, 5.7), (3.4, 5.3), (4.9, 5.4)), 0.5),
            (((3.1, 0.7), (4.2, -0.2), (4.6, -1.6), (5.6, -2.3)), 0.62), (((2.9, 0.0), (3.6, -1.2), (3.7, -2.6)), 0.5),
            (((0.5, -3.7), (0.9, -4.7), (0.5, -5.9)), 0.55), (((1.4, -3.5), (2.2, -4.4), (2.3, -5.5)), 0.5)):
            cord([on(side * a, max(b, -4.0))[0] + 0.25 * up + FACING @ Vector((0, min(b + 4.0, 0), 0)) for a, b in points], thick, gold, 0.9)
        whisker = [on(side * 1.9, 1.0)[0] + up * 0.1]
        whisker += [at(u0 + side * a, b, c) for a, b, c in ((3.4, 0.9, 14.4), (4.9, 2.0, 13.6), (6.2, 1.2, 12.4), (6.9, -0.6, 11.4), (6.3, -1.9, 11.0))]
        cord(whisker, 0.27, gold, 0.55)

    ball = {name: primitive("ball", name, material) for name, material in dict(
        white=plastic("white", 0xFFD75A, 0.2, 0.8, glow=0.4), dark=plastic("dark", look["eye"], 0.12, 0.8), shine=plastic("shine", 0xFFFFFF, 0.2, glow=1.4),
        gem=plastic("gem", look["gem"], 0.08, 1.0, glow=0.35), gold=gold).items()}
    for side in (-1, 1):
        eye = at(u0 + side * 2.05, 4.2, 12.3)
        put(ball["white"], eye, (1.05, 0.95, 0.95), TOWARD)
        put(ball["dark"], eye + FACING @ Vector((-side * 0.12, -0.05, 0.72)), (0.46, 0.6, 0.36), TOWARD)
        put(ball["shine"], eye + FACING @ Vector((-0.2, 0.28, 1.05)), 0.2, TOWARD)
    place, way = on(0, 6.6)
    put(ball["gold"], place, (1.15, 1.15, 0.55), way)
    put(ball["gem"], place + way * 0.35, (0.8, 0.8, 0.75), way)


def cloud(u, v, chance, materials, scale, over):
    """Rolls of cloud, with a trail to each side. - over: how much higher than the seat it is."""
    turn, high = chance.choice((-1, 1)), FRONT_OF + 0.8 + over
    rolls = [(0, 0, 2.0), (2.3 * turn, -0.5, 1.45), (-2.1 * turn, -0.35, 1.25)]
    rolls = [(a * scale, b * scale, size * scale) for a, b, size in rolls]
    shape = Clay((u - 8, -15, 2), (u + 8, 13, 13), 0.09)
    for a, b, size in rolls:
        shape.ball(tuple(at(u + a, v + b, high)), (size, size, size * 0.75), 0.15, turn=TURN)
    for way, long, low, thick in ((turn, 5.4, -1.2, 0.62), (-turn, 4.9, -1.1, 0.55)):
        shape.cord([(*at(u + 2.4 * way * scale, v + low * scale, high - 0.3), thick * scale), (*at(u + long * way * scale, v + (low + 0.25) * scale, high - 0.4), 0.12)], 0.3)
    for (a, b, size), way in zip(rolls, (turn, -turn, turn)):
        middle, line = at(u + a, v + b, high), []
        for k in range(30):
            t = k / 29
            angle, r = way * (0.6 + 1.5 * math.tau * t), size * 0.93 * (1 - t) ** 0.8
            line.append((*(middle + FACING @ Vector((r * math.cos(angle), r * math.sin(angle), size * 0.75 * math.sqrt(max(1 - (r / size) ** 2, 0))))), 0.15))
        shape.cord(line, 0.1, cut=True)
    shape.mesh("cloud", materials[chance.integers(len(materials))])


def pearl(u, v, look, gold):
    """It glows, and flames blow from it."""
    middle = at(u, v, FRONT_OF + 1.9)
    put(primitive("ball", "pearl", plastic("pearl", look["gem"], 0.08, 1.0, 0.2, glow=0.7), detail=4), middle, 1.8, TOWARD)
    for a, long, bend, thick in ((62, 3.4, 0.7, 0.85), (28, 4.3, -0.6, 0.95), (-4, 4.0, 0.6, 0.85), (-34, 3.0, -0.5, 0.7), (96, 2.6, -0.5, 0.65)):
        way = FACING @ Vector((math.cos(math.radians(a)), math.sin(math.radians(a)), 0))
        side = way.cross(Vector(TOWARD)).normalized() * bend
        root = middle - Vector(TOWARD) * 0.9 + way * 0.8
        cord([root, root + way * long * 0.4 + side, root + way * long * 0.72 + side * 0.4, root + way * long - side * 0.7], thick, gold, 0.95)


def leg(u, chance, skin, gold, bone):
    """It comes from under the body, and its paw lies over the front edge with three claws."""
    hip, knee, foot = at(u + 0.6, 0.4, 5.2), at(u - 0.9, -2.9, 5.4), at(u + 0.2, -5.0, 6.0)
    shape = Clay((u - 6, -15, 0), (u + 6, 6, 12), 0.09)
    shape.cord([(*hip, 1.7), (*knee, 1.35), (*foot, 1.15)], 0.6)
    toes = [(-1.65, -6.0, 0.72), (0.1, -6.6, 0.78), (1.75, -5.9, 0.72)]
    for a, b, size in toes:
        shape.cord([(*foot, 0.95), (*at(u + 0.2 + a * 0.75, (b - 5.0) / 2 - 0.1, 6.5), size), (*at(u + 0.2 + a, b, 5.9), size * 0.86)], 0.25)
    shape.mesh("leg", skin)
    for a, b, size in toes:
        cord([at(u + 0.2 + a * 0.96, b + 0.1, 6.3), at(u + 0.2 + a * 1.16, b - 0.95, 6.4), at(u + 0.2 + a * 1.12, b - 1.95, 5.2)], size * 0.72, bone, 0.92)
    for rise, long in ((0.9, 2.2), (0.1, 2.6), (-0.7, 2.0)):
        cord([knee, knee + FACING @ Vector((-1.2, 0.2 + rise * 0.6, 0.4)), knee + FACING @ Vector((-long, 0.5 + rise, 0.2))], 0.62, gold, 0.94)
