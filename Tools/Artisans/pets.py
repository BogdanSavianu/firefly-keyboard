"""Cats and dogs in a bed that is the key. A longer key has more of them."""
import math

import numpy as np
from mathutils import Matrix

import cat as cats
import dog as dogs
from cat import CURLED, coil
from common import *  # noqa: F403
from food import dress, fine, mixed, points_of, puck, tone
from fur import Limbs, coat, facing, turned

RIM, PAD = 1.0, 4.2


def bed(cap, look):
    """A plush edge around a cushion of short wool."""
    noise, half = Noise(look["seed"]), cap.width / 2
    outer = Clay((-half - 1, -10, -1), (half + 1, 10, 8), fine(cap))
    puck(outer, (-half + 0.25, half - 0.25), (-8.85, 8.25), (0, 5.3), 3.0, 1.2, 1.3)
    puck(outer, (-half + RIM + 0.15, half - RIM - 0.15), (-7.85, 7.25), (3.4, 9.0), 2.3, 0.6, 0.6, 0.4, cut=True)
    cloth, wool = tone(look["cloth"]), tone(look["wool"])
    colors = lambda p, n: mixed(cloth, cloth * 0.72, 0.35 + 0.9 * noise(p[:, 0] * 0.5, p[:, 1] * 0.5 + p[:, 2], 3))  # noqa: E731
    side = dress(outer.mesh("cloth", painted("cloth", rough=0.95)), colors, lambda p, n: 0.1 * noise(p[:, 0] * 0.7, p[:, 1] * 0.7 + p[:, 2] * 0.3, 3))
    p, n = points_of(side)
    a = 5 * noise(p[:, 0] * 0.6, p[:, 1] * 0.6 + p[:, 2] * 0.6, 2)
    brushed = np.stack([0.5 * np.cos(a), 0.5 * np.sin(a) - 0.3, np.full(len(p), -0.5)], axis=1)
    coat(side, Matrix.Identity(4), colors(p, n) * 1.25, brushed, np.full(len(p), 0.26), dense=170, thick=0.017, lift=0.8, seed=look["seed"] + 4, lock=0.8, lit=0.1)
    step, corner = 0.25, 2.3
    xs, ys = np.arange(-half, half + step, step), np.arange(-9.0, 9.0, step)
    x, y = np.meshgrid(xs, ys)
    qx, qy = np.abs(x) - (half - RIM - corner), np.abs(y + 0.3) - (7.65 - corner)
    far = corner - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0)
    z = PAD - 0.05 + 0.2 * noise(x * 0.35, y * 0.35, 3) + 0.4 * smooth(1.6, 0.0, far)
    pad, keep = surface("wool", xs, ys, z, far > -0.45, plastic("under", look["wool"], 0.9))
    x, y = x[keep], y[keep]
    a = 9 * noise(x * 0.9, y * 0.9, 2)
    tones = mixed(wool, wool * 0.8, 0.4 + 0.8 * noise(x * 1.3, y * 1.3, 2))
    coat(pad, Matrix.Identity(4), tones, np.stack([np.cos(a), np.sin(a), 0 * a], axis=1), np.full(len(x), 0.55), dense=150, thick=0.022, lift=1.0, seed=look["seed"], lock=1.2, lit=0.1)


def lying(middle, size, flip, stout, way, points, long=10):
    """Moves a body that is drawn for a square key to where it lies."""
    mx, my = middle
    half = long * size + 1

    def move(p):
        q = turned(p * np.array([flip, 1, 1, 1]), way)
        q[:, 0], q[:, 1], q[:, 2], q[:, 3] = mx + q[:, 0] * size, my + q[:, 1] * size, PAD + (p[:, 2] - 4.4) * size, p[:, 3] * size * stout
        return q

    clay = Clay((mx - half, max(my - half, -10.5), 3), (mx + half, min(my + half, 10.5), 15), 0.075)
    limbs = Limbs(clay, move)
    for name, line, soft in points:
        limbs.add(name, line, soft)
    for name in limbs.lines:
        if "leg" in name:
            limbs.paw(name, 0.95)
    return limbs, move


def both(name, line, soft):
    return [(name + " left", [(-x, y, z, r) for x, y, z, r in line], soft), (name + " right", line, soft)]


UPWARD = lambda places: np.tile(np.array([0, 0.12, 0.993]), (len(places), 1))  # noqa: E731

LOAF = [
    ("spine", [(0, -1.6, 7.4, 2.9), (0, 0.4, 8.0, 3.7), (0, 2.8, 8.0, 4.0), (0, 4.8, 7.2, 3.5), (0, 6.0, 6.6, 2.6)], 1.0),
    *both("hind leg", [(2.4, 4.4, 7.0, 2.6), (3.7, 2.4, 6.6, 2.6), (4.2, 0.2, 5.9, 1.7), (4.0, -1.4, 5.5, 1.15)], 0.7),
    *both("fore leg", [(2.4, -0.8, 6.6, 2.1), (2.3, -3.4, 6.0, 1.5), (1.75, -5.7, 5.6, 1.15), (1.6, -6.5, 5.55, 1.25)], 0.6),
    ("chest", [(0, -1.0, 6.8, 2.9), (0, -3.8, 6.2, 2.2)], 0.8),
    ("tail", [(1.6, 6.6, 6.2, 1.2), (4.6, 5.6, 5.8, 1.2), (6.3, 3.0, 5.6, 1.15), (6.6, 0.0, 5.6, 1.1), (5.9, -2.8, 5.6, 1.05), (4.6, -4.4, 5.6, 0.8)], 0.15)]


# On its back and stretched: an arm over its head, the other on its chest, its hind legs apart. Its head is at the top.
BELLY = [
    ("spine", [(-0.5, 3.6, 7.2, 2.3), (0, 1.4, 7.4, 2.9), (0.4, -1.4, 7.4, 3.2), (0.3, -4.2, 7.3, 3.3), (-0.4, -6.2, 7.0, 2.7)], 0.9),
    ("fore leg left", [(-1.9, 2.8, 7.6, 1.6), (-4.9, 4.4, 7.6, 1.25), (-6.9, 6.6, 7.2, 1.05), (-7.7, 9.0, 6.9, 1.15)], 0.5),
    ("fore leg right", [(1.9, 2.4, 8.4, 1.6), (3.7, 1.0, 9.6, 1.25), (2.8, -0.8, 10.5, 1.05), (1.7, -1.4, 10.7, 1.1)], 0.35),
    ("hind leg left", [(-1.7, -5.2, 7.8, 2.4), (-4.2, -6.4, 8.8, 2.0), (-5.2, -8.8, 8.2, 1.25), (-4.7, -10.8, 7.8, 1.2)], 0.6),
    ("hind leg right", [(1.8, -5.4, 7.7, 2.4), (3.9, -7.4, 8.2, 2.0), (4.2, -10.2, 7.2, 1.25), (3.9, -12.2, 6.9, 1.2)], 0.6),
    ("tail", [(-0.4, -7.6, 6.2, 1.2), (0.4, -10.0, 5.7, 1.2), (2.0, -13.0, 5.6, 1.15), (4.8, -14.0, 5.6, 1.05), (7.0, -12.6, 5.6, 0.8)], 0.15)]
# A dog on its back, all paws in the air.
PAWS_UP = [
    ("spine", [(0, 3.4, 7.0, 2.1), (0, 1.2, 7.3, 2.8), (0.2, -1.4, 7.4, 3.1), (0.1, -4.0, 7.2, 3.0), (-0.2, -6.0, 6.9, 2.5)], 0.9),
    ("fore leg left", [(-1.9, 2.4, 8.2, 1.6), (-3.5, 1.3, 9.6, 1.25), (-3.1, -0.6, 10.7, 1.05), (-2.0, -1.6, 10.9, 1.15)], 0.4),
    ("fore leg right", [(1.9, 2.4, 8.2, 1.6), (3.9, 2.0, 9.3, 1.25), (4.7, 0.1, 10.4, 1.05), (4.4, -1.5, 10.8, 1.15)], 0.4),
    ("hind leg left", [(-1.7, -5.0, 7.8, 2.3), (-4.3, -5.9, 8.9, 1.9), (-5.2, -7.9, 9.1, 1.2), (-4.7, -9.6, 9.0, 1.2)], 0.6),
    ("hind leg right", [(1.7, -5.0, 7.8, 2.3), (4.0, -6.3, 8.9, 1.9), (4.6, -8.5, 9.2, 1.2), (3.8, -10.0, 9.2, 1.2)], 0.6)]
# Flat on its tummy like a frog, its hind legs stretched out behind.
SPLOOT = [
    ("spine", [(0, -1.6, 6.7, 2.2), (0, 0.6, 6.9, 2.8), (0, 3.0, 7.0, 3.1), (0, 5.2, 6.7, 2.9), (0, 6.8, 6.3, 2.2)], 0.9),
    ("hind leg left", [(-1.9, 5.2, 6.5, 2.3), (-3.9, 6.9, 6.0, 1.75), (-4.5, 9.2, 5.6, 1.15), (-4.2, 11.2, 5.5, 1.2)], 0.6),
    ("hind leg right", [(1.9, 5.2, 6.5, 2.3), (3.8, 7.2, 6.0, 1.75), (4.0, 9.7, 5.6, 1.15), (3.5, 11.6, 5.5, 1.2)], 0.6),
    ("fore leg left", [(-2.3, -0.7, 6.4, 1.75), (-4.2, -2.4, 5.8, 1.25), (-5.2, -4.9, 5.5, 1.0), (-5.0, -6.8, 5.45, 1.15)], 0.5),
    ("fore leg right", [(2.3, -0.7, 6.4, 1.75), (4.0, -2.8, 5.8, 1.25), (4.6, -5.4, 5.5, 1.0), (4.2, -7.3, 5.45, 1.15)], 0.5)]


def beans(limbs, name, color):
    """The soft pads of a paw that shows its sole."""
    line, skin = limbs.lines[name], plastic("bean" + str(color), color, 0.55, 0.15)
    end, r = Vector(line[-1, :3]), line[-1, 3]
    way = Vector(line[-1, :3] - line[-4, :3])
    way.z = 0
    way.normalize()
    side, up = way.cross(Vector((0, 0, 1))), Vector((0, 0, 1))
    put(primitive("ball", "bean", skin, detail=3), end + up * r * 0.93 - way * 0.05 * r, (0.5 * r, 0.42 * r, 0.3 * r))
    for across, ahead in ((-0.72, 0.55), (-0.26, 0.92), (0.26, 0.92), (0.72, 0.55)):
        put(primitive("ball", "bean", skin, detail=3), end + side * across * r + way * ahead * r + up * 0.42 * r, 0.2 * r)


def flat_of(kind):
    tail = [(-0.4, 7.0, 6.3, 1.0), (-2.8, 7.0, 5.9, 0.9), (-5.0, 5.8, 5.6, 0.8), (-6.2, 3.8, 5.5, 0.65), (-6.4, 2.4, 5.5, 0.4)]
    if kind["tail"]:
        tail = [(-0.4, 6.4, 6.8, 1.1), (-1.8, 6.0, 8.4, 1.3), (-3.4, 4.4, 9.2, 1.4), (-4.3, 2.4, 8.8, 1.3), (-4.4, 1.0, 8.0, 0.7)]
    return [
        ("spine", [(0, -1.4, 6.9, 2.2), (0, 0.6, 7.2, 2.8), (0, 2.8, 7.4, 3.2), (0, 4.8, 7.0, 3.0), (0, 6.2, 6.5, 2.2)], 0.9),
        *both("hind leg", [(2.3, 4.4, 6.9, 2.3), (3.8, 2.8, 6.4, 1.9), (4.7, 0.9, 5.7, 1.1), (4.7, -0.5, 5.4, 1.1)], 0.6),
        *both("fore leg", [(2.4, -0.6, 6.5, 1.8), (2.7, -3.2, 5.9, 1.25), (2.1, -5.8, 5.5, 1.0), (1.9, -7.0, 5.45, 1.15)], 0.5),
        ("tail", tail, 0.2)]


def loaf(middle, name, seed, size, flip=1, way=0.0, look=0.0):
    """A cat with its paws under its chest. - look: how far it turned its head."""
    kind = cats.KINDS[name]
    tones, noise = [tone(c) for c in kind["tones"]], Noise(seed)
    limbs, move = lying(middle, size, flip, kind["stout"], way, LOAF)
    cats.body_of(limbs, tones, noise, UPWARD, seed, kind, long=size**0.5, socks=0.86)
    r = 4.4 * size
    place = move(np.array([(0, -3.9, 9.0, 0)], dtype=float))[0, :3]
    cats.head(facing(place, r, pitch=12, yaw=-3 * flip + look, roll=-4 * flip - look, way=way), tones, r, seed, kind)


def belly(middle, name, seed, size, flip=1, way=0.0, look=0.0):
    """A cat that shows its tummy."""
    kind = cats.KINDS[name]
    tones, noise = [tone(c) for c in kind["tones"]], Noise(seed)
    limbs, move = lying(middle, size, flip, kind["stout"], way, BELLY, long=15)
    # Its belly is seen in full, and pure white looked cold.
    tones = [tones[0], tones[1], tones[2] * np.array([1.0, 0.87, 0.72])]
    cats.body_of(limbs, tones, noise, lambda places: -UPWARD(places), seed, kind, long=size**0.5, socks=0.86)
    for side in ("left", "right"):
        beans(limbs, "hind leg " + side, 0x5A3A34 if kind["pattern"] == "points" else 0xE08A84)
    r = 4.3 * size
    place = move(np.array([(-0.7, 6.5, 8.2, 0)], dtype=float))[0, :3]
    cats.head(facing(place, r, pitch=-4, yaw=6 * flip + look, roll=17 * flip - look, way=way), [tone(c) for c in kind["tones"]], r, seed, kind)


def dog(middle, name, seed, size, flip=1, awake=True, way=0.0, look=0.0, pose="flat"):
    """With its chin on its paws, or as dogs lie when nothing worries them."""
    kind = dogs.KINDS[name]
    tones, noise, brush = [tone(c) for c in kind["tones"]], Noise(seed), 1.35 if kind["hair"] > 1.5 else 1.0
    tail, up, stout = 0.25 * (brush - 1), UPWARD, kind["stout"]
    if pose == "curled":
        size *= 0.94
        half = 10 * size + 1

        def move(p):
            q = turned(p * np.array([flip, 1, 1, 1]), way)
            q[:, 0], q[:, 1], q[:, 2], q[:, 3] = middle[0] + q[:, 0] * size, middle[1] + q[:, 1] * size, 4.4 + (p[:, 2] - 4.4) * size, p[:, 3] * size * stout
            return q

        limbs, up = coil(Clay((middle[0] - half, max(middle[1] - half, -10.5), 3), (middle[0] + half, min(middle[1] + half, 10.5), 15), 0.09), move, size, 0.8 * brush)
        at_, angles = (1.0, -1.7, 8.6), dict(pitch=24, yaw=-6 * flip, roll=-14 * flip)
    elif pose == "belly":
        limbs, move = lying(middle, size, flip, stout, way, [
            *PAWS_UP, ("tail", [(0, -7.2, 6.1, 1.0 * brush), (0.6, -9.6, 5.8, 0.95 * brush), (2.0, -11.6, 5.7, 0.85 * brush), (3.8, -12.6, 5.7, 0.5 * brush)], 0.2)], long=15)
        up, at_, angles = lambda places: -UPWARD(places), (0, 6.2, 8.2), dict(pitch=12, yaw=5 * flip, roll=14 * flip)
    elif pose == "sploot":
        limbs, move = lying(middle, size, flip, stout, way, [
            *SPLOOT, ("tail", [(0, 7.6, 6.6, 1.0 * brush), (0.3, 9.0, 6.9, 0.95 * brush), (1.0, 10.6, 6.6, 0.8 * brush), (1.9, 11.8, 6.2, 0.45 * brush)], 0.2)], long=15)
        at_, angles = (0, -3.0, 7.7), dict(pitch=26, yaw=3 * flip, roll=5 * flip)
    else:
        limbs, move = lying(middle, size, flip, stout, way, flat_of(kind))
        at_, angles = (0, -3.0, 7.9), dict(pitch=26, yaw=3 * flip, roll=5 * flip)
    dogs.hound(limbs, tones, noise, up, seed, kind)
    if pose != "curled":
        dogs.collar(limbs.lines["spine"], 2, kind["collar"], kind["hair"])
    if pose in ("belly", "sploot"):
        for side in ("left", "right"):
            beans(limbs, "hind leg " + side, 0x4A3530)
    r = 4.05 * size
    place = move(np.array([(*at_, 0)], dtype=float))[0, :3]
    angles["yaw"] += look
    angles["roll"] -= look
    dogs.head(facing(place, r, **angles, way=way), tones, r, seed, kind, awake)


# How each lies on a long key, one after the other. One alone is always as it was drawn first.
POSES = dict(
    golden=("flat", "belly", "sploot"), beagle=("belly", "flat", "sploot"), husky=("curled", "flat", "belly"), corgi=("sploot", "flat", "belly"),
    british=("loaf",), siamese=("loaf",), tabby=("curled",), persian=("curled",), coon=("curled",))


def print_of(name, look, size, flip, pose):
    """The ground a body takes, as circles, before it is turned."""
    if name == "toy":
        return np.array([(0, 0, 2.3), (0, -2.0, 1.2)]) if look["who"] == "cat" else np.array([(0, 0, 2.3)])
    isCat = look["who"] == "cat"
    kind = (cats if isCat else dogs).KINDS[name]
    if pose == "curled":
        # Round, so it is wider than the others.
        size, lines, head = (0.92 if isCat else 0.94) * size, CURLED, (1.1, -2.6, 4.3)
    elif isCat:
        lines, head = (BELLY, (-0.7, 6.8, 4.4)) if pose == "belly" else (LOAF, (0, -4.4, 4.4))
    elif pose == "belly":
        lines, head = [*PAWS_UP, ("tail", [(1, -10.5, 0, 1.6)], 0)], (0, 6.4, 4.2)
    else:
        lines, head = SPLOOT if pose == "sploot" else flat_of(kind), (0, -4.2, 4.0)
    hair = 0.35 * kind["hair"] ** 0.5
    spots = [(x, y, r * kind["stout"]) for _, line, _ in lines for x, y, _, r in line] + [head]
    return np.array([(flip * x * size, y * size, r * size + hair) for x, y, r in spots])


def strewn(names, look, room, big, small, seed):
    """Where everybody lies, at an angle of their own: they are pushed around until nobody lies on anybody. - Returns: how much that failed, and for
    each the name, the size, the side, the pose, the place and the angle."""
    chance = np.random.default_rng(seed)
    # Seen from the front a little, what is high up reaches further back.
    count, (wide, high, low) = len(names), (room / 2, 5.7, 7.4)
    who, prints, middles, most = [], [], np.zeros(count), np.full(count, 85.0)
    animals = [n for n in range(count) if names[n] != "toy"]
    grown = [n for n in animals if names[n][0] != "-" and names[n] not in look["loafs"]]
    # One cat in six or so shows its tummy, where there is room to stretch.
    backs = chance.choice(grown, min(max(round(len(animals) / 6), 1), len(grown)), replace=False) if look["who"] == "cat" and len(animals) > 3 else []
    seen = {}
    for n, name in enumerate(names):
        isSmall, name = name[0] == "-", name.strip("-")
        poses, turn = POSES.get(name, ("",)), seen.get(name, 0)
        seen[name] = turn + 1
        pose = "belly" if n in backs else poses[turn % len(poses)]
        size = (small if isSmall else big) * chance.uniform(0.95, 1.05) * (0.92 if pose in ("belly", "sploot") else 1)
        flip = int(chance.choice((-1, 1)))
        who.append((name, size, flip, pose))
        prints.append(print_of(name, look, size, flip, pose))
        # A long one lies along the key. A small one on its back has its head at the top.
        if pose in ("belly", "sploot") and not (isSmall and pose == "belly"):
            middles[n], most[n] = chance.choice((-90, 90)), 36
    # One in five of the others lies the other way around.
    rest = [n for n in animals if middles[n] == 0 and who[n][3] != "belly"]
    for n in chance.choice(rest, round(len(rest) / 5), replace=False) if rest else []:
        middles[n], most[n] = 180, 50
    x = np.linspace(-1, 1, count) * wide * (1 - 1 / count) + chance.normal(0, 0.8, count)
    y = chance.uniform(-2.2, 2.2, count)
    # Most look towards whoever types, more or less.
    ways = chance.normal(0, 45, count)
    for n in range(1, count):
        if abs(ways[n] - ways[n - 1]) < 28:
            ways[n] += 50 * (-1 if ways[n] > 0 else 1)
    ways = middles + np.clip(ways, -most, most)

    def lain(n, x, y, way):
        a, p = math.radians(way), prints[n]
        return np.stack([x + p[:, 0] * math.cos(a) - p[:, 1] * math.sin(a), y - 0.6 + p[:, 0] * math.sin(a) + p[:, 1] * math.cos(a), p[:, 2]], axis=1)

    now = [lain(n, x[n], y[n], ways[n]) for n in range(count)]

    def cost(n, mine):
        """Too near to somebody, or on the edge of the bed. A little closer than hair to hair is how they like it."""
        out = np.maximum(np.abs(mine[:, 0]) + mine[:, 2] - wide, 0).max() ** 2 + np.maximum(np.maximum(mine[:, 1] + mine[:, 2] - high, -mine[:, 1] + mine[:, 2] - low), 0).max() ** 2
        near = []
        for k in range(count):
            if k != n and abs(x[k] - mine[0, 0]) < 22:
                d = np.hypot(mine[:, None, 0] - now[k][None, :, 0], mine[:, None, 1] - now[k][None, :, 1]) - mine[:, None, 2] - now[k][None, :, 2]
                near.append(d.min())
                out += min(d.min() + 0.25, 0) ** 2 * 3
        return out + (0.02 * max(min(near), 0) if near else 0)

    costs = [cost(n, now[n]) for n in range(count)]
    for step in range(260 * count):
        n, heat = step % count, 1 - step / (260 * count)
        to = (x[n] + chance.normal(0, 0.15 + 1.2 * heat), y[n] + chance.normal(0, 0.1 + 0.6 * heat), middles[n] + np.clip(ways[n] - middles[n] + chance.normal(0, 2 + 10 * heat), -most[n], most[n]))
        mine = lain(n, *to)
        new, old = cost(n, mine), cost(n, now[n])
        if new < old or chance.random() < math.exp((old - new) / (0.02 + 0.25 * heat)) * (heat > 0.3):
            (x[n], y[n], ways[n]), now[n], costs[n] = to, mine, new
    total = sum(cost(n, now[n]) for n in range(count))
    return total, [(*w, (x[n], y[n]), ways[n]) for n, w in enumerate(who)]


def together(look, room, big, small):
    """As many as there is room for, and a toy where some of it is left."""
    each = 11.2 * (big + small) / 2 + 0.9 if look["who"] == "cat" else 10.4 * (big + small) / 2 + 0.9
    for count in range(max(round(room / each) + 1, 2), 1, -1):
        names = [look["all"][n % len(look["all"])] for n in range(count)]
        toys = 1 + (count > 9)
        for some in (toys, 0):
            full = list(names)
            for k in range(some):
                full.insert((k * count // max(some, 1)) + count // 2 + k, "toy")
            best = min((strewn(full, look, room, big, small, look["seed"] * 100 + n) for n in range(10)), key=lambda found: found[0])
            if best[0] < 0.35:
                return best[1]
    return best[1]


def pets(cap, look):
    """Everybody lies inside the bed with room around it, smaller in a smaller one, and none is pulled. One alone, with a toy where there is room, or all
    kinds together, more in a longer bed.
    - all: who lies in it, a small one with a minus."""
    bed(cap, look)
    room, isCat = cap.width - 2 * RIM - 0.3, look["who"] == "cat"
    big = min(0.7, 0.9 * room / 14)
    chance = np.random.default_rng(look["seed"])
    if len(look["all"]) > 1:
        lying_ = together(look, room, big, 0.72 * big)
    else:
        large, toy = 14 * big + (0.7 if isCat else 0), 5.2
        has = large + toy <= room + 0.8
        gap = (room - large - toy * has) / (2 + has)
        lying_ = [(look["all"][0], big, 1, "", (-room / 2 + gap + large / 2, 0), 0.0)]
        if has:
            lying_.append(("toy", 1, 1, "", (room / 2 - gap - toy / 2, -2.0), 0.0))
    for n, (name, size, flip, pose, (x, y), way) in enumerate(lying_):
        seed, turn = look["seed"] + n, float(chance.uniform(-9, 9)) if len(lying_) > 2 else 0.0
        pose = pose or POSES.get(name, ("",))[0] * isCat or "flat"
        if name == "toy":
            cats.yarn((x + 0.3 * isCat, y - 0.4, PAD + 1.75), look["toy"], 1.9, seed) if isCat else dogs.ball((x + 0.1, y - 0.2), look["toy"], seed, 2.1)
        elif not isCat:
            dog((x, y - 0.6), name, seed, size, flip, pose != "curled" and chance.random() > 0.25, way, turn, pose)
        elif pose == "curled":
            cats.curled((x, y - 0.4), name, seed, 0.92 * size, flip, way)
        else:
            (belly if pose == "belly" else loaf)((x, y - 0.6), name, seed, size, flip, way, turn)
