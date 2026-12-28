"""Five kinds of cats: their heads, their coats, and how one lies curled up. In a simple pose one believes it. The first ones were stretched out with their
legs crossed, and looked artificial."""
import math

import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403
from food import mixed, points_of, tone
from fur import Limbs, coat, facing, flap, moved, near, onto, stroke, turned

# What makes each kind another cat than the first. - cheek: how far out, and how large. - snout: how far its nose stands out. - ears: how far apart, how
# high, how wide, and how much they lean out. - hair: how long. - stout: how thick its body is without hair.
USUAL = dict(cheek=(0.5, 1.0), snout=0.0, ears=(0.56, 0.86, 0.43, 0.19), hair=1.0, stout=1.0, pattern="tabby", nose=0xB98172, tuft=0.0)
KINDS = dict(
    tabby=dict(USUAL, tones=(0xDE7F3C, 0x8E3A14, 0xFFF4E4)),
    persian=dict(USUAL, tones=(0xE3C59C, 0xBE8F5C, 0xF8EEDC), cheek=(0.56, 1.2), snout=-0.16, ears=(0.62, 0.66, 0.4, 0.2), hair=2.3, stout=0.95, pattern="plain", nose=0xD08A80),
    siamese=dict(USUAL, tones=(0xEFDDC2, 0x3A2720, 0xF6EAD8), cheek=(0.4, 0.86), snout=0.12, ears=(0.6, 1.04, 0.5, 0.34), hair=0.6, stout=0.9, pattern="points", nose=0x2E1E1A),
    british=dict(USUAL, tones=(0x7D8590, 0x5C636E, 0x98A0AA), cheek=(0.6, 1.2), snout=-0.08, ears=(0.64, 0.6, 0.4, 0.2), hair=0.9, stout=1.05, pattern="plain", nose=0x4A4A52),
    coon=dict(USUAL, tones=(0x9A7650, 0x35261A, 0xEFE3CF), cheek=(0.48, 1.0), snout=0.1, ears=(0.5, 1.08, 0.45, 0.12), hair=2.0, stout=0.95, nose=0xA8695A, tuft=1.0))


def yarn(middle, color, size, seed):
    """Wound around itself, with a loose end."""
    chance, wool = np.random.default_rng(seed), plastic("wool", color, 0.8)
    put(primitive("ball", "yarn", wool, detail=4), middle, size * 0.93)
    for bundle in range(22):
        way = Vector(chance.normal(0, 1, 3)).normalized()
        a = way.orthogonal().normalized()
        b = way.cross(a)
        for k in range(-4, 5):
            off = k * 0.075 * size
            r = math.sqrt(size * size - off * off) * (0.95 + 0.003 * bundle)
            cord([Vector(middle) + way * off + (a * math.cos(t) + b * math.sin(t)) * r for t in np.linspace(0, math.tau, 13)], 0.055 * size, wool)
    x, y, z = middle
    cord([(x - 0.6 * size, y - 0.8 * size, z - 0.75 * size), (x - 1.0 * size, y - 1.25 * size, 4.95), (x - 0.3 * size, y - 1.55 * size, 4.9), (x + 0.5 * size, y - 1.3 * size, 4.95), (x + 1.0 * size, y - 1.55 * size, 4.9)], 0.05 * size, wool)


def marked(limbs, places, ways, tones, noise, dorsal, kind, stripes=1.75):
    """The coat of a tabby: a dark line along its back, stripes down from it, rings on legs and tail, pale below. - dorsal: the way to its back."""
    base, stripe, white = tones
    number, far, share, way, out = limbs.find(places)
    x, y, z = places.T
    wobble = noise(x * 0.35, y * 0.35 + z * 0.3, 2)
    back = (out * dorsal).sum(axis=1)
    body = number == limbs.number("spine")
    lines = np.sin(far * stripes + 1.5 * wobble + 1.1 * (1 - back))
    broken = 0.35 * noise(x * 0.9 + 5, y * 0.9 + z, 2)
    dark = smooth(0.15, 0.75, lines + broken) * smooth(-0.75, -0.1, back)
    dark = np.maximum(dark, smooth(0.86, 0.97, back + 0.05 * wobble))
    rings = smooth(0.1, 0.6, np.sin(far * 2.1 + 0.8 * wobble) + broken)
    dark = np.where(body, dark, rings * 0.9)
    tail = number == limbs.number("tail")
    dark = np.where(tail, np.maximum(dark, smooth(0.86, 0.94, share)), dark)
    color = mixed(base, base * np.array([0.8, 0.72, 0.62]), 0.45 + 0.7 * noise(x * 0.8, y * 0.8 + z, 2))
    if kind["pattern"] == "tabby":
        color = mixed(color, stripe, dark * 0.95)
    elif kind["pattern"] == "points":
        # Its legs and tail are dark where they are cool.
        color = mixed(base, base * np.array([0.8, 0.7, 0.58]), 0.2 + 0.5 * noise(x * 0.4, y * 0.4 + z, 2) + 0.4 * smooth(0.2, 0.9, back))
        color = mixed(color, stripe, np.where(tail, smooth(-0.1, 0.2, share), np.where(body, 0.0, smooth(0.5, 0.85, share))))
    else:
        color = mixed(base, stripe, 0.15 + 0.6 * noise(x * 0.5, y * 0.5 + z * 0.5, 3))
    belly = np.where(body, smooth(-0.35, -0.8, back), 0.0)
    return mixed(color, white, belly), number, share, way, out, back


def body_of(limbs, tones, noise, dorsal, seed, kind, long=1.1, socks=0.8):
    thing = limbs.clay.mesh("cat", painted("cat", rough=0.7))
    places, ways = points_of(thing)
    along = dorsal(places)
    color, number, share, way, out, back = marked(limbs, places, ways, tones, noise, along, kind)
    legs = np.isin(number, [n for n, name in enumerate(limbs.lines) if "leg" in name])
    if "chest" in limbs.lines:
        color = mixed(color, tones[2] * 0.96, (number == limbs.number("chest")) * 1.0)
    if socks and kind["pattern"] == "tabby":
        color = mixed(color, tones[2], legs * smooth(socks - 0.06, socks + 0.05, share + 0.05 * noise(places[:, 0], places[:, 1], 1)))
    paint(thing.data, color * 0.7)
    flow = way - np.where(legs | (number == limbs.number("tail")), 0, 0.45)[:, None] * along
    size = long * kind["hair"] * np.where(legs, 0.55 - 0.25 * smooth(0.7, 1, share), 1.0) * np.where(number == limbs.number("tail"), 1.15, 1.0)
    coat(thing, Matrix.Identity(4), color, flow, size, dense=420 / max(kind["hair"], 1) ** 0.6, thick=0.013, lift=0.42, seed=seed, lit=0.1, lock=0.3 * max(kind["hair"], 1) ** 0.5)


def ring(a, r=1.0):
    return 4.5 * r * math.cos(math.radians(a)), 0.5 + 4.3 * r * math.sin(math.radians(a))


CURLED = [
    ("spine", [(*ring(a), z, r) for a, z, r in ((-28, 8.2, 2.2), (0, 7.7, 2.8), (32, 7.6, 3.0), (66, 7.6, 2.95), (100, 7.5, 2.9), (134, 7.4, 3.0), (168, 7.3, 3.1), (200, 7.0, 2.9), (222, 6.4, 2.2))], 0.8),
    ("hind leg", [(-3.6, 0.6, 8.3, 2.5), (-3.0, -2.2, 8.0, 2.4), (-2.4, -4.6, 6.8, 1.5), (-0.6, -5.7, 6.0, 1.1), (1.4, -5.8, 5.9, 1.2)], 0.45),
    ("fore leg", [(4.0, -1.0, 7.0, 1.7), (4.6, -3.6, 6.4, 1.25), (4.2, -5.6, 6.0, 1.1), (3.4, -6.1, 6.0, 1.15)], 0.4),
    ("chest", [(3.4, -2.4, 6.6, 1.9), (2.2, -4.2, 6.2, 1.7), (0.6, -4.6, 5.8, 1.2)], 0.5),
    ("tail", [(-4.7, -2.4, 6.3, 1.45), (-5.4, -4.6, 6.0, 1.3), (-4.4, -7.0, 5.8, 1.25), (-1.6, -8.1, 5.8, 1.2), (1.6, -8.0, 5.8, 1.1), (4.4, -7.4, 5.8, 0.85)], 0.15)]


def coil(clay, move, size, brush=1.0):
    """Nose to tail. - brush: how thick the tail is. - Returns: the limbs, and the way to its back, which is the outer side."""
    limbs = Limbs(clay, move)
    for name, line, soft in CURLED:
        limbs.add(name, [(x, y, z, r * (brush if name == "tail" else 1)) for x, y, z, r in line], soft)
        if name == "spine":
            clay.ball(move(np.array([(0, 0.6, 6.0, 0)], dtype=float))[0, :3], (3.8 * size, 3.4 * size, 2.2 * size), 1.2)
        if "leg" in name:
            limbs.paw(name)
    center = np.append(move(np.array([(0, 0.6, 0, 0)], dtype=float))[0, :2], 5.0)

    def dorsal(places):
        way = places - center
        way[:, 2] *= 0.5
        return way / np.maximum(np.linalg.norm(way, axis=1), 1e-6)[:, None]

    return limbs, dorsal


def curled(middle, name, seed, size, flip=1, way=0.0):
    """- way: how far it is turned."""
    kind = KINDS[name]
    tones, noise = [tone(c) for c in kind["tones"]], Noise(seed)
    mx, my = middle
    half = 10 * size + 1

    def move(p):
        q = turned(p * np.array([flip, 1, 1, 1]), way)
        q[:, 0], q[:, 1], q[:, 2], q[:, 3] = mx + q[:, 0] * size, my + q[:, 1] * size, 4.4 + (p[:, 2] - 4.4) * size, p[:, 3] * size * kind["stout"]
        return q

    clay = Clay((mx - half, max(my - half, -10.5), 3), (mx + half, min(my + half, 10.5), 15), 0.1)
    limbs, dorsal = coil(clay, move, size)
    body_of(limbs, tones, noise, dorsal, seed, kind, long=1.1 * size**0.5)
    r = 4.26 * size
    place = move(np.array([(1.1, -2.1, 9.2, 0)], dtype=float))[0, :3]
    head(facing(place, r, pitch=12, yaw=-8 * flip, roll=-13 * flip, way=way), tones, r, seed, kind)


# In the directions of its face: right, up, and out. Half its width is 1.


def head(matrix, tones, r, seed, kind):
    base, stripe, white = tones
    noise, (out, large), dz = Noise(seed + 5), kind["cheek"], kind["snout"]
    clay = Clay((-1.4, -1.3, -1.2), (1.4, 1.4, 1.6), 0.032)
    clay.ball((0, 0.06, 0), (0.9, 0.8, 0.84), 0.1)
    for side in (-1, 1):
        clay.ball((out * side, -0.24, 0.22), (0.44 * large, 0.42 * large, 0.46), 0.25)
        # The eyeball under its lid.
        clay.ball((0.4 * side, 0.03, 0.56), (0.25, 0.22, 0.24), 0.1)
    clay.cord([(0, 0.36, 0.62, 0.24), (0, 0.06, 0.8 + 0.6 * dz, 0.18), (0, -0.2, 0.98 + dz, 0.14)], 0.22)
    clay.ball((0, -0.6, 0.74 + 0.7 * dz), (0.22, 0.17, 0.2), 0.12)
    for side in (-1, 1):
        clay.ball((0.165 * side, -0.41, 0.9 + 0.9 * dz), (0.22 * large**0.5, 0.17, 0.19), 0.06)
    thing = clay.mesh("head", painted("head", rough=0.7))
    thing.matrix_world = matrix
    places, ways = points_of(thing)
    x, y, z = places.T
    side, flat = np.abs(x), np.stack([np.abs(x), y], axis=1)
    front = smooth(-0.1, 0.35, z)
    dark = near(flat, [(0.5, 0.26), (0.33, 0.56), (0.05, 0.3)], 0.055) * front
    for line in ([(0.33, 0.52), (0.3, 1.1)], [(0.13, 0.42), (0.12, 1.1)], [(0.52, 0.4), (0.6, 1.0)]):
        dark = np.maximum(dark, near(flat, line, 0.05))
    for line in ([(0.64, 0.06), (0.8, 0.02), (1.05, -0.02)], [(0.5, -0.2), (0.74, -0.3), (0.95, -0.24)]):
        dark = np.maximum(dark, near(flat, line, 0.05))
    color = mixed(base, base * np.array([0.8, 0.72, 0.62]), 0.35 + 0.7 * noise(x * 3, y * 3, 2))
    if kind["pattern"] == "points":
        mask = np.hypot(x * 1.05, y + 0.14) + 0.12 * noise(x * 3, y * 3, 2)
        color = mixed(mixed(base, base * np.array([0.8, 0.7, 0.58]), 0.3), stripe, smooth(0.78, 0.4, mask) * front * 0.96)
    elif kind["pattern"] == "plain":
        color = mixed(base, stripe, 0.1 + 0.5 * noise(x * 3, y * 3, 2) + 0.35 * near(flat, [(0.2, -0.02), (0.4, -0.12), (0.6, -0.02)], 0.09) * front)
    else:
        color = mixed(color, stripe, dark * 0.85)
    pale = smooth(0.42, 0.26, np.hypot(x * 0.85, (y + 0.46) * 1.25)) + smooth(-0.5, -0.66, y)
    pale = pale + 0.3 * near(flat, [(0.26, 0.13), (0.4, 0.17), (0.54, 0.12)], 0.06) + 0.5 * near(flat, [(0.22, -0.2), (0.4, -0.25), (0.58, -0.15)], 0.07)
    color = mixed(color, white, pale * {"tabby": 1.0, "plain": 0.45, "points": 0.0}[kind["pattern"]])
    paint(thing.data, color * 0.6)
    lid = lambda s, t: (s * (0.2 + 0.37 * t), -0.04 - 0.1 * math.sin(math.pi * t) + 0.035 * t)  # noqa: E731
    slit = [lid(1, t) for t in np.linspace(0, 1, 9)]
    open_ = 1 - near(flat, slit, 0.05) * front
    nose = np.hypot(x * 0.9, (y + 0.24) * 1.1)
    edge = np.hypot(x, y + 0.3)
    size = 0.95 * min(kind["hair"], 1) * (0.28 + 0.72 * smooth(0.25, 1.0, edge)) * (1 + max(kind["hair"] - 1, 0) * smooth(0.72, 1.12, edge)) * open_ * smooth(0.1, 0.17, nose)
    # Away from the nose, everywhere.
    flow = places - np.array([0, -0.22, 1.25])
    flow[:, 1] -= 0.25 * smooth(-0.3, -0.5, y)
    coat(thing, matrix, color, flow, size * r / 3.45, dense=700, thick=0.01, lift=0.26, seed=seed + 1, lock=0.16, lit=0.08)
    ink, fold, skin = plastic("lid", 0x3B2A20, 0.6), plastic("fold", 0x8A6452, 0.7), plastic("nose" + str(kind["nose"]), kind["nose"], 0.5, 0.1, 0.2)
    world = lambda p: Vector(moved(matrix, np.array(p)))  # noqa: E731

    def line(spots, widths, material, lift_=0.02):
        found = [onto(clay, *s) for s in spots]
        pairs = [(world(f[0] + f[1] * lift_), w * r) for f, w in zip(found, widths) if f is not None]
        if len(pairs) > 1:
            stroke([p for p, _ in pairs], [w for _, w in pairs], material)

    for s in (-1, 1):
        line([lid(s, t) for t in np.linspace(0, 1, 9)], [0.005 + 0.011 * math.sin(math.pi * t) for t in np.linspace(0.05, 0.95, 9)], ink)
        line([(0.0, -0.36), (s * 0.04, -0.43), (s * 0.13, -0.475), (s * 0.22, -0.47)], [0.006, 0.008, 0.007, 0.002], fold)
        dark = (stripe, stripe, stripe) if kind["pattern"] == "points" else tones
        ear(matrix, s, dark, r, seed, kind["ears"], kind["hair"], kind["tuft"])
    line([(0, -0.29), (0, -0.37)], [0.007, 0.006], fold)
    snout = Clay((-0.4, -0.5, 0.6), (0.4, 0.1, 1.5), 0.016)
    tip = onto(clay, 0, -0.24)[0]
    snout.cord([(-0.075, tip[1] + 0.035, tip[2] - 0.02, 0.05), (0.075, tip[1] + 0.035, tip[2] - 0.02, 0.05)], 0.03)
    snout.cord([(0, tip[1] + 0.03, tip[2], 0.055), (0, tip[1] - 0.055, tip[2] - 0.01, 0.028)], 0.05)
    snout.mesh("nose", skin).matrix_world = matrix
    chance, hair = np.random.default_rng(seed), plastic("whisker", 0xFFFDF8, 0.35)
    for s in (-1, 1):
        for k in range(5):
            root = onto(clay, s * (0.2 + 0.05 * (k % 2)), -0.33 - 0.045 * k)
            if root is None:
                continue
            a = 0.3 - 0.2 * k + chance.normal(0, 0.05)
            long = 0.95 + 0.25 * math.sin(k)
            places_ = [root[0] + np.array([s * long * t * math.cos(a), long * t * math.sin(a) - 0.18 * t * t, 0.14 * t - 0.42 * t * t]) for t in (0, 0.35, 0.7, 1)]
            stroke([world(p) for p in places_], [0.0085 * r, 0.0075 * r, 0.005 * r, 0.0015 * r], hair)


def ear(matrix, s, tones, r, seed, shape=USUAL["ears"], hair_=1.0, tip=0.0, skins=(0xE9A08F, 0xB9655C), thick=0.05, up=None):
    """Stands on the corner of its head and is open to the front."""
    base, stripe, white = tones
    ts = np.linspace(0, 1, 12)
    apart, high, broad, out = shape
    up = 0.06 + 0.8 * math.sqrt(1 - (apart / 0.9) ** 2) - 0.2 if up is None else up
    spine = [(s * (apart + out * t), up + high * t, 0.1 + 0.02 * t - 0.1 * t * t) for t in ts]
    lean = np.array([0.93, -0.3 * s, 0.22 * -s]) if s > 0 else np.array([0.93, 0.3, 0.22])
    lean = lean / np.linalg.norm(lean)
    widths = [broad * (1 - t) ** 0.72 * (1 + 0.25 * t) + 0.012 for t in ts]
    cups = [0.56 * broad * (1 - t) ** 0.6 for t in ts]
    thing, marks = flap("ear", spine, [lean] * len(ts), widths, cups, thick, painted("ear", rough=0.6))
    thing.matrix_world = matrix
    t, across, front = marks.T
    inner = front * smooth(0.92, 0.72, np.abs(across)) * smooth(0.97, 0.85, t)
    skin = mixed(tone(skins[0]), tone(skins[1]), smooth(0.45, 0.0, t) + 0.5 * smooth(0.5, 0.0, np.abs(across)))
    outer = mixed(base, stripe, 0.25 + 0.5 * smooth(0.6, 1, t))
    paint(thing.data, mixed(outer * 0.7, skin, inner))
    places, _ = points_of(thing)
    way = np.tile(np.array(spine[-1]) - np.array(spine[0]), (len(places), 1))
    k = r / 3.45
    coat(thing, matrix, outer, way, np.where(inner > 0.3, 0.0, 0.5) * k * (hair_**0.5 + 2.6 * tip * smooth(0.72, 0.95, t)), dense=600, thick=0.01, lift=0.22, seed=seed + 2 + s, lock=0.12)
    # The long pale hairs that grow over the opening, from its inner edge.
    tuft = front * (smooth(-0.35, -0.8, across * s) + 0.4 * smooth(0.6, 0.9, across * s)) * smooth(0.6, 0.35, t)
    over = way * 0.6 + np.array([s * 0.55, 0, 0.35]) * np.where(across * s < 0, 1, -0.6)[:, None]
    coat(thing, matrix, np.tile(mixed(white, base, np.array(0.12)), (len(places), 1)), over, 1.5 * k * hair_**0.4 * (tuft > 0.3), dense=110, thick=0.009, lift=0.5, seed=seed + 7 + s, lock=0.3)
