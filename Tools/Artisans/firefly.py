"""A firefly at night: our own creature, after which the keyboard is named. On a longer key it sits in a forest, with others of its kind around."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403


def firefly(cap, look):
    half = cap.width / 2
    creature(look, min(half / 6.9, 1.0))
    isLong = cap.width > 17
    where = -half + 7.4 if isLong else 0.0
    if isLong or cap.width < 11:
        fit(0.87 if isLong else 0.9, tuple(at(0, -6.6, 3.0)))
    bpy.context.view_layer.update()
    for thing in bpy.context.scene.objects:
        thing.matrix_world = Matrix.Translation((where, 0, 0)) @ thing.matrix_world
    forest(cap, look, where)


def forest(cap, look, where):
    """Moss and ferns, mushrooms and flowers, lit by those that fly over them."""
    chance, noise = np.random.default_rng(look["seed"]), Noise(look["seed"])
    half, deep, high = cap.width / 2, DEPTH / 2, 3.0
    area = cap.width / 12.5
    cap_body(cap, plastic("seat", look["seat"], 0.55, 0.1), height=high, bevel=0.9, dish=0.1)

    def inside(x, y):
        return cap.distance(np.asarray(x), np.asarray(y), 3.0)

    def ground(x, y):
        return high - 0.35 + 0.9 * smooth(0.2, 2.4, inside(x, y)) * (0.75 + 0.8 * noise(np.asarray(x) * 0.22, np.asarray(y) * 0.22, 2))

    taken = [(where, -1.0 + 1.6 * k, 5.4) for k in (-2, -1, 0, 1, 2, 3)]

    def spots(count, room, wall):
        found = 0
        for _ in range(count * 80):
            if found >= count:
                return
            x, y = chance.uniform(-half, half), chance.uniform(-deep, deep)
            if float(inside(x, y)) < wall or any((x - a) ** 2 + (y - b) ** 2 < (0.9 * (room + r)) ** 2 for a, b, r in taken):
                continue
            taken.append((x, y, room))
            found += 1
            yield x, y, Vector((x, y, float(ground(x, y))))

    # Things stand up toward whoever looks, or one would see them only from above.
    up = (Vector(TOWARD) * 0.62 + Vector(UP) * 0.78).normalized()
    # Mushrooms in groups.
    stalk, spot = plastic("stalk", 0xF6E6CB, 0.5, 0.1, 0.3, glow=0.08), primitive("ball", "spot", plastic("spot", 0xFFF3DC, 0.5, glow=0.15), detail=3)
    for x, y, foot in spots(round((cap.width - 13) / 10.5), 2.7, 2.4):
        cap_ = primitive("ball", "hat", plastic("hat", look["caps"][chance.integers(len(look["caps"]))], 0.3, 0.5, 0.2, glow=0.1), detail=4)
        for a, b, size, long in ((0, 0.2, 2.0, 2.3), (-1.9, -1.3, 1.25, 1.2), (1.8, -1.5, 1.0, 0.9)):
            way = (up + Vector((0.12 * a + chance.normal(0, 0.05), 0, 0))).normalized()
            root = foot + Vector((a, b, -0.3))
            top = root + way * long
            cord([root, root.lerp(top, 0.5) + Vector((0.12, 0, 0)), top], 0.42 * size, stalk, 0.25)
            put(cap_, top, (size, size, size * 0.78), way)
            turn = way.to_track_quat("Z", "Y")
            for k in range(11):
                e = 1 - 0.93 * (k + 0.4) / 11
                flat = math.sqrt(1 - e**2)
                out = turn @ Vector((flat * math.cos(2.4 * k + size), flat * math.sin(2.4 * k + size), e * 0.78))
                if e > 0.12:
                    put(spot, top + out * size * 0.99, (0.2 * size * chance.uniform(0.7, 1.2),) * 2 + (0.07 * size,), turn @ Vector((flat * math.cos(2.4 * k + size), flat * math.sin(2.4 * k + size), e / 0.78)))
    # Ferns.
    leaves = [plastic("leaf", c, 0.5, 0.15, 0.2, glow=0.06) for c in (0x1F9E6B, 0x37B56E, 0x178A7A)]
    for x, y, foot in spots(round(1.0 * area - 0.6), 2.6, 2.6):
        leaf = leaves[chance.integers(len(leaves))]
        blade = primitive("ball", "blade", leaf, detail=2)
        for k in range(7):
            a = math.tau * k / 7 + chance.normal(0, 0.14)
            out, long = Vector((math.cos(a), math.sin(a), 0)), chance.uniform(2.9, 3.9)
            points = [foot + out * long * t + Vector((0, 0, 0.2 + 2.6 * t * (1.15 - t))) for t in np.linspace(0, 1, 12)]
            cord(points[::3] + points[-1:], 0.13, leaf, 0.6)
            for t, (p, q) in enumerate(zip(points[2:], points[3:])):
                along = (q - p).normalized()
                size = 0.95 * math.sin(math.pi * (0.22 + 0.72 * t / 9)) + 0.1
                for side in (-1, 1):
                    across = along.cross(Vector((0, 0, 1))).normalized() * side
                    thing = put(blade, p + (across + along * 0.45) * size * 0.55, (size * 0.6, 0.15, 0.06))
                    way = (across + along * 0.55).normalized()
                    thing.rotation_quaternion = Matrix((way, Vector((0, 0, 1)).cross(way).normalized(), Vector((0, 0, 1)))).transposed().to_quaternion()
    # Small white flowers.
    petal, heart = primitive("ball", "petal", plastic("petal", 0xFFF6FF, 0.5, 0.1, 0.3, glow=0.15), detail=2), primitive("ball", "heart", plastic("heart", look["glow"], 0.5, glow=0.4), detail=2)
    for x, y, foot in spots(0 if look.get("bare") else round(1.7 * area), 1.0, 1.0):
        middle, turn = foot + Vector((0, 0, 0.95)), chance.uniform(0, 1)
        for k in range(5):
            a = math.tau * k / 5 + turn
            thing = put(petal, middle + Vector((math.cos(a), math.sin(a), 0.05)) * 0.52, (0.46, 0.3, 0.1), turn=a)
        put(heart, middle + Vector((0, 0, 0.1)), 0.24)
    # Others of its kind.
    for k, u in enumerate(np.arange(where + 9.5, half - 3, 10.5)):
        flying(u + chance.uniform(-1, 1), (3.4, -2.6, 1.0)[k % 3] + chance.uniform(-0.8, 0.8), chance.uniform(-0.6, 0.6) + (math.pi if k % 2 else 0), look)
    # Moss covers the rest.
    greens = [primitive("ball", "moss", plastic("moss", c, 0.8, soft=0.1, glow=0.03), detail=1) for c in (0x0A3A40, 0x0E4F4A, 0x14695A, 0x1F8463, 0x46A35A)]
    count = int(2600 * area)
    mx, my = chance.uniform(-half, half, count), chance.uniform(-deep, deep, count)
    near, foot = inside(mx, my), ground(mx, my)
    shades = np.clip((noise(mx * 0.22, my * 0.22 + 20, 2) * 1.4 + 0.5) * len(greens) + chance.normal(0, 0.6, count), 0, len(greens) - 1).astype(int)
    for k in np.nonzero(near > 0.25)[0]:
        put(greens[shades[k]], (mx[k], my[k], foot[k] + chance.uniform(-0.1, 0.35)), chance.uniform(0.24, 0.5))


def flying(u, v, turn, look):
    """A small one, seen from above, whose light falls on what is under it."""
    middle, along = at(u, v, 8.2), FACING @ Vector((math.cos(turn), math.sin(turn), 0))
    across, front = Vector(TOWARD).cross(along).normalized(), Vector(TOWARD)
    lamp = bpy.data.lights.new("lamp", "POINT")
    (lamp.energy, lamp.color, lamp.shadow_soft_size) = (2600, (1, 0.68, 0.16), 0.7)
    thing = bpy.data.objects.new("lamp", lamp)
    thing.location = middle - front * 1.6
    bpy.context.collection.objects.link(thing)

    def part(material, place, size):
        thing = put(primitive("ball", "part", material, detail=3), middle + along * place[0] + across * place[1] + front * place[2], size)
        thing.rotation_quaternion = Matrix((along, across, front)).transposed().to_quaternion()

    skin, dark = plastic("skin", look["skin"], 0.35, 0.4, 0.2, glow=0.08), plastic("dark", look["dark"], 0.35, 0.4)
    part(plastic("lit", look["glow"], 0.35, 0.3, 0.3, glow=1.5), (-1.2, 0, 0), (1.35, 0.95, 0.85))
    for x in (-0.75, -1.45):
        part(dark, (x, 0, 0.05), (0.13, 0.96, 0.87))
    part(dark, (0.2, 0, 0.1), (0.62, 0.8, 0.7))
    part(skin, (1.15, 0, 0.2), (0.85, 0.92, 0.8))
    for side in (-1, 1):
        part(plastic("eye", 0x160C22, 0.06, 1.0), (1.45, side * 0.5, 0.72), (0.27, 0.27, 0.24))
        part(plastic("shine", 0xFFFFFF, 0.2, glow=1.4), (1.42, side * 0.46 + 0.06, 0.94), (0.09, 0.09, 0.06))
        root = middle + along * 1.7 + across * side * 0.3 + front * 0.5
        cord([root, root + along * 0.5 + across * side * 0.25 + front * 0.2, root + along * 0.8 + across * side * 0.7], 0.09, dark, 0.2)
        part(plastic("tip", look["glow"], 0.3, glow=1.0), (2.5, side * 1.0, 0.5), (0.2, 0.2, 0.2))
        glass = plastic("wing", look["wing"], 0.15, 0.7, glow=0.25)
        glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.5
        for a, long in ((0.35, 2.5), (-0.35, 1.9)):
            way = across * side * math.cos(a) + along * math.sin(a)
            thing = put(primitive("ball", "wing", glass, detail=3), middle + along * 0.3 + front * 0.75 + way * long * 0.55, (long * 0.55, long * 0.23, 0.05))
            thing.rotation_quaternion = Matrix((way, front.cross(way).normalized(), front)).transposed().to_quaternion()


def creature(look, wide):
    skin = plastic("skin", look["skin"], 0.4, 0.25, 0.2)
    dark = plastic("dark", look["dark"], 0.38, 0.3, 0.1)
    glow = plastic("glow", look["glow"], 0.35, 0.3, 0.3, glow=0.75)
    head = Clay((-9, -12, 1), (9, 12, 20))
    middle = at(0, 4.2, 7.4)
    head.ball(tuple(middle), (5.9 * wide, 4.3, 4.2), 0, turn=TURN)
    head.ball(tuple(at(0, 2.7, 7.3)), (6.2 * wide, 3.4, 4.0), 1.2, turn=TURN)
    head.mesh("head", skin)

    def on(u, v):
        found = head.hit(u, v)
        return (Vector(found[0]), Vector(found[1])) if found else (middle, Vector(TOWARD))

    # Its belly is the lantern, in rings.
    belly = Clay((-8, -13, 1), (8, 6, 14))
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

    # A collar of fluff, and freckles. As small as an icon is, the fluff looks like teeth.
    fluff = [primitive("ball", "fluff", plastic("fluff", c, 0.8, soft=0.4, glow=0.1), detail=2) for c in (0xFFF1D8, 0xFFE3BC)]
    for row, (low, size) in enumerate(() if look.get("bare") else ((-0.55, 0.78), (0.25, 0.85))):
        for k in range(15):
            a = -1 + 2 * (k + 0.5 * (row % 2)) / 14.5
            spot, way = Vector(at(a * 4.7 * wide, low - 0.75 * (1 - a * a), 9.2 - 2.4 * a * a)), Vector(TOWARD)
            put(fluff[(k + row) % 2], spot, (size * 0.8 * wide, size * wide, size * wide), way, turn=0.4 * a)
    for side in (-1, 1):
        for u, v in ((3.7, 6.3), (3.0, 7.0), (4.4, 5.5)):
            spot, way = on(side * u * wide, v)
            put(ball["dark"], spot - way * 0.02, (0.2, 0.2, 0.06), way)

    # Antennae with lit tips.
    for side in (-1, 1):
        root, _ = on(side * 2.0 * wide, 7.5)
        line = [root + FACING @ Vector((side * u * wide, v, w)) for u, v, w in ((0, -0.4, -0.3), (0.2, 0.8, 0.7), (0.9, 1.5, 1.1), (2.0, 1.4, 1.2))]
        cord(line, 0.33, dark, 0.3)
        put(ball["tip"], line[-1], 1.0)

    # Arms on its belly, and feet over the edge.
    for side in (-1, 1):
        limb = Clay((-10, -16, -2), (10, 4, 14))
        limb.cord([(*at(side * 5.3 * wide, 0.2, 6.0), 1.05), (*at(side * 6.0 * wide, -2.7, 5.4), 1.05), (*at(side * 4.0 * wide, -4.3, 7.4), 1.1)], 0.4)
        limb.ball(tuple(at(side * 3.7 * wide, -4.4, 7.6)), 1.3, 0.3)
        limb.mesh("arm", skin)
        foot = Clay((-10, -17, -3), (10, 0, 9))
        foot.ball(tuple(at(side * 3.0 * wide, -6.7, 3.0)), (1.9, 1.7, 2.0), 0, turn=TURN)
        foot.ball(tuple(at(side * 3.2 * wide, -7.0, 4.0)), (1.9, 1.6, 1.3), 0.6, turn=TURN)
        foot.mesh("foot", dark)

    # Wings behind it, thin and clear.
    glass = plastic("wing", look["wing"], 0.15, 0.7, glow=0.15)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.78
    vein = plastic("vein", 0xFFFFFF, 0.3, glow=0.4)
    for side in (-1, 1):
        for (u, v, z), long, a in (((3.4, 3.4, 3.8), 5.2, 34), ((3.6, 1.2, 3.4), 4.5, -6)):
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
