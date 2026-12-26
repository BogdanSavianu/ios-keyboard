"""Things to eat, modeled as in clay. A longer key is a longer sandwich, or a row of more pieces: none is pulled."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403

# Tools


def tone(value):
    return np.array(rgb(value)[:3])


def mixed(a, b, share):
    share = np.clip(np.asarray(share), 0, 1)[..., None]
    return a * (1 - share) + b * share


def fine(cap):
    """How fine the clay is: coarser on the longest, which are drawn smaller."""
    return 0.1 if cap.width < 40 else 0.13 if cap.width < 100 else 0.17


def puck(clay, across, deep, high, corner, low_edge, high_edge, soft=0.0, cut=False):
    """A round-cornered box, with other edges below than above: a bun, a cake, a slice."""
    (x0, x1), (y0, y1), (z0, z1) = across, deep, high
    mx, my, hx, hy = (x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) / 2, (y1 - y0) / 2
    corner = min(corner, hx - 0.01, hy - 0.01)
    split = z0 + (z1 - z0) * low_edge / max(low_edge + high_edge, 1e-6)

    def shape(x, y, z):
        qx, qy = np.abs(x - mx) - hx + corner, np.abs(y - my) - hy + corner
        flat = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - corner
        edge = np.where(z > split, high_edge, low_edge)
        a, b = flat + edge, np.where(z > split, z - z1, z0 - z) + edge
        return np.sqrt(np.maximum(a, 0) ** 2 + np.maximum(b, 0) ** 2) + np.minimum(np.maximum(a, b), 0) - edge

    clay.add(shape, (x0, y0, z0), (x1, y1, z1), soft, cut)


def points_of(thing):
    count = len(thing.data.vertices)
    places, ways = np.empty(count * 3, dtype=np.float32), np.empty(count * 3, dtype=np.float32)
    thing.data.vertices.foreach_get("co", places)
    thing.data.vertices.foreach_get("normal", ways)
    return places.reshape(-1, 3), ways.reshape(-1, 3)


def dress(thing, colors, bumps=None):
    """- colors, bumps: take places and the ways they look, and give a color, or how far it stands out there."""
    places, ways = points_of(thing)
    if bumps is not None:
        places = places + ways * bumps(places, ways)[:, None]
        thing.data.vertices.foreach_set("co", places.astype(np.float32).ravel())
        thing.data.update()
    paint(thing.data, colors(places, ways))
    return thing


def on(clay, x, y, high=16.0):
    """Where something that falls on it lies, and which way the surface looks."""
    z = high
    while z > -1:
        d = clay.value((x, y, z))
        if d < 0.012:
            way = np.array([clay.value(np.array((x, y, z)) + 0.15 * n) - clay.value(np.array((x, y, z)) - 0.15 * n) for n in np.eye(3)])
            return Vector((x, y, z)), Vector(way / max(np.linalg.norm(way), 1e-6))
        z -= max(d * 0.7, 0.02)
    return None


def outline(half, low, high, corner, apart, out=0.0):
    """Places around a round-cornered box, evenly apart, and the way out of each."""
    deep, middle = (high - low) / 2, (high + low) / 2
    corner = min(corner, half, deep)
    straight, bow = (2 * (half - corner), 2 * (deep - corner)), corner * math.pi / 2
    whole = 2 * sum(straight) + 4 * bow
    count = max(int(round(whole / apart)), 8)
    found = []
    for k in range(count):
        s, quarter = whole * k / count, 0
        while True:
            side = straight[quarter % 2]
            a = math.pi / 2 * quarter
            way, along = np.array((-math.sin(a) * -1, -math.cos(a))), np.array((math.cos(a), math.sin(a)))
            reach = (deep if quarter % 2 == 0 else half)
            if s <= side:
                place = way * reach + along * (s - side / 2)
                break
            s -= side
            if s <= bow:
                b = a + s / corner
                way = np.array((math.sin(b), -math.cos(b)))
                middle_ = np.array((math.sin(a), -math.cos(a))) * (reach - corner) + along * (side / 2)
                place = middle_ + way * corner
                break
            s -= bow
            quarter += 1
        found.append((place[0] + way[0] * out, place[1] + way[1] * out + middle, way[0], way[1]))
    return found


def lathe(profile, material, around=36, name="lathe"):
    """Turned on a wheel, from (radius, height)."""
    rings = [[(r * math.cos(math.tau * k / around), r * math.sin(math.tau * k / around), z) for k in range(around)] for r, z in profile]
    thing = loft(name, rings, material)
    mesh = thing.data
    bpy.data.objects.remove(thing)
    return mesh


def lean(angle, low=-8.0):
    """Turns all there is toward whoever looks, so that one sees its layers, and puts it down where the key begins."""
    bpy.context.view_layer.update()
    turn = Matrix.Rotation(-math.radians(angle), 4, "X")
    lowest = 99.0
    for thing in bpy.context.scene.objects:
        if thing.type not in ("MESH", "CURVE"):
            continue
        thing.matrix_world = turn @ thing.matrix_world
        if thing.type == "MESH" and len(thing.data.vertices) > 200:
            places = np.array(thing.matrix_world) @ np.concatenate([points_of(thing)[0], np.ones((len(thing.data.vertices), 1))], axis=1).T
            lowest = min(lowest, float(seen(places[:3].T)[1].min()))
    move = Matrix.Translation(Vector(UP) * (low - lowest))
    for thing in bpy.context.scene.objects:
        if thing.type in ("MESH", "CURVE"):
            thing.matrix_world = move @ thing.matrix_world


def baked(noise, pale=0xF4CF95, gold=0xDB9240, dark=0xA5561C, upper=6.0, deep=0.55):
    """Bread: pale below, golden above, darker where it was nearest to the fire."""

    def colors(places, ways):
        x, y, z = places.T
        spots = noise(x * 0.5 + z * 0.3, y * 0.5 - z * 0.2, 3)
        brown = smooth(-0.35, 0.75, ways[:, 2] + 0.35 * spots)
        color = mixed(tone(pale), tone(gold), brown)
        return mixed(color, tone(dark), smooth(0.35, 1.1, ways[:, 2] * smooth(0, upper, z) + 0.75 * spots) * deep)

    return colors


def scatter(chance, count, half, deep, apart, wall=0.0, corner=2.0, tries=60):
    """Places that keep apart from each other."""
    found = []
    for _ in range(count * tries):
        if len(found) >= count:
            break
        x, y = chance.uniform(-half + wall, half - wall), chance.uniform(-deep + wall, deep - wall)
        if all((x - a) ** 2 + (y - b) ** 2 > apart**2 for a, b in found):
            found.append((x, y))
    return found


def strawberry(size):
    """Pointing up."""
    red = plastic("berry", 0xD9142B, 0.22, 0.7, 0.2)
    profile = [(0.02, 2.75), (0.3, 2.62), (0.62, 2.25), (0.95, 1.7), (1.25, 1.1), (1.45, 0.5), (1.48, 0.0), (1.25, -0.45), (0.6, -0.7), (0.02, -0.72)]
    body, seed = lathe([(r, z) for r, z in reversed(profile)], red, name="berry"), primitive("ball", "seed", plastic("seed", 0xFFC85A, 0.4), detail=1)

    def place(at_, way=(0, 0, 1)):
        turn = Vector(way).to_track_quat("Z", "Y")
        put(body, at_, size, way)
        for row, (z, r) in enumerate(((2.15, 0.69), (1.6, 1.0), (1.05, 1.26), (0.5, 1.44), (-0.05, 1.47))):
            for k in range(5 + row):
                a = math.tau * (k + 0.5 * (row % 2)) / (5 + row)
                out = Vector((math.cos(a), math.sin(a), 0.5))
                # They lie in it, longer from tip to stalk.
                put(seed, Vector(at_) + turn @ Vector((r * math.cos(a), r * math.sin(a), z)) * size, (0.075 * size, 0.13 * size, 0.035 * size), turn @ out)

    return place


# Food


def burger(cap, look):
    """Longer, it is a sandwich as long as the key."""
    noise, chance, step = Noise(3), np.random.default_rng(look["seed"]), fine(cap)
    half, front, back = cap.width / 2 - 0.35, -6.5, 6.4
    round_ = min(half, 6.2)

    def clay():
        return Clay((-half - 1.5, front - 2, -1), (half + 1.5, back + 2, 13), step)

    low = clay()
    puck(low, (-half + 0.2, half - 0.2), (front + 0.1, back), (0, 3.0), round_, 1.5, 0.8)
    dress(low.mesh("low", painted("low", rough=0.55, coat=0.15)), baked(noise, upper=9, deep=0.25), lambda p, n: 0.05 * noise(p[:, 0] * 2, p[:, 1] * 2 + p[:, 2] * 2, 2))

    # Lettuce, wavier the further out.
    edge = outline(half - 0.4, front + 0.3, back - 0.3, round_, 0.16)
    rows, verts, faces, colors = 12, [], [], []
    for j in range(rows):
        t = j / (rows - 1)
        for k, (x, y, a, b) in enumerate(edge):
            s = k * 0.16
            wave = math.sin(s * 2.6 + 1.5 * float(noise(s * 0.3, 1.0))) * 0.62 + 0.35 * float(noise(s * 1.3, 4.0))
            out = -1.6 + 2.75 * t + 0.3 * t * float(noise(s * 0.8, 9.0))
            verts.append((x + a * out, y + b * out, 3.35 + wave * t**1.6 - 0.75 * t**2))
            colors.append(mixed(tone(0xDDEB8F), tone(0x57A82B), t**0.7 + 0.25 * wave * t))
    n = len(edge)
    faces = [(j * n + k, j * n + (k + 1) % n, (j + 1) * n + (k + 1) % n, (j + 1) * n + k) for j in range(rows - 1) for k in range(n)]
    mesh = bpy.data.meshes.new("lettuce")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    paint(mesh, np.array(colors))
    thick = add(mesh, painted("lettuce", rough=0.4, coat=0.25)).modifiers.new("thick", "SOLIDIFY")
    thick.thickness = 0.18

    patty = clay()
    puck(patty, (-half + 0.1, half - 0.1), (front - 0.15, back), (3.7, 6.3), round_, 1.0, 1.0)
    dress(
        patty.mesh("patty", painted("patty", rough=0.5, coat=0.3)),
        lambda p, n: mixed(tone(0x4A2412), tone(0x8A4B24), 0.5 + 0.9 * noise(p[:, 0] * 1.4 + p[:, 2], p[:, 1] * 1.4 + p[:, 2] * 1.3, 2)),
        lambda p, n: 0.24 * noise(p[:, 0] * 1.5 + p[:, 2] * 0.8, p[:, 1] * 1.5 + p[:, 2] * 1.5, 3))

    # Cheese, whose corners hang over the edge.
    apart = 2 * half / max(round(2 * half / 7.4), 1)
    xs = np.linspace(-half + 0.35, half - 0.35, max(int(cap.width / 0.16), 40))
    hang = 0.35 + 2.0 * np.abs(((xs + half) / apart) % 1 - 0.5) ** 0.9 * 0 + 1.9 * (1 - np.abs(((xs + half) / apart) % 1 - 0.5) * 2) ** 1.15
    lines = []
    for t in np.linspace(0, 1, 24):
        if t < 0.45:
            lines.append([(x, front + 3.4 - 3.45 * t / 0.45, 6.5) for x in xs])
        else:
            q = (t - 0.45) / 0.55
            lines.append([(x, front - 0.32 - 0.2 * min(q * 5, 1), 6.5 - 0.12 * min(q * 5, 1) - h * q) for x, h in zip(xs, hang)])
    verts, n = [p for line in lines for p in line], len(xs)
    mesh = bpy.data.meshes.new("cheese")
    mesh.from_pydata(verts, [], [(j * n + k, j * n + k + 1, (j + 1) * n + k + 1, (j + 1) * n + k) for j in range(len(lines) - 1) for k in range(n - 1)])
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    thick = add(mesh, plastic("cheese", 0xFFB61E, 0.35, 0.35, 0.25)).modifiers.new("thick", "SOLIDIFY")
    (thick.thickness, thick.offset) = (0.42, 1)

    tomato, red = clay(), max(round(2 * half / 7.0), 1)
    for k in range(red):
        x = -half + 2 * half * (k + 0.5) / red
        r = min(half / red + 0.35, 5.6)
        puck(tomato, (x - r, x + r), (front - 0.1, front + 2 * r), (6.7, 7.6), 9, 0.3, 0.3)
    tomato.mesh("tomato", plastic("tomato", 0xD92B1E, 0.18, 0.7, 0.2))

    top = clay()
    puck(top, (-half, half), (front + 0.15, back), (7.5, 12.3), round_, 1.0, min(4.0, half - 0.2))
    dress(top.mesh("top", painted("top", rough=0.38, coat=0.35)), baked(noise, upper=13, deep=0.6), lambda p, n: 0.06 * noise(p[:, 0] * 0.8, p[:, 1] * 0.8 + p[:, 2], 2))
    seed = primitive("ball", "sesame", plastic("sesame", 0xFFF0CB, 0.4, 0.2, 0.2), detail=2)
    for x, y in scatter(chance, int(2.1 * cap.width), half, 6.4, 1.25, 1.0):
        found = on(top, x, y)
        if found and found[0].z > 8.6:
            put(seed, found[0], (0.33, 0.52, 0.2), found[1], turn=chance.uniform(0, math.tau))
    lean(33)


def watermelon(cap, look):
    """A slice, its rind to the front."""
    noise, chance, half = Noise(8), np.random.default_rng(look["seed"]), cap.width / 2 - 0.1
    body = Clay((-half - 1, -10, -1), (half + 1, 10, 13), fine(cap))
    puck(body, (-half, half), (-8.9, 8.1), (0, 10.6), min(5.2, half), 0.5, 1.7)
    round_ = min(half * 0.95, 8.5)

    def inside(x, y, z):
        """How far from the rind a place is, as one sees it: at the back there is none."""
        u, v = x, y * UP[1] + z * UP[2]
        qx, qy = np.abs(u) - (half - 0.1) + round_, (-3.7 - v) + round_
        return -(np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - round_)

    def colors(p, n):
        x, y, z = p.T
        d = inside(x, y, z) + 0.12 * noise(x * 0.8, y * 0.8, 2)
        flesh = mixed(tone(0xE81F3F), tone(0xFF5468), 0.45 + 0.6 * noise(x * 0.7, y * 0.7, 3))
        flesh = mixed(flesh, tone(0xFF9AA0), smooth(3.2, 1.9, d))
        color = mixed(tone(0xE6EDC2), flesh, smooth(1.35, 1.95, d))
        color = mixed(tone(0x9CCB5B), color, smooth(0.55, 1.15, d))
        # The rind goes down the front, in stripes.
        stripes = smooth(-0.1, 0.35, np.sin(x * 1.5 + 1.6 * noise(x * 0.3, z * 0.35, 2)) + 0.5 * noise(x * 1.1, z * 0.9, 2))
        rind = mixed(tone(0x0F5B2A), tone(0x4FA63C), stripes)
        return mixed(rind, color, smooth(0.25, 0.6, d) * smooth(0.5, 0.75, n[:, 2]))

    dress(body.mesh("melon", painted("melon", rough=0.4, coat=0.15)), colors)
    # Thrown in: here a few together, there none, some deep in the flesh, some still white.
    pits = [primitive("ball", "pit", plastic("pit", c, 0.14, 0.9), detail=3) for c in (0x1A100E, 0x2B1A12, 0x4A2C1A)]
    pale, taken = primitive("ball", "pale", plastic("pale", 0xFBE3C4, 0.3, 0.4, 0.2), detail=2), []
    wanted = int(0.62 * cap.width)
    for _ in range(wanted * 60):
        if len(taken) >= wanted:
            break
        x, y = chance.uniform(-half + 2.6, half - 2.6), chance.uniform(-5.2, 6.4)
        if chance.random() > 0.5 + 1.5 * float(noise(x * 0.2 + 50, y * 0.2 + 9)) or inside(np.array(x), np.array(y), np.array(10.6)) < 2.5 + chance.uniform(0, 0.8):
            continue
        if any((x - a) ** 2 + (y - b) ** 2 < chance.uniform(1.25, 2.6) ** 2 for a, b in taken):
            continue
        found = on(body, x, y)
        if not found:
            continue
        taken.append((x, y))
        size, turn = chance.uniform(0.74, 1.12), chance.normal(0.02 * x, 0.65)
        if chance.random() < 0.13:
            put(pale, found[0] - found[1] * 0.03, (0.26 * size, 0.46 * size, 0.12), found[1], turn=turn)
        else:
            put(pits[chance.choice(3, p=(0.6, 0.3, 0.1))], found[0] - found[1] * chance.uniform(0.02, 0.17), (0.5 * size, 0.9 * size, 0.29), found[1], turn=turn)


def waffle(cap, look):
    noise, chance = Noise(12), np.random.default_rng(look["seed"])
    half, front, back, high = cap.width / 2 - 0.15, -8.8, 7.8, 9.4
    body = Clay((-half - 1, -10, -1), (half + 1, 9, 12), fine(cap))
    puck(body, (-half, half), (front, back), (0, high), 2.6, 0.8, 1.0)
    columns, rows = max(round(2 * (half - 0.5) / 3.9), 2), 4
    pitch = 2 * (half - 0.45) / columns
    deep = (back - front - 0.9) / rows
    places = [(-half + 0.45 + pitch * (i + 0.5), front + 0.45 + deep * (j + 0.5)) for j in range(rows) for i in range(columns)]
    for x, y in places:
        body.block((x - pitch / 2 + 0.62, y - deep / 2 + 0.62, high - 2.5), (x + pitch / 2 - 0.62, y + deep / 2 - 0.62, high + 3), 0.55, 0.45, cut=True)
    for i in range(columns):
        x = -half + 0.45 + pitch * (i + 0.5)
        body.block((x - pitch / 2 + 0.7, front - 3, 1.2), (x + pitch / 2 - 0.7, front + 0.7, 4.3), 0.5, 0.4, cut=True)
        body.block((x - pitch / 2 + 0.7, front - 3, 5.4), (x + pitch / 2 - 0.7, front + 0.7, 8.2), 0.5, 0.4, cut=True)

    def colors(p, n):
        x, y, z = p.T
        spots = noise(x * 0.6, y * 0.6 + z * 0.4, 3)
        color = mixed(tone(0xF0B45C), tone(0xC97728), 0.4 + 0.7 * spots)
        # What touched the iron is darkest.
        return mixed(color, tone(0x9A4F16), smooth(high - 0.5, high, z) * 0.35 + smooth(high - 1.6, high - 2.4, z) * smooth(0.4, 0.9, n[:, 2]) * 0.4)

    dress(body.mesh("waffle", painted("waffle", rough=0.55, coat=0.1)), colors, lambda p, n: 0.05 * noise(p[:, 0] * 2, p[:, 1] * 2 + p[:, 2] * 2, 2))

    # Butter where it melts, and syrup from there over the front edge, each time another way.
    count = max(round(cap.width / 21), 1)
    middles = [-half + 2 * half * (k + 0.5) / count + (chance.uniform(-2.6, 2.6) if count > 1 else 0) for k in range(count)]
    syrup = Clay((-half - 1, -11, 0), (half + 1, 9, 13), fine(cap))
    for m in middles:
        wide, up = min(half * 0.72, 6.4) * chance.uniform(0.82, 1.08), chance.uniform(-0.3, 0.8)
        for x, y in places:
            if ((x - m) / wide) ** 2 + ((y - up) / 6.2) ** 2 < chance.uniform(0.75, 1.2):
                syrup.block((x - pitch / 2 + 0.3, y - deep / 2 + 0.3, high - 1.7), (x + pitch / 2 - 0.3, y + deep / 2 - 0.3, high - 0.35), 0.6, 0.6)
        syrup.ball((m, up, high - 0.1), (wide * 0.62, 3.9, 0.75), 0.9)
        streams = 3 if count == 1 else chance.integers(2, 5)
        for share in np.linspace(-0.62, 0.58, streams) + chance.normal(0, 0.07, streams):
            x, long, thick = m + share * wide, chance.uniform(2.2, 6.9), chance.uniform(0.82, 1.12)
            syrup.cord([(x * 0.9 + m * 0.1, up - 2.3, high, 0.95 * thick), (x, front + 0.5, high - 0.05, 0.85 * thick), (x, front - 0.12, high - min(1.2, long * 0.5), 0.72 * thick), (x, front - 0.2, high - long, 0.62 * thick)], 0.6)
            syrup.ball((x, front - 0.25, high - long), 0.86 * thick, 0.4)
    dress(
        syrup.mesh("syrup", painted("syrup", rough=0.22, coat=0.25, glow=0.12)),
        lambda p, n: mixed(tone(0xB4540C), tone(0x7A2E06), 0.4 + 0.5 * smooth(high - 0.2, high - 1.4, p[:, 2]) * smooth(front, front + 1.5, p[:, 1])))
    butter = plastic("butter", 0xFFE680, 0.3, 0.4, 0.35, glow=0.05)
    for m in middles:
        pat, size = Clay((-4, -4, -2), (4, 4, 3)), min(half / 4.4, 1.0)
        puck(pat, (-2.15 * size, 2.15 * size), (-1.9 * size, 1.9 * size), (0, 1.75), 0.5, 0.4, 0.45)
        thing = pat.mesh("butter", butter)
        thing.matrix_world = Matrix.Translation((m, 0.7 + chance.uniform(-0.6, 0.6) * (count > 1), high + 0.25)) @ Matrix.Rotation(chance.uniform(-0.75, 0.75), 4, "Z") @ Matrix.Rotation(0.06, 4, "X")
    # Fruit around it, in heaps, as it fell.
    berry = strawberry(0.95)
    blue = primitive("ball", "blueberry", plastic("blueberry", 0x3C4C94, 0.4, 0.15, 0.1), detail=3)
    crown = primitive("ring", "crown", plastic("crown", 0x27305F, 0.5), major=0.42, minor=0.14)
    wanted, taken = round(max(cap.width - 17, 0) / 4.4), []
    for _ in range(wanted * 80):
        if len(taken) >= wanted:
            break
        x, y = chance.uniform(-half + 1.7, half - 1.7), chance.uniform(-5.6, 5.4)
        size = 1.35 if chance.random() < 0.24 else 1.08
        if chance.random() > 0.45 + 1.6 * float(noise(x * 0.17 + 30, y * 0.17)) or any(abs(x - m) < 3.6 + size for m in middles):
            continue
        if any((x - a) ** 2 + (y - b) ** 2 < (size + c + 0.1) ** 2 for a, b, c in taken):
            continue
        taken.append((x, y, size))
        if size > 1.2:
            angle = chance.uniform(0, math.tau)
            berry((x, y, high + 0.5), (0.7 * math.cos(angle), 0.7 * math.sin(angle), 0.65))
        else:
            put(blue, (x, y, high + 0.75), size * chance.uniform(0.86, 1.06))
            way = Vector((chance.normal(0, 0.45), chance.normal(-0.3, 0.4), 0.85)).normalized()
            put(crown, Vector((x, y, high + 0.75)) + way * 0.98, 1.0, way)


def pie(cap, look):
    """Cherries under a lattice, in a dish."""
    noise, chance = Noise(21), np.random.default_rng(look["seed"])
    half, front, back = cap.width / 2 - 0.55, -8.4, 7.4
    ring = lambda out, z, flutes: [(x + a * f, y + b * f, z) for k, (x, y, a, b) in enumerate(outline(half, front, back, 3.4, 0.2, out)) for f in [flutes * math.cos(math.tau * k * 0.2 / 1.55)]]  # noqa: E731
    loft("dish", [ring(-1.5, 0, 0), ring(-1.2, 0.3, 0.12), ring(-0.75, 2.5, 0.2), ring(-0.3, 5.2, 0.24), ring(0.05, 7.4, 0.24), ring(0.1, 7.9, 0.1), ring(-0.5, 8.0, 0)], plastic("dish", look["dish"], 0.15, 0.9))
    filling = Clay((-half - 1, -10, 5), (half + 1, 9, 11), fine(cap))
    puck(filling, (-half + 0.6, half - 0.6), (front + 0.6, back - 0.6), (6, 8.4), 3, 0.3, 0.3)
    for x, y in scatter(chance, int(cap.width * 3.6), half, 7.4, 1.75, 1.3):
        filling.ball((x, y - 0.5, 8.1 + chance.uniform(-0.1, 0.25)), 1.12, 0.22)
    dress(filling.mesh("filling", painted("filling", rough=0.08, coat=1.0)), lambda p, n: mixed(tone(0x7E0716), tone(0xD11226), 0.55 + 0.7 * noise(p[:, 0] * 0.6, p[:, 1] * 0.6, 2)))

    crust = painted("crust", rough=0.45, coat=0.25)
    bread = baked(noise, 0xF2C885, 0xDE9A47, 0xAE5F20, 12, 0.6)

    def strip(points, wide, high):
        """A flat band of dough."""
        count, rings = 20, []
        for k, p in enumerate(points):
            along = (Vector(points[min(k + 1, len(points) - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
            across = Vector((0, 0, 1)).cross(along).normalized()
            up = along.cross(across)
            ring_ = []
            for j in range(count):
                a = math.tau * j / count
                c, s = math.cos(a), math.sin(a)
                ring_.append(tuple(Vector(p) + across * wide * math.copysign(abs(c) ** 0.7, c) + up * high * math.copysign(abs(s) ** 0.8, s)))
            rings.append(ring_)
        dress(loft("strip", rings, crust), bread, lambda p, n: 0.05 * noise(p[:, 0] * 2.2, p[:, 1] * 2.2, 2))

    columns = max(round(2 * half / 4.1), 2)
    pitch, deep = 2 * half / columns, (back - front) / 4
    lines = [front + deep * (j + 1) - 0.2 for j in range(3)]
    stands = [-half + pitch * (i + 0.5) for i in range(columns)]
    for j, y in enumerate(lines):
        xs = np.linspace(-half + 0.3, half - 0.3, int(cap.width / 0.4))
        strip([(x, y, 9.15 + 0.42 * math.cos(math.pi * ((x - stands[0]) / pitch + j))) for x in xs], 1.12, 0.42)
    for i, x in enumerate(stands):
        ys = np.linspace(front + 0.3, back - 0.3, 44)
        strip([(x, y, 9.15 - 0.42 * math.cos(math.pi * ((y - lines[0]) / deep + i))) for y in ys], 1.12, 0.42)
    # The edge, pressed with a thumb all around.
    lump = Clay((-half - 2, -11, 6), (half + 2, 10, 11), fine(cap))
    edge = outline(half, front, back, 3.4, 1.62, -0.35)
    for x, y, a, b in edge:
        t = 0.62
        lump.cord([(x - a * 0.75 - b * t, y - b * 0.75 + a * t, 8.75, 0.72), (x + a * 0.7 + b * 0.2, y + b * 0.7 - a * 0.2, 8.35, 0.86)], 0.32)
    dress(lump.mesh("edge", crust), bread)
    sugar = primitive("ball", "sugar", plastic("sugar", 0xFFFFFF, 0.2, 0.5), smooth=False, detail=1)
    for _ in range(int(cap.width * 3)):
        put(sugar, (chance.uniform(-half, half) * 0.94, chance.choice(lines) + chance.uniform(-0.8, 0.8), 9.72 + chance.uniform(-0.3, 0.05)), 0.09)


def hotdog(cap, look):
    """Across a letter it lies from front to back."""
    isUpright = cap.width < 17.5
    before = set(bpy.context.scene.objects)
    if isUpright:
        size = cap.width / 17.2
        dog(8.7, look, fine(cap), size)
        turn = Matrix.Rotation(math.pi / 2, 4, "Z")
        bpy.context.view_layer.update()
        for thing in set(bpy.context.scene.objects) - before:
            thing.matrix_world = Matrix.Translation((0, -0.4, 0)) @ turn @ thing.matrix_world
    else:
        dog(cap.width / 2 - 0.2, look, fine(cap), 1.0)


def dog(half, look, step, size):
    noise = Noise(33)
    s = size
    low = 10 * (1 - s) * 0.8
    bun = Clay((-half - 1, -10, -1), (half + 1, 10, 13), step)
    end = half - 1.0
    for y, z, r in ((4.35, 4.5, 4.25), (-4.3, 4.0, 4.35)):
        r_ = r * s
        bun.cord([(-end + r_, y * s, low + z * s, r_ * 0.93), (-end + r_ + 3, y * s, low + z * s, r_), (end - r_ - 3, y * s, low + z * s, r_), (end - r_, y * s, low + z * s, r_ * 0.93)], 0.7)
    bun.cord([(-end + 4 * s, 0, low + 2.2 * s, 2.2 * s), (end - 4 * s, 0, low + 2.2 * s, 2.2 * s)], 1.2)
    bun.cord([(-half, 0, low + 8.4 * s, 3.0 * s), (half, 0, low + 8.4 * s, 3.0 * s)], 0.35, cut=True)
    bread = baked(noise, 0xF7D7A0, 0xDF9A47, 0xB0621F, low + 9 * s, 0.5)

    def colors(p, n):
        # The inside is white.
        color, y = bread(p, n), np.abs(p[:, 1] / s)
        return mixed(color, tone(0xFFF0CF), smooth(3.3, 2.5, y) * smooth(4.0, 5.5, (p[:, 2] - low) / s))

    dress(bun.mesh("bun", painted("bun", rough=0.45, coat=0.25)), colors, lambda p, n: 0.05 * noise(p[:, 0] * 0.8, p[:, 1] * 0.8, 2))
    # Leaves on both sides of it.
    green = plastic("leaf", 0x6DB52F, 0.4, 0.3, 0.2)
    for side in (-1, 1):
        points = [(x, side * (3.0 + 0.55 * math.sin(2.1 * x + side)) * s, low + (7.6 + 0.4 * math.sin(3.3 * x)) * s) for x in np.arange(-end + 2.4 * s, end - 2.3 * s, 0.55)]
        cord(points, 0.55 * s, green)
    meat, r, z = Clay((-half - 1, -5, 0), (half + 1, 5, 14), step), 2.72 * s, low + 7.75 * s
    meat.cord([(-half + r, 0, z - 0.35, r * 0.9), (-half + r + 2, 0, z, r), (half - r - 2, 0, z, r), (half - r, 0, z - 0.35, r * 0.9)], 0.5)
    dress(
        meat.mesh("meat", painted("meat", rough=0.2, coat=0.6)),
        lambda p, n: mixed(tone(0xB6321B), tone(0x7A1C10), 0.35 + 0.8 * noise(p[:, 0] * 0.5, p[:, 1] * 0.8, 2) + 0.6 * smooth(half - 2.6 * s, half - 0.4, np.abs(p[:, 0]))))
    mustard = plastic("mustard", 0xFFC20E, 0.25, 0.6, 0.15)
    apart, line = 4.3 * s, []
    for x in np.arange(-half + 2.7 * s, half - 2.6 * s, 0.27 * s):
        y = 1.55 * s * math.sin(math.tau * x / apart)
        line.append((x, y, z + math.sqrt(max(r * r - y * y, 0)) + 0.18 * s))
    cord(line, 0.56 * s, mustard)


def sushi(cap, look):
    """On a board, with sticks where there is room for them."""
    noise, chance = Noise(44), np.random.default_rng(look["seed"])
    half = cap.width / 2
    high = 5.4
    wood = Clay((-half - 1, -10, -1), (half + 1, 10, 7), fine(cap))
    puck(wood, (-half + 0.1, half - 0.1), (-8.8, 8.4), (0, high), 1.8, 0.4, 0.6)
    dress(
        wood.mesh("board", painted("board", rough=0.5, coat=0.2)),
        lambda p, n: mixed(tone(0xD9A866), tone(0xA8703A), 0.45 + 0.55 * np.sin(9 * noise(p[:, 0] * 0.05, p[:, 1] * 0.45 + p[:, 2] * 0.45, 2)) * 0.8))
    grains = [primitive("ball", "grain", plastic("grain", c, 0.35, 0.3, 0.4, glow=0.05), detail=2) for c in (0xF4F0E6, 0xEBE3D2)]

    def rice(clay, count, low, high_):
        """Grains all over what is there."""
        for _ in range(count * 6):
            if count <= 0:
                return
            x, y = chance.uniform(*low), chance.uniform(*high_)
            found = on(clay, x, y)
            if found and found[0].z > high + 0.4:
                put(grains[count % 2], found[0] - found[1] * 0.1, (0.62, 0.32, 0.32), found[1], turn=chance.uniform(0, math.tau))
                count -= 1

    def nigiri(m, wide, long, fish, isAcross):
        """- fish: its color, the lines in it, and how far apart they are."""
        (a, b) = (long, wide) if isAcross else (wide, long)
        bed = Clay((m - a - 1, -b - 1, 3), (m + a + 1, b + 1, 14))
        puck(bed, (m - a + 0.5, m + a - 0.5), (-b + 0.35, b - 0.45), (high - 0.4, high + 3.4), 2.6, 0.9, 1.4)
        bed.mesh("rice", plastic("rice", 0xEFE9DC, 0.45, 0.2, 0.4))
        rice(bed, int(26 * a * b / 12), (m - a, m + a), (-b, b))
        color, line, apart = fish
        slab = Clay((m - a - 2, -b - 2.5, 3), (m + a + 2, b + 2, 14))
        # It lies over the rice, and its ends hang down.
        def bent(x, y, z):
            along, side = ((x - m) / a, y / b) if isAcross else (y / b, (x - m) / a)
            falls = 1.9 * np.minimum(np.abs(along), 1.1) ** 3.2 + 1.35 * np.minimum(np.abs(side), 1.1) ** 2.6
            reach = 1 - 0.1 * along**2
            qx, qy = np.abs(x - m) - a * (1 if isAcross else 0.93 * reach) + 2.2, np.abs(y) - b * (0.9 * reach if isAcross else 1) + 2.2
            flat = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - 2.2
            u, v = flat + 0.8, np.abs(z - (high + 4.3 - falls)) - 0.95 + 0.8
            return 0.75 * (np.sqrt(np.maximum(u, 0) ** 2 + np.maximum(v, 0) ** 2) + np.minimum(np.maximum(u, v), 0) - 0.8)

        slab.add(bent, (m - a - 1, -b - 1, high), (m + a + 1, b + 1, high + 6), 0)

        def colors(p, n):
            x, y = p[:, 0] - m, p[:, 1]
            along, side = (x, y) if isAcross else (y, x)
            s = along + 0.55 * side + 0.09 * side**2 + 0.25 * noise(x * 0.5, y * 0.5, 2)
            lines = smooth(0.2, 0.07, np.abs((s / apart) % 1 - 0.5))
            base = mixed(tone(color), tone(color) * 0.72, 0.3 + 0.6 * noise(x * 0.4, y * 0.4, 2))
            return mixed(base, tone(line), lines * 0.92)

        dress(slab.mesh("fish", painted("fish", rough=0.16, coat=0.7)), colors)

    def roll(m, y, r, inside):
        """A slice standing on the board: rice in a dark leaf, and something in the middle."""
        nori = Clay((m - r - 1, y - r - 1, 3), (m + r + 1, y + r + 1, 13))
        top = high + 4.4
        puck(nori, (m - r, m + r), (y - r, y + r), (high - 0.4, top), r, 0.4, 0.35)
        puck(nori, (m - r + 0.45, m + r - 0.45), (y - r + 0.45, y + r - 0.45), (top - 1, top + 2), r, 0.1, 0.1, cut=True)
        dress(nori.mesh("nori", painted("nori", rough=0.45, coat=0.2)), lambda p, n: mixed(tone(0x0E1F17), tone(0x25422F), 0.4 + 0.8 * noise(p[:, 0] * 2, p[:, 1] * 2 + p[:, 2] * 2, 2)))
        bed = Clay((m - r - 1, y - r - 1, 3), (m + r + 1, y + r + 1, 13))
        puck(bed, (m - r + 0.4, m + r - 0.4), (y - r + 0.4, y + r - 0.4), (high, top - 0.05), r, 0.3, 0.4)
        bed.mesh("rice", plastic("rice", 0xEFE9DC, 0.45, 0.2, 0.4))
        rice(bed, int(5.2 * r * r), (m - r + 0.5, m + r - 0.5), (y - r + 0.5, y + r - 0.5))
        core = Clay((m - r, y - r, 3), (m + r, y + r, 13))
        spots = [(0, 0)] if len(inside) == 1 else [(-0.27, 0.05), (0.27, -0.05)]
        for c, (a, b) in zip(inside, spots):
            size = r * (0.46 if len(inside) == 1 else 0.3)
            core = Clay((m - r, y - r, 3), (m + r, y + r, 13))
            puck(core, (m + a * r - size, m + a * r + size), (y + b * r - size * 1.05, y + b * r + size * 1.05), (high, top + 0.32), size * 0.5, 0.3, 0.3)
            core.mesh("inside", plastic("inside", c, 0.2, 0.6, 0.2))

    salmon, tuna, egg = (0xFF7A33, 0xFFE3C9, 2.35), (0xC9203A, 0xE8697A, 3.4), (0xF7BE2E, 0xFFE588, 90)
    if half < 6.6:
        nigiri(0, half - 0.3, 8.0, salmon, False)
        return
    if cap.width < 26:
        nigiri(0, 6.4, min(half - 0.3, 9.6), salmon, True)
        return
    # Along a longer board, one kind after another.
    kinds = ["salmon", "rolls", "tuna", "rolls", "egg", "rolls"]
    isLong = cap.width > 45
    x, k = -half + 1.2, 0
    room = cap.width - 2.4
    each = {"salmon": 8.6, "tuna": 8.6, "egg": 8.6, "rolls": 7.6}
    chosen, used = [], 0.0
    while used + each[kinds[k % 6]] <= room + 0.8:
        chosen.append(kinds[k % 6])
        used += each[kinds[k % 6]]
        k += 1
    gap = (room - used) / max(len(chosen), 1)
    fillings = [(0xFF7A33,), (0x7DBB3C, 0xF2F6DC), (0xC9203A,), (0xFF7A33, 0x8CC63F)]
    count = 0
    for kind in chosen:
        m = x + (each[kind] + gap) / 2
        if kind == "rolls":
            for y in (4.0, -3.7):
                roll(m, y, 3.45, fillings[count % 4])
                count += 1
        else:
            nigiri(m, 3.75, 7.6, dict(salmon=salmon, tuna=tuna, egg=egg)[kind], False)
            if kind == "egg":
                band = Clay((m - 5, -2, 4), (m + 5, 2, 12))
                puck(band, (m - 3.95, m + 3.95), (-0.95, 0.85), (high, high + 5.55), 0.6, 0.3, 1.9)
                band.mesh("band", plastic("band", 0x14281E, 0.4, 0.25))
        x += each[kind] + gap


def donut(cap, look):
    """In a row, each with another icing."""
    chance = np.random.default_rng(look["seed"])
    half = cap.width / 2
    cap_body(cap, plastic("tray", look["tray"], 0.4, 0.3), height=5.0, bevel=0.8, dish=0.1)
    rows = 2 if half < 6.2 else 1
    count = max(round(cap.width / 17.0), 1)
    room = cap.width / count
    size = min(room / 2 - 0.15, 8.15) if rows == 1 else min(half - 0.15, 4.55)
    kinds = [
        (0xFF7FB2, "sprinkles"), (0x4A2314, "lines"), (0x8FD3F4, "sprinkles"), (0xEBDDC6, "nuts"), (0x9CCB6B, "lines"), (0xB48CF0, "sprinkles")]
    for k in range(count):
        for row in range(rows):
            icing, extra = kinds[(k + 2 * row) % len(kinds)]
            y = -0.35 if rows == 1 else (4.35, -4.55)[row]
            one(Vector((-half + room * (k + 0.5), y, 5.0)), size, icing, extra, chance, k + row)


def one(middle, size, icing, extra, chance, number):
    noise = Noise(50 + number)
    minor = size * 0.385
    major = size - minor
    around, up = 220, 96
    a, b = np.meshgrid(math.tau * np.arange(around) / around, math.tau * np.arange(up) / up, indexing="ij")
    # The dough is flatter below, with a pale line around it.
    lump = 1 + 0.03 * noise(3 * np.cos(a) + 9, 3 * np.sin(a) + 9)
    r = major * lump + minor * np.cos(b)
    z = minor * 1.02 * np.sin(b)
    drip = 0.3 * noise(4.2 * np.cos(a) + 20, 4.2 * np.sin(a) + 20) + 0.16 * noise(9 * np.cos(a) + 3, 9 * np.sin(a) + 3)
    outer, inner = smooth(-0.12, 0.1, np.sin(b) - 0.02 - drip), np.cos(b) < 0
    there = np.where(inner, smooth(-0.1, 0.1, np.sin(b) + 0.2), outer)
    thick = 0.4 * size / 8 * there
    r, z = r + thick * np.cos(b), z + thick * np.sin(b)
    x, y = r * np.cos(a), r * np.sin(a)
    n = around * up
    verts = np.stack([x, y, z + minor * 0.98], axis=2).reshape(-1, 3)
    faces = [(i * up + j, ((i + 1) % around) * up + j, ((i + 1) % around) * up + (j + 1) % up, i * up + (j + 1) % up) for i in range(around) for j in range(up)]
    mesh = bpy.data.meshes.new("donut")
    mesh.from_pydata(verts.tolist(), [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    spots = noise(x * 0.8, y * 0.8 + z, 3)
    dough = mixed(tone(0xC97B35), tone(0xE9AA5C), 0.4 + 0.7 * spots)
    dough = mixed(dough, tone(0xF9DDA6), smooth(0.24, 0.08, np.abs(np.sin(b) + 0.28)))
    paint(mesh, mixed(dough, tone(icing), smooth(0.35, 0.65, there)).reshape(n, 3))
    thing = add(mesh, painted("donut", rough=0.2, coat=0.7))
    thing.location = middle

    def surface_(angle, side):
        """- side: across the ring, -1 at the hole, 1 outside."""
        c = math.acos(max(min(side, 1), -1))
        r_ = major + (minor + 0.42 * size / 8) * math.cos(c)
        return middle + Vector((r_ * math.cos(angle), r_ * math.sin(angle), minor * 0.98 + (minor * 1.02 + 0.42 * size / 8) * math.sin(c)))

    def out(angle, side):
        c = math.acos(max(min(side, 1), -1))
        return Vector((math.cos(c) * math.cos(angle), math.cos(c) * math.sin(angle), math.sin(c)))

    if extra == "sprinkles":
        colors = [plastic("sprinkle", c, 0.25, 0.5) for c in (0xFFFFFF, 0xFFD93B, 0x35C2E8, 0xFF4B4B, 0x7BD24A, 0x9B5DE5)]
        found = []
        for _ in range(4000):
            if len(found) >= 62:
                break
            angle, side = chance.uniform(0, math.tau), chance.uniform(-0.72, 0.74)
            spot = surface_(angle, side)
            if all((spot - other).length > 0.115 * size for other in found):
                found.append(spot)
                way = out(angle, side)
                along = (Vector((chance.normal(), chance.normal(), chance.normal())).cross(way)).normalized() * 0.075 * size
                cord([spot - along, spot + along], 0.036 * size, colors[len(found) % len(colors)])
    elif extra == "lines":
        light_ = plastic("line", 0xFFE9D6 if icing == 0x4A2314 else 0xFFFFFF, 0.25, 0.5)
        turns, points = 17, []
        for k in range(turns * 12 + 1):
            t = k / 12
            points.append(surface_(math.tau * t / turns, 0.72 * math.sin(math.pi * t)) + out(math.tau * t / turns, 0.72 * math.sin(math.pi * t)) * 0.02 * size)
        cord(points, 0.05 * size, light_)
    else:
        nut = [primitive("ball", "nut", plastic("nut", c, 0.6), smooth=False, detail=1) for c in (0xC98B4B, 0xA9692F, 0xE3B577)]
        for k in range(150):
            angle, side = chance.uniform(0, math.tau), chance.uniform(-0.6, 0.66)
            put(nut[k % 3], surface_(angle, side), tuple(chance.uniform(0.022, 0.055, 3) * size), out(angle, side), turn=chance.uniform(0, 6))


def avocado(cap, look):
    """Half a fruit. A longer key is toast with it."""
    if cap.width > 26:
        toast(cap, look)
        return
    noise, half = Noise(61), cap.width / 2
    body = Clay((-half - 1, -10, -1), (half + 1, 10, 13), fine(cap))
    a = half - 0.15
    # As a pear, its narrow end away from whoever looks.
    puck(body, (-a, a), (-8.9, 5.0), (0, 10.2), 6.9, 3.4, 0.9)
    puck(body, (-a * 0.74, a * 0.74), (-3.0, 8.3), (0, 10.2), 5.4, 3.4, 0.9, soft=2.2)
    pit = (0, -2.1, 10.0)
    r = min(a * 0.46, 3.85)
    places = None

    def rim(x, y):
        """How far inside the edge of the cut."""
        qx, qy = np.abs(x) - a + 6.4, np.abs(y + 1.95) - 6.95 + 6.4
        k = min(6.4, a)
        qx, qy = np.abs(x) - a + k, np.abs(y + 1.95) - 6.95 + k
        one_ = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - k
        m = min(5.4, a * 0.74)
        qx, qy = np.abs(x) - a * 0.74 + m, np.abs(y - 2.65) - 5.65 + m
        two = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - m
        h = np.clip(0.5 + 0.5 * (two - one_) / 2.2, 0, 1)
        return -(two + (one_ - two) * h - 2.2 * h * (1 - h))

    body.ball(pit, r + 0.18, 0.25, cut=True)

    def colors(p, n):
        x, y, z = p.T
        d = rim(x, y) + 0.1 * noise(x * 0.7, y * 0.7, 2)
        skin = mixed(tone(0x1F3A1C), tone(0x47692B), 0.45 + 0.8 * noise(x * 1.8 + z, y * 1.8 + z * 1.6, 2))
        flesh = mixed(tone(0x86B83C), tone(0xD9E27E), smooth(0.5, 1.9, d))
        flesh = mixed(flesh, tone(0xF6EE9E), smooth(1.7, 4.2, d))
        flesh = mixed(flesh, tone(0xC9B765), smooth(0.6, 0.0, np.sqrt((x - pit[0]) ** 2 + (y - pit[1]) ** 2) - r) * 0.55)
        return mixed(skin, flesh, smooth(0.28, 0.5, d) * smooth(9.3, 9.7, z + 6 * (np.hypot(x - pit[0], y - pit[1]) < r + 0.3)))

    dress(body.mesh("avocado", painted("avocado", rough=0.33, coat=0.3)), colors, lambda p, n: 0.16 * noise(p[:, 0] * 2.2 + p[:, 2], p[:, 1] * 2.2 + p[:, 2] * 2, 2) * smooth(0.6, 0.2, n[:, 2]))
    ball = Clay((-6, -8, 4), (6, 5, 15))
    ball.ball(pit, (r, r * 1.05, r), 0)
    dress(
        ball.mesh("pit", painted("pit", rough=0.22, coat=0.6)),
        lambda p, n: mixed(tone(0x9A5426), tone(0x5C2A12), 0.42 + 0.9 * noise(p[:, 0] * 0.35, p[:, 1] * 1.1, 3)))


def toast(cap, look):
    """As somebody makes it in the morning: nothing is straight, and no two pieces are alike."""
    noise, chance, half = Noise(62), np.random.default_rng(look["seed"]), cap.width / 2 - 0.35
    high = 7.4
    bread = Clay((-half - 1.5, -10.5, -1), (half + 1.5, 10, 10), fine(cap))
    puck(bread, (-half, half), (-8.6, 7.8), (0, high), 4.6, 1.0, 1.2)

    def edge_of(x, y):
        qx, qy = np.abs(x) - half + 4.6, np.abs(y + 0.4) - 8.2 + 4.6
        return 4.6 - np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) - np.minimum(np.maximum(qx, qy), 0)

    def colors(p, n):
        x, y, z = p.T
        crust = mixed(tone(0xB5672A), tone(0x6E3410), 0.4 + 0.9 * noise(x * 0.5, y * 0.5 + z * 0.5, 3))
        crumb = mixed(tone(0xEBC88F), tone(0xB97A3A), 0.4 + 1.1 * noise(x * 0.6, y * 0.6, 3))
        return mixed(crust, crumb, smooth(0.9, 1.6, edge_of(x, y) + 0.5 * noise(x * 0.6, y * 0.6 + 9, 2)) * smooth(0.6, 0.9, n[:, 2]))

    def bumps(p, n):
        x, y, z = p.T
        side = 1 - np.abs(n[:, 2])
        return 0.55 * side * noise(x * 0.2 + 3, y * 0.24, 2) + 0.13 * noise(x * 1.6, y * 1.6 + z * 1.6, 3) + 0.25 * np.maximum(n[:, 2], 0) * noise(x * 0.25 + 9, y * 0.25, 2)

    dress(bread.mesh("bread", painted("bread", rough=0.7, coat=0.04)), colors, bumps)
    # Mashed with a fork: it ends here before the crust and there on it.
    mash = Clay((-half - 1, -10, 5), (half + 1, 10, 12), fine(cap))
    puck(mash, (-half + 2.3, half - 2.3), (-6.4, 5.7), (high - 0.6, high + 0.7), 3.2, 0.3, 0.6)
    for x, y, a, b in outline(half - 2.3, -6.4, 5.7, 3.2, 1.15):
        r, out = chance.uniform(0.7, 1.75), chance.uniform(-0.7, 0.75)
        mash.ball((x + a * out, y + b * out, high + 0.1), (r, r * chance.uniform(0.8, 1.2), chance.uniform(0.45, 0.85)), 0.55)
    for x, y in scatter(chance, int(cap.width * 0.9), half, 7.4, 1.5, 2.4):
        r = chance.uniform(0.5, 1.3)
        mash.ball((x, y - 0.4, high + 0.55), (r, r * chance.uniform(0.6, 1.3), chance.uniform(0.3, 0.75)), 0.4)
    dress(
        mash.mesh("mash", painted("mash", rough=0.42, coat=0.2)),
        lambda p, n: mixed(mixed(tone(0x7FA335), tone(0xBFCB55), 0.5 + 1.0 * noise(p[:, 0] * 0.45, p[:, 1] * 0.45, 3)), tone(0x5C8428), smooth(0.35, 0.7, noise(p[:, 0] * 0.9 + 30, p[:, 1] * 0.9, 2)) * 0.6),
        lambda p, n: 0.3 * noise(p[:, 0] * 0.8, p[:, 1] * 0.8, 3))
    top = high + 1.0

    # What lies on it, in no order, each a little turned and somewhere else.
    room_, each = 2 * half - 3.0, dict(slices=(9.5, 13.0), egg=(10.8, 12.8), tomatoes=(5.6, 9.0))
    chosen, used, last = [], 0.0, None
    first = ["slices", "egg", "tomatoes"]
    while True:
        kind = first[len(chosen)] if len(chosen) < 3 else chance.choice([k for k in each if k != last])
        wide = chance.uniform(*each[kind])
        if used + wide > room_:
            wide = room_ - used
            if wide < each[kind][0]:
                kind = "tomatoes" if last != "tomatoes" else None
                if kind is None or wide < each[kind][0]:
                    break
                wide = min(wide, each[kind][1])
        chosen.append((kind, wide))
        used, last = used + wide, kind
    gap, x = (room_ - used) / max(len(chosen), 1), -half + 1.5
    for kind, wide in chosen:
        m = x + (wide + gap) / 2
        x += wide + gap
        if kind == "slices":
            avocado_slices(m, -0.5 + chance.uniform(-0.5, 0.5), wide, chance.normal(0, 0.16) + chance.choice((-0.12, 0.14)), top, chance)
        elif kind == "egg":
            fried_egg(m + chance.uniform(-0.3, 0.3), -0.5 + chance.uniform(-0.8, 0.8), wide / 2 - 0.4, top, chance)
        else:
            spots = []
            for _ in range(200):
                r = chance.uniform(1.55, 2.5)
                a, b = m + chance.uniform(-1, 1) * max(wide / 2 - r + 0.2, 0), chance.uniform(-6.2 + r, 5.6 - r)
                if all((a - c) ** 2 + (b - d) ** 2 > (0.93 * (r + q)) ** 2 for c, d, q in spots):
                    spots.append((a, b, r))
                if len(spots) >= 3 + int(wide > 7.6):
                    break
            for a, b, r in spots:
                half_tomato(Vector((a, b, top + 0.15)), r, (chance.normal(0, 0.13), chance.normal(-0.04, 0.13)), chance.uniform(0, 6))
    cress = plastic("cress", 0x3E7F27, 0.45, 0.15, 0.1)
    leaf = primitive("ball", "cress leaf", cress, detail=2)
    for x, y in scatter(chance, int(cap.width / 4.5), half, 7.0, 2.4, 2.6):
        a, z = chance.uniform(0, math.tau), top + chance.uniform(1.0, 1.9)
        way = Vector((math.cos(a), math.sin(a), 0))
        middle = Vector((x, y - 0.4, z))
        cord([middle - way * 1.5 - Vector((0, 0, 0.5)), middle - way * 0.6 + Vector((0.2, 0, 0.25)), middle], 0.13, cress)
        for turn in (-0.6, 0.6):
            put(leaf, middle + Vector((math.cos(a + turn), math.sin(a + turn), 0.1)) * 0.5, (0.62, 0.4, 0.12), turn=a + turn)
    grains = [primitive("ball", "flake", plastic("flake", c, 0.55), smooth=False, detail=1) for c in (0xB32614, 0x1E1712, 0x1E1712, 0xD9552B)]
    # More of it where the hand was.
    for _ in range(int(cap.width * 2.6)):
        x, y = chance.uniform(-half + 1.6, half - 1.6), chance.uniform(-7.0, 6.2)
        if chance.random() < 0.35 + 1.3 * float(noise(x * 0.25 + 70, y * 0.25)):
            put(grains[chance.integers(4)], (x, y, top + chance.uniform(0.0, 0.3)), tuple(chance.uniform(0.07, 0.25, 3)), turn=chance.uniform(0, 6))


def avocado_slices(m, y_, wide, turn, top, chance):
    """A fan that slid a little, each slice on the one before."""
    count = int(round(wide / 2.05))
    c, s = math.cos(turn), math.sin(turn)
    flesh = painted("slice", rough=0.34, coat=0.25)
    for j in range(count):
        off = (j - (count - 1) / 2) * (wide - 3.0) / max(count - 1, 1) + chance.normal(0, 0.2)
        long, bow = 5.7 * chance.uniform(0.84, 1.04), 1.5 * chance.uniform(0.75, 1.25)
        lean_, up, thick = chance.normal(0.06 * (j - count / 2), 0.05), chance.normal(0, 0.35), chance.uniform(0.88, 1.08)

        def line(t):
            u, v = off + bow * math.cos(1.25 * t) - bow * 0.6 + lean_ * long * t, long * t + up
            return m + c * u - s * v, y_ + s * u + c * v

        piece = Clay((m - 10, -9.5, 6), (m + 10, 9.5, 14))
        piece.cord([(*line(t), top + 0.55 + 0.14 * j, (0.4 + 1.0 * (1 - abs(t) ** 2.4) * (1 - 0.22 * t)) * thick) for t in np.linspace(-1, 1, 15)], 0.25)

        def shade(p, n):
            a, b = p[:, 0] - m, p[:, 1] - y_
            u, v = c * a + s * b, -s * a + c * b
            t = (v - up) / long
            side = (u - (off + bow * np.cos(1.25 * t) - bow * 0.6 + lean_ * long * t)) / thick
            color = mixed(tone(0xE9DE86), tone(0x93B93E), smooth(-0.1, 0.85, side))
            return mixed(color, tone(0x3F6B1E), smooth(0.85, 1.25, side))

        dress(piece.mesh("slice", flesh), shade)


def fried_egg(m, y_, r, top, chance):
    """Its white ran where it wanted."""
    white, noise = Clay((m - r - 3, -10, 6), (m + r + 3, 9.5, 13)), Noise(int(chance.integers(1000)))
    r = min(r, 5.7)
    for j in range(13):
        a = math.tau * j / 13 + chance.normal(0, 0.12)
        far, size = r * chance.uniform(0.5, 0.74), chance.uniform(1.3, 2.4)
        white.ball((m + far * math.cos(a), y_ + 0.95 * far * math.sin(a), top + 0.25), (size, size * chance.uniform(0.85, 1.15), chance.uniform(0.5, 0.75)), 0.8)
    white.ball((m, y_, top + 0.4), (r * 0.72, r * 0.7, 0.85), 0.9)
    dress(
        white.mesh("white", painted("white", rough=0.3, coat=0.3)),
        # Thin and brown where the pan was hottest.
        lambda p, n: mixed(tone(0xF2EBDD), tone(0xB9803F), smooth(0.72, 1.12, np.hypot(p[:, 0] - m, p[:, 1] - y_) / r + 0.45 * noise(p[:, 0] * 0.5, p[:, 1] * 0.5, 2)) * smooth(top + 0.75, top + 0.2, p[:, 2]) * 0.75),
        lambda p, n: 0.16 * noise(p[:, 0] * 0.7, p[:, 1] * 0.7, 2))
    a, size = chance.uniform(0, math.tau), chance.uniform(2.1, 2.6)
    yolk = Clay((m - 5, y_ - 5, 7), (m + 5, y_ + 5, 13))
    yolk.ball((m + 0.9 * math.cos(a), y_ + 0.8 * math.sin(a), top + 0.95), (size, size * chance.uniform(0.92, 1.05), 1.6), 0)
    yolk.mesh("yolk", plastic("yolk", 0xF08A06, 0.15, 0.7, 0.2))


def half_tomato(at_, r, tilt=(0, 0), turn=0.0):
    """Cut side up, with its seeds."""
    before = set(bpy.context.scene.objects)
    middle, at_ = at_, Vector((0, 0, 0))
    body = Clay(tuple(at_ - Vector((r + 1, r + 1, 1.5))), tuple(at_ + Vector((r + 1, r + 1, 3))))
    puck(body, (-r, r), (-r * 0.94, r * 0.94), (-0.8, 1.5), r, 0.8, 0.4)

    def colors(p, n):
        x, y = p[:, 0], p[:, 1]
        far, a = np.hypot(x, y) / r, np.arctan2(y, x)
        pocket = smooth(0.3, 0.42, far) * smooth(0.8, 0.68, far) * smooth(0.18, 0.42, np.abs(np.sin(1.5 * a)))
        color = mixed(tone(0xDC4630), tone(0xB81C0C), smooth(0.75, 1, far))
        return mixed(color, tone(0xE8923F), pocket * 0.8 * smooth(0.6, 0.9, n[:, 2]))

    dress(body.mesh("tomato", painted("tomato", rough=0.2, coat=0.5)), colors)
    seed = primitive("ball", "seed", plastic("seed", 0xF0D48C, 0.3, 0.4), detail=1)
    for k in range(9):
        a = math.tau * (k // 3) / 3 + math.pi / 3 + 0.33 * (k % 3 - 1)
        put(seed, (math.cos(a) * 0.56 * r, math.sin(a) * 0.56 * r, 1.5), (0.2, 0.13, 0.08), turn=a)
    bpy.context.view_layer.update()
    move = Matrix.Translation(middle) @ Matrix.Rotation(tilt[0], 4, "Y") @ Matrix.Rotation(tilt[1], 4, "X") @ Matrix.Rotation(turn, 4, "Z")
    for thing in set(bpy.context.scene.objects) - before:
        thing.matrix_world = move @ thing.matrix_world


def cake(cap, look):
    noise, chance = Noise(71), np.random.default_rng(look["seed"])
    half, front, back = cap.width / 2 - 0.4, -6.3, 6.2

    def layer(name, low, high_, out, colors, bumps, rough, coat):
        clay = Clay((-half - 1, front - 1.5, low - 1), (half + 1, back + 1.5, high_ + 1), fine(cap))
        puck(clay, (-half - out, half + out), (front - out, back + out), (low, high_), 1.7, 0.35, 0.35)
        dress(clay.mesh(name, painted(name, rough=rough, coat=coat)), colors, bumps)

    sponge = lambda p, n: mixed(tone(look["sponge"][0]), tone(look["sponge"][1]), 0.45 + 0.9 * noise(p[:, 0] * 1.6 + p[:, 2], p[:, 1] * 1.6 + p[:, 2] * 1.7, 3))  # noqa: E731
    crumbs = lambda p, n: 0.13 * noise(p[:, 0] * 2.6 + p[:, 2], p[:, 1] * 2.6 + p[:, 2] * 2.4, 3) - 0.05  # noqa: E731
    cream = lambda p, n: np.broadcast_to(tone(look["cream"]), p.shape)  # noqa: E731
    waves = lambda p, n: 0.12 * noise(p[:, 0] * 0.9, p[:, 1] * 0.9, 2)  # noqa: E731
    layer("low", 0, 3.6, 0, sponge, crumbs, 0.8, 0)
    layer("cream", 3.5, 4.9, 0.12, cream, waves, 0.35, 0.3)
    layer("high", 4.8, 8.4, 0, sponge, crumbs, 0.8, 0)
    top, icing = 9.9, Clay((-half - 2, front - 2.5, 0), (half + 2, back + 2, 12), fine(cap))
    puck(icing, (-half - 0.25, half + 0.25), (front - 0.3, back + 0.25), (8.2, top), 1.9, 0.5, 0.75)
    # It runs down the front.
    x = -half + 1.2
    while x < half - 0.8:
        long, r = chance.uniform(0.7, 4.6), chance.uniform(0.5, 0.72)
        icing.cord([(x, front + 0.1, top - 0.8, r), (x, front - 0.38, top - 1.6, r), (x, front - 0.42, top - 1.6 - long, r * 0.9)], 0.5)
        icing.ball((x, front - 0.45, top - 1.6 - long), r * 1.12, 0.3)
        x += chance.uniform(1.7, 2.5)
    icing.mesh("icing", plastic("icing", look["icing"], 0.18, 0.5))
    # A row of cream roses, and a berry on every second one, or both on a letter.
    white = plastic("rose", look["cream"], 0.35, 0.3, 0.3)
    count = max(round((2 * half - 0.6) / 6.4), 1)
    berry = strawberry(min(1.55, half / 3.4))
    for k in range(count):
        m = -half + 2 * half * (k + 0.5) / count
        size = min(half / count * 0.98, 3.2)
        for turn in range(3):
            r, z = size * (0.74 - 0.22 * turn), top + 0.42 + 0.72 * turn
            cord([(m + r * math.cos(a), 0.1 + r * math.sin(a), z + 0.09 * a) for a in np.linspace(0, math.tau, 26)], (0.98 - 0.16 * turn) * size / 3.2, white)
        if k % 2 == 0 or count == 1:
            berry((m, 0.1, top + 2.5 * size / 3.2 + 0.4), (0, -0.28, 0.96))
        else:
            leaf = primitive("ball", "shaving", plastic("shaving", look["icing"], 0.3, 0.4), detail=3)
            for a in (0.5, 1.6, 2.6):
                put(leaf, (m + 0.9 * math.cos(a), 0.1, top + 2.9), (0.25, 1.5, 0.9), (math.cos(a), -0.2, math.sin(a)))
    for k in range(int(cap.width * 1.1)):
        color = (0xFFFFFF, 0xFF8FB3, 0xFFD34D)[k % 3]
        put(primitive("ball", "pearl", plastic("pearl", color, 0.2, 0.7), detail=2), (chance.uniform(-half + 0.8, half - 0.8), chance.choice([chance.uniform(front + 0.5, front + 1.7), chance.uniform(back - 1.6, back - 0.6)]), top + 0.05), 0.2)
    lean(31)


def icecream(cap, look):
    """In a waffle, one ball beside another."""
    chance, half = np.random.default_rng(look["seed"]), cap.width / 2
    noise = Noise(81)
    boat = Clay((-half - 1, -10, -1), (half + 1, 10, 9), fine(cap))
    puck(boat, (-half + 0.1, half - 0.1), (-8.9, 8.3), (0, 6.9), 4.2, 1.2, 0.6)
    puck(boat, (-half + 1.2, half - 1.2), (-7.8, 7.2), (4.5, 9), 3.4, 0.5, 0.5, cut=True)

    def lines(p):
        """The waffle's ridges, slanting both ways."""
        x, y, z = p.T
        a, b = (x + z * 1.15) / 2.5, (x - z * 1.15) / 2.5
        return np.maximum(smooth(0.2, 0.07, np.abs(a % 1 - 0.5)), smooth(0.2, 0.07, np.abs(b % 1 - 0.5)))

    dress(
        boat.mesh("waffle", painted("waffle", rough=0.5, coat=0.15)),
        lambda p, n: mixed(mixed(tone(0xD98E3C), tone(0xB4641F), 0.4 + 0.7 * noise(p[:, 0] * 0.6, p[:, 2] * 0.6, 2)), tone(0xF6C479), lines(p) * 0.75),
        lambda p, n: 0.28 * lines(p) * smooth(0.7, 0.2, np.abs(n[:, 2])))
    count = max(round(cap.width / 13.6), 1)
    room = cap.width / count
    r = min(room / 2 + (0.7 if count > 1 else -0.25), 7.6)
    kinds = [
        (0xBFE8CF, "chips"), (0xFF9DB8, "berries"), (0xFFF1CF, "sauce"), (0x7A4A2E, "sprinkles"), (0xC9B3F2, "berries"), (0xFFD27A, "chips")]
    for k in range(count):
        color, extra = kinds[k % len(kinds)]
        m = Vector((-half + room * (k + 0.5), -0.7, 7.0))
        ball = Clay((m.x - r - 2, m.y - r - 2, 2), (m.x + r + 2, m.y + r + 2, 16), 0.1)
        tall = min(r, 6.0)
        ball.ball(tuple(m), (r, min(r + 0.4, 7.2), tall), 0)
        # Where the spoon let go of it there is a ragged edge.
        deep = min(r + 0.4, 7.2)
        for j in range(30):
            a = math.tau * j / 30
            size = chance.uniform(0.7, 1.35)
            ball.ball((m.x + math.cos(a) * (r - 0.25), m.y + math.sin(a) * (deep - 0.25), m.z - 0.5 + chance.uniform(-0.4, 0.4)), (size, size, size * 0.72), 0.5)
        number = Noise(90 + k)
        dress(
            ball.mesh("ball", painted("ball", rough=0.5, coat=0.15)),
            lambda p, n, c=color, noise_=number: mixed(tone(c), tone(c) * 0.8, 0.25 + 0.8 * noise_(p[:, 0] * 0.9 + p[:, 2], p[:, 1] * 0.9 + p[:, 2], 3)),
            lambda p, n, noise_=number: 0.42 * noise_(p[:, 0] * 0.35 + 5, p[:, 1] * 1.3 + p[:, 2] * 0.9, 3) + 0.12 * noise_(p[:, 0] * 2.4, p[:, 1] * 2.4 + p[:, 2] * 2, 2))

        def somewhere(low=0.35):
            a, e = chance.uniform(0, math.tau), chance.uniform(low, 1)
            flat = math.sqrt(1 - e * e)
            way = Vector((flat * math.cos(a) / r, flat * math.sin(a) / deep, e / tall)).normalized()
            return Vector((m.x + r * flat * math.cos(a), m.y + deep * flat * math.sin(a), m.z + tall * e)), way

        if extra == "chips":
            chip = primitive("ball", "chip", plastic("chip", 0x3A1B0E, 0.35, 0.4), smooth=False, detail=1)
            for _ in range(int(0.62 * r * r)):
                spot, way = somewhere(0.1)
                put(chip, spot, (chance.uniform(0.35, 0.8), chance.uniform(0.25, 0.5), 0.3), way, turn=chance.uniform(0, 6))
            stick = plastic("wafer", 0xE8AE5E, 0.5, 0.1)
            for off in (0, 0.0):
                cord([m + Vector((r * 0.25, 1.4, tall * 0.6)), m + Vector((r * 0.62, 4.6, tall + 1.7))], 0.95, stick)
        elif extra == "berries":
            bit = primitive("ball", "bit", plastic("bit", 0xC81E45, 0.25, 0.6, 0.2), detail=2)
            for _ in range(int(0.34 * r * r)):
                spot, way = somewhere(0.1)
                put(bit, spot - way * 0.12, (chance.uniform(0.35, 0.8), chance.uniform(0.3, 0.55), 0.28), way, turn=chance.uniform(0, 6))
            strawberry(0.95)((m.x + 0.4, m.y + 0.6, m.z + tall + 0.2), (0.15, -0.35, 0.9))
        elif extra == "sauce":
            sauce = Clay((m.x - r - 2, m.y - r - 2, 2), (m.x + r + 2, m.y + r + 2, 16), 0.1)
            for j in range(9):
                a, long = math.tau * j / 9 + 0.2, chance.uniform(0.75, 1.45)
                points = []
                for t in np.linspace(0, long, 7):
                    points.append((m.x + (r + 0.12) * math.sin(t) * math.cos(a), m.y + (deep + 0.12) * math.sin(t) * math.sin(a), m.z + (tall + 0.12) * math.cos(t), 1.25 - 0.55 * t / long))
                sauce.cord(points, 0.7)
            sauce.mesh("sauce", plastic("sauce", 0x3B1609, 0.08, 1.0))
            cherry = put(primitive("ball", "cherry", plastic("cherry", 0xC80F24, 0.1, 1.0, 0.2), detail=4), (m.x, m.y + 0.2, m.z + tall + 1.35), 1.5)
            cord([cherry.location + Vector((0, 0, 1.3)), cherry.location + Vector((0.5, 0.5, 2.3)), cherry.location + Vector((1.5, 0.9, 3.0))], 0.16, plastic("stem", 0x4E7A2C, 0.5))
        else:
            colors = [plastic("sprinkle", c, 0.25, 0.5) for c in (0xFFFFFF, 0xFFD93B, 0x35C2E8, 0xFF6FA5, 0x7BD24A)]
            for j in range(int(1.3 * r * r)):
                spot, way = somewhere(0.25)
                along = (Vector((chance.normal(), chance.normal(), chance.normal())).cross(way)).normalized() * 0.5
                cord([spot - along + way * 0.1, spot + along + way * 0.1], 0.23, colors[j % 5])


def pizza(cap, look):
    noise, chance = Noise(95), np.random.default_rng(look["seed"])
    half, front, back = cap.width / 2 - 0.15, -8.8, 8.0
    dough = Clay((-half - 1, -10, -1), (half + 1, 10, 12), fine(cap))
    puck(dough, (-half + 0.2, half - 0.2), (front + 0.2, back - 0.2), (0, 7.4), 3.6, 1.0, 0.8)
    edge = outline(half, front, back, 3.6, 0.7, -1.2)
    for (x, y, *_), (p, q, *_) in zip(edge, edge[1:] + edge[:1]):
        r, s = 1.2 + 0.28 * float(noise(x * 0.45, y * 0.45)), 1.2 + 0.28 * float(noise(p * 0.45, q * 0.45))
        dough.cord([(x, y, 7.4, r), (p, q, 7.4, s)], 0.5)
    bread = baked(noise, 0xF5D6A0, 0xE2A555, 0xA85A22, 10, 0.5)

    def crust(p, n):
        # Dark blisters from the fire.
        x, y, z = p.T
        return mixed(bread(p, n), tone(0x5A2A10), smooth(0.42, 0.7, noise(x * 0.9 + 40, y * 0.9 + z * 0.5, 2)) * smooth(5, 8, z) * 0.8)

    dress(dough.mesh("dough", painted("dough", rough=0.6, coat=0.1)), crust, lambda p, n: 0.12 * noise(p[:, 0] * 1.2, p[:, 1] * 1.2 + p[:, 2], 3))
    cheese = Clay((-half, -9, 5), (half, 9, 12), fine(cap))
    puck(cheese, (-half + 1.6, half - 1.6), (front + 1.6, back - 1.6), (6.5, 8.35), 2.6, 0.3, 0.7)

    def melted(p, n):
        x, y, z = p.T
        wall = np.minimum(half - 1.7 - np.abs(x), 6.7 - np.abs(y + 0.4))
        color = mixed(tone(0xF2C566), tone(0xF3E0A8), 0.5 + 0.9 * noise(x * 0.5, y * 0.5, 3))
        color = mixed(color, tone(0xD8842E), smooth(0.38, 0.65, noise(x * 0.8 + 9, y * 0.8, 2)) * 0.7)
        # The sauce looks out at its edge and here and there between.
        return mixed(color, tone(0xC93213), np.maximum(smooth(0.75, 0.2, wall + 0.8 * noise(x * 0.9, y * 0.9 + 7, 2)), smooth(0.42, 0.62, noise(x * 0.55 + 3, y * 0.55 + 30, 2))) * 0.9)

    dress(cheese.mesh("cheese", painted("cheese", rough=0.28, coat=0.45)), melted, lambda p, n: 0.42 * noise(p[:, 0] * 0.6, p[:, 1] * 0.6, 2))
    r = min(half * 0.36, 2.6)
    # Slices with an edge that curls up.
    profile = [(0.02, -0.3), (r * 0.9, -0.3), (r, 0.1), (r * 0.99, 0.55), (r * 0.9, 0.62), (r * 0.78, 0.35), (r * 0.4, 0.22), (0.02, 0.2)]
    slice_ = lathe(profile, None, 44, "pepperoni")
    slice_.materials.append(painted("pepperoni", rough=0.22, coat=0.6))
    places = np.empty(len(slice_.vertices) * 3, dtype=np.float32)
    slice_.vertices.foreach_get("co", places)
    x, y, z = places.reshape(-1, 3).T
    paint(slice_, mixed(tone(0xC2331C), tone(0x8C1A10), smooth(0.35, 0.62, z)))
    fat = primitive("ball", "fat", plastic("fat", 0xF08A62, 0.25, 0.5), detail=1)
    taken = []
    for x, y in scatter(chance, max(int(cap.width / 4.2), 2), half, 8.0, 2 * r + 0.25, r + 1.75, tries=600):
        taken.append((x, y - 0.4))
        way = Vector((chance.normal(0, 0.08), chance.normal(0, 0.08), 1))
        put(slice_, (x, y - 0.4, 8.5), 1, way)
        for _ in range(9):
            a, f = chance.uniform(0, math.tau), chance.uniform(0.1, 0.72)
            put(fat, (x + f * r * math.cos(a), y - 0.4 + f * r * math.sin(a), 8.72), (0.18, 0.12, 0.05), turn=a)
    leaf = plastic("basil", 0x2F8A2E, 0.35, 0.35, 0.15)
    for x, y in scatter(chance, max(int(cap.width / 8), 1), half, 8.0, 5.5, 3.4, tries=300):
        turn = chance.uniform(0, math.tau)
        rows, verts = 13, []
        for i in range(rows):
            t = i / (rows - 1)
            wide = 1.15 * math.sin(math.pi * t**0.8) ** 0.8 if 0 < t < 1 else 0.02
            for j in range(9):
                s = -1 + 2 * j / 8
                verts.append((3.4 * (t - 0.5), wide * s, 0.42 * abs(s) ** 1.5 + 0.5 * math.sin(math.pi * t) + 0.08 * math.sin(9 * t)))
        mesh = bpy.data.meshes.new("leaf")
        mesh.from_pydata(verts, [], [(i * 9 + j, i * 9 + j + 1, (i + 1) * 9 + j + 1, (i + 1) * 9 + j) for i in range(rows - 1) for j in range(8)])
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        thing = add(mesh, leaf)
        thing.matrix_world = Matrix.Translation((x, y - 0.4, 9.05)) @ Matrix.Rotation(turn, 4, "Z")
        thing.modifiers.new("thick", "SOLIDIFY").thickness = 0.14


def citrus(cap, look):
    """Slices beside each other: lemon, orange, lime and grapefruit."""
    half = cap.width / 2
    count = max(round(cap.width / 16.4), 1)
    room = cap.width / count
    # Peel, juice and the white under the peel, none of them near white: they are lit, and wet.
    kinds = [(0xEDB800, 0xEFC531, 0xEBDCA6), (0xEE7A00, 0xEE8714, 0xECD3A6), (0x5FA528, 0xA0C94A, 0xDDE6B6), (0xEE7F55, 0xDC404D, 0xEDC8B4)]
    for k in range(count):
        peel, juice, pith = kinds[k % 4]
        m, noise = -half + room * (k + 0.5), Noise(100 + k)
        a, front, back = room / 2 - 0.15, -8.9, 8.2
        body = Clay((m - a - 1, -10, -1), (m + a + 1, 10, 13), 0.1)
        puck(body, (m - a, m + a), (front, back), (0, 10.2), 7.6, 3.2, 0.8)
        middle, deep = (front + back) / 2, (back - front) / 2
        parts = 10

        def there(x, y):
            """0 in the middle, 1 at the edge, and the angle."""
            c = min(7.6, a)
            qx, qy = np.abs(x) - a + c, np.abs(y) - deep + c
            edge = -(np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) + np.minimum(np.maximum(qx, qy), 0) - c)
            return edge, np.arctan2(y / deep, x / a), np.hypot(x / a, y / deep)

        def pulp(x, y):
            """How much a place is inside one of its parts."""
            edge, angle, far = there(x, y)
            wall = np.abs((angle / math.tau * parts + 0.25) % 1 - 0.5)
            side = (0.5 - wall) * math.tau / parts * far * min(a, deep)
            return smooth(1.55, 1.95, edge) * smooth(0.12, 0.42, side) * smooth(0.1, 0.17, far)

        def colors(p, n, m=m, noise=noise, peel=peel, juice=juice, pith=pith):
            x, y, z = p[:, 0] - m, p[:, 1] - middle, p[:, 2]
            edge, angle, far = there(x, y)
            skin = mixed(tone(peel), tone(peel) * 0.72, 0.3 + 0.7 * noise(x * 0.5 + z * 0.4, y * 0.5 - z * 0.4, 2))
            # Drops of juice, long, from the middle outward.
            drops = noise(angle * 9 + 40, far * 5, 2)
            flesh = mixed(tone(juice), tone(juice) * 0.78, 0.35 + 0.8 * drops)
            flesh = mixed(flesh, tone(0xFFFFFF), smooth(0.35, 0.8, drops) * 0.14)
            cut = mixed(tone(pith), flesh, pulp(x, y))
            return mixed(skin, cut, smooth(0.5, 0.75, edge) * smooth(0.55, 0.8, n[:, 2]))

        def bumps(p, n, m=m, noise=noise):
            x, y, z = p[:, 0] - m, p[:, 1] - middle, p[:, 2]
            edge, angle, far = there(x, y)
            top = smooth(0.7, 0.9, n[:, 2])
            pores = -0.12 * smooth(0.35, 0.7, noise(x * 2.6 + z * 2, y * 2.6 - z * 2.2, 1)) * (1 - top)
            return pores + top * pulp(x, y) * (0.3 + 0.14 * noise(angle * 9 + 40, far * 5, 2))

        dress(body.mesh("fruit", painted("fruit", rough=0.18, coat=0.6)), colors, bumps)
        drop = primitive("ball", "drop", plastic("drop", 0xFFFFFF, 0.02, 1.0), detail=3)
        drop.materials[0].node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.35
        chance = np.random.default_rng(look["seed"] + k)
        for _ in range(4):
            put(drop, (m + chance.uniform(-0.55, 0.55) * a, middle + chance.uniform(-0.5, 0.6) * deep, 10.5), chance.uniform(0.3, 0.55))
