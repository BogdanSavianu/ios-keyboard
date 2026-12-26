"""Draws the artisan keys, each modeled from nothing in the file of its name.

    Tools/draw-artisans [name …] [--wide 0.8,1.2] [--high 210] [--samples 96] [--out folder]

Tools/draw-artisans makes the keyboard's pictures of what this draws. Needs Blender 5.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F403
from coral import coral  # noqa: E402
from dragon import dragon  # noqa: E402
from dusk import dusk  # noqa: E402
from firefly import firefly  # noqa: E402
import food  # noqa: E402
from river import river  # noqa: E402


LOOKS = {
    "coral": (coral, dict(
        seed=4, resin=0xEDEBFF, fan=0xFF4F9A, fans=(-0.6, 0.55), ground=(0xB0246E, 0x5A2E9E), beads=[0xE3175F, 0xF23A2A, 0xE033A8, 0x9130D6, 0xFF6F8F],
        cups=[(0xF7F3EE, 0xF58AB5), (0xF48BBE, 0xFFFFFF), (0x7CCBEA, 0xF4FBFF), (0xE9468F, 0xFBD9E6)],
        corals=[(0x7B1FA2, 0xFF8AD0), (0xC2185B, 0xFFC0DC), (0x3949AB, 0x8FD8FF)], fish=[(0xFFB300, 0xFFFFFF), (0x29B6F6, 0xFFF59D)],
        sand=0xF0D9F2, stars=(0xFF8A3D, 0x5CC8F2))),
    "coral-fire": (coral, dict(
        seed=9, resin=0xFFF0E4, fan=0xFFC233, fans=(0.1,), ground=(0xA31414, 0xC2410C), beads=[0xD81E1E, 0xF4511E, 0xFF8A1F, 0xB3122B, 0xFFB03A],
        cups=[(0xFFF1E0, 0xFF7A3C), (0xFFB45A, 0xFFF6E6), (0xF6E7D8, 0xD6243A), (0xFF6A3D, 0xFFE3B8)],
        corals=[(0xB71C1C, 0xFFD180), (0xE65100, 0xFFF3C4), (0x880E4F, 0xFF8A65)], fish=[(0x26C6DA, 0xFFFFFF), (0xFFEB3B, 0xD84315)],
        sand=0xFFE7BF, stars=(0xD81E4A, 0x2BB5B0))),
    "coral-sunset": (coral, dict(
        seed=17, resin=0xE6FBF7, fan=0xFFE066, fans=(-0.35, 0.7), ground=(0x0E7C86, 0x155E9C), beads=[0x17A7A0, 0x2BC4B0, 0x1D7FC4, 0xFF9E3D, 0x7CE0C3],
        cups=[(0xFFF3EA, 0xFF8A3D), (0xFFB45A, 0xFFFFFF), (0xFF7F6B, 0xFFE8D0), (0xBDF5E6, 0x12908C)],
        corals=[(0x00796B, 0xA7FFEB), (0xEF6C00, 0xFFE0B2), (0x1565C0, 0x80DEEA)], fish=[(0xFF7043, 0xFFFFFF), (0xFFEE58, 0x1565C0)],
        sand=0xF7EBCB, stars=(0xF0503C, 0xFFB02E))),
    "river": (river, dict(seed=11, water=(0x0B9C98, 0x4FD6C4), side=1, bend=0.4)),
    "river-violet": (river, dict(seed=23, water=(0x5B2BB0, 0xA77BEA), side=-1, bend=0.9)),
    "river-blue": (river, dict(seed=31, water=(0x0B4FA8, 0x4E9CE8), side=1, bend=2.4)),
    "dusk": (dusk, dict(seed=7)),
    "firefly": (firefly, dict(
        seed=3, skin=0x25A89B, dark=0x3B2350, glow=0xFFD83A, deep=0xFF8A00, cheek=0xFF8A6B, seat=0x3A2433, wing=0xD9E6FF, caps=(0xE8433A, 0xF0772B, 0xB6409A))),
    "burger": (food.burger, dict(seed=6)),
    "watermelon": (food.watermelon, dict(seed=2)),
    "waffle": (food.waffle, dict(seed=3)),
    "pie": (food.pie, dict(seed=4, dish=0x7FB9C9)),
    "hotdog": (food.hotdog, dict(seed=5)),
    "sushi": (food.sushi, dict(seed=6)),
    "donut": (food.donut, dict(seed=7, tray=0xB98A5E)),
    "avocado": (food.avocado, dict(seed=8)),
    "cake": (food.cake, dict(seed=9, sponge=(0x4A2415, 0x7A4226), cream=0xFFF4E3, icing=0x35150B)),
    "icecream": (food.icecream, dict(seed=10)),
    "pizza": (food.pizza, dict(seed=11)),
    "citrus": (food.citrus, dict(seed=12)),
    "dragon": (dragon, dict(
        seed=5, skin=0xD01C2A, rim=0xFFC24A, belly=0xFFE2AE, mane=0xF0A51E, bone=0xFFF1D6, seat=0x15123C, clouds=(0x8E9BE8, 0xB9A6F2, 0x6FA9E6), eye=0x1A0D12, gem=0x27C9B0)),
}

# How many times wider than high the pictures are: from a letter to the space bar of the open phone. What lies between is cut out of the next longer
# one (`ArtisanPicture.swift`). The dragon can't be cut, nor a donut, and out of a river key the river might be, so there are more of them. The same as in
# Artisan.swift. The longest are on low keys.
PIECES = (0.6, 0.7, 0.8, 0.92, 1.08, 1.26, 1.47, 1.72, 2, 2.34, 2.74, 3.2, 3.75, 4.4, 5.15, 6.05, 7.1, 8.3, 9.6, 11)
WIDTHS = {
    "": (0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.9, 3.2, 5.5, 11),
    "river": (0.6, 0.7, 0.8, 0.9, 1, 1.2, 1.35, 1.55, 1.9, 2.3, 2.7, 3.2, 3.9, 5.5, 11),
    "firefly": (0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.9, 3.2, 5.5, 11),
    "dragon": (0.6, 0.7, 0.8, 0.9, 1, 1.1, 1.2, 1.35, 1.55, 1.75, 2, 2.3, 2.7, 3.2, 3.8, 4.6, 5.5, 6.7, 8.2, 11),
    **dict.fromkeys(("waffle", "pie", "sushi", "donut", "avocado", "cake", "icecream", "citrus"), PIECES),
}


def main():
    words = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    options = {"--wide": "", "--high": "210", "--samples": "96", "--out": "build/artisans"}
    names = []
    while words:
        word = words.pop(0)
        if word in options:
            options[word] = words.pop(0)
        else:
            names.append(word)
    for name in names or LOOKS:
        make, look = LOOKS[name]
        for wide in map(float, options["--wide"].split(",") if options["--wide"] else WIDTHS.get(name.split("-")[0], WIDTHS[""])):
            begin()
            cap = Cap(wide * DEPTH * math.cos(TILT))
            make(cap, look)
            # Clear resin takes some of it.
            daylight(1.35 if make in (coral, dusk, dragon) else 1)
            render(os.path.join(os.path.abspath(options["--out"]), f"{name}-{wide}.png"), cap.width, int(int(options["--high"]) * (0.76 if wide > 6 else 1)), int(options["--samples"]))


if __name__ == "__main__":
    main()
