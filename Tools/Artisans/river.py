"""A hill of stacked wood with a river: it comes from the back, bends, and falls over the front edge."""
import math

import bpy
import numpy as np

from common import *  # noqa: F403


def river(cap, look):
    chance = np.random.default_rng(look["seed"])
    noise = Noise(look["seed"])
    layer = 1.15
    half, scale = cap.width / 2, cap.width / 12.5
    side = look["side"]

    def bed(y):
        """The middle of the river."""
        return side * scale * (2.1 * np.sin(np.asarray(y) * 0.3 + look["bend"]) - 0.4)

    def level(y):
        """The water stands in steps, and falls from one to the next."""
        y = np.asarray(y, dtype=float)
        return 3.0 + 1.7 * smooth(-3.6, -3.0, y) + 1.5 * smooth(3.4, 4.0, y)

    def bank(x, y):
        """How far from the water."""
        return np.abs(x - bed(y)) - (1.55 + 0.7 * smooth(-1, -7, y)) * (0.7 + 0.3 * scale) + 0.45 * noise(x * 0.5, y * 0.5, 2)

    def land(x, y):
        d = bank(x, y)
        tall = 6.6 + 1.6 * smooth(-7, 7, y) + 2.2 * noise(x * 0.17 + 30, y * 0.17, 2) + side * 1.6 * x / half * -1
        h = level(y) - 0.6 + (tall - level(y) + 1.6) * smooth(-0.3, 4.4 * scale**0.5, d) + 0.9 * smooth(-0.1, 0.15, d)
        step = h / layer
        whole = np.floor(step)
        return np.clip((whole + smooth(0.9, 1.0, step - whole)) * layer, 0.8, 9.4)

    def outline(x, y):
        w, d, r = half - 0.15, DEPTH / 2 - 0.15, 2.4
        qx, qy = np.abs(x) - (w - r), np.abs(y) - (d - r)
        return r - np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qy, 0) ** 2) - np.minimum(np.maximum(qx, qy), 0)

    # The hill, cut out of boards that lie on each other. Its walls lean in, as a key's do.
    def slim(z):
        return 1 - 0.021 * np.clip(z, 0, None)

    hill = Clay((-half - 0.4, -DEPTH / 2 - 0.4, -0.4), (half + 0.4, DEPTH / 2 + 0.4, 10.2), 0.08)
    _, (x, y, z) = hill.part(hill.low, hill.low + hill.count * hill.step)
    high = land(*np.meshgrid(np.linspace(-half - 0.4, half + 0.4, 320), np.linspace(-DEPTH / 2 - 0.4, DEPTH / 2 + 0.4, 420)))
    for k in range(hill.count[2]):
        up = float(hill.low[2] + k * hill.step)
        px, py = x[:, 0, 0] / slim(up), y[0, :, 0] / slim(up)
        i = np.clip((px + half + 0.4) / (2 * half + 0.8) * 319, 0, 319).round().astype(int)
        j = np.clip((py + DEPTH / 2 + 0.4) / (DEPTH + 0.8) * 419, 0, 419).round().astype(int)
        gap = up / layer - np.round(up / layer)
        groove = 0.13 * max(0, 1 - abs(gap) * layer / 0.16)
        wall = groove - outline(px[:, None], py[None, :])
        hill.far[:, :, k] = np.maximum(np.maximum((up - high[np.ix_(j, i)].T) * 0.6, wall), -up)
    wood = hill.mesh("hill", painted("wood", rough=0.6))
    count = len(wood.data.vertices)
    places, ways = np.empty(count * 3, np.float32), np.empty(count * 3, np.float32)
    wood.data.vertices.foreach_get("co", places)
    wood.data.vertices.foreach_get("normal", ways)
    places, flat = places.reshape(-1, 3), smooth(0.45, 0.8, ways.reshape(-1, 3)[:, 2])[:, None]
    low, light_wood, burnt = (np.array(rgb(c)[:3]) for c in (0xCE9E60, 0xF0D8AC, 0x5A3418))
    grain = 0.5 + 0.5 * np.sin(places[:, 0] * 4.2 + 12 * noise(places[:, 0] * 0.4, places[:, 1] * 0.12, 2))
    top = low + (light_wood - low) * (0.35 + 0.65 * grain[:, None])
    # On the sides each board is another shade, with a dark line between two.
    number = np.floor(places[:, 2] / layer).astype(int)
    line = smooth(0.2, 0.07, np.abs(places[:, 2] / layer - np.round(places[:, 2] / layer)) * layer)[:, None]
    sides = (low + (light_wood - low) * np.array([0.1, 0.6, 0.25, 0.75, 0.35, 0.6, 0.2, 0.7, 0.4, 0.5])[np.clip(number, 0, 9)][:, None]) * (1 - line) + burnt * line
    paint(wood.data, top * flat + sides * (1 - flat))

    xs = np.linspace(-half, half, int(560 * cap.width / DEPTH))
    # The water: a sheet that follows its bed, with foam where it falls.
    ys2 = np.linspace(-DEPTH / 2 - 0.35, DEPTH / 2, 520)
    x2, y2 = np.meshgrid(xs, ys2)
    fall = smooth(-DEPTH / 2 + 0.35, -DEPTH / 2 - 0.3, y2)
    h = level(y2) * (1 - fall) + 0.1 * noise(x2 * 0.8, y2 * 0.8, 2) + 0.25
    wet = (bank(x2, y2) < 0.35) & ((outline(x2, y2) > 0.1) | (y2 < -DEPTH / 2 + 1.2) & (np.abs(x2) < half - 1.6))
    slope = np.abs(np.gradient(h, ys2, axis=0))
    turn = 2.2 * noise(x2 * 0.25 + 3, y2 * 0.25, 2)
    threads = np.zeros_like(x2)
    for k in range(2):
        value = noise(x2 * 0.45 + turn + 11 * k, y2 * 0.22 - turn + 7 * k, 3)
        threads = np.maximum(threads, 1 - smooth(0.0, 0.09, np.abs(value)))
    streaks = 0.45 + 0.55 * smooth(-0.2, 0.3, noise(x2 * 2.4, y2 * 0.2, 2))
    below = np.max([smooth(1.5, 0.0, np.abs(y2 - c)) for c in (-3.9, 3.1)], axis=0) * smooth(-0.4, 0.3, noise(x2 * 1.3, y2 * 1.3, 2))
    white = np.clip(0.55 * threads + smooth(0.8, 2.4, slope) * streaks + 0.7 * below + 0.6 * smooth(-0.45, 0.2, bank(x2, y2)), 0, 1)[..., None]
    deep, light_ = np.array(rgb(look["water"][0])[:3]), np.array(rgb(look["water"][1])[:3])
    shore = smooth(-1.6, 0.0, bank(x2, y2))[..., None]
    water, kept = surface("water", xs, ys2, h, wet, painted("water", rough=0.08, coat=0.8, glow=0.35))
    paint(water.data, ((deep * (1 - shore) + light_ * shore) * (1 - white) + np.array([0.9, 0.97, 0.97]) * white)[kept])

    # Moss in cushions on the edges, and a few pines.
    greens = [primitive("ball", "moss", plastic("moss", c, 0.8, soft=0.1), detail=1) for c in (0x4F8A14, 0x7DB51C, 0xA9D32B, 0x3B7016, 0xD3E23A)]
    count = int(9000 * scale)
    mx, my = chance.uniform(-half, half, count), chance.uniform(-DEPTH / 2, DEPTH / 2, count)
    d, foot = bank(mx, my), land(mx, my)
    likes = noise(mx * 0.42 + 70, my * 0.42, 2) + 0.42 - 0.13 * d
    shades = np.clip((noise(mx * 0.9, my * 0.9 + 20, 2) + 0.5) * len(greens) + chance.normal(0, 0.8, count), 0, len(greens) - 1).astype(int)
    for k in np.nonzero((d >= 0.35) & (likes >= 0) & (outline(mx, my) >= 0.4))[0]:
        put(greens[shades[k]], (mx[k], my[k], foot[k] + chance.uniform(0, min(likes[k] * 1.9, 0.9))), chance.uniform(0.16, 0.34))
    trunk = plastic("trunk", 0x6B4424, 0.8)
    needles = [plastic("needles", c, 0.75, soft=0.1) for c in (0x1F6B3A, 0x2E8545)]
    trees = []
    for _ in range(4000):
        if len(trees) >= round(4 * scale):
            break
        tx, ty = chance.uniform(-half + 1.9, half - 1.9), chance.uniform(-5.0, DEPTH / 2 - 3.2)
        if float(bank(tx, ty)) < 1.1 or any((tx - a) ** 2 + (ty - b) ** 2 < 2.2**2 for a, b in trees):
            continue
        trees.append((tx, ty))
        foot, size = float(land(np.float64(tx), np.float64(ty))), chance.uniform(0.6, 0.85)
        cord([Vector((tx, ty, foot - 0.3)), Vector((tx, ty, foot + 0.9 * size))], 0.24, trunk)
        for k in range(3):
            r, z0, tall = (1.25 - 0.32 * k) * size, foot + (0.6 + 0.95 * k) * size, 1.7 * size
            rings = [[(tx + r * f * (1 + 0.1 * math.sin(7 * a)) * math.cos(a), ty + r * f * (1 + 0.1 * math.sin(7 * a)) * math.sin(a), z0 + tall * (1 - f)) for a in np.linspace(0, math.tau, 28, endpoint=False)] for f in (1.0, 0.55, 0.05)]
            loft("tree", rings, needles[k % 2])
    # What stands on it leans in with it.
    bpy.context.view_layer.update()
    for thing in bpy.context.scene.objects:
        if thing.type != "MESH" or thing.name.startswith("hill"):
            continue
        if thing.name.startswith(("water", "tree")):
            count = len(thing.data.vertices)
            places = np.empty(count * 3, dtype=np.float32)
            thing.data.vertices.foreach_get("co", places)
            places = places.reshape(-1, 3)
            places[:, :2] *= slim(places[:, 2:])
            thing.data.vertices.foreach_set("co", places.ravel())
            thing.data.update()
        else:
            thing.location.x, thing.location.y = thing.location.x * slim(thing.location.z), thing.location.y * slim(thing.location.z)
