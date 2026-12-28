"""Pieces of land, as small as a key: a geode, a volcano, a bed of succulents, a valley under snow. A longer key has more land: nothing is pulled."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from animals import cells, floor_
from common import *  # noqa: F403
from food import lathe, mixed, tone


def stand(mesh, place, along, over, size):
    """Puts a shape so that its x goes along one way and its z looks over there."""
    x = Vector(along).normalized()
    z = Vector(over) - x * Vector(over).dot(x)
    z = z.normalized() if z.length > 1e-4 else x.orthogonal().normalized()
    thing = put(mesh, place, size)
    thing.rotation_quaternion = Matrix((x, z.cross(x), z)).transposed().to_quaternion()
    return thing


def shape(name, verts, faces, colors, material, smooth_=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([tuple(map(float, v)) for v in verts], [], faces)
    mesh.update()
    mesh.polygons.foreach_set("use_smooth", [smooth_] * len(mesh.polygons))
    paint(mesh, np.asarray(colors, dtype=np.float32))
    mesh.materials.append(material)
    return mesh


# A geode


def crystal(name, root, tip, material, chance):
    """Six sides and a point that is not quite in the middle."""
    verts, colors, faces = [], [], []
    off = chance.uniform(-0.18, 0.18, 2)
    for z, r, share in ((-0.6, 0.92, 0.0), (0.0, 1.0, 0.1), (0.64, 0.94, 0.62)):
        for k in range(6):
            a = math.tau * k / 6
            verts.append((r * math.cos(a), r * math.sin(a), z + (chance.uniform(-0.09, 0.09) if z > 0.1 else 0)))
            colors.append(mixed(tone(root), tone(tip), np.array(share)))
    verts.append((off[0], off[1], 1.0))
    colors.append(tone(tip) * 1.05)
    for ring in range(2):
        for k in range(6):
            faces.append((ring * 6 + k, ring * 6 + (k + 1) % 6, ring * 6 + 6 + (k + 1) % 6, ring * 6 + 6 + k))
    faces += [(12 + k, 12 + (k + 1) % 6, 18) for k in range(6)]
    return shape(name, verts, faces, np.array(colors).reshape(-1, 3), material)


def geode(cap, look):
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    rock, bands = [tone(c) for c in look["rock"]], [tone(c) for c in look["bands"]]
    high = 8.6

    def deep(x, y):
        """How far inside the shell, which is rounder than the key and has no straight line."""
        w, d, middle, _ = cap.section(high)
        r = min(5.6, w, d)
        qx, qy = np.abs(x) - (w - r), np.abs(y - middle) - (d - r)
        return r - np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) - np.minimum(np.maximum(qx, qy), 0) + 0.95 * noise(x * 0.26, y * 0.26, 2)

    def colors(x, y, d):
        e = deep(x, y)
        stone = mixed(rock[0], rock[1], 0.5 + 0.9 * noise(x * 0.9, y * 0.9, 3))
        step = np.clip((e - 1.25) / 1.75, 0, 0.999) * (len(bands) - 1)
        number = step.astype(int)
        ring = mixed(np.array(bands)[number], np.array(bands)[number + 1], smooth(0.35, 0.65, step - number)) * (0.93 + 0.07 * np.sin(step * math.tau * 2))[..., None]
        color = mixed(stone, ring, smooth(1.15, 1.32, e))
        return mixed(color, tone(look["gem"][0]) * 0.6, smooth(2.9, 3.15, e))

    bump = lambda x, y, d: 0.35 * noise(x * 0.9, y * 0.9, 3) * smooth(1.6, 0.9, deep(x, y)) - 3.6 * smooth(2.7, 5.6, deep(x, y))  # noqa: E731
    ground = floor_(cap, high, colors, bump, 0.42, 0.15, look["rock"][0], round_=1.3, name="shell", hollow=True)
    gem = painted("gem", rough=0.08, coat=0.7, glow=0.1)
    kinds = [crystal("crystal", look["gem"][k % 2], look["gem"][2 + k % 3], gem, chance) for k in range(7)]
    apart = 1.12
    for y in np.arange(-DEPTH / 2, DEPTH / 2, apart):
        for x in np.arange(-half, half, apart):
            a, b = x + chance.uniform(-0.5, 0.5) * apart, y + chance.uniform(-0.5, 0.5) * apart
            e = float(deep(np.array(a), np.array(b)))
            if e < 2.75:
                continue
            # Those at the wall lean to the middle, and the largest stand there.
            step = 0.4
            slope = Vector((ground(a - step, b) - ground(a + step, b), ground(a, b - step) - ground(a, b + step), 2 * step))
            way = (slope.normalized() * 0.9 + Vector(TOWARD) * 0.55 + Vector((*chance.normal(0, 0.17, 2), 0))).normalized()
            size = chance.uniform(0.5, 0.78) + 0.5 * float(smooth(3, 6.5, e)) * chance.uniform(0.1, 1) ** 2
            put(kinds[chance.integers(len(kinds))], Vector((a, b, ground(a, b))), (size, size, size * chance.uniform(2.3, 3.7)), way, chance.uniform(0, 1))


# A volcano


def volcano(cap, look):
    noise, half = Noise(look["seed"]), cap.width / 2
    chance = np.random.default_rng(look["seed"])
    dark, pale, hot, bright = (tone(look[c]) for c in ("dark", "pale", "hot", "bright"))
    # One in the middle, or one to the left and smaller ones after it.
    cones = [(0.0 if cap.width < 27 else -half + 9.5, 1.5, 0.94)]
    while cones[-1][0] + 17 < half:
        size = (0.62, 0.86, 0.7, 0.95)[len(cones) % 4]
        cones.append((cones[-1][0] + chance.uniform(13.5, 17), chance.uniform(1.0, 2.4), size))
    streams = [[(-1.75, 0.55), (-0.85, 0.34), (-2.7, 0.36)] for _ in cones]

    def land(x, y):
        """How high it is, how much lava is there, and how near to the middle of the stream."""
        rise, lava, crater = np.zeros(np.broadcast(x, y).shape), np.zeros(np.broadcast(x, y).shape), np.zeros(np.broadcast(x, y).shape)
        first, second, _ = cells(x + 0.9 * noise(x * 0.4, y * 0.4, 2), y + 0.9 * noise(x * 0.4 + 9, y * 0.4, 2), 2.7, look["seed"])
        cracks = smooth(0.17, 0.03, second - first)
        far = np.full(rise.shape, 99.0)
        for (a, b, size), flows in zip(cones, streams):
            dx, dy = (x - a) / size, (y - b) / size
            r, angle = np.hypot(dx, dy), np.arctan2(dy, dx)
            folds = (0.75 * np.abs(np.sin(3.5 * angle + 1.3 * noise(angle * 1.7, r * 0.3, 2))) - 0.4 + 0.6 * noise(angle * 2.6 + 11, r * 0.4, 2)) * smooth(1.2, 3.2, r) * smooth(7.6, 4.6, r)
            cone = 12.5 * np.clip(1 - r / 7.6, 0, 1) ** 1.6 + folds
            lip = 12.5 * (1 - 1.7 / 7.6) ** 1.6
            hole = smooth(1.7, 1.1, r)
            cone = np.where(r < 1.7, lip - 1.6 * hole, cone)
            rise = np.maximum(rise, cone * size)
            crater = np.maximum(crater, hole)
            far = np.minimum(far, r)
            for to, broad in flows:
                gap = (angle - to - 0.42 * noise(np.array(to * 3.0), r * 0.33, 2) + math.pi) % math.tau - math.pi
                run = smooth(1.0, 0.55, np.abs(gap) * r / (broad * (0.85 + 0.16 * r))) * smooth(1.2, 1.7, r) * smooth(9.4, 8.0, r)
                lava = np.maximum(lava, run)
        lava = np.maximum(lava, cracks * smooth(5.6, 7.2, far))
        return rise, lava, crater

    def colors(x, y, d):
        rise, lava, crater = land(x, y)
        stone = mixed(dark, pale, 0.3 + 0.9 * noise(x * 0.8, y * 0.8, 3) + 0.09 * rise)
        fire = mixed(hot, bright, np.maximum(smooth(0.45, 1.0, lava) * (0.75 + 0.5 * noise(x * 0.9, y * 0.9, 2)), crater))
        # The stone beside it is warm.
        color = mixed(stone, hot * 0.45, smooth(0.02, 0.4, lava) * 0.8)
        return mixed(color, fire, np.maximum(smooth(0.35, 0.55, lava), smooth(0.35, 0.8, crater)))

    def bump(x, y, d):
        rise, lava, crater = land(x, y)
        return rise + 0.24 * noise(x * 1.1, y * 1.1, 3) * (1 - np.maximum(lava, crater)) - 0.22 * smooth(0.1, 0.8, lava)

    ground = floor_(cap, 4.2, colors, bump, 0.55, 0.1, look["dark"], name="lava", glow=0.55)
    # Small stones, and what the mountain threw out.
    stones = [primitive("ball", "stone", plastic("stone", c, 0.7), detail=1, smooth=False) for c in (look["dark"], look["pale"])]
    for _ in range(int(cap.width * 2.2)):
        x, y = chance.uniform(-half + 0.9, half - 0.9), chance.uniform(-8.2, 7.6)
        _, lava, crater = land(np.array(x), np.array(y))
        if lava < 0.1 and crater < 0.1:
            put(stones[chance.integers(2)], (x, y, ground(x, y)), tuple(chance.uniform(0.14, 0.42, 3)), turn=chance.uniform(0, 3))
    # Smoke, lit from below.
    puff = plastic("smoke", look["smoke"], 0.9, soft=0.3)
    for a, b, size in cones:
        smoke, foot = Clay((a - 7, b - 7, 5), (a + 8, b + 9, 20), 0.1), Vector((a, b, ground(a, b) + 0.5))
        for u, v, z, r_ in ((0.0, 0.4, 0.4, 0.7), (0.45, 1.1, 0.9, 0.95), (-0.4, 1.5, 1.0, 0.75), (1.6, 1.7, 1.2, 1.2), (0.7, 2.2, 1.2, 0.95), (3.0, 1.9, 1.3, 0.95), (2.4, 2.6, 1.3, 0.75)):
            smoke.ball(tuple(foot + (FACING @ Vector((u, v, z))) * size), r_ * size, 0.22)
        smoke.mesh("smoke", puff)


# Succulents


def leaf(name, colors, material, broad=0.34, thick=0.16, point=0.72):
    """Fat and pointed, one long, its upper side hollow. - colors: at its root, in its middle, at its tip."""
    rows, around = 13, 10
    verts, shades, faces = [], [], []
    for i in range(rows):
        t = i / (rows - 1)
        w = broad * (math.sin(math.pi * min(t / point, 1) * 0.5) ** 0.8 if t < point else math.sqrt(max(1 - ((t - point) / (1 - point)) ** 1.7, 0))) + 0.015
        w = w if t > 0 else broad * 0.35
        h = thick * (0.55 + 0.75 * math.sin(math.pi * min(t + 0.12, 1))) * min(1, (1.04 - t) * 5)
        color = mixed(mixed(tone(colors[0]), tone(colors[1]), np.array(smooth(0.05, 0.6, t))), tone(colors[2]), np.array(smooth(0.72, 0.97, t)))
        for k in range(around):
            a = math.tau * k / around
            up = math.sin(a)
            verts.append((t, w * math.cos(a), h * up * (0.45 if up > 0 else 1) + 0.16 * t * t + 0.07 * math.cos(a) ** 2 * math.sin(math.pi * t)))
            shades.append(color * (1.0 if up > -0.2 else 0.85))
    for i in range(rows - 1):
        for k in range(around):
            faces.append((i * around + k, i * around + (k + 1) % around, (i + 1) * around + (k + 1) % around, (i + 1) * around + k))
    faces.append(tuple(range((rows - 1) * around, rows * around)))
    return shape(name, verts, faces, np.array(shades).reshape(-1, 3), material, True)


def rosette(middle, reach, mesh, count, turn, up, chance, open_=1.0):
    """Leaves in the spiral that plants grow in, those inside still upright."""
    side = Vector((1, 0, 0))
    side = (side - up * side.dot(up)).normalized()
    ahead = up.cross(side)
    for k in range(count):
        f = (k + 0.6) / count
        a, lies = turn + k * 2.39996, math.radians(12 + 68 * f**0.72 * open_ + chance.normal(0, 2.5))
        out = side * math.cos(a) + ahead * math.sin(a)
        way = up * math.cos(lies) + out * math.sin(lies)
        long = reach * (0.34 + 0.66 * f**0.75) * chance.uniform(0.95, 1.05)
        stand(mesh, middle + out * reach * 0.1 * f + up * reach * 0.12 * (1 - f), way, up - out * 0.3, (long, long * (1.15 - 0.25 * f), long))


class Within(Cap):
    """The same key, but for its rim."""

    def __init__(self, cap, rim):
        super().__init__(cap.width)
        self.rim = rim

    def distance(self, x, y, z=0.0, inset=0.0):
        return super().distance(x, y, z, inset + self.rim)


def succulents(cap, look):
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    soil = lambda x, y, d: mixed(tone(look["soil"][0]), tone(look["soil"][1]), 0.45 + 0.9 * noise(x * 1.3, y * 1.3, 3))  # noqa: E731
    cap_body(cap, plastic("pot", look["pot"], 0.62), height=6.3, bevel=0.5, dish=0)
    ground = floor_(Within(cap, 1.0), 6.4, soil, lambda x, y, d: 0.5 * smooth(0, 4, d) + 0.12 * noise(x, y, 2), 0.9, side=None, round_=0.25, name="soil")
    skin = painted("leaf", rough=0.42, coat=0.15)
    plants = [(leaf("leaf", colors, skin, *form), count, open_) for colors, form, count, open_ in look["plants"]]
    taken = []

    def free(x, y, r, wall):
        return float(cap.distance(np.array(x), np.array(y), 6.0)) > r * wall and all((x - a) ** 2 + (y - b) ** 2 > (0.87 * (r + c)) ** 2 for a, b, c in taken)

    def grow(x, y, r, kind):
        taken.append((x, y, r))
        mesh, count, open_ = plants[kind % len(plants)]
        up = (Vector((0, 0, 1)) * 0.75 + Vector(TOWARD) * 0.45 + Vector((x * 0.012 if cap.width < 27 else chance.normal(0, 0.06), chance.normal(0, 0.05), 0))).normalized()
        rosette(Vector((x, y, ground(x, y) + 0.35)), r, mesh, max(int(count * min(r / 4, 1) ** 0.7), 9), chance.uniform(0, 6), up, chance, open_)

    narrow = min(half / 8.3, 1)
    x, kind = (-half + 5.9 if cap.width > 13 else 0.0), 0
    while x < half - 4.0 or not taken:
        grow(x, 2.1 if kind % 2 == 0 else -1.6, 5.3 * narrow**0.6, kind)
        x += chance.uniform(9.6, 11.2)
        kind += 1
    for r in (3.9, 3.1, 2.5, 1.9, 1.5):
        for _ in range(int(60 * cap.width / 16)):
            x, y = chance.uniform(-half, half), chance.uniform(-8.6, 7.1 - 0.35 * r)
            if free(x, y, r, 0.62):
                kind += 1
                grow(x, y, r, kind)
    pebbles = [primitive("ball", "pebble", plastic("pebble", c, 0.6), detail=2) for c in look["pebbles"]]
    for _ in range(int(cap.width * 16)):
        x, y = chance.uniform(-half + 1, half - 1), chance.uniform(-8.2, 7.8)
        if float(cap.distance(np.array(x), np.array(y), 6.0)) > 1.1:
            put(pebbles[chance.integers(len(pebbles))], (x, y, ground(x, y) + 0.05), (chance.uniform(0.25, 0.5), chance.uniform(0.2, 0.4), 0.24), turn=chance.uniform(0, 3))


# A valley


def alps(cap, look):
    chance, noise, half = np.random.default_rng(look["seed"]), Noise(look["seed"]), cap.width / 2
    stone, shade, snow, grass, field = (tone(look[c]) for c in ("stone", "shade", "snow", "grass", "field"))
    peaks, x = [], -half + 1.5
    tall = (6.4, 9.6, 7.2, 10.2, 6.8, 8.8)
    if cap.width < 27:
        peaks = [(0.6 * narrow_, *rest) for narrow_, rest in ((0, (3.6, 10.0, 0.4)),)]
        peaks += [(-half * 0.62, 4.6, 7.0, 2.0), (half * 0.66, 4.4, 7.6, 4.1)]
    else:
        k = 0
        while x < half - 1:
            peaks.append((x, chance.uniform(3.0, 5.0), tall[k % len(tall)], chance.uniform(0, 6)))
            x += chance.uniform(4.6, 6.6)
            k += 1

    def rise(x, y):
        high = np.zeros(np.broadcast(x, y).shape)
        for a, b, top, turn in peaks:
            dx, dy = x - a, (y - b) * 0.92
            r, angle = np.hypot(dx, dy), np.arctan2(dy, dx)
            ridges = 1 + 0.2 * np.abs(np.sin(1.5 * angle + turn)) + 0.13 * noise(angle * 1.9 + a, r * 0.3, 2)
            high = np.maximum(high, top - 1.28 * r * ridges * (1 - 0.018 * np.minimum(r, 25)))
        # They end before the key does.
        high = high * smooth(0.1, 2.6, cap.distance(x, y, 4.6))
        rough = np.abs(noise(x * 0.5, y * 0.5, 3))
        return np.maximum(high, 0) + 1.1 * (0.35 - rough) * smooth(0.4, 3, high)

    def lake(x, y):
        return smooth(0.0, 0.35, 1 - np.hypot((x - look["lake"][0] * min(half / 8.3, 1)) / 3.7, (y + 5.3) / 1.75) + 0.12 * noise(x * 0.6, y * 0.6, 2))

    def colors(x, y, d):
        z, e = rise(x, y), 0.15
        steep = np.hypot(rise(x + e, y) - rise(x - e, y), rise(x, y + e) - rise(x, y - e)) / (2 * e)
        rock = mixed(shade, stone, 0.5 + 0.9 * noise(x * 0.7 + z * 0.8, y * 0.7, 3))
        low = mixed(grass, field, 0.45 + 0.9 * noise(x * 0.35, y * 0.35, 3))
        color = mixed(low, rock, smooth(0.7, 2.2, z + 0.7 * noise(x, y, 2)))
        lies = smooth(3.4, 5.2, z + 1.5 * noise(x * 0.8, y * 0.8, 3)) * smooth(2.5, 1.35, steep - 0.12 * z)
        color = mixed(color, snow, lies)
        return mixed(color, mixed(tone(look["water"][0]), tone(look["water"][1]), 0.5 + noise(x * 0.5, y * 0.9, 2)), lake(x, y))

    bump = lambda x, y, d: (rise(x, y) + 0.12 * noise(x * 0.8, y * 0.8, 2)) * (1 - lake(x, y)) - 0.3 * lake(x, y)  # noqa: E731
    ground = floor_(cap, 4.6, colors, bump, 0.62, 0.08, look["earth"], name="land")
    trees = [lathe([(0.13, -0.3), (0.13, 0.25), (0.62, 0.25), (0.26, 0.95), (0.47, 0.9), (0.18, 1.5), (0.33, 1.46), (0.02, 2.2)], plastic("tree", c, 0.8), 9, "tree") for c in look["trees"]]
    # They lean back, or one would see them only from above.
    up = (Vector((0, 0, 1)) * 0.5 + Vector(UP) * 0.8).normalized()
    cabin = (look["cabin"] * min(half / 8.3, 1), -3.1)
    placed = []
    for _ in range(int(cap.width * 34)):
        x, y = chance.uniform(-half + 0.7, half - 0.7), chance.uniform(-8.3, 6)
        z = float(rise(np.array(x), np.array(y)))
        wood = float(noise(np.array(x * 0.22 + 5), np.array(y * 0.22), 2))
        if z > 3.6 or wood < -0.06 - 0.1 * (z > 0.6) or lake(np.array(x), np.array(y)) > 0.02 or float(cap.distance(np.array(x), np.array(y), 4.6)) < 0.8:
            continue
        if any((x - a) ** 2 + (y - b) ** 2 < 0.42 for a, b in placed) or (x - cabin[0]) ** 2 + ((y - cabin[1] + 0.9) / 1.3) ** 2 < 3.4:
            continue
        placed.append((x, y))
        size = chance.uniform(0.75, 1.15) * (1 - 0.09 * z)
        put(trees[chance.integers(len(trees))], (x, y, ground(x, y)), size, up, chance.uniform(0, 3))
    # Somebody lives there, and has the light on.
    foot = Matrix.Translation((*cabin, ground(*cabin) - 0.35)) @ Vector((0, 0, 1)).rotation_difference(up).to_matrix().to_4x4() @ Matrix.Rotation(-0.32, 4, "Z")
    walls, roof = plastic("walls", look["walls"], 0.7), plastic("roof", look["roof"], 0.6)
    x, y, low, high, top = 1.25, 0.95, -0.8, 1.15, 2.1

    def part(verts, faces, material, thick=0.0):
        mesh = bpy.data.meshes.new("cabin")
        mesh.from_pydata([tuple(foot @ Vector(v)) for v in verts], [], faces)
        thing = add(mesh, material)
        if thick:
            thing.modifiers.new("thick", "SOLIDIFY").thickness = thick

    part([(a, b, c) for c in (low, high) for a, b in ((-x, -y), (x, -y), (x, y), (-x, y))] + [(0, -y, top), (0, y, top)],
        [(0, 1, 5, 8, 4), (1, 2, 6, 5), (2, 3, 7, 9, 6), (3, 0, 4, 7), (4, 5, 8), (6, 7, 9)][:4], walls)
    for way in (-1, 1):
        part([(0, -y - 0.35, top + 0.1), (0, y + 0.35, top + 0.1), (way * (x + 0.45), y + 0.35, high - 0.25), (way * (x + 0.45), -y - 0.35, high - 0.25)], [(0, 1, 2, 3)], roof, 0.2)
    lit = plastic("pane", 0xFFC24A, 0.4, glow=1.2)
    for a, b, wide, tall_ in ((-0.55, 0.62, 0.26, 0.28), (0.55, 0.62, 0.26, 0.28), (0, 1.4, 0.18, 0.2)):
        part([(a - wide, -y - 0.03, b - tall_), (a + wide, -y - 0.03, b - tall_), (a + wide, -y - 0.03, b + tall_), (a - wide, -y - 0.03, b + tall_)], [(0, 1, 2, 3)], lit)
