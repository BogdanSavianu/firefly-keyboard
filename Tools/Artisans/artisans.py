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
import animals  # noqa: E402
import food  # noqa: E402
import nature  # noqa: E402
from pets import pets  # noqa: E402
from river import river  # noqa: E402


CATS = dict(who="cat", seed=3, toy=0xC8453A, cloth=0x4A6A86, wool=0xE9E1D2, loafs=("british", "siamese"))
DOGS = dict(who="dog", seed=6, toy=0x2F7FD0, cloth=0x7A8060, wool=0xEDE5D6)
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
        seed=3, skin=0x3FA596, dark=0x33203F, edge=0xF3C98B, blush=0xE0564A, glow=0xFFDC4A, deep=0xFF8A00, cheek=0xF08A6A, seat=0x3A2433, wing=0xD9E6FF, caps=(0xE8433A, 0xF0772B, 0xB6409A))),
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
    **{f"cat-{one}": (pets, dict(CATS, all=(one, *friends))) for one, friends in dict(
        tabby=("-siamese", "-british"), persian=("-tabby", "-coon"), siamese=("-persian", "-tabby"), british=("-tabby", "-siamese"), coon=("-british", "-tabby")).items()},
    **{f"dog-{one}": (pets, dict(DOGS, all=(one, *friends))) for one, friends in dict(
        golden=("-beagle", "-husky"), husky=("-golden", "-corgi"), corgi=("-husky", "-beagle"), beagle=("-corgi", "-golden")).items()},
    "cats": (pets, dict(CATS, all=("tabby", "-siamese", "persian", "british", "-tabby", "coon", "siamese", "-persian"))),
    "dogs": (pets, dict(DOGS, all=("golden", "-beagle", "husky", "corgi", "-golden", "beagle", "-husky"))),
    "turtle": (animals.turtle, dict(seed=5, deep=0x0A7F9C, shallow=0x4FD0CF, skin=(0xE8DFA8, 0x3F7A4B), shell=(0x6B3F1D, 0xB9762F, 0xE8B45A))),
    "koi": (animals.koi, dict(seed=8, deep=0x0B4D55, shallow=0x1F8F86, leaf=(0x2C7A3F, 0x63B04E, 0xB7DB7C), petal=(0xF7A8C4, 0xFFD3E0, 0xFFF3F6))),
    "crocodile": (animals.crocodile, dict(seed=12, deep=0x3B5B2A, shallow=0x7E9C46, skin=(0x5E8F3A, 0x2F5A2B, 0xE9E0A6, 0x27451F))),
    "octopus": (animals.octopus, dict(seed=4, ground=(0xD9B77E, 0xF3DDAE), skin=(0xE2543C, 0x9E2440, 0xFFB58A), cup=0xFFE0C8)),
    "bees": (animals.bees, dict(seed=6, wing=0xE6F0FF)),
    "frog": (animals.frog, dict(
        seed=9, deep=0x0E4B4A, shallow=0x2F8C74, leaf=(0x2F8A3C, 0x6DBB4B, 0xC4E37F), petal=(0xF3B8E0, 0xFBDDF2, 0xFFFFFF),
        skin=[(0x5CB531, 0xF4F0B8, 0xF08A24), (0x2E9AD0, 0xE8F4F0, 0x1C3F8C), (0xF0B92A, 0xFFF4C8, 0xC8491E)])),
    "hedgehog": (animals.hedgehog, dict(seed=7, face=(0xE8C79A, 0xC79A66, 0x8A5E3A), spine=(0x4A3222, 0x8A6340, 0xF0DDB4))),
    "ladybird": (animals.ladybird, dict(seed=10, leaf=(0x2C7D34, 0x5DB13F, 0xB9DE7A), shell=[(0xD81E22, 0x9C0F1C, 0x17100F), (0xF2A01C, 0xC96A0C, 0x17100F), (0xE2482A, 0xA8231A, 0x17100F)])),
    "geode": (nature.geode, dict(
        seed=6, rock=(0x6B6660, 0xA79F92), bands=(0xE9E4DA, 0xB9C3CF, 0xF6F2EC, 0x9C8FC0, 0xDCCFF0, 0x7E5FB8), gem=(0x4A1F9A, 0x3A1478, 0xB48AF2, 0x9A66E8, 0xD6BCFB))),
    "volcano": (nature.volcano, dict(seed=5, dark=0x2A2023, pale=0x8A7068, hot=0xF23A08, bright=0xFFC637, smoke=0xB9AFB4)),
    "succulents": (nature.succulents, dict(
        seed=4, pot=0xB9623F, soil=(0x3A2A20, 0x6A4E3A), pebbles=(0xE9E1D3, 0xB9AE9E, 0x8C8378), plants=[
            ((0xD6EBCB, 0x86BE9A, 0xE0637E), (0.34, 0.16, 0.72), 34, 1.0), ((0xE9D9EE, 0xA592C4, 0x7A4F9E), (0.3, 0.15, 0.7), 30, 1.0),
            ((0xBFE08A, 0x5FA544, 0xC9452F), (0.2, 0.17, 0.5), 34, 0.85), ((0xD9F0EE, 0x7FB7BE, 0x4E8FA6), (0.36, 0.15, 0.76), 28, 1.05),
            ((0xF7D3B4, 0xE98A72, 0xB8324A), (0.31, 0.16, 0.7), 30, 0.95)])),
    "alps": (nature.alps, dict(
        seed=8, stone=0x8C93A3, shade=0x4F5669, snow=0xFBFDFF, grass=0x5E9A3E, field=0xA8C65A, earth=0x5A4030, water=(0x1B7FA8, 0x6FD0DB), trees=(0x1F5A3A, 0x2E7446, 0x174A35),
        lake=(-2.6, 0), cabin=4.6, walls=0x9A5B34, roof=0xB2392E)),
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
    **dict.fromkeys(("waffle", "pie", "sushi", "donut", "avocado", "cake", "icecream", "citrus",
        "turtle", "koi", "octopus", "crocodile", "bees", "frog", "hedgehog", "ladybird", "volcano", "succulents", "alps"), PIECES),
    # A short key shows one kind, a long one all of them together.
    **dict.fromkeys(("cat", "dog"), PIECES[:9]),
    **dict.fromkeys(("cats", "dogs"), PIECES[9:]),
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
