"""Four kinds of dogs: their heads, their coats and their collars."""
import math

import numpy as np
from mathutils import Matrix, Vector

from cat import ear as standing
from common import *  # noqa: F403
from food import mixed, points_of
from fur import coat, curve, flap, moved, near, onto, stroke

GROUND = 4.2


# What makes each kind another dog than the first. - skull: how wide, high and deep its head is. - muzzle: how wide. - ears: falling ones as (how long, how
# wide), standing ones as in a cat. - hair: how long. - tail: whether it lies curled over the back.
USUAL = dict(skull=(0.8, 0.68, 0.84), muzzle=1.0, fall=(1.0, 1.0), ears=None, hair=1.0, stout=1.0, eye=0x4A2410, pattern="hound", tail=False)
KINDS = dict(
    beagle=dict(USUAL, tones=(0x2B2422, 0xA5683A, 0xF6F0E6), collar=0xC8302A),
    golden=dict(USUAL, tones=(0xC98A44, 0xE3B674, 0xF7E6C4), collar=0x2E7D5B, skull=(0.87, 0.7, 0.86), muzzle=1.14, fall=(0.7, 0.95), hair=2.1, pattern="golden", eye=0x3A1C0E),
    husky=dict(USUAL, tones=(0x3E434C, 0x8C9098, 0xF7F6F3), collar=0x2F62B0, skull=(0.84, 0.68, 0.84), muzzle=0.9, ears=(0.44, 0.78, 0.36, 0.1), hair=1.9, pattern="husky", eye=0x74BDF0, tail=True),
    corgi=dict(USUAL, tones=(0xB9672C, 0xD08A48, 0xFAF4E9), collar=0xE0A92E, skull=(0.86, 0.68, 0.84), muzzle=0.86, ears=(0.5, 0.86, 0.37, 0.24), hair=1.35, stout=1.03))


def ball(middle, color, seed, size=2.7):
    """Made of rubber, with two pale lines around it."""
    x, y = middle
    rubber = plastic("rubber" + str(color), color, 0.35, 0.3)
    at_ = Vector((x, y, GROUND + size - 0.15))
    put(primitive("ball", "ball", rubber, detail=5), at_, size)
    way = Vector((0.5, -0.45, 0.75)).normalized()
    a = way.orthogonal().normalized()
    b = way.cross(a)
    band = plastic("band", 0xFFF6E4, 0.4, 0.2)
    for off in (0.34, -0.34):
        r = math.sqrt(1 - off * off) * size
        cord([at_ + way * off * size + (a * math.cos(t) + b * math.sin(t)) * (r - 0.03) for t in np.linspace(0, math.tau, 17)], 0.13, band)


def hound(limbs, tones, noise, dorsal, seed, kind, long=0.62):
    """Three colors: a dark back that turns brown where it ends, and white legs, belly, neck and end of the tail."""
    saddle, brown, white = tones
    thing = limbs.clay.mesh("dog", painted("dog", rough=0.6))
    places, _ = points_of(thing)
    up = dorsal(places)
    number, far, share, way, out = limbs.find(places)
    x, y, z = places.T
    wobble = noise(x * 0.4, y * 0.4 + z * 0.4, 2)
    back = (out * up).sum(axis=1)
    named = lambda word: np.isin(number, [n for n, name in enumerate(limbs.lines) if word in name])  # noqa: E731
    legs, hind, tail, body = named("leg"), named("hind"), named("tail"), named("spine")
    fringe = mixed(brown, brown * np.array([0.8, 0.72, 0.65]), 0.4 + 0.8 * noise(x * 0.8, y * 0.8 + z, 2))
    # On a leg the dark ends first, then the brown.
    depth = np.where(body, back + 0.22 * wobble, np.where(hind, 0.95 - 3.0 * share, 0.55 - 3.4 * share) + 0.25 * wobble)
    color = mixed(np.tile(white, (len(places), 1)), fringe, smooth(-0.42, -0.2, depth))
    color = mixed(color, saddle, smooth(-0.1, 0.25, depth) * np.where(body, smooth(0.08, 0.2, share + 0.06 * wobble), 1))
    color = mixed(color, white, body * smooth(0.1, 0.04, share + 0.03 * wobble))
    color = np.where(tail[:, None], mixed(np.tile(saddle, (len(places), 1)), white, smooth(0.72, 0.8, share + 0.04 * wobble)), color)
    if kind["pattern"] == "golden":
        color = mixed(brown, saddle, 0.35 + 0.8 * noise(x * 0.5, y * 0.5 + z * 0.5, 3) + 0.25 * smooth(0.3, 0.9, back))
        color = mixed(color, white, np.where(body, 0.0, np.where(tail, 0.5 * smooth(0.3, 1.0, share), 0.75 * smooth(0.35, 0.9, share))))
    paint(thing.data, color * 0.75)
    flow = way - np.where(legs | tail, 0, 0.35)[:, None] * up
    size = long * kind["hair"] * np.where(legs, 0.75 - 0.45 * smooth(0.45, 1, share), np.where(tail, 1.25, 1.0))
    coat(thing, Matrix.Identity(4), color, flow, size, dense=320 / kind["hair"] ** 0.5, thick=0.015, lift=0.24 + 0.12 * (kind["hair"] - 1), seed=seed, lock=0.24 * kind["hair"] ** 0.8, lit=0.16)


def collar(line, k, color, hair_=1.0):
    """Around its neck, the second point of its back."""
    middle, way = Vector(line[k, :3]), Vector(line[k + 1, :3] - line[k - 1, :3]).normalized()
    a = way.orthogonal().normalized()
    b, r = way.cross(a), line[k, 3] + 0.42 + 0.22 * (hair_ - 1)
    cloth = plastic("collar" + str(color), color, 0.8)
    for off in np.linspace(-0.4, 0.4, 7):
        cord([middle + way * off + (a * math.cos(t) + b * math.sin(t)) * r for t in np.linspace(0, math.tau, 17)], 0.15, cloth)


# In the directions of its face: right, up, and out along the muzzle. Half its width, without the ears, is about 0.8.


def head(matrix, tones, r, seed, kind, awake):
    saddle, brown, white = tones
    noise = Noise(seed + 5)
    clay = Clay((-1.2, -1.2, -1.2), (1.2, 1.2, 1.9), 0.032)
    m = kind["muzzle"]
    clay.ball((0, 0.1, -0.12), kind["skull"], 0.1)
    for s in (-1, 1):
        clay.ball((0.42 * s, -0.16, 0.2), (0.38, 0.4, 0.44), 0.25)
        clay.ball((0.26 * s, 0.28, 0.42), (0.24, 0.18, 0.24), 0.2)
    # The muzzle: a short square box with soft lips.
    clay.cord([(0, 0.02, 0.5, 0.36 * m), (0, -0.14, 0.9, 0.27 * m), (0, -0.17, 1.24, 0.23 * m)], 0.2)
    clay.ball((0, -0.46, 0.84), (0.25 * m, 0.17, 0.38), 0.12)
    for s in (-1, 1):
        clay.ball((0.19 * m * s, -0.31, 1.02), (0.2 * m, 0.22, 0.34), 0.1)
        if awake:
            clay.ball((0.4 * s, 0.1, 0.72), (0.13, 0.11, 0.12), 0.1, cut=True)
        else:
            clay.ball((0.39 * s, 0.1, 0.5), (0.2, 0.17, 0.2), 0.12)
    thing = clay.mesh("head", painted("head", rough=0.6))
    thing.matrix_world = matrix
    places, _ = points_of(thing)
    x, y, z = places.T
    side = np.abs(x)
    wobble = noise(x * 2.5, y * 2.5 + z, 2)
    # From the nose, 0, over the eyes to the crown, 90.
    high = np.degrees(np.arctan2(y + 0.12, z - 0.1))
    color = mixed(brown, brown * np.array([0.8, 0.72, 0.65]), 0.35 + 0.7 * wobble)
    color = mixed(color, saddle, 0.5 * smooth(45, 85, high + 14 * wobble) * smooth(0.02, 0.2, side))
    color = mixed(color, brown + (1 - brown) * 0.22, 0.6 * smooth(0.17, 0.08, np.hypot(side - 0.3, (y - 0.33) * 1.3)) * (z > 0.3))
    wide = np.interp(high, [-20, 8, 18, 28, 50, 72, 80], [0.7, 0.42, 0.17, 0.07, 0.05, 0.035, 0.0]) + 0.025 * wobble
    pale = smooth(wide + 0.05, wide - 0.02, np.abs(x - 0.015 * np.sin(high / 9))) * (z > -0.1)
    color = mixed(color, white, np.maximum(pale, smooth(-0.34, -0.46, y + 0.05 * wobble)))
    if kind["pattern"] == "golden":
        color = mixed(brown, saddle, 0.3 + 0.7 * wobble + 0.35 * smooth(0.2, 0.0, side) * smooth(25, 60, high))
        light = np.maximum(0.7 * smooth(0.62, 0.35, np.hypot(side, (y + 0.3) * 1.1)) * (z > 0.3), 0.55 * smooth(0.2, 0.08, np.hypot(side - 0.3, (y - 0.32) * 1.3)))
        color = mixed(color, white, np.maximum(light, 0.6 * smooth(-0.3, -0.5, y)))
    elif kind["pattern"] == "husky":
        # A dark cap that comes down between the eyes, and two pale spots over them.
        cap = smooth(40, 50, high + 9 * wobble + 20 * smooth(0.2, 0.04, side)) * smooth(-0.35, 0.05, y)
        cap = np.maximum(cap, smooth(0.6, 0.72, side + 0.05 * wobble) * smooth(-0.2, 0.02, y))
        cap = np.maximum(cap, 0.35 * smooth(0.1, 0.04, side) * (high > 12) * (z > 0.3))
        cap = cap * (1 - 0.95 * smooth(0.17, 0.09, np.hypot((side - 0.27) * 0.9, (y - 0.36) * 1.25)) * (z > 0.2))
        color = mixed(np.tile(white, (len(places), 1)), mixed(saddle, brown, 0.3 * wobble), cap)
    color = color * (1 - 0.13 * smooth(0.1, 0.6, noise(x * 9 + 3, y * 9 + z * 5, 1)))[:, None]
    paint(thing.data, color * 0.7)
    spots = [np.array((0.4 * s, 0.1)) for s in (-1, 1)]
    lid = lambda s, t: (s * (0.25 + 0.3 * t), 0.09 - 0.055 * math.sin(math.pi * t) - 0.03 * t)  # noqa: E731
    flat = np.stack([side, y], axis=1)
    if awake:
        gap = np.min([np.hypot((x - e[0]) / 1.2, y - e[1]) for e in spots], axis=0)
        bare = np.where(z > 0.3, smooth(0.11, 0.15, gap), 1)
    else:
        bare = 1 - near(flat, [lid(1, t) for t in np.linspace(0, 1, 7)], 0.045) * (z > 0.3)
    tip = onto(clay, 0, -0.1)[0]
    nose = np.sqrt((x / 1.2) ** 2 + (y - tip[1]) ** 2 + (z - tip[2]) ** 2)
    size = 0.55 * (0.55 + 0.45 * smooth(0.9, 0.1, z)) * (1 + (kind["hair"] - 1) * smooth(0.45, 0.95, np.hypot(x, y * 0.8)) * smooth(0.7, 0.2, z)) * bare * smooth(0.15, 0.2, nose)
    flow = places - np.array([0, -0.05, 1.8])
    flow[:, 1] -= 0.3 * smooth(-0.15, -0.4, y)
    coat(thing, matrix, color, flow, size * r / 3.7, dense=420, thick=0.012, lift=0.2, seed=seed + 1, lock=0.14, lit=0.1)
    world = lambda p: Vector(moved(matrix, np.array(p, dtype=float)))  # noqa: E731
    ink = plastic("rim", 0x1A0F0C, 0.4, 0.2)

    def line(spots_, widths, material, lift=0.012):
        found = [onto(clay, *s) for s in spots_]
        pairs = [(world(f[0] + f[1] * lift), w * r) for f, w in zip(found, widths) if f is not None]
        if len(pairs) > 1:
            stroke([p for p, _ in pairs], [w for _, w in pairs], material)

    for s, e in zip((-1, 1), spots):
        if kind["ears"]:
            shade = (saddle, saddle * 0.8, white)
            standing(matrix, s, shade, r, seed, kind["ears"], kind["hair"], skins=(0xD8C3B4, 0xA58478), thick=0.1, up=0.42)
        else:
            ear(matrix, s, tones, r, seed, kind)
        if awake:
            eye(clay, matrix, world, s, e, r, ink, kind["eye"])
        else:
            line([lid(s, t) for t in np.linspace(0, 1, 7)], [0.01 + 0.015 * math.sin(math.pi * t) for t in np.linspace(0.08, 0.92, 7)], ink)
    # The nose: broad and moist, with two holes.
    snout = Clay((-0.4, -0.5, 0.9), (0.4, 0.3, 1.9), 0.018)
    snout.cord([(-0.085, tip[1] + 0.03, tip[2] - 0.02, 0.095), (0.085, tip[1] + 0.03, tip[2] - 0.02, 0.095)], 0.05)
    snout.cord([(0, tip[1] + 0.02, tip[2], 0.09), (0, tip[1] - 0.09, tip[2] - 0.01, 0.05)], 0.06)
    for s in (-1, 1):
        snout.ball((0.095 * s, tip[1] - 0.005, tip[2] + 0.08), (0.04, 0.03, 0.06), 0.02, cut=True)
    snout.mesh("nose", plastic("nose", 0x1D1413, 0.33, 0.45)).matrix_world = matrix
    line([(0, tip[1] - 0.1), (0, tip[1] - 0.2)], [0.012, 0.01], ink)
    for s in (-1, 1):
        line([(0, tip[1] - 0.2), (0.07 * s, tip[1] - 0.3), (0.2 * s, tip[1] - 0.35), (0.33 * s, tip[1] - 0.3)], [0.01, 0.013, 0.012, 0.004], ink)


def eye(clay, matrix, world, s, e, r, ink, iris):
    """Dark and wet, and it looks up at whoever types: some white shows below."""
    size = 0.115
    place = onto(clay, e[0], e[1])[0] + np.array([0, 0, -0.02])
    put(primitive("ball", "white", plastic("white", 0xE9DED3, 0.1, 1.0), detail=5), world(place), size * r)
    sight = (Vector(TOWARD) * 0.9 + Vector(UP) * 0.28 + Vector(moved(matrix, np.array([0, 0.0, 0.35]), True)).normalized() * 0.35).normalized()
    for part, color, deep in ((0.106, iris, 0.042), (0.058, 0x070304, 0.078)):
        put(primitive("ball", "iris", plastic("iris", color, 0.05, 1.0), detail=4), world(place) + sight * deep * r, (part * r, part * r, (size - deep + (0.004 if part > 0.1 else 0.012)) * r), sight)
    window = (sight + Vector((-0.3, 0, 0)) + Vector(UP) * 0.16).normalized()
    put(primitive("ball", "shine", plastic("shine", 0xFFFFFF, 0.3, glow=1.2), detail=3), world(place) + window * (size + 0.01) * r, 0.022 * r)
    ring = []
    for a in np.linspace(0, math.tau, 17)[:-1]:
        q = (e[0] + 0.125 * math.cos(a), e[1] + (0.075 if math.sin(a) > 0 else 0.09) * math.sin(a) - 0.012 * math.cos(a) * s)
        found = onto(clay, *q)
        ring.append(world(found[0] * 0.5 + (place + np.array([q[0] - e[0], q[1] - e[1], 0.06])) * 0.5))
    stroke(ring, [(0.011 + 0.01 * max(math.sin(a), 0)) * r for a in np.linspace(0, math.tau, 17)[:-1]], ink)
    strands[ink.name].splines[-1].use_cyclic_u = True


def ear(matrix, s, tones, r, seed, kind):
    """Broad and soft. It begins behind the eye, falls beside the cheek, and its end lies on the ground."""
    saddle, brown, white = tones
    ts = np.linspace(0, 1, 18)
    long, broad = kind["fall"]
    line = curve([(0.56 * s, 0.5, 0.0, 1), (0.84 * s, 0.38, 0.1, 1), (1.03 * s, 0.02, 0.3, 1), (1.12 * s, -0.36, 0.5, 1), (1.18 * s, -0.62, 0.72, 1)], 0.02)
    line = line[: int(len(line) * long)]
    spine = [line[int(t * (len(line) - 1)), :3] for t in ts]
    # It lies flat over the cheek: one sees its broad side, from above and a little from outside.
    above = np.linalg.inv(np.array(matrix)[:3, :3]) @ TOWARD
    above = above / np.linalg.norm(above) + np.array([0.45 * s, 0, 0])
    across = [np.cross(way, above) for way in np.gradient(np.array(spine), axis=0)]
    across = [a / np.linalg.norm(a) for a in across]
    widths = [broad * (0.2 + 0.2 * math.sin(math.pi * min(t * 0.72, 1)) ** 1.1) * math.sqrt(max(1 - t**5, 0.0)) + 0.012 for t in ts]
    thing, marks = flap("ear", spine, across, widths, [-0.1 - 0.05 * t for t in ts], 0.09, painted("ear", rough=0.6))
    thing.matrix_world = matrix
    t, over, _ = marks.T
    color = mixed(brown * np.array([0.8, 0.72, 0.64]), saddle * 0.6 + brown * 0.3, smooth(0.15, 0.6, t) * smooth(1.1, 0.5, np.abs(over)))
    if kind["pattern"] == "golden":
        color = mixed(saddle, saddle * np.array([0.82, 0.72, 0.6]), smooth(0.2, 0.9, t))
    paint(thing.data, color * 0.8)
    places, _ = points_of(thing)
    way = np.gradient(np.array(spine), axis=0)[np.round(t * (len(ts) - 1)).astype(int)]
    coat(thing, matrix, color, way, np.full(len(places), 0.5 * kind["hair"] ** 0.8 * r / 3.7), dense=380, thick=0.013, lift=0.18, seed=seed + 2 + s, lock=0.14, lit=0.12)
