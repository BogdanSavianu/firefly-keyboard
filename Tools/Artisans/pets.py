"""Cats and dogs in a bed that is the key. A longer key has more of them."""
import numpy as np
from mathutils import Matrix

import cat as cats
import dog as dogs
from common import *  # noqa: F403
from food import dress, fine, mixed, points_of, puck, tone
from fur import Limbs, coat, facing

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


def lying(middle, size, flip, stout, points):
    """Moves a body that is drawn for a square key to where it lies."""
    mx, my = middle
    half = 8.28 * size

    def move(p):
        q = p.copy()
        q[:, 0], q[:, 1], q[:, 2], q[:, 3] = mx + flip * p[:, 0] * size, my + p[:, 1] * size, PAD + (p[:, 2] - 4.4) * size, p[:, 3] * size * stout
        return q

    clay = Clay((mx - half - 1.5, -10.5, 3), (mx + half + 1.5, 10.5, 15), 0.075)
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


def loaf(middle, name, seed, size, flip=1):
    """A cat with its paws under its chest."""
    kind = cats.KINDS[name]
    tones, noise = [tone(c) for c in kind["tones"]], Noise(seed)
    limbs, move = lying(middle, size, flip, kind["stout"], [
        ("spine", [(0, -1.6, 7.4, 2.9), (0, 0.4, 8.0, 3.7), (0, 2.8, 8.0, 4.0), (0, 4.8, 7.2, 3.5), (0, 6.0, 6.6, 2.6)], 1.0),
        *both("hind leg", [(2.4, 4.4, 7.0, 2.6), (3.7, 2.4, 6.6, 2.6), (4.2, 0.2, 5.9, 1.7), (4.0, -1.4, 5.5, 1.15)], 0.7),
        *both("fore leg", [(2.4, -0.8, 6.6, 2.1), (2.3, -3.4, 6.0, 1.5), (1.75, -5.7, 5.6, 1.15), (1.6, -6.5, 5.55, 1.25)], 0.6),
        ("chest", [(0, -1.0, 6.8, 2.9), (0, -3.8, 6.2, 2.2)], 0.8),
        ("tail", [(1.6, 6.6, 6.2, 1.2), (4.6, 5.6, 5.8, 1.2), (6.3, 3.0, 5.6, 1.15), (6.6, 0.0, 5.6, 1.1), (5.9, -2.8, 5.6, 1.05), (4.6, -4.4, 5.6, 0.8)], 0.15)])
    cats.body_of(limbs, tones, noise, UPWARD, seed, kind, long=size**0.5, socks=0.86)
    r = 4.4 * size
    place = move(np.array([(0, -3.9, 9.0, 0)], dtype=float))[0, :3]
    cats.head(facing(place, r, pitch=12, yaw=-3 * flip, roll=-4 * flip), tones, r, seed, kind)


def flat(middle, name, seed, size, flip=1, awake=True):
    """A dog with its chin on its paws."""
    kind = dogs.KINDS[name]
    tones, noise = [tone(c) for c in kind["tones"]], Noise(seed)
    tail = [(-0.4, 7.0, 6.3, 1.0), (-2.8, 7.0, 5.9, 0.9), (-5.0, 5.8, 5.6, 0.8), (-6.2, 3.8, 5.5, 0.65), (-6.4, 2.4, 5.5, 0.4)]
    if kind["tail"]:
        tail = [(-0.4, 6.4, 6.8, 1.1), (-1.8, 6.0, 8.4, 1.3), (-3.4, 4.4, 9.2, 1.4), (-4.3, 2.4, 8.8, 1.3), (-4.4, 1.0, 8.0, 0.7)]
    limbs, move = lying(middle, size, flip, kind["stout"], [
        ("spine", [(0, -1.4, 6.9, 2.2), (0, 0.6, 7.2, 2.8), (0, 2.8, 7.4, 3.2), (0, 4.8, 7.0, 3.0), (0, 6.2, 6.5, 2.2)], 0.9),
        *both("hind leg", [(2.3, 4.4, 6.9, 2.3), (3.8, 2.8, 6.4, 1.9), (4.7, 0.9, 5.7, 1.1), (4.7, -0.5, 5.4, 1.1)], 0.6),
        *both("fore leg", [(2.4, -0.6, 6.5, 1.8), (2.7, -3.2, 5.9, 1.25), (2.1, -5.8, 5.5, 1.0), (1.9, -7.0, 5.45, 1.15)], 0.5),
        ("tail", tail, 0.2)])
    dogs.hound(limbs, tones, noise, UPWARD, seed, kind)
    dogs.collar(limbs.lines["spine"], 2, kind["collar"], kind["hair"])
    r = 4.05 * size
    place = move(np.array([(0, -3.0, 7.9, 0)], dtype=float))[0, :3]
    dogs.head(facing(place, r, pitch=26, yaw=3 * flip, roll=5 * flip), tones, r, seed, kind, awake)


def pets(cap, look):
    """Everybody lies inside the bed with room around it, smaller in a smaller one. A longer one has more of them, and none is pulled.
    - all: who lies in it, from the left, a small one with a minus."""
    bed(cap, look)
    room, isCat = cap.width - 2 * RIM - 0.3, look["who"] == "cat"
    big = min(0.7, 0.9 * room / 14)
    small = 0.72 * big
    near = 0.7 if isCat else 0
    large, little, toy = (14 * big + near, 14 * big + 3.2), (14 * small + 0.3 + near, 14 * small + 2.4), (4.4, 6.0)
    parts = []
    while sum(p[1] for p in parts) < room:
        name = look["all"][len(parts) % len(look["all"])]
        parts.append((name, *(little if name[0] == "-" else large)))
    while len(parts) > 1 and sum(p[1] for p in parts) > room:
        parts.pop()
    if len(parts) == 1:
        parts = [(look["all"][0], *large)] + [("toy", *toy)] * (large[0] + toy[0] <= room)
    least, most = sum(p[1] for p in parts), sum(p[2] for p in parts)
    share = min(max((room - least) / max(most - least, 1e-6), 0), 1)
    sizes = [low + (high - low) * share for _, low, high in parts]
    gap = (room - sum(sizes)) / (len(parts) + 1)
    x = -room / 2 + gap
    for n, ((name, _, _), long) in enumerate(zip(parts, sizes)):
        m, flip, seed, size, name = x + long / 2, -1 if n % 2 else 1, look["seed"] + n, small if name[0] == "-" else big, name.strip("-")
        x += long + gap
        if name == "toy":
            cats.yarn((m + 0.3, -2.4, PAD + 1.75), look["toy"], 1.9, seed) if isCat else dogs.ball((m + 0.1, -2.2), look["toy"], seed, 2.1)
        elif not isCat:
            flat((m, -0.8), name, seed, size=size, flip=flip, awake=n % 4 != 3)
        elif name in look["loafs"]:
            loaf((m, -0.8), name, seed, size=size, flip=flip)
        else:
            # Round, so it is wider than the others.
            cats.curled((m, -0.4), name, seed, 0.92 * size, flip)
