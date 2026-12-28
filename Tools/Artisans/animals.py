"""Animals, as one sees them from above. On a longer key they lie longer, or there are more of them: none is pulled."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403
from food import dress, fine, mixed, on, points_of, tone

# Tools


def cells(x, y, size=1.0, seed=1):
    """Fields around scattered points: how far the nearest is and the one after it, and a number for each field."""
    x, y = np.asarray(x) / size, np.asarray(y) / size
    table = np.random.default_rng(seed).uniform(0, 1, (64, 64, 3))
    i, j = np.floor(x).astype(int), np.floor(y).astype(int)
    first, second, number = np.full(x.shape, 9.0), np.full(x.shape, 9.0), np.zeros(x.shape)
    for a in (-1, 0, 1):
        for b in (-1, 0, 1):
            spot = table[(j + b) % 64, (i + a) % 64]
            d = np.hypot(i + a + 0.15 + 0.7 * spot[..., 0] - x, j + b + 0.15 + 0.7 * spot[..., 1] - y)
            nearer = d < first
            second = np.where(nearer, first, np.minimum(second, d))
            number = np.where(nearer, spot[..., 2], number)
            first = np.where(nearer, d, first)
    return first, second, number


def floor_(cap, high, colors, bump=None, rough=0.5, coat=0.0, side=0x222222, round_=0.9, name="floor", glow=0.0, hollow=False):
    """A cap whose top is painted, and may have hills. Returns how high it is at a place.
    - colors, bump: take x, y and how far inside the edge that is. - side: its color, or None for a floor in something else. - hollow: with walls
    only, for hills that go far down."""
    step = 0.1 if cap.width < 40 else 0.14
    xs, ys = np.arange(-cap.width / 2, cap.width / 2 + step, step), np.arange(-DEPTH / 2, DEPTH / 2 + step, step)

    def top(x, y):
        d = cap.distance(np.asarray(x, dtype=float), np.asarray(y, dtype=float), high)
        t = np.clip(1 - d / round_, 0, 1)
        z = high - round_ * (1 - np.sqrt(np.clip(1 - t * t, 0, 1)))
        return z + (0 if bump is None else bump(np.asarray(x, dtype=float), np.asarray(y, dtype=float), d) * smooth(0.1, 1.2, d)), d

    x, y = np.meshgrid(xs, ys)
    z, d = top(x, y)
    keep = d > 0.0
    thing, keep = surface(name, xs, ys, z, keep, painted(name, rough=rough, coat=coat, glow=glow))
    paint(thing.data, colors(x, y, d)[keep])
    if hollow:
        edge = high - round_ + 0.03
        rings = [[(a, b, c) for a, b in cap.ring(c)] for c in np.linspace(0, edge, 9)] + [[(a, b, edge + 0.15) for a, b in cap.ring(high, 0.25)]]
        loft("wall", rings, plastic(name + " side", side, rough, coat), closed_top=False)
    elif side is not None:
        cap_body(cap, plastic(name + " side", side, rough, coat), height=high - 0.35, bevel=0.5, dish=0)
    return lambda a, b: float(top(np.array(a), np.array(b))[0])


def water(cap, high, deep, shallow, foam=0xFFFFFF, seed=1, side=None, waves=0.12):
    """A pool with light playing in it."""
    noise = Noise(seed)

    def colors(x, y, d):
        n = noise(x * 0.16, y * 0.16, 3)
        color = mixed(tone(deep), tone(shallow), 0.45 + 0.8 * n)
        a, b, _ = cells(x + 1.2 * noise(x * 0.4, y * 0.4 + 7, 2), y + 1.2 * noise(x * 0.4 + 30, y * 0.4, 2), 3.1, seed)
        return mixed(color, tone(foam), smooth(0.13, 0.0, b - a) * 0.5 * smooth(0.0, 1.5, d) + 0.35 * smooth(0.55, 0.0, d))

    return floor_(cap, high, colors, lambda x, y, d: waves * noise(x * 0.55, y * 0.55, 2), 0.12, 0.8, side or deep, name="water")


def turned(angle):
    """For `Clay.ball`: lengths along this way, across it, and up."""
    c, s = math.cos(angle), math.sin(angle)
    return [[c, -s, 0], [s, c, 0], [0, 0, 1]]


def eye(place, way, size, iris=None, slit=False, look_=(0, 0)):
    """Round and wet. - iris: its color, or it is all black. - look_: where it looks to, right and up."""
    way = Vector(way).normalized()
    toward = (way + Vector(TOWARD) * 0.8 + Vector((look_[0], 0, 0)) + Vector(UP) * look_[1]).normalized()
    ball = primitive("ball", "eye", plastic("eye", iris or 0x120C0E, 0.05, 1.0), detail=4)
    put(ball, place, size)
    if iris:
        flat = (size * 0.78, size * 0.26, size * 0.2) if slit == "flat" else (size * 0.24, size * 0.72, size * 0.2) if slit else (size * 0.6, size * 0.6, size * 0.2)
        thing = put(primitive("ball", "pupil", plastic("pupil", 0x0C0808, 0.05, 1.0), detail=3), Vector(place) + toward * size * 0.86, flat)
        side = Vector((1, 0, 0))
        side = (side - toward * side.dot(toward)).normalized()
        thing.rotation_quaternion = Matrix((side, toward.cross(side), toward)).transposed().to_quaternion()
    shine = primitive("ball", "shine", plastic("shine", 0xFFFFFF, 0.3, glow=1.2), detail=2)
    out = (toward + Vector((-0.42, 0, 0)) + Vector(UP) * 0.45).normalized()
    put(shine, Vector(place) + out * size * 0.93, size * 0.24)


def lies(clay, points, radius, material, lift=0.0):
    """A line on what is seen at these places of the picture."""
    found = [clay.hit(u, v) for u, v in points]
    line = [Vector(place) + Vector(way) * lift for place, way in (f for f in found if f is not None)]
    if len(line) > 1:
        cord(line, radius, material)


def bend(start, heading, long, turn, curl, first, last, low, rise, box, count=46):
    """An arm that winds: its places and how thick it is there."""
    points, (x, y), step = [], start, long / count
    for k in range(count + 1):
        t = k / count
        a = heading + turn * math.sin(math.pi * 1.3 * t) + curl * t**3
        points.append((min(max(x, box[0]), box[1]), min(max(y, box[2]), box[3]), low + rise * t**2.2, first * (1 - t) ** 0.85 + last))
        x, y = x + math.cos(a) * step, y + math.sin(a) * step
    return points


# Animals


def turtle(cap, look):
    """Swims over a reef. On a longer key its young ones follow."""
    chance, half = np.random.default_rng(look["seed"]), cap.width / 2
    noise = Noise(look["seed"])
    water(cap, 5.6, look["deep"], look["shallow"], seed=look["seed"])
    if cap.width < 26:
        s = min(half / 8.3, 1.0) ** 0.8
        swimmer((0.1, 0.55, 8.0), s, -math.pi / 2 - 0.22 * (half > 7), look, noise)
        return
    places, x = [(-half + 9.0, 0.1, 0.94, math.pi + 0.35)], -half + 19.0
    while x < half - 5:
        size = chance.uniform(0.42, 0.6)
        places.append((x, 2.9 * (-1) ** len(places) + chance.uniform(-0.6, 0.6), size, math.pi + chance.uniform(-0.4, 0.45)))
        x += 8.6 * size + 3.6
        if len(places) % 5 == 0 and x < half - 14:
            places.append((x + 5.5, -0.4, 0.9, math.pi - 0.3))
            x += 18.5
    for x, y, size, way in places:
        swimmer((x, y, 6.4 + 1.6 * size), size, way, look, noise)


def swimmer(middle, s, way, look, noise):
    """- way: where it swims to."""
    c, si = math.cos(way), math.sin(way)
    x0, y0, z0 = middle
    place = lambda f, w, z: (x0 + s * (f * c - w * si), y0 + s * (f * si + w * c), z0 + s * z)  # noqa: E731
    reach = 9.5 * s
    skin = Clay((x0 - reach, y0 - reach, z0 - 4 * s), (x0 + reach, y0 + reach, z0 + 5 * s), 0.1)
    skin.cord([(*place(4.2, 0, -0.3), 1.35 * s), (*place(6.1, 0, 0.35), 1.45 * s)], 0.6)
    skin.ball(place(7.0, 0, 0.55), (1.95 * s, 1.75 * s, 1.5 * s), 0.6, turn=turned(way))
    for side in (-1, 1):
        # The front ones as wings, the back ones as oars.
        skin.cord([(*place(3.6, 3.2 * side, -0.5), 1.25 * s), (*place(4.5, 5.4 * side, -0.45), 1.15 * s)], 0.6)
        skin.ball(place(3.0, 6.7 * side, -0.5), (3.1 * s, 1.35 * s, 0.55 * s), 0.7, turn=turned(way - side * 0.95))
        skin.ball(place(-5.0, 3.3 * side, -0.9), (2.1 * s, 1.15 * s, 0.5 * s), 0.5, turn=turned(way + math.pi - side * 0.6))
    skin.cord([(*place(-5.2, 0, -0.7), 0.7 * s), (*place(-6.6, 0, -0.9), 0.2 * s)], 0.4)
    pale, dark = tone(look["skin"][0]), tone(look["skin"][1])

    def spots(p, n):
        f = ((p[:, 0] - x0) * c + (p[:, 1] - y0) * si) / s
        w = (-(p[:, 0] - x0) * si + (p[:, 1] - y0) * c) / s
        a, b, k = cells(f, w, 1.05, 5)
        return mixed(pale, mixed(dark, dark * 1.7, k), smooth(0.08, 0.24, b - a) * smooth(-0.35, 0.25, n[:, 2]))

    dress(skin.mesh("skin", painted("skin", rough=0.35, coat=0.35)), spots)
    for side in (-1, 1):
        spot = Vector(place(7.35, 1.25 * side, 1.15))
        eye(spot, Vector(place(7.8, 2.6 * side, 1.7)) - spot, 0.5 * s)
    shell = Clay((x0 - 7 * s, y0 - 7 * s, z0 - 3 * s), (x0 + 7 * s, y0 + 7 * s, z0 + 5 * s), 0.09)
    shell.ball(place(-0.3, 0, -0.1), (5.7 * s, 4.75 * s, 3.3 * s), 0.1, turn=turned(way))
    shell.ball(place(-0.3, 0, -0.35), (6.15 * s, 5.2 * s, 0.75 * s), 0.5, turn=turned(way))
    centers = [(4.1, 0), (2.0, 0), (-0.2, 0), (-2.4, 0), (-4.5, 0)] + [(f, w * k) for f, w in ((3.1, 2.55), (0.9, 2.9), (-1.4, 2.8), (-3.5, 2.3)) for k in (-1, 1)]

    def plates(p):
        f = ((p[:, 0] - x0) * c + (p[:, 1] - y0) * si) / s + 0.3
        w = (-(p[:, 0] - x0) * si + (p[:, 1] - y0) * c) / s
        d = np.sort(np.stack([np.hypot(f - a - 0.0, w - b) for a, b in centers]), axis=0)
        out = np.hypot(f / 5.75, w / 4.8)
        around = np.abs((np.arctan2(w / 4.8, f / 5.75) / (math.tau / 22)) % 1 - 0.5)
        rim = smooth(0.86, 0.9, out)
        line = np.maximum(smooth(0.42, 0.12, d[1] - d[0]) * (1 - rim), np.maximum(smooth(0.42, 0.47, around) * rim, smooth(0.045, 0.02, np.abs(out - 0.87))))
        return f, w, d, line, rim

    shades = [tone(k) for k in look["shell"]]

    def colors(p, n):
        f, w, d, line, rim = plates(p)
        ray = np.clip(0.5 + 0.9 * noise(d[0] * 0.5 + f * 1.1, w * 1.3, 3), 0, 1)
        color = mixed(shades[0], shades[1], ray)
        color = mixed(color, shades[1], smooth(0.2, 1.7, d[0]) * 0.5)
        return mixed(mixed(color, shades[0] * 0.8, rim * 0.55), shades[2], line)

    dress(shell.mesh("shell", painted("shell", rough=0.22, coat=0.7)), colors, lambda p, n: s * (0.16 * (1 - smooth(0.0, 0.9, plates(p)[2][0]) * 0.6) - 0.24 * plates(p)[3]) * smooth(-0.1, 0.4, n[:, 2]))


def koi(cap, look):
    """In clear water, with leaves and a flower on it."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    clear_cap(cap, 0xE9FBF6)

    def ground(x, y, d):
        n = noise(x * 0.2, y * 0.2, 3)
        a, b, _ = cells(x + noise(x * 0.4, y * 0.4, 2), y + noise(x * 0.4 + 30, y * 0.4, 2), 3.0, 3)
        return mixed(mixed(tone(look["deep"]), tone(look["shallow"]), 0.42 + 0.7 * n), tone(0xBFF6E4), smooth(0.12, 0, b - a) * 0.28)

    inner = Cap(cap.width - 0.4)
    floor_(inner, 2.4, ground, rough=0.6, side=look["deep"], glow=0.12)
    stones = [primitive("ball", "stone", plastic("stone", c, 0.5, 0.2), detail=2) for c in (0x6F8584, 0x3E5A5E, 0xA9B5A4, 0x8A6F5C)]
    for _ in range(int(cap.width * 2.2)):
        x, y = chance.uniform(-half + 1.2, half - 1.2), chance.uniform(-7.4, 6.6)
        if noise(np.array(x * 0.3), np.array(y * 0.3 + 40), 2) > 0.02:
            put(stones[chance.integers(4)], (x, y, 2.5), tuple(chance.uniform(0.3, 0.75, 2)) + (0.4,), turn=chance.uniform(0, 3))
    kinds = [(0xFFFFFF, 0xF2501C, 0.02), (0xFFFFFF, 0xF2501C, 0.28), (0xFFB62B, 0xF58A10, 0.1), (0xFFFFFF, 0x1C1C22, 0.2), (0xF2501C, 0xD8360F, 0.1)]
    if cap.width < 26:
        s = min(half / 8.3, 1.0) ** 0.75
        ring = min(half - 3.3, 3.6)
        fish((ring * 0.95, 0.9, 5.3), 11.5 * s, math.pi / 2 - 0.15, 0.95, kinds[0], noise, 0)
        fish((-ring * 0.95, -1.0, 4.6), 10.5 * s, -math.pi / 2 - 0.15, 0.95, kinds[2], noise, 9)
        lily((half - 3.0, -6.2, 7.6), 1.75 * s, 2.2, look)
        lily((-half + 3.3, 5.4, 7.6), 2.0 * s, 0.4, look)
        flower((-half + 3.0, 5.6, 7.7), 1.35 * s, look)
        return
    x, k = -half + 6.2, 0
    while x < half - 5:
        way = chance.uniform(-0.55, 0.55) + (0 if k % 3 else math.pi)
        fish((x, (3.4, -3.3)[k % 2] + chance.uniform(-0.5, 0.5), 4.6 + chance.uniform(0, 0.9)), chance.uniform(9.5, 11.8), way, chance.uniform(-0.9, 0.9), kinds[k % 5], noise, 7 * k, half)
        x, k = x + 5.9, k + 1
    x, k = -half + 4.0, 0
    while x < half - 3:
        y = (5.7, -5.9)[k % 2] + chance.uniform(-0.5, 0.4)
        size = chance.uniform(1.5, 2.3)
        lily((x, y, 7.6), size, chance.uniform(0, 6), look)
        if k % 3 == 0:
            flower((x + 0.3, y + 0.2, 7.7), 1.45, look)
        x, k = x + chance.uniform(6, 12), k + 1


def fish(middle, long, way, turn, colors, noise, seed, half=None):
    """- turn: how far its body winds. half: of the key's width, when it has to stay inside with its tail."""
    base, patch, much = colors
    count, around = 60, 26
    t = np.linspace(0, 1, count)
    # From nose to tail.
    wide = long * 0.128 * (np.sin(np.pi * np.clip(t, 0, 1) ** 0.62) ** 0.8 * (1 - 0.35 * t) + 0.09) * smooth(-0.02, 0.05, t)
    angle = way + turn * (t - 0.35) * 1.5 + 0.25 * np.sin(5 * t)
    step = long * 0.8 / count
    x, y = -np.cumsum(np.cos(angle)) * step, -np.cumsum(np.sin(angle)) * step
    x, y = x - x[count * 2 // 5] + middle[0], y - y[count * 2 // 5] + middle[1]
    if half:
        tips = angle[-1] + math.pi + np.array([-0.62, 0, 0.62])
        for at, tip, most in ((x, np.cos(tips), half - 0.7), (y, np.sin(tips), 7.6)):
            far = np.concatenate([at, at[-1] + tip * long * 0.29])
            at += np.minimum(most - far.max(), 0) + np.maximum(-most - far.min(), 0)
    a = math.tau * np.arange(around) / around
    side = np.stack([-np.sin(angle), np.cos(angle)], axis=1)
    rings = [[(x[k] + side[k, 0] * wide[k] * math.cos(b), y[k] + side[k, 1] * wide[k] * math.cos(b), middle[2] + wide[k] * 0.86 * math.sin(b)) for b in a] for k in range(count)]
    body = loft("koi", rings, painted("koi", rough=0.18, coat=0.6, glow=0.06))
    along = np.repeat(t, around)
    p, n = points_of(body)
    q = np.tile(np.cos(a), count) * np.repeat(wide, around)
    spots = noise(along * 4.2 + seed, q * 0.45 + seed, 2)
    color = mixed(tone(base), tone(patch), smooth(much - 0.04, much + 0.04, spots))
    scale = np.abs(np.sin(along * 62)) * np.abs(np.sin(np.tile(a, count) * 7 + np.repeat((np.arange(count) % 2) * 0.22, around)))
    color = color * (0.86 + 0.14 * scale)[:, None]
    paint(body.data, color)
    fin = painted("fin", rough=0.35, coat=0.3, glow=0.15)

    def fan(root, heading, reach, spread, lift, fork=0.0):
        rows, columns = 9, 17
        verts, shades = [], []
        for i in range(rows):
            for j in range(columns):
                w = 2 * j / (columns - 1) - 1
                r = reach * (0.06 + i / (rows - 1)) * (1 - fork * (1 - abs(w) ** 1.3)) * (1 - 0.18 * w * w)
                b = heading + spread * w
                verts.append((root[0] + math.cos(b) * r, root[1] + math.sin(b) * r, root[2] + lift * i / rows + 0.1 * math.sin(9 * w) * i / rows))
                shades.append(mixed(tone(patch if much < 0.15 else base), tone(0xFFFFFF), 0.25 + 0.55 * i / rows) * (0.84 + 0.16 * math.cos(24 * w)))
        mesh = bpy.data.meshes.new("fan")
        mesh.from_pydata(verts, [], [(i * columns + j, i * columns + j + 1, (i + 1) * columns + j + 1, (i + 1) * columns + j) for i in range(rows - 1) for j in range(columns - 1)])
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        paint(mesh, np.array(shades))
        add(mesh, fin).modifiers.new("thick", "SOLIDIFY").thickness = 0.07

    fan((x[-1], y[-1], middle[2]), angle[-1] + math.pi, long * 0.27, 0.62, 0.1, 0.45)
    for k, reach in ((14, 0.17), (34, 0.1)):
        for s in (-1, 1):
            root = (x[k] + side[k, 0] * wide[k] * 0.8 * s, y[k] + side[k, 1] * wide[k] * 0.8 * s, middle[2] - 0.2)
            fan(root, angle[k] + s * (math.pi / 2 + 0.55), long * reach, 0.42, -0.2)
    for s in (-1, 1):
        k = 4
        put(primitive("ball", "eye", plastic("eye", 0x0D0D10, 0.1, 1), detail=2), (x[k] + side[k, 0] * wide[k] * 0.78 * s, y[k] + side[k, 1] * wide[k] * 0.78 * s, middle[2] + wide[k] * 0.55), 0.026 * long)


def lily(middle, size, turn, look, thick=0.12):
    """A leaf that lies on water, cut in from one side."""
    rows, columns = 16, 90
    r, a = np.meshgrid(np.linspace(0.0, 1, rows), np.linspace(0.12, math.tau - 0.12, columns), indexing="ij")
    x = middle[0] + size * r * np.cos(a + turn)
    y = middle[1] + size * r * np.sin(a + turn)
    z = middle[2] + 0.1 * size * r**4 + 0.03 * np.sin(9 * a) * r
    veins = smooth(0.8, 1.0, np.cos(a * 11)) * smooth(0.0, 0.3, r)
    color = mixed(tone(look["leaf"][0]), tone(look["leaf"][1]), 0.25 + 0.45 * r + 0.4 * veins)
    color = mixed(color, tone(look["leaf"][2]), smooth(0.93, 1.0, r) * 0.8)
    mesh = bpy.data.meshes.new("lily")
    mesh.from_pydata(np.stack([x, y, z], axis=2).reshape(-1, 3).tolist(), [], [(i * columns + j, i * columns + j + 1, (i + 1) * columns + j + 1, (i + 1) * columns + j) for i in range(rows - 1) for j in range(columns - 1)])
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    paint(mesh, color.reshape(-1, 3))
    add(mesh, painted("lily", rough=0.3, coat=0.4)).modifiers.new("thick", "SOLIDIFY").thickness = thick


def flower(middle, size, look):
    """A water lily, open."""
    petals = [primitive("ball", "petal", plastic("petal", c, 0.4, 0.2, 0.3, glow=0.08), detail=3) for c in look["petal"]]
    for row, (count, lean_, long) in enumerate(((9, 0.35, 1.0), (8, 0.75, 0.86), (6, 1.15, 0.66))):
        for k in range(count):
            a = math.tau * (k + 0.5 * (row % 2)) / count
            way = Vector((math.cos(a) * math.cos(lean_), math.sin(a) * math.cos(lean_), math.sin(lean_)))
            thing = put(petals[row], Vector(middle) + way * long * size * 0.55 + Vector((0, 0, 0.12)), (long * size * 0.55, size * 0.23, size * 0.09))
            across = Vector((-math.sin(a), math.cos(a), 0))
            thing.rotation_quaternion = Matrix((way, across, way.cross(across))).transposed().to_quaternion()
    put(primitive("ball", "heart", plastic("heart", 0xFFC93A, 0.5, 0.2, 0.2, glow=0.2), detail=3), Vector(middle) + Vector((0, 0, 0.32 * size)), (0.24 * size, 0.24 * size, 0.2 * size))


def crocodile(cap, look):
    """A letter has its head. A longer key has as much of it as there is room for."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    water(cap, 5.0, look["deep"], look["shallow"], 0xD9F2B0, look["seed"], waves=0.16)
    skin = Clay((-half - 1, -10, 1), (half + 1, 10.5, 14), fine(cap))
    ridges = []
    # Where its legs and its tail have no room, it lies in the middle and looks at one.
    isLong = cap.width > 37
    if not isLong:
        s = min(half / 8.3, 1.0) ** 0.85
        skin.ball((0, 4.9, 5.0), (6.0 * s, 4.3, 3.0), 1.2)
        jaws([(0, 5.6), (0, -7.9)], s, skin, ridges)
        for row, y in enumerate((7.4, 6.2, 5.1)):
            for x in ((-3.2, -1.1, 1.1, 3.2) if row < 2 else (-1.9, 0, 1.9)):
                ridges.append((x * s, y, 7.7 - 0.12 * x * x * 0.6, 0.62, -math.pi / 2))
    else:
        # From left to right: its head, its neck, four legs, and a tail that takes what is left.
        body = min(0.3 * cap.width + 6, 60)
        swing = lambda x: 1.35 * math.sin((x + half - 14) * math.tau / max(min(cap.width * 0.62, 60), 34)) * float(smooth(-half + 12, -half + 24, x))  # noqa: E731
        start = -half + 14.2
        end, tip = start + body, half - 1.0
        trunk = lambda x: 4.35 * float(smooth(start - 5, start + 6, x)) + 2.4 * float(1 - smooth(start - 5, start + 6, x)) if x < end - 4 else 0.5 + 3.85 * max(1 - (x - end + 4) / (tip - end + 4), 0) ** 0.8  # noqa: E731
        xs = np.arange(start - 3.0, tip, 1.6)
        skin.cord([(x, 0.4 + swing(x), 4.6 + 0.35 * trunk(x), trunk(x) * 0.92) for x in xs], 0.6)
        for x in xs[2:-3]:
            if trunk(x) > 3.4:
                skin.ball((x, 0.4 + swing(x), 5.4), (2.0, trunk(x) * 1.25, 2.3), 0.8)
        for x, forward in ((start + 3.5, -1), (end - 5.5, 1)):
            for side in (-1, 1):
                y = 0.4 + swing(x)
                foot = (x + 2.6 * forward, y + side * 6.9, 5.3)
                skin.cord([(x, y + side * 3.8, 5.6, 1.6), (x + 1.2 * -forward, y + side * 5.6, 5.6, 1.25), (*foot, 0.95)], 0.6)
                for k in (-1, 0, 1, 2):
                    skin.cord([(*foot, 0.6), (foot[0] + 1.3 * forward, foot[1] + 0.75 * k - 0.3, 5.0, 0.32)], 0.3)
        jaws([(-half + 14.0, 0.4), (-half + 0.9, -0.6)], 0.93, skin, ridges)
        for x in np.arange(start - 1.0, tip - 1.5, 1.75):
            t, top = trunk(x), 4.6 + 0.35 * trunk(x) + 0.92 * trunk(x)
            rows = (-0.62, -0.21, 0.21, 0.62) if t > 3.2 else (-0.35, 0.35) if x < end + 0.45 * (tip - end) else (0,)
            for row in rows:
                w = row * t
                ridges.append((x + 0.5 * abs(row), 0.4 + swing(x) + w, top - 0.26 * w * w * (1 if t > 3.2 else 1.6), (0.72 if t > 3.2 else 0.62 + 0.2 * (len(rows) == 1)) * (0.55 + 0.45 * t / 4.35), 0.0))
    top_, low_ = tone(look["skin"][0]), tone(look["skin"][1])

    def scales(p):
        a, b, k = cells(p[:, 0], p[:, 1] * 1.15 - p[:, 2] * 0.5, 0.85, 7)
        return smooth(0.02, 0.3, b - a), k

    dress(
        skin.mesh("crocodile", painted("crocodile", rough=0.38, coat=0.35)),
        lambda p, n: mixed(tone(look["skin"][2]), mixed(low_, top_, np.clip(0.5 + 0.9 * noise(p[:, 0] * 0.28, p[:, 1] * 0.28, 2) + 0.25 * (scales(p)[1] - 0.5), 0, 1)) * (0.6 + 0.4 * scales(p)[0])[:, None], smooth(-0.15, 0.35, n[:, 2])),
        lambda p, n: 0.13 * scales(p)[0] * smooth(-0.1, 0.4, n[:, 2]))
    plate = primitive("ball", "ridge", plastic("ridge", look["skin"][3], 0.35, 0.4), detail=2)
    for x, y, z, size, way in ridges:
        found = on(skin, x, y)
        if found:
            normal = (found[1] + Vector((0, 0, 1.2))).normalized()
            thing = put(plate, found[0] + normal * 0.12, (size * 1.05, size * 0.42, size * 0.85))
            along = Vector((math.cos(way), math.sin(way), 0))
            along = (along - normal * along.dot(normal)).normalized()
            thing.rotation_quaternion = Matrix((along, normal.cross(along), normal)).transposed().to_quaternion()
    # Duckweed.
    weed = [primitive("ball", "weed", plastic("weed", c, 0.5, 0.2), detail=2) for c in (0x9BCB3C, 0x6FA82C, 0xC3E05A)]
    for _ in range(int(cap.width * 9)):
        x, y = chance.uniform(-half, half), chance.uniform(-8.6, 8.2)
        if float(cap.distance(np.array(x), np.array(y), 5.0)) > 0.9 and noise(np.array(x * 0.35), np.array(y * 0.35), 2) > 0.1 and skin.value((x, y, 5.3)) > 0.35:
            put(weed[chance.integers(3)], (x, y, 5.12), (0.3, 0.24, 0.09), turn=chance.uniform(0, 3))
    if cap.width > 24:
        look_ = dict(leaf=(0x3E8A35, 0x7DBB45, 0xC6D65A), petal=(0xFFF3F8, 0xFFC9DE, 0xFF9CC2))
        for k in range(int(cap.width / 13)):
            x, y = -half + 9 + chance.uniform(0, cap.width - 14), (6.4, -6.6)[k % 2]
            size = chance.uniform(1.2, 1.9)
            if min(skin.value((x + a, y + b, 5.3)) for a in (-size, 0, size) for b in (-size * 0.7, 0, size * 0.7)) > 0.3:
                lily((x, y, 5.35), size, chance.uniform(0, 6), look_)
                if k % 2:
                    flower((x, y, 5.45), 1.15, look_)


def jaws(line, s, skin, ridges):
    """A head from its neck to its nose, on the water."""
    (x0, y0), (x1, y1) = line
    long = math.hypot(x1 - x0, y1 - y0)
    f, w = np.array(((x1 - x0) / long, (y1 - y0) / long)), np.array((-(y1 - y0) / long, (x1 - x0) / long))
    k = long / 13.5
    place = lambda a, b, z: (x0 + f[0] * a * k + w[0] * b * s, y0 + f[1] * a * k + w[1] * b * s, z)  # noqa: E731
    way = math.atan2(f[1], f[0])
    skin.ball(place(3.2, 0, 5.9), (4.2 * k, 5.1 * s, 2.9), 0.8, turn=turned(way))
    for side in (-1, 1):
        skin.cord([(*place(4.5, 2.6 * side, 5.7), 2.0 * s), (*place(8.4, 1.75 * side, 5.6), 1.6 * s), (*place(11.9, 1.35 * side, 5.75), 1.6 * s)], 0.9)
        skin.ball(place(12.2, 0.85 * side, 7.25), 0.72 * s, 0.5)
        skin.ball(place(4.6, 2.35 * side, 8.0), (1.75 * k, 1.35 * s, 1.35), 0.6, turn=turned(way))
        # It frowns.
        skin.cord([(*place(3.0, 2.9 * side, 8.8), 0.55 * s), (*place(5.6, 1.65 * side, 9.0), 0.5 * s)], 0.35)
        hole = Vector(place(12.6, 0.85 * side, 7.78))
        put(primitive("ball", "nostril", plastic("nostril", 0x14180C, 0.6), detail=2), hole, (0.32 * s, 0.24 * s, 0.16), (0, 0, 1), turn=way)
        spot = Vector(place(5.0, 2.95 * side, 8.45))
        eye(spot, Vector(place(6.2, 4.2 * side, 9.2)) - spot, 0.92 * s, 0xF7C31E, slit=True)
        tooth = lathe_tooth()
        for t in (5.6, 6.9, 8.2, 9.5, 10.7, 11.8, 12.8):
            out = np.interp(t, (5.6, 8.4, 11.8, 12.8), (4.45, 3.3, 2.95, 1.9))
            put(tooth, place(t, out * side, 5.95), (0.42 * s, 0.42 * s, 1.25 * (1.15 if round(t * 10) % 2 else 0.8)), (w[0] * side * 0.5, w[1] * side * 0.5, -1))
    skin.cord([(*place(5.6, 0, 7.5), 0.55 * s), (*place(10.8, 0, 7.0), 0.4 * s)], 0.7)
    for a, b in ((1.0, 1.0), (1.0, -1.0), (2.3, 0)):
        ridges.append((*place(a, b * 1.25, 8.6)[:2], 8.6, 0.66 * s, way))


def lathe_tooth():
    rings = [[(r * math.cos(math.tau * k / 12), r * math.sin(math.tau * k / 12), z) for k in range(12)] for r, z in ((0.6, -0.3), (0.55, 0.1), (0.38, 0.5), (0.18, 0.82), (0.03, 1.0))]
    thing = loft("tooth", rings, plastic("tooth", 0xFFF8E4, 0.2, 0.6))
    mesh = thing.data
    bpy.data.objects.remove(thing)
    return mesh


def octopus(cap, look):
    """Its arms take as much of the key as there is."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    sand = lambda x, y, d: mixed(tone(look["ground"][0]), tone(look["ground"][1]), 0.45 + 0.7 * noise(x * 0.25, y * 0.25, 3))  # noqa: E731
    floor_(cap, 3.6, sand, lambda x, y, d: 0.16 * np.sin(1.7 * y + 2.2 * noise(x * 0.15, y * 0.15, 2)) + 0.1 * noise(x, y, 2), 0.7, side=look["ground"][0])
    body = Clay((-half - 1, -10, 1), (half + 1, 10.5, 15), fine(cap))
    s = min(half / 8.3, 1.0) ** 0.7
    body.ball((0, 3.6, 8.4), (4.4 * s, 4.3, 4.0), 1.0)
    body.ball((0, -0.4, 7.3), (4.1 * s, 3.2, 3.2), 1.4)
    for side in (-1, 1):
        body.ball(tuple(at(2.75 * side * s, 1.9, 9.6)), (1.45 * s, 1.35, 1.5), 0.7)
    box = (-half + 0.9, half - 0.9, -8.3, 7.6)
    far = cap.width > 27
    # Where each begins to go, how far it winds, how it curls up, and how long it is.
    arms = [
        (-1.95, 0.5, -5.6, 10.6), (-1.15, -0.35, 5.8, 9.8), (-2.55, 0.25, -5.4, 10.4), (-0.62, -0.5, 5.6, 10.9),
        (-3.05, 0.35, -5.2, 9.0), (-0.02, -0.3, 5.4, 9.4), (2.5, 0.2, -4.6, 9.6), (0.66, -0.2, 4.4, 9.2)]
    if far:
        long = half + 1.5
        arms = [(-2.2, 0.35, -4.6, 9.8), (-0.94, -0.35, 4.6, 9.8)]
        for k, (lift, reach) in enumerate(((-0.33, 1.0), (0.1, 0.86), (0.42, 0.62))):
            wind = 0.75 * (-1) ** k
            arms += [(math.pi - lift, wind, 5.0 * (-1) ** k, long * reach), (lift, -wind, -5.0 * (-1) ** k, long * reach)]
    paths = []
    for heading, turn, curl, long in arms:
        start = (2.9 * s * math.cos(heading), -0.9 + 2.0 * math.sin(heading))
        if far and long > 14:
            # It waves on its way, as many times as there is room for.
            count, points = int(long * 2.2), []
            waves, x, y = long / 13, *start
            for k in range(count + 1):
                t = k / count
                a = heading * (1 - smooth(0, 0.15, t)) + (0 if math.cos(heading) > 0 else math.pi) * smooth(0, 0.15, t) + 0.95 * math.sin(math.tau * waves * t + turn * 2) * (1 - t**4) + curl * 1.1 * smooth(1 - 9 / long, 1, t) ** 2
                points.append((min(max(x, box[0]), box[1]), min(max(y, box[2]), box[3]), 4.9 + 0.5 * math.sin(7 * t + turn) + 0.8 * t**3, 1.65 * (1 - t) ** 0.7 + 0.38))
                x, y = x + math.cos(a) * long / count * 1.12, y + math.sin(a) * long / count * 1.12
        else:
            points = bend(start, heading, long * (0.75 + 0.25 * s), turn, curl, 1.12 * s, 0.26, 4.7, 1.5, box)
        paths.append((points, 1 if curl > 0 else -1))
        body.cord(points[:: 2 if len(points) > 60 else 1], 0.14)
    a_, b_, c_ = (tone(c) for c in look["skin"])

    def colors(p, n):
        spots = cells(p[:, 0], p[:, 1] - 0.4 * p[:, 2], 1.5, 11)
        color = mixed(a_, b_, np.clip(0.4 + 0.8 * noise(p[:, 0] * 0.25, p[:, 1] * 0.25 + p[:, 2] * 0.1, 2) + 0.05 * (p[:, 2] - 7), 0, 1))
        return mixed(color, c_, smooth(0.34, 0.22, spots[0]) * (spots[2] > 0.45) * smooth(0.1, 0.5, n[:, 2]) * 0.75)

    dress(body.mesh("octopus", painted("octopus", rough=0.25, coat=0.6)), colors, lambda p, n: 0.05 * noise(p[:, 0] * 1.6, p[:, 1] * 1.6 + p[:, 2], 2))
    cup, hollow = primitive("ring", "cup", plastic("cup", look["cup"], 0.35, 0.4, 0.3), major=0.62, minor=0.34), primitive("ball", "hollow", plastic("hollow", look["skin"][1], 0.4, 0.3), detail=2)
    for points, side in paths:
        gone = 0.0
        for p, q in zip(points[6:-1], points[7:]):
            way = Vector(q[:3]) - Vector(p[:3])
            gone += way.length
            r = p[3]
            if way.length < 1e-6 or gone < max(r * 1.02, 0.42):
                continue
            gone = 0.0
            across = Vector((-way.y, way.x, 0)).normalized() * side
            out = (across + Vector((0, 0, 0.75))).normalized()
            put(cup, Vector(p[:3]) + out * r * 0.96, r * 0.42, out)
            put(hollow, Vector(p[:3]) + out * r * 0.98, (r * 0.24, r * 0.24, r * 0.1), out)
    for side in (-1, 1):
        found = body.hit(2.75 * side * s, 1.9)
        if found:
            eye(Vector(found[0]) - Vector(found[1]) * 0.25, found[1], 0.92 * s, 0xE9B44C, "flat")
    # What lies on the sand.
    shells = [plastic("pebble", c, 0.3, 0.5) for c in (0xFFE9D6, 0xF7B7A3, 0xBFD9E8)]
    for _ in range(int(cap.width * 0.9)):
        x, y = chance.uniform(-half + 1, half - 1), chance.uniform(-8, 7.6)
        if body.value((x, y, 4.0)) > 0.5:
            put(primitive("ball", "pebble", shells[chance.integers(3)], detail=2), (x, y, 3.75), (chance.uniform(0.2, 0.5), chance.uniform(0.2, 0.4), 0.22), turn=chance.uniform(0, 3))


def bees(cap, look):
    """At work on their comb. Honey runs down its front."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    high, count = 8.6, max(round(cap.width / 4.9), 2)
    pitch = (cap.width + 0.9) / count
    row = pitch * math.sqrt(3) / 2

    def comb(x, y):
        """How far from the nearest wall, and which cell."""
        best, second, which = np.full(np.shape(x), 99.0), np.full(np.shape(x), 99.0), np.zeros(np.shape(x), dtype=int)
        j0 = np.floor(y / row).astype(int)
        for dj in (-1, 0, 1, 2):
            j = j0 + dj
            shift = np.where(j % 2, 0.5, 0.0)
            i0 = np.round(x / pitch - shift).astype(int)
            for di in (-1, 0, 1):
                i = i0 + di
                d = np.hypot(x - (i + shift) * pitch, y - j * row)
                nearer = d < best
                second = np.where(nearer, best, np.minimum(second, d))
                which = np.where(nearer, i * 31 + j * 7 + 500, which)
                best = np.where(nearer, d, best)
        return (second - best) / 2, which

    full = np.random.default_rng(look["seed"]).uniform(0, 1, 4000)

    def heights(x, y, d):
        wall, which = comb(x, y)
        level = full[which % 4000]
        closed = level > 0.8
        inside = smooth(0.28, 0.62, wall)
        return np.where(closed, 0.12 * smooth(0.25, 1.4, wall) + 0.05 * noise(x * 1.5, y * 1.5, 2) - 0.1, -inside * (0.95 + 1.6 * (level < 0.13)))

    def colors(x, y, d):
        wall, which = comb(x, y)
        level = full[which % 4000]
        wax = mixed(tone(0xF7C75A), tone(0xD9902A), 0.45 + 0.7 * noise(x * 0.6, y * 0.6, 2))
        honey = mixed(tone(0xFFA41C), tone(0xC85A05), 0.4 + 0.5 * noise(x * 0.35, y * 0.35, 2) + 0.35 * smooth(0.6, 1.6, wall))
        inside = smooth(0.42, 0.62, wall)
        color = mixed(wax, honey, inside)
        color = np.where((level < 0.13)[..., None], mixed(wax, tone(0x7A3E0A), inside * 0.85), color)
        return np.where((level > 0.8)[..., None], mixed(wax * 0.92, tone(0xF3CF86), smooth(0.2, 0.7, wall)), color)

    floor_(cap, high, colors, heights, 0.16, 0.8, 0xE09B2B, name="comb", glow=0.05)
    # The front is comb too, under the honey.
    honey = Clay((-half - 1, -10.5, -1), (half + 1, 10, 11), fine(cap))
    front = -DEPTH / 2 + 0.75
    x = -half + chance.uniform(1.4, 2.4)
    while x < half - 1.2:
        long, r = chance.uniform(2.2, 6.6), chance.uniform(0.75, 1.2)
        honey.cord([(x, front + 2.6, high - 0.4, r * 0.8), (x, front + 0.75, high - 0.55, r), (x, front + 0.2, high - 1.8, r * 0.82), (x, front - 0.3, high - long, r * 0.7)], 0.7)
        honey.ball((x, front - 0.3, high - long), r * 0.98, 0.5)
        x += chance.uniform(2.0, 4.4)
    honey.cord([(-half + 1.6, front + 0.95, high - 0.6, 0.62), (half - 1.6, front + 0.95, high - 0.6, 0.62)], 0.8)
    dress(honey.mesh("honey", painted("honey", rough=0.08, coat=0.9, glow=0.12)), lambda p, n: mixed(tone(0xFFB02A), tone(0xD96A08), smooth(high, high - 6, p[:, 2])))
    if cap.width < 26:
        s = min(half / 8.3, 1.0) ** 0.75
        bee((0.2, -0.1, high + 1.7), 1.0 * s, -math.pi / 2 - 0.35, noise, look)
        return
    x, k = -half + 7.0, 0
    while x < half - 5.5:
        bee((x, (0.4, -1.4, 0.9)[k % 3] + chance.uniform(-0.5, 0.5), high + 1.5), chance.uniform(0.76, 0.9), chance.uniform(-2.7, -0.4) + (math.pi if k % 4 == 3 else 0), noise, look)
        x, k = x + chance.uniform(11.5, 15), k + 1


def bee(middle, s, way, noise, look):
    c, si = math.cos(way), math.sin(way)
    x0, y0, z0 = middle
    place = lambda f, w, z: (x0 + s * (f * c - w * si), y0 + s * (f * si + w * c), z0 + s * z)  # noqa: E731
    reach = 7 * s
    body = Clay((x0 - reach, y0 - reach, z0 - 3 * s), (x0 + reach, y0 + reach, z0 + 4 * s), 0.09)
    body.ball(place(-3.1, 0, -0.1), (3.5 * s, 2.55 * s, 2.35 * s), 0.3, turn=turned(way))
    body.ball(place(-6.5, 0, -0.5), (0.7 * s, 0.4 * s, 0.4 * s), 0.7, turn=turned(way))
    body.ball(place(1.1, 0, 0.35), (2.2 * s, 2.25 * s, 2.05 * s), 0.25)
    body.ball(place(3.65, 0, 0.1), (1.5 * s, 1.95 * s, 1.55 * s), 0.2, turn=turned(way))
    black, gold = tone(0x24160E), tone(0xFFB81C)

    def along(p):
        return ((p[:, 0] - x0) * c + (p[:, 1] - y0) * si) / s

    def colors(p, n):
        f = along(p)
        stripes = smooth(-0.15, 0.15, np.sin((f + 0.62) * 3.7))
        fuzz = noise(p[:, 0] * 4, p[:, 1] * 4 + p[:, 2] * 3, 2)
        color = mixed(gold, black, np.where(f < -0.6, stripes, 0))
        color = np.where(((f > -0.6) & (f < 2.75))[:, None], mixed(tone(0xF2A21A), tone(0xB4650E), 0.35 + 0.8 * fuzz), color)
        return np.where((f >= 2.75)[:, None], mixed(black, tone(0x4A2E1A), 0.3 + fuzz), color)

    furry = lambda p, n: s * np.where((along(p) > -0.6) & (along(p) < 2.9), 0.32 * np.abs(noise(p[:, 0] * 3.4, p[:, 1] * 3.4 + p[:, 2] * 3, 2)), 0.03)  # noqa: E731
    dress(body.mesh("bee", painted("bee", rough=0.32, coat=0.45)), colors, furry)
    for side in (-1, 1):
        spot = Vector(place(4.15, 1.42 * side, 0.55))
        eye(spot, Vector(place(5.2, 2.6 * side, 1.6)) - spot, 0.78 * s)
        dark = plastic("leg", 0x20140D, 0.35, 0.4)
        cord([place(4.7, 0.55 * side, 0.9), place(5.9, 0.9 * side, 1.7), place(6.7, 1.7 * side, 1.3)], 0.17 * s, dark)
        put(primitive("ball", "tip", dark, detail=2), place(6.75, 1.75 * side, 1.3), 0.27 * s)
        for f, out in ((2.1, 0.8), (0.8, 0.0), (-0.4, -1.0)):
            cord([place(f, 1.6 * side, -0.6), place(f + 0.6 * out, 3.3 * side, 0.1), place(f + 1.3 * out, 4.4 * side, -1.75)], 0.2 * s, dark, 0.35)
        for f, turn, size in ((0.9, 0.62, (4.3, 1.5)), (-0.1, 1.05, (3.0, 1.15))):
            wing(place(f, 0.9 * side, 2.0), way + math.pi - side * turn, (size[0] * s, size[1] * s), look["wing"])


def wing(root, way, size, color):
    """Thin and clear, with veins."""
    along, across, up = Vector((math.cos(way), math.sin(way), 0.16)).normalized(), Vector((-math.sin(way), math.cos(way), 0)), Vector((0, 0, 1))
    glass = bpy.data.materials.get("wing")
    if glass is None:
        glass = plastic("wing", color, 0.12, 0.8, glow=0.12)
        glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.5
    outline_ = []
    for k in range(40):
        a = math.tau * k / 40
        t = 0.5 - 0.5 * math.cos(a)
        outline_.append(Vector(root) + along * size[0] * t + across * size[1] * math.sin(a) * (0.5 + 0.62 * t) + up * 0.25 * math.sin(math.pi * t))
    mesh = bpy.data.meshes.new("wing")
    middle = Vector(root) + along * size[0] * 0.55 + up * 0.32
    mesh.from_pydata([tuple(p) for p in outline_] + [tuple(middle)], [], [(k, (k + 1) % 40, 40) for k in range(40)])
    mesh.polygons.foreach_set("use_smooth", [True] * 40)
    add(mesh, glass)
    vein = plastic("vein", 0xFFFFFF, 0.3, 0.4, glow=0.15)
    cord(outline_ + outline_[:1], 0.055, vein)
    for k in (14, 20, 26):
        cord([Vector(root), (Vector(root) + outline_[k]) / 2 + up * 0.2, outline_[k]], 0.04, vein)


def frog(cap, look):
    """On a leaf in a pond."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    water(cap, 4.4, look["deep"], look["shallow"], 0xE4FBE0, look["seed"])
    if cap.width < 26:
        s = min(half / 8.3, 1.0) ** 0.8
        lily((0, 0.2, 4.75), min(half - 0.2, 8.1), 2.2, look, 0.4)
        sitter((0, 0.6, 5.0), s, -math.pi / 2, noise, look["skin"][0])
        return
    x, k = -half + 8.2, 0
    while x < half - 5:
        size = 7.4 if k % 2 == 0 else chance.uniform(3.0, 3.6)
        if x + size > half - 0.3:
            size = min(3.2, half - 0.5 - x)
            if size < 2:
                break
        y = 0.2 if k % 2 == 0 else (4.0, -4.2)[(k // 2) % 2]
        lily((x, y, 4.75), size, chance.uniform(0, 6), look, 0.4 if size > 5 else 0.2)
        if size > 5:
            sitter((x, 0.8, 5.0), 0.86, -math.pi / 2 + chance.uniform(-0.5, 0.5), noise, look["skin"][(k // 2) % len(look["skin"])])
        else:
            flower((x, y, 4.95), 2.5, look)
            y = -y
            lily((x + chance.uniform(-0.8, 0.8), y, 4.7), chance.uniform(2.0, 3.0), chance.uniform(0, 6), look, 0.2)
        x, k = x + (11.4 if size > 5 else 11.2), k + 1


def sitter(middle, s, way, noise, colors):
    c, si = math.cos(way), math.sin(way)
    x0, y0, z0 = middle
    place = lambda f, w, z: (x0 + s * (f * c - w * si), y0 + s * (f * si + w * c), z0 + s * z)  # noqa: E731
    body = Clay((x0 - 9 * s, y0 - 9 * s, z0 - 1), (x0 + 9 * s, y0 + 9 * s, z0 + 9 * s), 0.1)
    body.ball(place(-1.5, 0, 2.5), (4.5 * s, 3.5 * s, 2.7 * s), 0.8, turn=turned(way))
    body.ball(place(3.2, 0, 3.1), (3.3 * s, 3.9 * s, 2.3 * s), 1.2, turn=turned(way))
    feet = []
    for side in (-1, 1):
        body.ball(place(4.2, 2.45 * side, 4.9), 1.35 * s, 0.5)
        # Behind, folded.
        body.cord([(*place(-3.6, 2.6 * side, 1.9), 1.65 * s), (*place(-1.0, 5.6 * side, 2.0), 1.5 * s), (*place(-3.0, 5.6 * side, 1.0), 0.95 * s), (*place(-4.2, 4.9 * side, 0.7), 0.85 * s), (*place(-1.9, 6.4 * side, 0.55), 0.6 * s)], 0.45)
        body.cord([(*place(2.0, 3.0 * side, 1.7), 1.05 * s), (*place(2.6, 4.7 * side, 1.2), 0.85 * s), (*place(4.4, 4.7 * side, 0.55), 0.6 * s)], 0.45)
        feet += [((-1.9, 6.4), (1.9, 0.9), side), ((4.4, 4.7), (1.7, 0.75), side)]
    skin, belly, toe = (tone(k) for k in colors)

    def shade(p, n):
        z = (p[:, 2] - z0) / s
        color = mixed(skin, skin * 0.62, 0.35 + 0.8 * noise(p[:, 0] * 0.5, p[:, 1] * 0.5, 2))
        a, b, k = cells(p[:, 0], p[:, 1], 2.1 * s, 13)
        color = mixed(color, skin * 0.42, smooth(0.36, 0.26, a) * (k > 0.55) * smooth(0.4, 0.8, n[:, 2]) * 0.8)
        f, w = ((p[:, 0] - x0) * c + (p[:, 1] - y0) * si) / s, (-(p[:, 0] - x0) * si + (p[:, 1] - y0) * c) / s
        return mixed(color, belly, smooth(0.0, -0.5, n[:, 2]) + smooth(2.75, 2.35, z) * smooth(3.6, 4.6, f) * smooth(4.2, 3.6, np.abs(w)))

    dress(body.mesh("frog", painted("frog", rough=0.14, coat=0.85)), shade)
    pad = plastic("toe", colors[2], 0.2, 0.7)
    for (f, w), (long, spread), side in feet:
        for k in (-1, 0, 1):
            end = (f + long * math.cos(0.55 * k), w * side + long * spread * math.sin(0.55 * k) * 0.9)
            cord([place(f, w * side, 0.5), place((f + end[0]) / 2, (w * side + end[1]) / 2, 0.55), place(*end, 0.35)], 0.26 * s, pad)
            put(primitive("ball", "pad", pad, detail=3), place(*end, 0.35), (0.48 * s, 0.48 * s, 0.32 * s))
    for side in (-1, 1):
        spot = Vector(place(4.75, 2.75 * side, 5.25))
        eye(spot, Vector(place(6.4, 4.2 * side, 6.4)) - spot, 1.12 * s, 0xD9871A, "flat")
        put(primitive("ball", "nostril", plastic("nostril", 0x1C3314, 0.5), detail=2), place(6.05, 0.62 * side, 4.05), 0.14 * s)
    u, v = seen(np.array(place(5.9, 0, 2.6)))
    lies(body, [(float(u) + 2.7 * s * t, float(v) + 0.75 * s * t * t - 0.25) for t in np.linspace(-1, 1, 13)], 0.12 * s, plastic("mouth", 0x1C3314, 0.4), 0.02)


def hedgehog(cap, look):
    """In fallen leaves. A longer key has a family of them."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    floor_(cap, 3.4, lambda x, y, d: mixed(tone(0x4A2A17), tone(0x7A4A22), 0.5 + 0.8 * noise(x * 0.6, y * 0.6, 3)), lambda x, y, d: 0.3 * noise(x * 0.7, y * 0.7, 2), 0.8, side=0x3A2112)
    middles = []
    if cap.width < 26:
        s = min(half / 8.3, 1.0) ** 0.85
        middles = [(0, 0.1, 0.92 * s)]
    else:
        x, k = -half + 8.3, 0
        while x < half - 4.4:
            size = 0.88 if k % 4 == 0 else chance.uniform(0.52, 0.66)
            if x + 7 * size > half:
                size = max((half - x) / 7.2, 0.5)
            middles.append((x, 0.0 if size > 0.8 else chance.uniform(-1.8, 2.2), size))
            x, k = x + (15.2 if size > 0.8 else 10.6), k + 1
            if k % 4 == 0:
                x += 2.6
    leaves = [plastic("leaf", c, 0.45, 0.25, 0.1) for c in (0xD9531E, 0xF08A24, 0xB5301C, 0xE8B02E, 0x8C4A1E)]
    for _ in range(int(cap.width * 5.4)):
        x, y = chance.uniform(-half + 0.7, half - 0.7), chance.uniform(-8.3, 7.8)
        if float(cap.distance(np.array(x), np.array(y), 3.4)) < 0.9 or any(math.hypot(x - a, y - b) < 4.2 * s_ for a, b, s_ in middles):
            continue
        fallen((x, y, 3.65 + chance.uniform(0, 0.55)), chance.uniform(0.75, 1.35), chance.uniform(0, math.tau), chance.normal(0, 0.3, 2), leaves[chance.integers(5)])
    for x, y, size in middles:
        prickly((x, y, 3.5), size, chance, noise, look)


def fallen(middle, size, turn, tip, material):
    """A leaf, folded a little along its middle."""
    along = Vector((math.cos(turn), math.sin(turn), tip[0])).normalized()
    across = Vector((-math.sin(turn), math.cos(turn), tip[1])).normalized()
    up, verts, faces, count = along.cross(across), [], [], 14
    for k in range(count + 1):
        t = k / count
        w = size * 0.62 * math.sin(math.pi * t**0.75) * (1 + 0.16 * math.sin(14 * t))
        spine = Vector(middle) + along * size * 2 * (t - 0.5) + up * 0.22 * size * math.sin(math.pi * t)
        verts += [tuple(spine - across * w + up * 0.3 * w), tuple(spine), tuple(spine + across * w + up * 0.3 * w)]
        if k:
            n = 3 * k
            faces += [(n - 3, n - 2, n + 1, n), (n - 2, n - 1, n + 2, n + 1)]
    mesh = bpy.data.meshes.new("leaf")
    mesh.from_pydata(verts, [], faces)
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    add(mesh, material).modifiers.new("thick", "SOLIDIFY").thickness = 0.07


def prickly(middle, s, chance, noise, look):
    """It looks at whoever types."""
    x0, y0, z0 = middle
    place = lambda x, y, z: (x0 + s * x, y0 + s * y, z0 + s * z)  # noqa: E731
    face = Clay((x0 - 8 * s, y0 - 9.5 * s, z0 - 1), (x0 + 8 * s, y0 + 7 * s, z0 + 8 * s), 0.1 if s > 0.7 else 0.08)
    face.ball(place(0, -3.4, 3.1), (4.1 * s, 3.2 * s, 2.9 * s), 0.6)
    face.cord([(*place(0, -5.0, 3.0), 2.1 * s), (*place(0, -7.0, 3.2), 0.95 * s)], 1.0)
    for side in (-1, 1):
        face.ball(place(3.35 * side, -2.9, 5.2), (1.15 * s, 0.65 * s, 1.1 * s), 0.35)
        face.ball(place(2.4 * side, -6.0, 0.8), (1.05 * s, 1.35 * s, 0.8 * s), 0.4)
    fur = [tone(c) for c in look["face"]]

    def colors(p, n):
        color = mixed(fur[0], fur[1], 0.4 + 0.7 * noise(p[:, 0] * 0.9, p[:, 1] * 0.9 + p[:, 2], 2))
        nose = np.sqrt((p[:, 0] - x0) ** 2 + (p[:, 1] - y0 + 7 * s) ** 2) / s
        return mixed(color, fur[2], smooth(2.6, 1.4, nose) * 0.55)

    dress(face.mesh("face", painted("face", rough=0.6)), colors, lambda p, n: 0.05 * noise(p[:, 0] * 3, p[:, 1] * 3 + p[:, 2] * 3, 2))
    put(primitive("ball", "nose", plastic("nose", 0x1B1214, 0.08, 1.0), detail=3), place(0, -7.85, 3.55), (0.85 * s, 0.7 * s, 0.72 * s))
    put(primitive("ball", "shine", plastic("shine", 0xFFFFFF, 0.3, glow=1.2), detail=2), place(-0.25, -7.95, 4.2), 0.17 * s)
    for side in (-1, 1):
        spot = face.hit(x0 + 1.6 * side * s, float(seen(np.array(place(0, -5.0, 4.6)))[1]))
        if spot:
            eye(Vector(spot[0]) - Vector(spot[1]) * 0.22 * s, spot[1], 0.74 * s)
        cheek = face.hit(x0 + 2.75 * side * s, float(seen(np.array(place(0, -5.9, 3.4)))[1]))
        if cheek:
            put(primitive("ball", "cheek", plastic("cheek", 0xF29A8C, 0.6), detail=3), cheek[0], (0.62 * s, 0.45 * s, 0.07), cheek[1])
    back = primitive("ball", "back", plastic("back", look["spine"][0], 0.6), detail=4)
    put(back, place(0, 0.9, 2.9), (6.1 * s, 5.9 * s, 4.0 * s))
    # Each spine is dark at its root, and pale at its tip.
    around, rings = 7, ((0.17, 0.0), (0.155, 0.45), (0.1, 0.8), (0.015, 1.0))
    mesh = bpy.data.meshes.new("spine")
    verts = [(r * math.cos(math.tau * k / around), r * math.sin(math.tau * k / around), z) for r, z in rings for k in range(around)]
    mesh.from_pydata(verts, [], [(i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k) for i in range(3) for k in range(around)])
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    paint(mesh, np.array([tone(look["spine"][min(i, 2)]) for i in range(4) for _ in range(around)]))
    mesh.materials.append(painted("spine", rough=0.4, coat=0.3))
    count = int(1250 * min(s, 1) ** 1.1)
    for k in range(count):
        z = 1 - 1.02 * (k + 0.5) / count
        a, flat = 2.39996 * k, math.sqrt(max(1 - z * z, 0))
        out = Vector((flat * math.cos(a), flat * math.sin(a), z))
        root = Vector(place(6.0 * out.x, 0.9 + 5.8 * out.y, 2.9 + 3.9 * out.z))
        # None where its face is.
        if root.y < y0 + s * (-2.2 - 0.09 * ((root.x - x0) / s) ** 2) and abs(root.x - x0) < 4.7 * s:
            continue
        way = (out + Vector((0, 0.55, 0.12)) + Vector(chance.normal(0, 0.13, 3))).normalized()
        put(mesh, root, (1.15 * s, 1.15 * s, chance.uniform(2.0, 2.7) * s), way)


def ladybird(cap, look):
    """On a wet leaf."""
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    isLong = cap.width > 26

    def vein(x, y):
        """The leaf lies along the longer side."""
        along, across = (x, y - 0.3) if isLong else (y, x)
        apart = 3.3
        ribs = np.abs(((along - 0.75 * np.abs(across)) / apart) % 1 - 0.5) * apart
        return np.minimum(np.abs(across), np.where(np.abs(across) > 0.2, ribs * 0.8 + 0.12 * np.abs(across) * 0.3, 9)), across, along

    def colors(x, y, d):
        line, across, along = vein(x, y)
        color = mixed(tone(look["leaf"][0]), tone(look["leaf"][1]), 0.42 + 0.75 * noise(x * 0.3, y * 0.3, 3))
        small = cells(x, y, 0.8, 5)
        color = color * (0.9 + 0.1 * smooth(0, 0.2, small[1] - small[0]))[..., None]
        color = mixed(color, tone(look["leaf"][2]), smooth(0.3, 0.1, line))
        return mixed(color, tone(look["leaf"][2]), smooth(0.7, 0.2, d) * 0.4)

    def hills(x, y, d):
        line, across, along = vein(x, y)
        return -0.45 * smooth(0.75, 0.0, line) + 0.012 * across**2 + 0.12 * noise(x * 0.4, y * 0.4, 2)

    ground = floor_(cap, 6.2, colors, hills, 0.28, 0.6, look["leaf"][0], name="leaf")
    taken = []
    if not isLong:
        s = min(half / 8.3, 1.0) ** 0.85
        beetle((0, 0.6, 6.5), 1.06 * s, -math.pi / 2 - 0.28 * (half > 6), look["shell"][0], noise)
        taken.append((0, 0.6, 7.2 * s))
    else:
        x, k = -half + 7.6, 0
        while x < half - 5:
            size = 0.92 if k % 3 == 0 else chance.uniform(0.5, 0.66)
            y = 0.3 if size > 0.8 else (3.4, -3.3)[k % 2]
            beetle((x, y, ground(x, y) + 0.2), size, chance.uniform(-2.9, -0.3), look["shell"][k % len(look["shell"])], noise)
            taken.append((x, y, 7.6 * size))
            x, k = x + (13.4 if size > 0.8 else 8.8), k + 1
    clear = plastic("dew", 0xFFFFFF, 0.0, 0.0)
    shader = clear.node_tree.nodes["Principled BSDF"]
    shader.inputs["Transmission Weight"].default_value = 1.0
    shader.inputs["IOR"].default_value = 1.2
    drop, spark = primitive("ball", "dew", clear, detail=4), primitive("ball", "spark", plastic("spark", 0xFFFFFF, 0.3, glow=1.5), detail=2)
    count = 0
    for _ in range(2500):
        if count > cap.width * 0.75:
            break
        x, y, r = chance.uniform(-half + 1.4, half - 1.4), chance.uniform(-7.6, 7.2), chance.choice((0.35, 0.5, 0.75, 1.05))
        if any(math.hypot(x - a, y - b) < c_ * 0.72 + r for a, b, c_ in taken):
            continue
        taken.append((x, y, r * 1.6))
        z = ground(x, y)
        put(drop, (x, y, z + 0.12 * r), (r, r, 0.62 * r))
        put(spark, (x - 0.3 * r, y + 0.42 * r, z + 0.62 * r), 0.13 * r)
        count += 1


def beetle(middle, s, way, shell, noise):
    c, si = math.cos(way), math.sin(way)
    x0, y0, z0 = middle
    place = lambda f, w, z: (x0 + s * (f * c - w * si), y0 + s * (f * si + w * c), z0 + s * z)  # noqa: E731
    dark = plastic("dark", 0x17100F, 0.15, 0.9)
    reach = 8 * s
    head = Clay((x0 - reach, y0 - reach, z0 - 1), (x0 + reach, y0 + reach, z0 + 6 * s), 0.09)
    head.ball(place(4.5, 0, 1.6), (2.0 * s, 3.4 * s, 1.95 * s), 0.3, turn=turned(way))
    head.ball(place(6.2, 0, 1.3), (1.35 * s, 1.95 * s, 1.35 * s), 0.35, turn=turned(way))
    white = [(5.1, 2.25 * k, 2.45) for k in (-1, 1)]

    def pale(p, n):
        color = np.broadcast_to(tone(0x17100F), p.shape).copy()
        for f, w, z in white:
            q = np.array(place(f, w, z))
            color = mixed(color, tone(0xFFF6E6), smooth(1.12 * s, 0.95 * s, np.sqrt(((p - q) ** 2).sum(axis=1))))
        return color

    dress(head.mesh("head", painted("head", rough=0.12, coat=0.9)), pale)
    wings = Clay((x0 - reach, y0 - reach, z0 - 1), (x0 + reach, y0 + reach, z0 + 8 * s), 0.09)
    wings.ball(place(-0.9, 0, 1.3), (5.7 * s, 5.35 * s, 4.7 * s), 0.1, turn=turned(way))
    wings.block((x0 - reach, y0 - reach, z0 - 3), (x0 + reach, y0 + reach, z0 + 0.75 * s), 0.1, 0.4, cut=True)
    dots = [(2.6, 0, 1.15), (1.5, 2.9, 1.1), (1.5, -2.9, 1.1), (-1.6, 2.0, 1.25), (-1.6, -2.0, 1.25), (-3.9, 3.0, 0.95), (-3.9, -3.0, 0.95)]

    def local(p):
        return ((p[:, 0] - x0) * c + (p[:, 1] - y0) * si) / s, (-(p[:, 0] - x0) * si + (p[:, 1] - y0) * c) / s

    def colors(p, n):
        f, w = local(p)
        color = mixed(tone(shell[0]), tone(shell[1]), 0.35 + 0.5 * noise(f * 0.3, w * 0.3, 2) + 0.4 * smooth(3.4, 1.2, (p[:, 2] - z0) / s))
        for a, b, r in dots:
            color = mixed(color, tone(shell[2]), smooth(r * 1.06, r * 0.94, np.hypot(f - a, w - b)))
        return mixed(color, tone(shell[2]), smooth(0.13, 0.07, np.abs(w)) * smooth(2.9, 2.6, f))

    seam = lambda p, n: -0.22 * s * smooth(0.22, 0.02, np.abs(local(p)[1]))  # noqa: E731
    dress(wings.mesh("wings", painted("wings", rough=0.07, coat=1.0)), colors, seam)
    for side in (-1, 1):
        cord([place(6.9, 0.7 * side, 1.9), place(8.0, 1.3 * side, 2.7), place(8.7, 2.3 * side, 2.4)], 0.17 * s, dark)
        put(primitive("ball", "tip", dark, detail=2), place(8.75, 2.35 * side, 2.4), 0.3 * s)
        spot = Vector(place(6.95, 1.25 * side, 1.95))
        eye(spot, Vector(place(8.4, 2.4 * side, 3)) - spot, 0.44 * s)
        for f, out in ((3.6, 1.1), (0.4, 0.1), (-2.9, -0.9)):
            cord([place(f, 3.8 * side, 0.9), place(f + 0.5 * out, 5.9 * side, 1.3), place(f + 1.3 * out, 7.1 * side, 0.1)], 0.3 * s, dark, 0.3)
