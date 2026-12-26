"""What all artisan keys share: the shape of a cap, clay to model in, materials, light and the camera. Millimeters, as real keys are measured."""
import math
import os

import bmesh
import bpy
import numpy as np
from mathutils import Matrix, Vector

DEPTH = 18.0  # front to back, at the foot
HEIGHT = 10.0  # a little more than the 8 to 9 of the keys beside it, as with real ones
SIDE, FRONT, BACK = 2.1, 2.2, 2.4  # how much narrower the top is
RADIUS = 2.3
TILT = math.radians(23)  # seen from the front, so that a key shows its side
SEEN = DEPTH * math.cos(TILT)  # how high the foot is in the picture
# How far a picture goes on around the foot, as shares of the foot's height. The same as in Artisan.swift.
ABOVE, BESIDE, BELOW = 0.2, 0.12, 0.2


class Cap:
    """The outline of a key at any height. `width` is the foot's."""

    def __init__(self, width):
        self.width = width

    def section(self, z, inset=0.0):
        """Half width, half depth, the middle's y and the corner radius at a height."""
        t = min(max(z / HEIGHT, 0), 1.2)
        # Steep at the foot, leaning in more toward the top.
        t = 0.55 * t + 0.45 * t * t
        half = self.width / 2 - SIDE * t - inset
        front, back = -DEPTH / 2 + FRONT * t + inset, DEPTH / 2 - BACK * t - inset
        return half, (back - front) / 2, (back + front) / 2, max(RADIUS - 0.5 * t - inset * 0.6, 0.4)

    def ring(self, z, inset=0.0, corner=10, side=12):
        """Points around the outline, always equally many, so that rings can be joined."""
        w, d, middle, r = self.section(z, inset)
        points = []
        for cx, cy, start in [(w - r, d - r, 0), (-w + r, d - r, 90), (-w + r, -d + r, 180), (w - r, -d + r, 270)]:
            for i in range(corner + 1):
                a = math.radians(start + 90 * i / corner)
                points.append((cx + r * math.cos(a), cy + r * math.sin(a) + middle))
        out = []
        for i, p in enumerate(points):
            out.append(p)
            if i % (corner + 1) == corner:
                q = points[(i + 1) % len(points)]
                out += [(p[0] + (q[0] - p[0]) * k / side, p[1] + (q[1] - p[1]) * k / side) for k in range(1, side)]
        return out

    def distance(self, x, y, z=0.0, inset=0.0):
        """How far inside the outline a point is; less than 0 outside. Takes arrays."""
        w, d, middle, r = self.section(z, inset)
        qx, qy = np.abs(x) - (w - r), np.abs(y - middle) - (d - r)
        outside = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2)
        return r - outside - np.minimum(np.maximum(qx, qy), 0)


def loft(name, rings, material=None, closed_top=True, smooth=True):
    """A body out of rings of (x, y, z)."""
    mesh = bpy.data.meshes.new(name)
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(len(rings) - 1) for i in range(n)]
    faces.append(tuple(reversed(range(n))))
    if closed_top:
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    return add(mesh, material)


def cap_body(cap, material, inset=0.0, bottom=0.0, height=HEIGHT, bevel=0.9, dish=0.35):
    """A whole key cap: sides, a round edge, and a top that is a little hollow."""
    rings = []

    def at(z, more=0.0, lift=0.0):
        rings.append([(x, y, z + lift) for x, y in cap.ring(z, inset + more)])

    for k in range(9):
        at(bottom + (height - bevel - bottom) * k / 8)
    for k in range(1, 7):
        a = math.pi / 2 * k / 6
        at(height - bevel + bevel * math.sin(a), bevel * (1 - math.cos(a)))
    edge, middle = cap.ring(height, inset + bevel), cap.section(height)[2]
    for k in range(1, 10):
        t = 1 - k / 9.2
        rings.append([(x * t, middle + (y - middle) * t, height - dish * (1 - t * t)) for x, y in edge])
    return loft("cap", rings, material)


def add(mesh, material=None):
    if material is not None:
        mesh.materials.append(material)
    thing = bpy.data.objects.new(mesh.name, mesh)
    bpy.context.collection.objects.link(thing)
    return thing


def primitive(kind, name, material, smooth=True, **options):
    mesh = bpy.data.meshes.new(name)
    form = bmesh.new()
    if kind == "ball":
        bmesh.ops.create_icosphere(form, subdivisions=options.get("detail", 3), radius=1)
    elif kind == "ring":
        major, minor, thick = options["major"], options["minor"], options.get("squash", 1)
        rows = []
        for i in range(28):
            a = 2 * math.pi * i / 28
            rows.append(
                [
                    form.verts.new(((major + minor * math.cos(b)) * math.cos(a), (major + minor * math.cos(b)) * math.sin(a), minor * thick * math.sin(b)))
                    for b in [2 * math.pi * j / 14 for j in range(14)]
                ])
        for i in range(28):
            for j in range(14):
                form.faces.new((rows[i][j], rows[(i + 1) % 28][j], rows[(i + 1) % 28][(j + 1) % 14], rows[i][(j + 1) % 14]))
    form.to_mesh(mesh)
    form.free()
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    if material is not None:
        mesh.materials.append(material)
    return mesh


def put(mesh, at, size=1.0, normal=None, turn=0.0):
    """One more of a shape, standing on a surface with this normal."""
    from mathutils import Euler, Vector

    thing = bpy.data.objects.new(mesh.name, mesh)
    thing.location = at
    thing.scale = size if isinstance(size, (tuple, list)) else (size, size, size)
    way = Vector(normal).to_track_quat("Z", "Y") if normal is not None else Euler((0, 0, 0)).to_quaternion()
    thing.rotation_mode = "QUATERNION"
    thing.rotation_quaternion = way @ Euler((0, 0, turn)).to_quaternion()
    bpy.context.collection.objects.link(thing)
    return thing


# All lines of a material are one thing: thousands of things take gigabytes.
strands = {}


def cord(points, radius, material, thinner=0.0):
    """A round line through these points. - thinner: how much of its thickness is gone at the end."""
    curve = strands.get(material.name)
    if curve is None:
        curve = strands[material.name] = bpy.data.curves.new("cord", "CURVE")
        (curve.dimensions, curve.bevel_depth, curve.bevel_resolution, curve.use_fill_caps, curve.resolution_u) = ("3D", 1, 4, True, 8)
        curve.materials.append(material)
        bpy.context.collection.objects.link(bpy.data.objects.new("cord", curve))
    line = curve.splines.new("BEZIER")
    line.bezier_points.add(len(points) - 1)
    for k, (point, at) in enumerate(zip(line.bezier_points, points)):
        point.co = at
        point.handle_left_type = point.handle_right_type = "AUTO"
        point.radius = radius * (1 - thinner * k / (len(points) - 1))


# Clay


class Clay:
    """Something soft to model in: each piece flows into what is there. Kept as the distance to the surface at every point of a grid."""

    def __init__(self, low, high, step=0.085):
        self.low, self.step = np.array(low, dtype=float), step
        self.count = np.ceil((np.array(high) - self.low) / step).astype(int) + 1
        self.far = np.full(self.count, 2.0, dtype=np.float32)

    def part(self, low, high):
        """The grid's points in a box, and where they are."""
        a = np.clip(np.floor((np.array(low) - self.low) / self.step).astype(int), 0, self.count)
        b = np.clip(np.ceil((np.array(high) - self.low) / self.step).astype(int) + 1, 0, self.count)
        lines = [(self.low[i] + self.step * np.arange(a[i], b[i])).astype(np.float32) for i in range(3)]
        return tuple(slice(p, q) for p, q in zip(a, b)), np.meshgrid(*lines, indexing="ij", sparse=True)

    def add(self, shape, low, high, soft=0.3, cut=False):
        """- soft: how far it flows into what is there. - cut: takes it away instead."""
        box, (x, y, z) = self.part(np.array(low) - soft - 0.3, np.array(high) + soft + 0.3)
        there = self.far[box]
        if there.size == 0:
            return
        new = np.minimum(shape(x, y, z), 2.0)
        a, b = (-there, new) if cut else (there, new)
        h = np.clip(0.5 + 0.5 * (b - a) / max(soft, 1e-3), 0, 1)
        if cut:
            # The larger of what is there and what is not in the new one.
            a, b = there, -new
            h = np.clip(0.5 - 0.5 * (b - a) / max(soft, 1e-3), 0, 1)
            self.far[box] = b + (a - b) * h + max(soft, 1e-3) * h * (1 - h)
        else:
            self.far[box] = b + (a - b) * h - max(soft, 1e-3) * h * (1 - h)

    def ball(self, at, size, soft=0.3, cut=False, turn=None):
        """- size: one radius, or three. - turn: a rotation matrix."""
        r = np.array(size if isinstance(size, (tuple, list)) else (size,) * 3, dtype=float)
        reach = r.max() if turn is not None else r

        def shape(x, y, z):
            p = [x - at[0], y - at[1], z - at[2]]
            if turn is not None:
                p = [turn[0][i] * p[0] + turn[1][i] * p[1] + turn[2][i] * p[2] for i in range(3)]
            k = np.sqrt((p[0] / r[0]) ** 2 + (p[1] / r[1]) ** 2 + (p[2] / r[2]) ** 2)
            g = np.sqrt((p[0] / r[0] ** 2) ** 2 + (p[1] / r[1] ** 2) ** 2 + (p[2] / r[2] ** 2) ** 2)
            return np.where(k < 1e-3, -r.min(), k * (k - 1) / np.maximum(g, 1e-6))

        self.add(shape, np.array(at) - reach, np.array(at) + reach, soft, cut)

    def cord(self, points, soft=0.3, cut=False):
        """A line through (x, y, z, radius)."""
        points = [np.array(p, dtype=float) for p in points]
        for p, q in zip(points, points[1:]):
            way, long = q[:3] - p[:3], max(float(((q - p)[:3] ** 2).sum()), 1e-9)

            def shape(x, y, z):
                a, b, c = x - p[0], y - p[1], z - p[2]
                t = np.clip((a * way[0] + b * way[1] + c * way[2]) / long, 0, 1)
                return np.sqrt((a - t * way[0]) ** 2 + (b - t * way[1]) ** 2 + (c - t * way[2]) ** 2) - (p[3] + (q[3] - p[3]) * t)

            reach = max(p[3], q[3])
            self.add(shape, np.minimum(p[:3], q[:3]) - reach, np.maximum(p[:3], q[:3]) + reach, soft, cut)

    def block(self, low, high, round_, soft=0.3, cut=False):
        middle, half = (np.array(low) + np.array(high)) / 2, (np.array(high) - np.array(low)) / 2

        def shape(x, y, z):
            q = [np.abs(v - m) - h + round_ for v, m, h in zip((x, y, z), middle, half)]
            return np.sqrt(sum(np.maximum(v, 0) ** 2 for v in q)) + np.minimum(np.maximum(np.maximum(q[0], q[1]), q[2]), 0) - round_

        self.add(shape, low, high, soft, cut)

    def value(self, at):
        p = (np.array(at) - self.low) / self.step
        i = np.floor(p).astype(int)
        if (i < 0).any() or (i >= self.count - 1).any():
            return 2.0
        t, total = p - i, 0.0
        for k in range(8):
            way = [(k >> n) & 1 for n in range(3)]
            total += self.far[tuple(i + way)] * np.prod([t[n] if way[n] else 1 - t[n] for n in range(3)])
        return float(total)

    def hit(self, u, v):
        """Where one sees the surface at a place of the picture: right and up from the middle of the foot. And which way it looks."""
        at = np.array([u, v * UP[1], v * UP[2]]) + 30 * TOWARD
        for _ in range(4000):
            d = self.value(at)
            if d < 0.01:
                e = 0.12
                way = np.array([self.value(at + e * n) - self.value(at - e * n) for n in np.eye(3)])
                return at, way / max(np.linalg.norm(way), 1e-6)
            at = at - TOWARD * max(d * 0.6, 0.02)
            if at @ TOWARD < -30:
                break
        return None

    def mesh(self, name, material=None):
        import openvdb

        grid = openvdb.FloatGrid(2.0)
        grid.copyFromArray(np.clip(self.far, -2, 2))
        points, three, four = grid.convertToPolygons(0.0, 0.0)
        mesh = bpy.data.meshes.new(name)
        faces = [tuple(map(int, f)) for f in four] + [tuple(map(int, f)) for f in three]
        mesh.from_pydata((points * self.step + self.low).tolist(), [], faces)
        mesh.update()
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        return add(mesh, material)


# The way to the camera, and up in the picture.
TOWARD = np.array([0, -math.sin(TILT), math.cos(TILT)])
UP = np.array([0, math.cos(TILT), math.sin(TILT)])


def at(u, v, z):
    """Right and up in the picture, and how high over the board: where that is."""
    w = (z - v * UP[2]) / TOWARD[2]
    return Vector((u, *(v * UP[1:] + w * TOWARD[1:])))


# Turns right, up and toward the camera into the board's directions.
FACING = Matrix((Vector((1, 0, 0)), Vector(UP), Vector(TOWARD))).transposed()
TURN = [list(row) for row in FACING.transposed()]


def seen(points):
    """Where points are in the picture: right and up from the middle of the foot, in millimeters."""
    points = np.asarray(points)
    return points[..., 0], points[..., 1] * UP[1] + points[..., 2] * UP[2]


def cut_stone(cap, cuts, tint=0xFFFFFF, ior=1.22, bright=0, haze=1.0):
    """A key of clear resin with a few faces cut into it.
    - cuts: a point as shares of the foot's half width and depth and a height, and which way the face looks. - bright: which of them catches the window. - haze: how much each face is seen.
    On a long key the faces at its ends stay as large as on a letter, and those along it lie flatter."""
    letter = min(6.6 / (cap.width / 2), 1)
    form = bmesh.new()
    rings = [[form.verts.new((x, y, z)) for x, y in cap.ring(z, inset, corner=4, side=1)] for z, inset in ((0, 0.0), (1.2, 0.0), (4, 0.0), (7, 0.0), (HEIGHT + 0.6, 0.0))]
    for one, next_ in zip(rings, rings[1:]):
        for k in range(len(one)):
            form.faces.new((one[k], one[(k + 1) % len(one)], next_[(k + 1) % len(one)], next_[k]))
    form.faces.new(rings[0][::-1])
    form.faces.new(rings[-1])
    faces = []
    for (u, v, z), way in cuts:
        if abs(way[0]) > 0.8 * max(abs(way[1]), abs(way[2])):
            u = math.copysign(1 - (1 - abs(u)) * letter, u)
        else:
            way = (way[0] * letter, *way[1:])
        way = Vector(way).normalized()
        made = bmesh.ops.bisect_plane(form, geom=[*form.verts, *form.edges, *form.faces], dist=1e-4, plane_co=(u * cap.width / 2, v * DEPTH / 2, z), plane_no=way, clear_outer=True)
        edges = [g for g in made["geom_cut"] if isinstance(g, bmesh.types.BMEdge)]
        if len(edges) > 2:
            bmesh.ops.contextual_create(form, geom=edges)
        faces.append(way)
    form.normal_update()
    # Each face lets through a little more or less, as the faces of a real one do. Its edges are polished.
    milk = [0.03, 0.1, 0.05, 0.14, 0.07, 0.02, 0.12]
    materials = [resin("side", tint, ior, milk=0.03), resin("edge", 0xFFFFFF, ior, milk=0.22), resin("bright", 0xFFFFFF, ior, milk=0.38 * haze)]
    materials += [resin("face", tint, ior, milk=m * haze) for m in milk]
    for face in form.faces:
        for number, way in enumerate(faces):
            if face.normal.dot(way) > 0.9995:
                face.material_index = 2 if number == bright else 3 + number % len(milk)
        face.smooth = face.material_index == 0
    sharp = [e for e in form.edges if len(e.link_faces) == 2 and e.calc_face_angle(0) > 0.15 and any(f.material_index for f in e.link_faces)]
    bmesh.ops.bevel(form, geom=sharp, offset=0.09, segments=2, affect="EDGES", profile=0.6, material=1)
    mesh = bpy.data.meshes.new("stone")
    form.to_mesh(mesh)
    form.free()
    for material in materials:
        mesh.materials.append(material)
    return add(mesh)


def fit(size, about=(0, 0, 0), but=()):
    """Makes everything smaller or larger, as seen from a point, but not these."""
    move = Matrix.Translation(about) @ Matrix.Scale(size, 4) @ Matrix.Translation(-Vector(about))
    bpy.context.view_layer.update()
    for thing in bpy.context.scene.objects:
        if thing.type in ("MESH", "CURVE") and thing not in but:
            thing.matrix_world = move @ thing.matrix_world


# Materials


def rgb(value):
    """A color as it is written on the web, in the linear numbers that light is counted in."""
    parts = [(value >> 16 & 255) / 255, (value >> 8 & 255) / 255, (value & 255) / 255]
    return tuple(p / 12.92 if p <= 0.04045 else ((p + 0.055) / 1.055) ** 2.4 for p in parts) + (1,)


def plastic(name, color, rough=0.35, coat=0.0, soft=0.0, glow=0.0, metal=0.0, shine=0.5):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = rgb(color) if isinstance(color, int) else color
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Coat Weight"].default_value = coat
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Specular IOR Level"].default_value = shine
    shader.inputs["Subsurface Weight"].default_value = soft
    shader.inputs["Subsurface Radius"].default_value = (1.2, 0.5, 0.4)
    if glow:
        shader.inputs["Emission Color"].default_value = shader.inputs["Base Color"].default_value
        shader.inputs["Emission Strength"].default_value = glow
    return material


def resin(name="resin", color=0xFFFFFF, ior=1.4, rough=0.0, milk=0.0):
    """Clear plastic, or with `milk` one that catches the light. Light goes straight through it to what is inside: real refraction of shadows would take forever."""
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    glass = tree.nodes.new("ShaderNodeBsdfGlass")
    glass.inputs["Color"].default_value = rgb(color)
    glass.inputs["Roughness"].default_value = rough
    glass.inputs["IOR"].default_value = ior
    clear = tree.nodes.new("ShaderNodeBsdfTransparent")
    clear.inputs["Color"].default_value = rgb(color)
    path = tree.nodes.new("ShaderNodeLightPath")
    mix = tree.nodes.new("ShaderNodeMixShader")
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    tree.links.new(path.outputs["Is Shadow Ray"], mix.inputs[0])
    tree.links.new(glass.outputs[0], mix.inputs[1])
    tree.links.new(clear.outputs[0], mix.inputs[2])
    last = mix
    if milk:
        white = tree.nodes.new("ShaderNodeEmission")
        white.inputs["Color"].default_value = (0.86, 0.92, 1, 1)
        last = tree.nodes.new("ShaderNodeMixShader")
        last.inputs[0].default_value = milk
        tree.links.new(mix.outputs[0], last.inputs[1])
        tree.links.new(white.outputs[0], last.inputs[2])
    tree.links.new(last.outputs[0], out.inputs["Surface"])
    return material


def painted(name, attribute="paint", rough=0.45, coat=0.0, glow=0.0):
    """Its colors come with the mesh."""
    material = plastic(name, 0xFFFFFF, rough, coat)
    tree = material.node_tree
    shader = tree.nodes["Principled BSDF"]
    color = tree.nodes.new("ShaderNodeAttribute")
    color.attribute_name = attribute
    tree.links.new(color.outputs["Color"], shader.inputs["Base Color"])
    if glow:
        tree.links.new(color.outputs["Color"], shader.inputs["Emission Color"])
        shader.inputs["Emission Strength"].default_value = glow
    return material


def paint(mesh, colors, attribute="paint"):
    """- colors: one linear RGB for each vertex."""
    layer = mesh.color_attributes.new(name=attribute, type="FLOAT_COLOR", domain="POINT")
    whole = np.ones((len(mesh.vertices), 4), dtype=np.float32)
    whole[:, :3] = colors
    layer.data.foreach_set("color", whole.ravel())


def surface(name, xs, ys, z, keep, material=None):
    """A sheet over a grid, only where `keep` is true. Returns it and which vertices of the grid it has."""
    rows, columns = z.shape
    number = -np.ones(z.shape, dtype=np.int64)
    number[keep] = np.arange(keep.sum())
    x, y = np.meshgrid(xs, ys)
    verts = np.stack([x[keep], y[keep], z[keep]], axis=1)
    a, b, c, d = number[:-1, :-1], number[:-1, 1:], number[1:, 1:], number[1:, :-1]
    whole = (a >= 0) & (b >= 0) & (c >= 0) & (d >= 0)
    faces = np.stack([a[whole], b[whole], c[whole], d[whole]], axis=1)
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts.tolist(), [], faces.tolist())
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    return add(mesh, material), keep


# Noise


class Noise:
    """Soft hills, the same ones for the same seed, however wide the key is."""

    def __init__(self, seed, size=64):
        self.grid = np.random.default_rng(seed).uniform(-1, 1, (size, size))
        self.size = size

    def __call__(self, x, y, octaves=1):
        total, strength = np.zeros(np.broadcast(x, y).shape), 0.0
        for k in range(octaves):
            f, s = 2.0**k, 0.5**k
            total = total + s * self.once(np.asarray(x) * f + 17.3 * k, np.asarray(y) * f + 5.1 * k)
            strength += s
        return total / strength

    def once(self, x, y):
        i, j = np.floor(x).astype(int), np.floor(y).astype(int)
        u, v = x - i, y - j
        u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
        g, n = self.grid, self.size
        low = g[j % n, i % n] * (1 - u) + g[j % n, (i + 1) % n] * u
        high = g[(j + 1) % n, i % n] * (1 - u) + g[(j + 1) % n, (i + 1) % n] * u
        return low * (1 - v) + high * v


def smooth(low, high, value):
    t = np.clip((value - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


# Scene


def begin():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    strands.clear()
    world = bpy.data.worlds.new("room")
    bpy.context.scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.86, 0.92, 1, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55


def light(at, size, power, color=(1, 1, 1), toward=(0, 0, 3), shines=True):
    """- shines: whether one sees it in what is polished."""
    from mathutils import Vector

    lamp = bpy.data.lights.new("lamp", "AREA")
    (lamp.shape, lamp.size, lamp.size_y, lamp.energy, lamp.color) = ("RECTANGLE", size[0], size[1], power, color)
    thing = bpy.data.objects.new("lamp", lamp)
    thing.location = at
    thing.rotation_euler = (Vector(toward) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    thing.visible_glossy = thing.visible_transmission = shines
    bpy.context.collection.objects.link(thing)
    return thing


def room(width):
    """The window is behind the keyboard, to the left: upper edges shine, and what looks to the front is in the shade.
    Beside a long key the lamps go on, so that its ends have as much light as its middle."""
    more = max(width - 24, 0) / 2
    light((-14, 30, 38), (22, 16), 19000, toward=(0, 0, 6))
    light((-34 - more, -14, 26), (12, 18), 4200, (0.85, 0.92, 1), toward=(-more, 0, 6))
    light((30 + more, -24, 22), (12, 16), 2600, (1, 0.93, 0.85), toward=(more, 0, 6))
    if more:
        for side in (-1, 1):
            x = side * (11 + more / 2)
            light((x - 14, 30, 38), (more, 16), 19000 * more / 22, toward=(x, 0, 6), shines=False)
        light((0, -26, 26), (2 * more, 16), 95 * more, (0.93, 0.93, 0.95), toward=(0, 0, 6), shines=False)


def render(path, width, pixels, samples, shade=0.55):
    """- pixels: how high the foot is in the picture. It is drawn twice as large: small edges get cleaner."""
    scene = bpy.context.scene
    (whole, high) = (width + 2 * BESIDE * SEEN, (1 + ABOVE + BELOW) * SEEN)
    camera = bpy.data.cameras.new("camera")
    camera.type = "ORTHO"
    camera.ortho_scale = max(whole, high)
    camera.clip_end = 300
    thing = bpy.data.objects.new("camera", camera)
    thing.location = 100 * TOWARD + UP * (ABOVE - BELOW) / 2 * SEEN
    thing.rotation_euler = (TILT, 0, 0)
    scene.collection.objects.link(thing)
    scene.camera = thing
    scene.render.engine = "CYCLES"
    scene.render.resolution_y = 2 * round(pixels * high / SEEN)
    scene.render.resolution_x = 2 * round(pixels * whole / SEEN)
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    scene.view_settings.exposure = 0
    cycles = scene.cycles
    cycles.film_transparent_glass = True
    cycles.samples, cycles.use_denoising = samples, True
    cycles.max_bounces, cycles.transmission_bounces, cycles.transparent_max_bounces = 14, 12, 16
    cycles.caustics_refractive = cycles.caustics_reflective = False
    cycles.sample_clamp_indirect = 6
    try:
        settings = bpy.context.preferences.addons["cycles"].preferences
        settings.compute_device_type = "METAL"
        settings.get_devices()
        for device in settings.devices:
            device.use = device.type == "METAL"
        cycles.device = "GPU"
    except Exception as problem:
        print("on the processor:", problem)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    large = bpy.data.images.load(path)
    (w, h) = large.size
    dots = np.empty(w * h * 4, dtype=np.float32)
    large.pixels.foreach_get(dots)
    dots = dots.reshape(h, w, 4)
    dots[..., :3] *= dots[..., 3:]
    dots = dots.reshape(h // 2, 2, w // 2, 2, 4).mean(axis=(1, 3))
    dots = shadowed(dots, pixels, shade)
    dots[..., :3] /= np.maximum(dots[..., 3:], 1e-4)
    small = bpy.data.images.new("small", w // 2, h // 2, alpha=True)
    small.alpha_mode = "STRAIGHT"
    small.pixels.foreach_set(np.clip(dots, 0, 1).ravel().astype(np.float32))
    small.file_format = "PNG"
    small.save(filepath=path)


def shadowed(dots, pixels, strength):
    """Its shadow lies on the keys in front of it: a wide one from its height, and a narrow one where it stands. The rows begin at the bottom."""
    solid = dots[..., 3]

    def soft(value, size):
        size = max(int(size), 1)
        for _ in range(3):
            for axis in (0, 1):
                room = [(size, size + 1) if n == axis else (0, 0) for n in (0, 1)]
                total = np.cumsum(np.pad(value, room), axis=axis)
                ends = np.take(total, range(2 * size, total.shape[axis]), axis=axis)
                starts = np.take(total, range(0, total.shape[axis] - 2 * size), axis=axis)
                value = ((ends - starts) / (2 * size))[: solid.shape[0], : solid.shape[1]]
        return value

    def moved(value, right, down):
        right, down = int(right), int(down)
        out = np.zeros_like(value)
        out[: value.shape[0] - down, right:] = value[down:, : value.shape[1] - right]
        return out

    wide = soft(moved(solid, 0.02 * pixels, 0.06 * pixels), 0.035 * pixels) * strength
    near = soft(moved(solid, 0.0, 0.018 * pixels), 0.012 * pixels) * strength * 0.8
    shade = 1 - (1 - np.clip(wide, 0, 1)) * (1 - np.clip(near, 0, 1))
    # It ends before the picture does.
    rows, columns = shade.shape
    for axis, count in ((0, rows), (1, columns)):
        at = np.minimum(np.arange(count), np.arange(count)[::-1]) / (0.06 * pixels)
        shade = shade * np.clip(at, 0, 1).reshape((-1, 1) if axis == 0 else (1, -1))
    out = dots.copy()
    out[..., 3] = solid + shade * (1 - solid)
    return out
