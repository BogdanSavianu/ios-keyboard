"""Draws the artisan keys, each modeled here from nothing.

    Tools/draw-artisans [name …] [--wide 0.83,1.2] [--high 288] [--samples 160] [--out folder]

Without a folder the pictures go where the keyboard takes them from. Needs Blender 5.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F403


# Coral in clear resin


def coral(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    cap_body(cap, resin(ior=1.22), bevel=1.0, dish=0.25)
    floor = [[(x, y, z) for x, y in cap.ring(z, 0.5)] for z in (0.15, 0.6, 1.2)]
    loft("floor", floor, plastic("floor", look["floor"], 0.6))

    half, deep, middle, _ = cap.section(3.5, 1.0)

    def hill(x, y):
        """A mound that fills the key, with bumps."""
        a, b = np.abs(x) / half, np.abs(y - middle) / deep
        r = (a**3 + b**3) ** (1 / 3)
        return 1.0 + 4.7 * np.clip(1 - r**2.6, 0, None) ** 0.6 + 0.55 * noise(np.asarray(x) * 0.45, np.asarray(y) * 0.45, 2)

    def standing(x, y):
        e = 0.15
        n = np.array([hill(x - e, y) - hill(x + e, y), hill(x, y - e) - hill(x, y + e), 2 * e])
        return n / np.linalg.norm(n)

    grid = np.linspace(-1, 1, 160)
    xs, ys = grid * half * 1.02, middle + grid * deep * 1.02
    x, y = np.meshgrid(xs, ys)
    z = hill(x, y)
    ground, keep = surface("ground", xs, ys, z, cap.distance(x, y, 3.5, 0.9) > 0, painted("ground", rough=0.6))
    mix = smooth(-0.35, 0.35, noise(x * 0.35 + 9, y * 0.35, 3))[keep][:, None]
    paint(ground.data, np.array(rgb(look["ground"][0])[:3]) * (1 - mix) + np.array(rgb(look["ground"][1])[:3]) * mix)

    beads = [primitive("ball", "bead", plastic("bead", c, 0.4, 0.3, 0.15), detail=2) for c in look["beads"]]
    count = int(2300 * cap.width / 15)
    for _ in range(count):
        x, y = chance.uniform(-half, half), middle + chance.uniform(-deep, deep)
        if cap.distance(np.float64(x), np.float64(y), 3.5, 1.2) < 0:
            continue
        size = chance.uniform(0.2, 0.42)
        # Neighbors are mostly alike.
        place = (float(noise(x * 0.32 + 40, y * 0.32, 2)) + 0.6) / 1.2 * len(beads) + chance.normal(0, 0.55)
        n = standing(x, y)
        lift = chance.uniform(0, 0.35)
        at = Vector((x, y, float(hill(x, y)))) + Vector(n) * lift
        put(beads[int(np.clip(place, 0, len(beads) - 1))], at, (size, size, size * chance.uniform(0.85, 1.15)), n)

    cups = []
    for rim, heart in look["cups"]:
        cups.append(
            (primitive("ring", "rim", plastic("rim", rim, 0.35, 0.4, 0.2), major=0.74, minor=0.3, squash=1.25),
             primitive("ball", "heart", plastic("heart", heart, 0.45, 0.2, 0.2, glow=0.25))))
    standing_at = []
    wanted = int(23 * cap.width / 15)
    tries = 0
    while len(standing_at) < wanted and tries < 6000:
        tries += 1
        x, y = chance.uniform(-half, half), middle + chance.uniform(-deep, deep)
        if cap.distance(np.float64(x), np.float64(y), 3.5, 1.7) < 0 or any((x - a) ** 2 + (y - b) ** 2 < 2.35**2 for a, b in standing_at):
            continue
        standing_at.append((x, y))
        n = Vector(standing(x, y)) + Vector((chance.normal(0, 0.16), chance.normal(0, 0.16), 0))
        n.normalize()
        size = chance.uniform(0.72, 1.15)
        rim, heart = cups[chance.integers(len(cups))]
        at = Vector((x, y, float(hill(x, y)))) + n * 0.72
        stretch = chance.uniform(0.82, 1.2)
        put(rim, at, (size * stretch, size, size), n, chance.uniform(0, 6))
        put(heart, at - n * 0.02, (size * 0.62 * stretch, size * 0.62, size * 0.24), n)
    # Something that glitters in the water.
    for color in (0x7A5CFF, 0x4BC8FF, 0xFFE9B0):
        spark = primitive("ball", "spark", plastic("spark", color, 0.2, glow=5), detail=1)
        for _ in range(int(14 * cap.width / 15)):
            x, y = chance.uniform(-half, half), middle + chance.uniform(-deep, deep)
            if cap.distance(np.float64(x), np.float64(y), 5, 1.4) > 0:
                put(spark, (x, y, min(float(hill(x, y)) + chance.uniform(0.3, 1.6), 7)), chance.uniform(0.045, 0.09))


# Stacked wood, moss and a river


def river(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    cap_body(cap, resin(ior=1.1), bevel=1.0, dish=0.25)
    layer, water = 0.82, 2.35
    scale = cap.width / 15

    def bank(x, y):
        """How far a point is from the water, which comes in at the front, bends around an island and leaves at the back."""
        y = np.asarray(y, dtype=float)
        bed = scale * (look["bend"][0] * np.sin(y * 0.21 + look["bend"][1]) + look["bend"][2] * y / 9)
        wide = 0.9 + 3.6 * smooth(3.0, -8.5, y)
        d = np.abs(x - bed) - wide * (0.75 + 0.25 * scale)
        island = 3.4 * (1.45 - np.sqrt(((x - look["island"][0] * scale) / 1.2) ** 2 + ((y - look["island"][1]) / 1.7) ** 2))
        return np.maximum(d, island) + 0.5 * noise(x * 0.42, y * 0.42, 3)

    def land(x, y):
        d = bank(x, y)
        h = 0.5 + 6.1 * smooth(-0.9, 6.0, d) + 1.1 * np.clip(d, 0, 1) * (0.5 + noise(x * 0.23 + 30, y * 0.23, 2))
        # Boards on each other: flat, with steep edges.
        step = h / layer
        whole = np.floor(step)
        return np.clip((whole + smooth(0.86, 1.0, step - whole)) * layer, 0.5, 6.6)

    n = 420
    ys = np.linspace(-DEPTH / 2, DEPTH / 2, n)
    xs = np.linspace(-cap.width / 2, cap.width / 2, int(n * cap.width / DEPTH))
    x, y = np.meshgrid(xs, ys)
    z = land(x, y)
    # The wood ends where the cap does at that height.
    edge = np.stack([cap.distance(x, y, h, 0.32) for h in np.arange(0, 7.4, layer)], axis=2)
    level = np.arange(0, 7.4, layer)
    allowed = np.where(edge > 0, level[None, None, :], 0).max(axis=2)
    z = np.minimum(z, allowed)
    ground, keep = surface("wood", xs, ys, z, edge[:, :, 0] > 0, painted("wood", rough=0.62))
    grain = 0.5 + 0.5 * np.sin(x * 5.5 + 2.2 * noise(x * 0.5, y * 0.12, 2) * 6)
    low = np.array(rgb(0xD9B98C)[:3])
    high = np.array(rgb(0xF3E3C6)[:3])
    burnt = np.array(rgb(0x7A5230)[:3])
    colors = low + (high - low) * (0.35 + 0.65 * grain[..., None])
    gy, gx = np.gradient(z, ys, xs)
    steep = smooth(1.0, 4.0, np.hypot(gx, gy))
    # Each board is lighter in the middle of its side, with a dark line where the next one lies.
    part = z / layer - np.floor(z / layer)
    line = np.maximum(smooth(0.25, 0.0, part), smooth(0.8, 1.0, part))
    side = low * (1 - 0.6 * line[..., None]) + burnt * 0.6 * line[..., None]
    colors = colors * (1 - steep[..., None]) + side * steep[..., None]
    paint(ground.data, colors[keep])

    # The water, with milk in it.
    pool = [[(px, py, h) for px, py in cap.ring(h, 0.36)] for h in np.linspace(0.05, water, 6)]
    loft("deep", pool, plastic("deep", look["water"][0], 0.12, 0.6, glow=0.35))
    x2, y2 = np.meshgrid(np.linspace(-cap.width / 2, cap.width / 2, int(380 * cap.width / DEPTH)), np.linspace(-DEPTH / 2, DEPTH / 2, 380))
    turn = 2.6 * noise(x2 * 0.2 + 3, y2 * 0.2, 2)
    threads = np.zeros_like(x2)
    for k in range(3):
        value = noise(x2 * 0.26 + turn + 11 * k, y2 * 0.3 - turn + 7 * k, 3)
        threads = np.maximum(threads, (1 - smooth(0.0, 0.075 + 0.03 * k, np.abs(value))) * (0.9 - 0.2 * k))
    cloud = smooth(0.0, 0.55, noise(x2 * 0.22 + turn * 0.6 + 50, y2 * 0.22 + turn * 0.4, 3)) * 0.4
    white = np.clip(threads * 0.75 + cloud, 0, 1)
    shore = smooth(1.4, 0.0, -bank(x2, y2)) * 0.35
    base = np.array(rgb(look["water"][0])[:3]) * (1 - shore[..., None]) + np.array(rgb(look["water"][1])[:3]) * shore[..., None]
    sheet, kept = surface("water", x2[0], y2[:, 0], np.full(x2.shape, water + 0.02), cap.distance(x2, y2, water, 0.4) > 0, painted("water", rough=0.1, coat=0.6, glow=0.3))
    paint(sheet.data, (base * (1 - white[..., None]) + np.array([0.86, 0.95, 0.95]) * white[..., None])[kept])

    # Moss, on the edges near the water and wherever it liked it.
    greens = [primitive("ball", "moss", plastic("moss", c, 0.8, soft=0.1), detail=1) for c in (0x5C8A12, 0x86B81A, 0xB2D42A, 0x3F6E12, 0xDCE33E)]
    for _ in range(int(26000 * scale)):
        mx, my = chance.uniform(-cap.width / 2, cap.width / 2), chance.uniform(-DEPTH / 2, DEPTH / 2)
        d = float(bank(np.float64(mx), np.float64(my)))
        if d < 0.02 or d > 3.2:
            continue
        likes = float(noise(mx * 0.38 + 70, my * 0.38, 2)) + 0.36 - 0.15 * d
        if likes < 0:
            continue
        h = float(land(np.float64(mx), np.float64(my)))
        if h > 6.3 or cap.distance(np.float64(mx), np.float64(my), h + 0.6, 0.75) < 0:
            continue
        bump = min(likes * 1.6, 0.75)
        shade = int(np.clip((float(noise(mx * 0.9, my * 0.9 + 20, 2)) + 0.5) * len(greens) + chance.normal(0, 0.8), 0, len(greens) - 1))
        put(greens[shade], (mx, my, h + chance.uniform(0, bump)), chance.uniform(0.06, 0.15))


# Mountains at dusk in a cut stone


def dusk(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    gem(cap, chance)
    half, deep, middle, _ = cap.section(1.2, 0.35)

    def sky(x, y):
        """Fire on the left horizon, magenta on the right, violet above, and the first of the night at the top."""
        u, v = x / half, (y - middle) / deep
        stops = [(-0.8, 0xFF7A2C), (-0.35, 0xF2468C), (0.0, 0xA23FCB), (0.4, 0x37458F), (0.9, 0x0A5A6E)]
        v = v + 0.16 * noise(x * 0.2, y * 0.2, 2)
        color = np.zeros(x.shape + (3,))
        for (a, ca), (b, cb) in zip(stops, stops[1:]):
            here = (v >= a) & (v < b)
            t = ((v - a) / (b - a))[..., None]
            color = np.where(here[..., None], np.array(rgb(ca)[:3]) * (1 - t) + np.array(rgb(cb)[:3]) * t, color)
        color = np.where((v < stops[0][0])[..., None], np.array(rgb(stops[0][1])[:3]), color)
        color = np.where((v >= stops[-1][0])[..., None], np.array(rgb(stops[-1][1])[:3]), color)
        sun = np.exp(-(((u + 0.62) / 0.42) ** 2 + ((v + 0.26) / 0.4) ** 2))[..., None]
        color = color * (1 - 0.85 * sun) + np.array(rgb(0xFFC168)[:3]) * 1.5 * sun
        dawn = np.exp(-(((u - 0.55) / 0.5) ** 2 + ((v + 0.22) / 0.18) ** 2))[..., None]
        color = color * (1 - 0.7 * dawn) + np.array(rgb(0xFF4FD0)[:3]) * 1.15 * dawn
        # A little smoke, thicker in some places.
        curl = 1.6 * noise(x * 0.16, y * 0.16, 2)
        mist = np.clip(1 - np.abs(noise(x * 0.2 + curl, y * 0.34 + 9 - curl, 4)) / 0.2, 0, 1) ** 1.6
        mist = mist * smooth(0.05, 0.5, noise(x * 0.17 + 21, y * 0.2 + 4, 2))
        mist = (mist * smooth(-0.35, 0.1, v) * smooth(0.95, 0.35, v) * 0.5)[..., None]
        color = color * (1 - mist) + np.array([0.75, 0.8, 0.95]) * mist
        stars = (chance.random(x.shape) > 0.9996) & (v > 0.3)
        color = np.where(stars[..., None], 2.0, color)
        # Below the mountains there is only earth.
        earth = smooth(-0.62, -0.8, (y - middle) / deep)[..., None]
        return color * (1 - earth) + np.array(rgb(0x120810)[:3]) * earth

    xs = np.linspace(-half, half, int(420 * half / deep))
    ys = np.linspace(middle - deep, middle + deep, 420)
    x, y = np.meshgrid(xs, ys)
    sheet, kept = surface("sky", xs, ys, np.full(x.shape, 1.2), cap.distance(x, y, 1.2, 0.3) > 0, painted("sky", rough=0.5, glow=0.8))
    paint(sheet.data, sky(x, y)[kept])
    base = [[(px, py, h) for px, py in cap.ring(h, 0.3)] for h in (0.02, 0.6, 1.15)]
    loft("base", base, plastic("base", 0x160B14, 0.7, shine=0.1))

    # Ridges, split like old wood, each nearer one darker and lower.
    ridges = [(-0.12, 1.75, 0x5A2458, 1.5, 0.9), (-0.4, 2.35, 0x2A0F2A, 2.0, 1.0), (-0.66, 3.1, 0x0B0409, 1.5, 1.0)]
    for number, (line, height, color, tall, rough) in enumerate(ridges):
        w, d, m, _ = cap.section(height, 0.55)
        count = int(150 * cap.width / 15)
        at = np.linspace(-w, w, count)
        shape = noise(at * 0.2 + 31 * number, np.full(count, 3.0 * number), 2)
        teeth = np.repeat(chance.uniform(-1, 1, count // 3 + 1), 3)[:count] * 0.5 + chance.uniform(-1, 1, count) * 0.22
        peak = tall * np.exp(-(((at / w) - look["peaks"][number]) / 0.2) ** 2) * 1.5
        top = m + d * line + tall * shape + rough * teeth * (0.4 + 0.6 * np.abs(shape) + 0.3 * peak / tall) + peak
        top = np.minimum(top, m + d * 0.55)
        # Down to the outline of the stone.
        low = []
        for px in at:
            ys2 = np.linspace(m - d, m, 60)
            inside = cap.distance(np.full(60, px), ys2, height, 0.5) > 0
            low.append(ys2[inside][0] if inside.any() else m)
        low = np.array(low)
        good = top > low + 0.05
        verts, faces = [], []
        for px, a, b in zip(at[good], low[good], top[good]):
            verts += [(px, a, height - 0.9), (px, b, height - 0.9), (px, b, height), (px, a, height + 0.5)]
        for k in range(int(good.sum()) - 1):
            i, j = 4 * k, 4 * (k + 1)
            faces += [(i + 3, j + 3, j + 2, i + 2), (i + 2, j + 2, j + 1, i + 1)]
        mesh = bpy.data.meshes.new("ridge")
        mesh.from_pydata(verts, [], faces)
        add(mesh, plastic("ridge", color, 0.9, shine=0.05))


def gem(cap, chance):
    """The foot of a key, and above it a stone with a few large faces, none like another. One of them catches the light."""
    import bmesh

    form = bmesh.new()
    for z, inset in ((0.0, 0.0), (1.4, 0.05)):
        for px, py in cap.ring(z, inset, corner=3, side=1):
            form.verts.new((px, py, z))

    def corner(u, v, z):
        w, d, m, _ = cap.section(z, 0.0)
        form.verts.new((w * u, m + d * v, z))

    waist = [(1.0, 0.5, 4.4), (0.62, 1.0, 5.2), (-0.35, 1.0, 4.6), (-1.0, 0.62, 5.0), (-1.0, -0.4, 4.2), (-0.55, -1.0, 4.9), (0.35, -1.0, 4.3), (1.0, -0.55, 5.0)]
    crown = [(0.72, 0.62, 7.6), (0.12, 0.78, 9.0), (-0.6, 0.5, 8.0), (-0.72, -0.28, 7.5), (-0.1, -0.66, 7.7), (0.62, -0.4, 8.1), (0.05, 0.2, 9.3)]
    for u, v, z in waist + crown:
        corner(u + chance.uniform(-0.04, 0.04), v + chance.uniform(-0.04, 0.04), z)
    made = bmesh.ops.convex_hull(form, input=form.verts)
    bmesh.ops.delete(form, geom=[g for g in made["geom_interior"] if isinstance(g, bmesh.types.BMVert)], context="VERTS")
    bmesh.ops.dissolve_limit(form, angle_limit=math.radians(3), verts=form.verts, edges=form.edges)
    form.normal_update()
    # Each face lets through a little more or less, as the faces of a real one do.
    faces = [resin("face", c, 1.36) for c in (0xFFFFFF, 0xDDE4F4, 0xF6D9E6, 0xC4CCE8, 0xFFF0E0)] + [resin("bright", ior=1.36, milk=0.62)]
    up = [f for f in form.faces if f.normal.z > 0.35]
    for number, face in enumerate(sorted(up, key=lambda f: math.atan2(f.calc_center_median().y, f.calc_center_median().x))):
        face.material_index = number * 2 % 5
    right = [f for f in up if f.normal.z > 0.5 and f.calc_center_median().x > cap.width * 0.12 and f.calc_center_median().y > DEPTH * 0.14]
    if right:
        max(right, key=lambda f: f.calc_area()).material_index = 5
    bmesh.ops.bevel(form, geom=list(form.edges), offset=0.09, segments=2, affect="EDGES", profile=0.6, material=-1)
    mesh = bpy.data.meshes.new("gem")
    form.to_mesh(mesh)
    form.free()
    for material in faces:
        mesh.materials.append(material)
    return add(mesh)


# An axolotl that is a key


def axolotl(cap, look):
    skin = plastic("skin", look["skin"], 0.38, 0.25, 0.25)
    cap_body(cap, skin, bevel=1.5, dish=0.1)
    scale = min(cap.width / 15, 1.25)
    w, d, m, _ = cap.section(HEIGHT, 0)
    top = HEIGHT - 0.12
    eye = primitive("ball", "eye", plastic("eye", 0x140A10, 0.06, 1.0))
    shine = primitive("ball", "shine", plastic("shine", 0xFFFFFF, 0.2, glow=1.2))
    blush = primitive("ball", "blush", plastic("blush", look["blush"], 0.5, 0.1, 0.2))
    frill = primitive("ball", "frill", plastic("frill", look["frill"], 0.4, 0.2, 0.25))
    paw = primitive("ball", "paw", plastic("paw", look["paw"], 0.4, 0.2, 0.25))
    face = m - 1.0
    for side in (-1, 1):
        put(eye, (side * 2.95 * scale, face + 0.8, top), (0.92, 1.1, 0.6))
        put(shine, (side * 2.95 * scale - 0.26, face + 1.2, top + 0.52), (0.25, 0.3, 0.12))
        put(blush, (side * 3.75 * scale, face - 0.95, top - 0.02), (0.78, 0.44, 0.16))
        # Three feathery gills on each side, the middle one the longest.
        for k, (turn, long) in enumerate([(50, 3.7), (14, 4.1), (-20, 3.5)]):
            a = math.radians(turn)
            root = Vector((side * min(w - 1.35, 6.1), m + 3.3 - 2.7 * k, HEIGHT - (0.7 if w < 7.4 else 0.1)))
            # Over the edge of a narrow key, and flat on a wide one.
            way = Vector((side * math.cos(a), math.sin(a), -0.5 if w < 7.4 else 0.06)).normalized()
            across = Vector((-way.y, way.x, 0)).normalized()
            for i in range(9):
                t = i / 8
                at = root + way * long * t + Vector((0, 0, 0.5 * math.sin(math.pi * t)))
                size = 0.72 * (1 - 0.5 * t)
                put(paw, at, (size, size, size))
                if i == 0:
                    continue
                for edge in (-1, 1):
                    leaf = at + across * edge * (1.05 * (1 - 0.45 * t)) + way * 0.25
                    put(frill, leaf, (0.31, 0.31, 1.1 * (1 - 0.35 * t)), (across * edge + way * 0.55).normalized())
            put(frill, root + way * (long + 0.25), 0.3)
    # A wide smile.
    curve = bpy.data.curves.new("smile", "CURVE")
    (curve.dimensions, curve.bevel_depth, curve.bevel_resolution) = ("3D", 0.13, 4)
    line = curve.splines.new("BEZIER")
    line.bezier_points.add(2)
    wide = 1.25 * scale
    for point, at in zip(line.bezier_points, [(-wide, face + 0.15, top + 0.05), (0, face - 0.42, top + 0.03), (wide, face + 0.15, top + 0.05)]):
        point.co = at
        point.handle_left_type = point.handle_right_type = "AUTO"
    thing = bpy.data.objects.new("smile", curve)
    curve.materials.append(plastic("mouth", look["mouth"], 0.4))
    bpy.context.collection.objects.link(thing)
    # Small hands on the front, with three fingers each.
    for side in (-1, 1):
        x = side * 2.6 * scale
        base = cap.section(5.2)
        y = base[2] - base[1]
        put(paw, (x, y - 0.05, 5.6), (1.25, 0.8, 1.5))
        for k in (-1, 0, 1):
            put(paw, (x + 0.8 * k, y - 0.62, 4.45 - 0.2 * (k == 0)), (0.46, 0.46, 0.56))
    # The fin along its back.
    for k in range(12):
        t = k / 11
        put(frill, (0, m + d - 0.4 - 2.6 * t, HEIGHT - 0.7 + 0.8 * t), (0.3, 0.5, 0.75 * math.sin(math.pi * (0.15 + 0.8 * t))))


# A guardian lion, carved


def guardian(cap, look):
    n = 640
    ys = np.linspace(-DEPTH / 2, DEPTH / 2, n)
    xs = np.linspace(-cap.width / 2, cap.width / 2, int(n * cap.width / DEPTH))
    x, y = np.meshgrid(xs, ys)
    noise = Noise(look["seed"])
    inside = cap.distance(x, y, 0, 0.0)
    # A pillow with steep sides.
    body = 6.4 * smooth(-0.6, 3.4, inside) ** 0.75
    scale = min(cap.width / 15, 1.2)
    fx, fy = x / scale, y + 0.2  # the face, wherever the key ends

    def ball(cx, cy, rx, ry, high, turn=0.0, power=0.5):
        c, s = math.cos(math.radians(turn)), math.sin(math.radians(turn))
        u, v = ((fx - cx) * c + (fy - cy) * s) / rx, (-(fx - cx) * s + (fy - cy) * c) / ry
        return high * np.clip(1 - u * u - v * v, 0, None) ** power

    def both(cx, cy, rx, ry, high, turn=0.0, power=0.5):
        return np.maximum(ball(cx, cy, rx, ry, high, turn, power), ball(-cx, cy, rx, ry, high, -turn, power))

    def stroke(points, wide, high, power=0.5):
        """A cord along a line."""
        best = np.full(x.shape, 1e9)
        thick = np.ones(x.shape)
        for (ax, ay, aw), (bx, by, bw) in zip(points, points[1:]):
            px, py = bx - ax, by - ay
            t = np.clip(((fx - ax) * px + (fy - ay) * py) / (px * px + py * py), 0, 1)
            d = np.hypot(fx - ax - t * px, fy - ay - t * py) / (wide * (aw + (bw - aw) * t))
            closer = d < best
            best = np.where(closer, d, best)
            thick = np.where(closer, aw + (bw - aw) * t, thick)
        return high * thick * np.clip(1 - best**2, 0, None) ** power

    def mirrored(points, wide, high, power=0.5):
        return np.maximum(stroke(points, wide, high, power), stroke([(-a, b, c) for a, b, c in points], wide, high, power))

    def curl(cx, cy, size, turns, start, way, wide, high):
        points = []
        for k in range(int(26 * turns)):
            t = k / (26 * turns)
            a = math.radians(start) + way * 2 * math.pi * turns * t
            r = size * (1 - 0.86 * t)
            points.append((cx + r * math.cos(a), cy + r * math.sin(a), 1 - 0.35 * t))
        return mirrored(points, wide, high)

    # The mane: rows of locks that point away from the face, the outer ones under the inner ones.
    mane = np.zeros(x.shape)
    r, a = np.hypot(fx, (fy + 0.3) * 0.94), np.arctan2(fy + 0.3, fx)
    rows = [9.9 + 1.3 * k for k in range(max(0, math.ceil((cap.width / 2 / scale - 8.5) / 1.3)), -1, -1)] + [8.6, 7.4]
    for row, radius in enumerate(rows):
        long = 2.5
        count = 2 * round(1.73 * radius)
        step = 2 * math.pi / count
        b = a + (row % 2) * step / 2 + 0.05 * np.sin(5 * a)
        off = (b + math.pi) % step - step / 2
        along = np.clip((r - (radius - long)) / long, 0, 1.0)
        half = step * radius * 0.5 * np.sqrt(np.clip(1 - along**2.2, 0, 1))
        across = np.abs(off * r) / np.maximum(half, 1e-3)
        lock = np.where((along > 0) & (along < 1) & (across < 1), (1 - across**2) ** 0.6 * (0.75 + 0.45 * np.sin(math.pi * along)), 0)
        crease = 0.2 * np.clip(1 - np.abs(off * r) / 0.09, 0, 1) * (lock > 0)
        above = 0.32 * max(0, row - len(rows) + 3) + 0.06 * row
        mane = np.maximum(mane, np.where(lock > 0, lock - crease + above, 0))
    form = body + 0.95 * mane

    head = 2.1 * np.clip(1 - (np.abs(fx) / 6.6) ** 3.2 - (np.abs(fy + 0.1) / 7.3) ** 3.2, 0, None) ** 0.45
    form = np.maximum(form, body * 0.98 + head)

    parts = np.zeros(x.shape)

    def lay(value):
        nonlocal parts
        parts = np.maximum(parts, value)

    lay(ball(0, 4.55, 1.25, 1.15, 1.5))  # a jewel on the forehead
    lay(mirrored([(1.0, 2.55, 0.8), (2.6, 3.55, 1.1), (4.3, 3.7, 1.0), (5.5, 2.9, 0.6)], 0.8, 1.55))  # brows
    lay(curl(3.55, 5.1, 1.15, 1.35, 250, -1, 0.34, 1.05))
    lay(curl(5.35, 4.65, 0.85, 1.2, 230, -1, 0.28, 0.95))
    lay(both(2.75, 1.65, 1.45, 1.02, 0.95, 12))  # eyes
    lay(both(2.75, 1.65, 0.62, 0.62, 1.32))
    lay(ball(0, 1.6, 0.85, 1.9, 0.95))  # the bridge of the nose, and the nose
    lay(ball(0, 0.1, 1.55, 0.95, 1.95))
    lay(both(1.25, -0.1, 0.8, 0.72, 1.6))
    lay(both(2.35, -1.05, 2.15, 1.25, 1.5, -14))  # cheeks
    lay(both(4.75, 0.35, 1.1, 1.5, 1.0, 20))
    lay(mirrored([(0.25, -0.95, 0.7), (1.9, -2.0, 0.9), (4.1, -1.75, 1.0), (5.35, -0.5, 0.5)], 0.42, 1.55))  # upper lip
    lay(mirrored([(0.0, -5.55, 1.0), (2.3, -5.25, 1.0), (4.1, -4.1, 0.9), (5.3, -1.9, 0.6)], 0.72, 1.45))  # jaw
    # The mouth, wide open, with teeth.
    lips = np.clip(1 - (np.abs(fx) / 4.9) ** 2.6 - ((fy + 3.35 - 0.05 * fx**2) / 1.75) ** 2, 0, None)
    hole = smooth(0.0, 0.25, lips)
    teeth = np.zeros(x.shape)
    for k in range(-3, 4):
        cx = k * 1.02
        bend = 0.05 * cx * cx
        teeth = np.maximum(teeth, 1.15 * np.clip(1 - (np.abs(fx - cx) / 0.5) ** 4 - (np.abs(fy + 2.45 - bend) / 0.62) ** 4, 0, None) ** 0.4)
        teeth = np.maximum(teeth, 1.05 * np.clip(1 - (np.abs(fx - cx) / 0.48) ** 4 - (np.abs(fy + 4.5 - bend * 0.9) / 0.55) ** 4, 0, None) ** 0.4)
    tongue = ball(0, -3.6, 1.9, 0.72, 0.55)
    form = form + parts
    form = form * (1 - hole) + hole * (body * 0.98 + 0.55 + np.maximum(teeth, tongue))
    fang = np.maximum(
        mirrored([(3.75, -1.75, 1.15), (3.85, -3.2, 0.75), (3.6, -4.1, 0.12)], 0.62, 1.9),
        mirrored([(2.95, -5.0, 0.95), (3.05, -3.95, 0.6), (3.0, -3.3, 0.1)], 0.5, 1.5))
    form = np.maximum(form, np.where(fang > 0.02, body * 0.98 + 1.0 + fang, 0))
    # Carved lines: around the eyes, over the nose, and the nostrils.
    cut = np.zeros(x.shape)
    for ring in (0.92, 0.62):
        d = np.hypot((np.abs(fx) - 2.75) / 1.25, (fy - 1.65) / 0.95)
        cut = np.maximum(cut, 0.2 * np.clip(1 - np.abs(d - ring) / 0.07, 0, 1))
    pupil = np.hypot(np.abs(fx) - 2.7, fy - 1.6)
    cut = np.maximum(cut, 0.55 * smooth(0.36, 0.2, pupil))
    cut = np.maximum(cut, 0.8 * smooth(0.36, 0.14, np.hypot((np.abs(fx) - 0.72) / 1.25, fy + 0.25)))
    for k in range(3):
        cut = np.maximum(cut, 0.16 * np.clip(1 - np.abs(fy - 1.7 - 0.55 * k - 0.12 * fx * fx) / 0.09, 0, 1) * (np.abs(fx) < 0.95 - 0.12 * k))
    dots = ((np.floor(fx * 2.1) + np.floor(fy * 2.1)) % 2 == 0) * smooth(0.2, 0.05, np.hypot(fx * 2.1 % 1 - 0.5, fy * 2.1 % 1 - 0.5))
    cut = np.maximum(cut, 0.16 * dots * (ball(2.35, -1.0, 2.0, 1.1, 1, -14) + ball(-2.35, -1.0, 2.0, 1.1, 1, 14) > 0.5))
    form = form - cut
    # Ears stand in the corners.
    ear = mirrored([(4.9, 5.3, 1.25), (5.9, 6.7, 0.8), (6.3, 7.6, 0.15)], 1.0, 1.9)
    inner = mirrored([(5.1, 5.6, 0.9), (5.85, 6.6, 0.4)], 0.5, 1.0)
    form = np.maximum(form, np.where(ear > 0.02, body + 0.9 + ear - 1.1 * inner, 0))
    form = np.clip(form + 0.03 * noise(x * 2.5, y * 2.5, 2), 0, None) * smooth(-0.02, 0.35, inside)

    # Paint: blue runs into red, and white was rubbed over whatever stands out.
    def blur(value, size):
        kernel = np.exp(-np.linspace(-2, 2, 2 * size + 1) ** 2)
        kernel /= kernel.sum()
        value = np.apply_along_axis(lambda line: np.convolve(np.pad(line, size, "edge"), kernel, "valid"), 0, value)
        return np.apply_along_axis(lambda line: np.convolve(np.pad(line, size, "edge"), kernel, "valid"), 1, value)

    out = form - blur(form, 30)
    fine = form - blur(form, 5)
    white = np.clip(0.95 * smooth(0.05, 0.75, out) + 0.95 * smooth(0.0, 0.08, fine) * smooth(-0.5, 0.15, out), 0, 1)
    # More of it on the face, less toward the edges of the key.
    face = smooth(8.6, 4.6, np.hypot(fx, fy * 0.92))
    white = np.clip(white * (0.55 + 0.5 * face) + 0.3 * face * smooth(-0.35, 0.25, out), 0, 1)
    white = np.maximum(white, smooth(0.02, 0.5, np.maximum(fang, teeth * hole)))
    across = smooth(-0.55, 0.6, (x + 0.35 * y) / (cap.width / 2) + 0.25 * noise(x * 0.2, y * 0.2, 2))[..., None]
    dark = np.array(rgb(look["colors"][0])[:3]) * (1 - across) + np.array(rgb(look["colors"][1])[:3]) * across
    dark = dark * (0.35 + 0.65 * smooth(-0.9, 0.0, out))[..., None]
    pale = np.array(rgb(look["white"])[:3])
    colors = dark * (1 - white[..., None]) + pale * white[..., None]
    skin, kept = surface("lion", xs, ys, form, inside > 0.0, painted("lion", rough=0.42, coat=0.25))
    paint(skin.data, colors[kept])
    foot = [[(px, py, h) for px, py in cap.ring(h, 0.02 + h * 0.2)] for h in (0, 0.4)]
    loft("foot", foot, plastic("foot", look["colors"][0], 0.5))


LOOKS = {
    "coral": (coral, dict(
        seed=4, floor=0x6A34B8, ground=(0xB0246E, 0x5A2E9E), beads=[0xE3175F, 0xF23A2A, 0xE033A8, 0x9130D6, 0xFF6F8F],
        cups=[(0xF7F3EE, 0xF58AB5), (0xF48BBE, 0xFFFFFF), (0x9AD3EA, 0xF4FBFF), (0xE9468F, 0xFBD9E6)])),
    "coral-fire": (coral, dict(
        seed=9, floor=0xB01818, ground=(0xA31414, 0xC2410C), beads=[0xD81E1E, 0xF4511E, 0xFF8A1F, 0xB3122B, 0xFFB03A],
        cups=[(0xFFF1E0, 0xFF7A3C), (0xFFB45A, 0xFFF6E6), (0xF6E7D8, 0xD6243A), (0xFF6A3D, 0xFFE3B8)])),
    "coral-sunset": (coral, dict(
        seed=17, floor=0xC2267E, ground=(0xD9480F, 0xB01A72), beads=[0xFF7A1A, 0xF9512E, 0xFF9E3D, 0xE0218A, 0xC4159C],
        cups=[(0xFFF3EA, 0xE0218A), (0xFF9BCB, 0xFFFFFF), (0xFFD9A8, 0xFF6A2B), (0xE93A9A, 0xFFE1F0)])),
    "river": (river, dict(seed=11, water=(0x0B9C98, 0x4FD6C4), bend=(2.0, 0.5, 0.6), island=(1.9, -3.4))),
    "river-violet": (river, dict(seed=23, water=(0x5B2BB0, 0xA77BEA), bend=(-1.8, 0.9, -0.8), island=(-2.0, -3.0))),
    "river-blue": (river, dict(seed=31, water=(0x0B4FA8, 0x4E9CE8), bend=(2.2, 2.2, 0.2), island=(1.2, -4.0))),
    "dusk": (dusk, dict(seed=7, peaks=(-0.5, -0.05, 0.62))),
    "axolotl": (axolotl, dict(skin=0xF6A5BB, blush=0xEE6A9C, frill=0xD9437F, paw=0xF9BECD, mouth=0x9C2F55)),
    "guardian": (guardian, dict(seed=3, colors=(0x1226A8, 0xE00A40), white=0xF4F1F4)),
}


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    kept = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Packages/KeyboardViews/Sources/KeyboardViews/Artisans")
    # A letter, the wider keys of the open phone, and return.
    options = {"--wide": "0.83,1.2,1.9", "--high": "288", "--samples": "160", "--out": kept}
    names = []
    while words:
        word = words.pop(0)
        if word in options:
            options[word] = words.pop(0)
        else:
            names.append(word)
    for name in names or LOOKS:
        make, look = LOOKS[name]
        for wide in options["--wide"].split(","):
            begin()
            cap = Cap(float(wide) * DEPTH * math.cos(TILT))
            make(cap, look)
            room(cap.width)
            render(os.path.join(os.path.abspath(options["--out"]), f"{name}-{wide}.png"), cap.width, int(options["--high"]), int(options["--samples"]))


main()
