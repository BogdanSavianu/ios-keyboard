"""What all artisan keys share: the shape of a cap, materials, light and the camera. Millimeters, as real keys are measured."""
import math
import os

import bmesh
import bpy
import numpy as np

DEPTH = 18.0  # front to back, at the foot
HEIGHT = 8.4
SIDE, FRONT, BACK = 2.7, 2.5, 2.5  # how much narrower the top is
RADIUS = 2.7
TILT = math.radians(12)  # seen a little from the front, as the drawn keys are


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
    world = bpy.data.worlds.new("room")
    bpy.context.scene.world = world
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs[0].default_value = (0.86, 0.92, 1, 1)
    world.node_tree.nodes["Background"].inputs[1].default_value = 0.55


def light(at, size, power, color=(1, 1, 1), toward=(0, 0, 3)):
    from mathutils import Vector

    lamp = bpy.data.lights.new("lamp", "AREA")
    (lamp.shape, lamp.size, lamp.size_y, lamp.energy, lamp.color) = ("RECTANGLE", size[0], size[1], power, color)
    thing = bpy.data.objects.new("lamp", lamp)
    thing.location = at
    thing.rotation_euler = (Vector(toward) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(thing)
    return thing


def room(width):
    """The window is behind the keyboard, so upper edges shine, as on the drawn keys."""
    light((-6, 34, 40), (30, 16), 21000)
    light((-30, -10, 30), (14, 14), 4200, (0.85, 0.92, 1))
    light((26, -26, 26), (14, 14), 3200, (1, 0.93, 0.85))


def render(path, width, pixels, samples):
    """- pixels: how high the picture is. The key's foot fills it to the edges. It is drawn twice as large: small edges get cleaner."""
    scene = bpy.context.scene
    seen = DEPTH * math.cos(TILT)
    camera = bpy.data.cameras.new("camera")
    camera.type = "ORTHO"
    camera.ortho_scale = max(width, seen)
    camera.clip_end = 300
    thing = bpy.data.objects.new("camera", camera)
    thing.location = (0, -100 * math.sin(TILT), 100 * math.cos(TILT))
    thing.rotation_euler = (TILT, 0, 0)
    scene.collection.objects.link(thing)
    scene.camera = thing
    scene.render.engine = "CYCLES"
    scene.render.resolution_y = 2 * pixels
    scene.render.resolution_x = 2 * round(pixels * width / seen)
    scene.render.film_transparent = True
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    scene.view_settings.exposure = 0
    cycles = scene.cycles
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
    dots[..., :3] /= np.maximum(dots[..., 3:], 1e-4)
    # The keyboard cuts the corners itself. Behind them the colors go on, or they would shine through at the edge.
    known = dots[..., 3] > 0.5
    while not known.all():
        around = np.zeros(dots.shape[:2] + (4,), dtype=np.float32)
        for axis in (0, 1):
            for way in (-1, 1):
                there = np.roll(known, way, axis)
                around += np.dstack([np.roll(dots[..., :3], way, axis), np.ones(known.shape)]) * there[..., None]
        new = ~known & (around[..., 3] > 0)
        dots[new, :3] = around[new, :3] / around[new, 3:]
        known |= new
    dots[..., 3] = 1
    small = bpy.data.images.new("small", w // 2, h // 2)
    small.pixels.foreach_set(dots.ravel())
    small.file_format = "JPEG"
    small.save(filepath=path.replace(".png", ".jpg"), quality=88)
    os.remove(path)
