"""Draws the app icons: one artisan key among plain ones, with light between them.

    Tools/draw-icons [name …] [--size 1024] [--samples 128]

Squares without clear parts, as iOS wants them: it cuts the corners itself.
"""
import colorsys
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from artisans import LOOKS  # noqa: E402
from common import *  # noqa: E402,F403
import firefly as fireflies  # noqa: E402
from river import river  # noqa: E402

PITCH = 19.4


def lantern(cap, look):
    """A firefly over the moss at night, cast in clear resin."""
    fireflies.flying(0, 0, math.pi / 2, look)
    # So near, its light is a round belly and not a flat spot.
    for thing in bpy.context.scene.objects:
        if thing.type == "MESH" and thing.active_material and thing.active_material.name.startswith("lit"):
            belly = thing.active_material
            shader = belly.node_tree.nodes["Principled BSDF"]
            shader.inputs["Base Color"].default_value = rgb(look["deep"])
            shader.inputs["Emission Strength"].default_value = 0.8
            edge = belly.node_tree.nodes.new("ShaderNodeLayerWeight")
            shades = belly.node_tree.nodes.new("ShaderNodeValToRGB")
            edge.inputs["Blend"].default_value = 0.45
            shades.color_ramp.elements[0].color, shades.color_ramp.elements[1].color = rgb(0xFFDF2E), rgb(0xF07800)
            belly.node_tree.links.new(edge.outputs["Facing"], shades.inputs[0])
            belly.node_tree.links.new(shades.outputs[0], shader.inputs["Emission Color"])
        if thing.type == "LIGHT":
            thing.data.energy = 3200
    fit(2.35, tuple(at(0.0, 0.3, 7.6)))
    fireflies.forest(Cap(cap.width - 1.6), look, 0)
    clear_cap(cap, 0xFFFFFF, 1.22, 0.0)


# caps, plate: colors of the plain keys and of what is under them. light: how much daylight. glow: the light between the keys, None for all colors.
ICONS = {
    "lantern": (lantern, LOOKS["firefly"][1] | dict(bare=True), dict(caps=0x23262F, plate=0x0B0C10, light=0.5, glow=(0xFFA51E, 14))),
    "firefly": (fireflies.firefly, LOOKS["firefly"][1] | dict(bare=True), dict(caps=0x262A36, plate=0x0B0C10, light=0.95, glow=(0xFFA51E, 14))),
    "coral": (*LOOKS["coral"], dict(caps=0xC4C5CE, plate=0xC9CCD6, light=1.5, glow=(None, 5))),
    "river": (river, LOOKS["river"][1] | dict(large=True), dict(caps=0x23262F, plate=0x0B0C10, light=1.0, glow=(0x19C7B4, 12))),
    "dragon": (*LOOKS["dragon"], dict(caps=0x1D1A33, plate=0x0B0A16, light=1.4, glow=(0x6A3DFF, 16))),
    "dusk": (*LOOKS["dusk"], dict(caps=0x1C2340, plate=0x0A0D1C, light=1.25, glow=(0xFF7A3D, 12))),
    "donut": (*LOOKS["donut"], dict(caps=(0xBFE8DC, 0xFBE3A6, 0xD9CBF2, 0xBFDDF5, 0xF9C9B8), plate=0xF7B7CB, light=1.0, glow=(0xFF8FBC, 2.5))),
}


def lit(strength):
    """Light that is stronger on the keys than where one looks into it: there it would only be white."""
    material = painted("light", glow=strength)
    tree = material.node_tree
    path, much = tree.nodes.new("ShaderNodeLightPath"), tree.nodes.new("ShaderNodeMapRange")
    (much.inputs["To Min"].default_value, much.inputs["To Max"].default_value) = (strength, 1.0)
    shader = tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (0, 0, 0, 1)
    tree.links.remove(shader.inputs["Base Color"].links[0])
    tree.links.new(path.outputs["Is Camera Ray"], much.inputs["Value"])
    tree.links.new(much.outputs["Result"], shader.inputs["Emission Strength"])
    return material


def board(caps, plate, glow):
    color, strength = glow
    kinds = [plastic("caps", c, 0.42, 0.15) for c in (caps if isinstance(caps, tuple) else (caps,))]
    count = 0
    for row in (-1, 0, 1):
        for column in (-1, 0, 1) if row == 0 else (-1.75, -0.75, 0.25, 1.25) if row < 0 else (-1.25, -0.25, 0.75, 1.75):
            if (row, column) != (0, 0):
                count += 1
                key = cap_body(Cap(SEEN), kinds[count * 2 % len(kinds)], height=8.6, bevel=1.1, dish=0.5)
                key.location = (column * PITCH * SEEN / DEPTH, row * PITCH, 0)
    xs = ys = np.linspace(-40, 40, 161)
    x, y = np.meshgrid(xs, ys)
    floor, keep = surface("plate", xs, ys, np.zeros_like(x), np.ones_like(x, dtype=bool), plastic("under", plate, 0.6))
    if not strength:
        return
    # Brightest around the key, as if it were the one that was pressed.
    away = np.maximum(-Cap(SEEN).distance(x, y), 0)
    fade = (0.06 + 0.94 * np.exp(-((away / 5.5) ** 1.6)))[..., None]
    if color is None:
        turn = (np.arctan2(y, x) / math.tau) % 1
        shade = np.array([rgb(int("%02x%02x%02x" % tuple(round(255 * p) for p in colorsys.hsv_to_rgb(t, 0.8, 1)), 16))[:3] for t in turn.ravel()]).reshape(*turn.shape, 3)
    else:
        shade = np.array(rgb(color)[:3])
    sheet, keep = surface("light", xs, ys, np.full_like(x, 0.3), np.ones_like(x, dtype=bool), lit(strength))
    paint(sheet.data, (shade * fade).reshape(-1, 3))


def picture(path, size, samples, wide=25.2, lift=0.6):
    scene = bpy.context.scene
    camera = bpy.data.cameras.new("camera")
    (camera.type, camera.ortho_scale, camera.clip_end) = ("ORTHO", wide, 300)
    thing = bpy.data.objects.new("camera", camera)
    thing.location = 100 * TOWARD + UP * lift
    thing.rotation_euler = (TILT, 0, 0)
    scene.collection.objects.link(thing)
    scene.camera = thing
    scene.render.engine = "CYCLES"
    scene.render.resolution_x = scene.render.resolution_y = size
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGB"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "Medium High Contrast"
    cycles = scene.cycles
    cycles.samples, cycles.use_denoising = samples, True
    cycles.max_bounces, cycles.transmission_bounces, cycles.transparent_max_bounces = 14, 12, 16
    cycles.caustics_refractive = cycles.caustics_reflective = False
    cycles.sample_clamp_indirect = 6
    settings = bpy.context.preferences.addons["cycles"].preferences
    settings.compute_device_type = "METAL"
    settings.get_devices()
    for device in settings.devices:
        device.use = device.type == "METAL"
    cycles.device = "GPU"
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    options = {"--size": "1024", "--samples": "128", "--out": "build/icons"}
    names = []
    while words:
        word = words.pop(0)
        if word in options:
            options[word] = words.pop(0)
        else:
            names.append(word)
    for name in names or ICONS:
        make, look, scene = ICONS[name]
        begin()
        make(Cap(SEEN), look)
        board(scene["caps"], scene["plate"], scene["glow"])
        daylight(scene["light"])
        bpy.context.scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.55 * min(scene["light"], 1)
        picture(os.path.join(os.path.abspath(options["--out"]), f"{name}.png"), int(options["--size"]), int(options["--samples"]))


if __name__ == "__main__":
    main()
