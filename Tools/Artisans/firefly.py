"""A firefly at night: our own creature, after which the keyboard is named. On a longer key it sits in a forest, with others of its kind around."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403


def firefly(cap, look):
    half = cap.width / 2
    creature(look, min(half / 6.9, 1.0))
    isLong = cap.width > 17
    where = -half + 7.4 if isLong else 0.0
    if isLong or cap.width < 16:
        fit(0.87 if isLong else 0.9, tuple(at(0, -6.6, 3.0)))
    bpy.context.view_layer.update()
    for thing in bpy.context.scene.objects:
        thing.matrix_world = Matrix.Translation((where, 0, 0)) @ thing.matrix_world
    forest(cap, look, where)


def forest(cap, look, where):
    """Moss and ferns, mushrooms and flowers, lit by those that fly over them."""
    chance, noise = np.random.default_rng(look["seed"]), Noise(look["seed"])
    half, deep, high = cap.width / 2, DEPTH / 2, 3.0
    area = cap.width / 12.5
    cap_body(cap, plastic("seat", look["seat"], 0.55, 0.1), height=high, bevel=0.9, dish=0.1)

    def inside(x, y):
        return cap.distance(np.asarray(x), np.asarray(y), 3.0)

    def ground(x, y):
        return high - 0.35 + 0.9 * smooth(0.2, 2.4, inside(x, y)) * (0.75 + 0.8 * noise(np.asarray(x) * 0.22, np.asarray(y) * 0.22, 2))

    taken = [(where, -1.0 + 1.6 * k, 5.4) for k in (-2, -1, 0, 1, 2, 3)]

    def spots(count, room, wall):
        found = 0
        for _ in range(count * 80):
            if found >= count:
                return
            x, y = chance.uniform(-half, half), chance.uniform(-deep, deep)
            if float(inside(x, y)) < wall or any((x - a) ** 2 + (y - b) ** 2 < (0.9 * (room + r)) ** 2 for a, b, r in taken):
                continue
            taken.append((x, y, room))
            found += 1
            yield x, y, Vector((x, y, float(ground(x, y))))

    # Things stand up toward whoever looks, or one would see them only from above.
    up = (Vector(TOWARD) * 0.62 + Vector(UP) * 0.78).normalized()
    # Mushrooms in groups.
    stalk, spot = plastic("stalk", 0xF6E6CB, 0.5, 0.1, 0.3, glow=0.08), primitive("ball", "spot", plastic("spot", 0xFFF3DC, 0.5, glow=0.15), detail=3)
    for x, y, foot in spots(round((cap.width - 13) / 10.5), 2.7, 2.4):
        cap_ = primitive("ball", "hat", plastic("hat", look["caps"][chance.integers(len(look["caps"]))], 0.3, 0.5, 0.2, glow=0.1), detail=4)
        for a, b, size, long in ((0, 0.2, 2.0, 2.3), (-1.9, -1.3, 1.25, 1.2), (1.8, -1.5, 1.0, 0.9)):
            way = (up + Vector((0.12 * a + chance.normal(0, 0.05), 0, 0))).normalized()
            root = foot + Vector((a, b, -0.3))
            top = root + way * long
            cord([root, root.lerp(top, 0.5) + Vector((0.12, 0, 0)), top], 0.42 * size, stalk, 0.25)
            put(cap_, top, (size, size, size * 0.78), way)
            turn = way.to_track_quat("Z", "Y")
            for k in range(11):
                e = 1 - 0.93 * (k + 0.4) / 11
                flat = math.sqrt(1 - e**2)
                out = turn @ Vector((flat * math.cos(2.4 * k + size), flat * math.sin(2.4 * k + size), e * 0.78))
                if e > 0.12:
                    put(spot, top + out * size * 0.99, (0.2 * size * chance.uniform(0.7, 1.2),) * 2 + (0.07 * size,), turn @ Vector((flat * math.cos(2.4 * k + size), flat * math.sin(2.4 * k + size), e / 0.78)))
    # Ferns.
    leaves = [plastic("leaf", c, 0.5, 0.15, 0.2, glow=0.06) for c in (0x1F9E6B, 0x37B56E, 0x178A7A)]
    for x, y, foot in spots(round(1.0 * area - 0.6), 2.6, 2.6):
        leaf = leaves[chance.integers(len(leaves))]
        blade = primitive("ball", "blade", leaf, detail=2)
        for k in range(7):
            a = math.tau * k / 7 + chance.normal(0, 0.14)
            out, long = Vector((math.cos(a), math.sin(a), 0)), chance.uniform(2.9, 3.9)
            points = [foot + out * long * t + Vector((0, 0, 0.2 + 2.6 * t * (1.15 - t))) for t in np.linspace(0, 1, 12)]
            cord(points[::3] + points[-1:], 0.13, leaf, 0.6)
            for t, (p, q) in enumerate(zip(points[2:], points[3:])):
                along = (q - p).normalized()
                size = 0.95 * math.sin(math.pi * (0.22 + 0.72 * t / 9)) + 0.1
                for side in (-1, 1):
                    across = along.cross(Vector((0, 0, 1))).normalized() * side
                    thing = put(blade, p + (across + along * 0.45) * size * 0.55, (size * 0.6, 0.15, 0.06))
                    way = (across + along * 0.55).normalized()
                    thing.rotation_quaternion = Matrix((way, Vector((0, 0, 1)).cross(way).normalized(), Vector((0, 0, 1)))).transposed().to_quaternion()
    # Small white flowers.
    petal, heart = primitive("ball", "petal", plastic("petal", 0xFFF6FF, 0.5, 0.1, 0.3, glow=0.15), detail=2), primitive("ball", "heart", plastic("heart", look["glow"], 0.5, glow=0.4), detail=2)
    for x, y, foot in spots(0 if look.get("bare") else round(1.7 * area), 1.0, 1.0):
        middle, turn = foot + Vector((0, 0, 0.95)), chance.uniform(0, 1)
        for k in range(5):
            a = math.tau * k / 5 + turn
            thing = put(petal, middle + Vector((math.cos(a), math.sin(a), 0.05)) * 0.52, (0.46, 0.3, 0.1), turn=a)
        put(heart, middle + Vector((0, 0, 0.1)), 0.24)
    # Others of its kind.
    for k, u in enumerate(np.arange(where + 9.5, half - 3, 10.5)):
        flying(u + chance.uniform(-1, 1), (3.4, -2.6, 1.0)[k % 3] + chance.uniform(-0.8, 0.8), chance.uniform(-0.6, 0.6) + (math.pi if k % 2 else 0), look)
    # Moss covers the rest.
    greens = [primitive("ball", "moss", plastic("moss", c, 0.8, soft=0.1, glow=0.03), detail=1) for c in (0x0A3A40, 0x0E4F4A, 0x14695A, 0x1F8463, 0x46A35A)]
    count = int(2600 * area)
    mx, my = chance.uniform(-half, half, count), chance.uniform(-deep, deep, count)
    near, foot = inside(mx, my), ground(mx, my)
    shades = np.clip((noise(mx * 0.22, my * 0.22 + 20, 2) * 1.4 + 0.5) * len(greens) + chance.normal(0, 0.6, count), 0, len(greens) - 1).astype(int)
    for k in np.nonzero(near > 0.25)[0]:
        put(greens[shades[k]], (mx[k], my[k], foot[k] + chance.uniform(-0.1, 0.35)), chance.uniform(0.24, 0.5))


def flying(u, v, turn, look):
    """A small one, seen from above, whose light falls on what is under it."""
    middle, along = at(u, v, 8.2), FACING @ Vector((math.cos(turn), math.sin(turn), 0))
    across, front = Vector(TOWARD).cross(along).normalized(), Vector(TOWARD)
    lamp = bpy.data.lights.new("lamp", "POINT")
    (lamp.energy, lamp.color, lamp.shadow_soft_size) = (2600, (1, 0.68, 0.16), 0.7)
    thing = bpy.data.objects.new("lamp", lamp)
    thing.location = middle - front * 1.6
    bpy.context.collection.objects.link(thing)

    def part(material, place, size):
        thing = put(primitive("ball", "part", material, detail=3), middle + along * place[0] + across * place[1] + front * place[2], size)
        thing.rotation_quaternion = Matrix((along, across, front)).transposed().to_quaternion()

    skin, dark = plastic("skin", look["skin"], 0.35, 0.4, 0.2, glow=0.08), plastic("dark", look["dark"], 0.35, 0.4)
    part(plastic("lit", look["glow"], 0.35, 0.3, 0.3, glow=1.5), (-1.2, 0, 0), (1.35, 0.95, 0.85))
    # Stripes only where it is alone: among others it would be a bee.
    for x in (-0.75, -1.45) if look.get("bare") else ():
        part(dark, (x, 0, 0.05), (0.13, 0.96, 0.87))
    part(dark, (0.2, 0, 0.1), (0.62, 0.8, 0.7))
    part(skin, (1.15, 0, 0.2), (0.85, 0.92, 0.8))
    for side in (-1, 1):
        part(plastic("eye", 0x160C22, 0.06, 1.0), (1.45, side * 0.5, 0.72), (0.27, 0.27, 0.24))
        part(plastic("shine", 0xFFFFFF, 0.2, glow=1.4), (1.42, side * 0.46 + 0.06, 0.94), (0.09, 0.09, 0.06))
        root = middle + along * 1.7 + across * side * 0.3 + front * 0.5
        cord([root, root + along * 0.5 + across * side * 0.25 + front * 0.2, root + along * 0.8 + across * side * 0.7], 0.09, dark, 0.2)
        part(plastic("tip", look["glow"], 0.3, glow=1.0), (2.5, side * 1.0, 0.5), (0.2, 0.2, 0.2))
        glass = plastic("wing", look["wing"], 0.15, 0.7, glow=0.25)
        glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.5
        for a, long in ((0.35, 2.5), (-0.35, 1.9)):
            way = across * side * math.cos(a) + along * math.sin(a)
            thing = put(primitive("ball", "wing", glass, detail=3), middle + along * 0.3 + front * 0.75 + way * long * 0.55, (long * 0.55, long * 0.23, 0.05))
            thing.rotation_quaternion = Matrix((way, front.cross(way).normalized(), front)).transposed().to_quaternion()


def creature(look, wide):
    """After the real beetle: a hood over its head, wing cases with a pale edge, three pairs of legs, and a lamp only where its body ends. It holds
    that with its hands and looks at whoever types. Nothing on it is quite the same left and right, as on what is made by hand."""
    noise = Noise(look["seed"] + 5)
    skin, dark, pale, glow, deep = (np.array(rgb(look[name])[:3]) for name in ("skin", "dark", "edge", "glow", "deep"))

    def mix(a, b, share):
        share = np.clip(np.asarray(share), 0, 1)[..., None]
        return a * (1 - share) + b * share

    def way_(degrees):
        """For `Clay.ball`: its own right, up and front, turned this far in the picture."""
        a = math.radians(degrees)
        c, s = math.cos(a), math.sin(a)
        right, up, front = Vector((1, 0, 0)) * c + Vector(UP) * s, Vector(UP) * c - Vector((1, 0, 0)) * s, Vector(TOWARD)
        return [[right[i], up[i], front[i]] for i in range(3)]

    def dressed(thing, colors, bumps=None):
        """- colors, bumps: take where a point is in the picture, right and up. Clay keeps a few dents of the fingers."""
        count = len(thing.data.vertices)
        places, ways = np.empty(count * 3, dtype=np.float32), np.empty(count * 3, dtype=np.float32)
        thing.data.vertices.foreach_get("co", places)
        thing.data.vertices.foreach_get("normal", ways)
        places, ways = places.reshape(-1, 3), ways.reshape(-1, 3)
        u, v = seen(places)
        dents = noise(places[:, 0] * 0.8 + places[:, 2] * 0.5, places[:, 1] * 0.8 + 9, 2)
        out = 0.045 * dents + (0 if bumps is None else bumps(u, v))
        thing.data.vertices.foreach_set("co", (places + ways * out[:, None]).astype(np.float32).ravel())
        thing.data.update()
        paint(thing.data, colors(u, v) * (1 + 0.16 * dents)[:, None])

    flesh = painted("flesh", rough=0.55, coat=0.12)
    shell = painted("shell", rough=0.36, coat=0.35)

    # Its head leans to one side.
    lean, neck = math.radians(-6), (0.0, 1.6)

    def tilted(u, v):
        a, b = u * wide - neck[0], v - neck[1]
        return neck[0] + a * math.cos(lean) - b * math.sin(lean), neck[1] + a * math.sin(lean) + b * math.cos(lean)

    def upright(u, v):
        a, b = u - neck[0], v - neck[1]
        return (neck[0] + a * math.cos(lean) + b * math.sin(lean)) / wide, neck[1] - a * math.sin(lean) + b * math.cos(lean)

    turn = way_(math.degrees(lean))
    head = Clay((-9, -12, 1), (9, 12, 20))
    head.ball(tuple(at(*tilted(0, 3.7), 8.0)), (4.6 * wide, 3.5, 3.9), 0, turn=turn)
    head.ball(tuple(at(*tilted(0, 2.3), 8.3)), (4.5 * wide, 2.3, 3.5), 1.2, turn=turn)

    def on(u, v):
        found = head.hit(*tilted(u, v))
        return (Vector(found[0]), Vector(found[1])) if found else (Vector(at(0, 3, 9)), Vector(TOWARD))

    # Beads for eyes, pressed into the clay under a lid. What shines on them is the window.
    bead, eyes = primitive("ball", "bead", plastic("bead", 0x060405, 0.09, 0.35, shine=0.3), detail=5), []
    for side, size in ((-1, 1.3), (1, 1.26)):
        spot, way = on(side * 2.3, 3.0)
        middle = spot - way * 0.42 * size
        eyes.append((middle, size))
        over = (Vector(UP) + Vector(TOWARD) * 0.1).normalized()

        def lid(x, y, z, middle=middle, size=size, over=over):
            p = (x - middle[0], y - middle[1], z - middle[2])
            ball_ = np.sqrt(p[0] ** 2 + p[1] ** 2 + p[2] ** 2) - size * 1.16
            return np.maximum(ball_, 0.94 * size - (p[0] * over[0] + p[1] * over[1] + p[2] * over[2]))

        head.add(lid, np.array(middle) - 1.2 * size, np.array(middle) + 1.2 * size, 0.1)
    face = head.mesh("head", flesh)

    def blush(u, v):
        a, b = upright(u, v)
        warm = sum(np.exp(-(((a - side * 3.5) / 0.95) ** 2) - ((b - 1.45) / 0.7) ** 2) for side in (-1, 1))
        color = mix(skin * 1.12, skin * 0.62, smooth(3.6, 6.6, b))
        return mix(color, np.array(rgb(look["cheek"])[:3]), 0.55 * warm)

    dressed(face, blush)
    window = primitive("ball", "window", plastic("window", 0xFFFFFF, 0.3, glow=1.1), detail=3)
    for middle, size in eyes:
        put(bead, middle, size)
        out = (Vector(TOWARD) + Vector(UP) * 0.33 - Vector((0.4, 0, 0))).normalized()
        put(window, middle + out * size * 0.95, (0.26 * size, 0.26 * size, 0.1 * size), out)
    mouth = [on(u, v) for u, v in ((-0.85, 1.42), (-0.3, 1.02), (0.42, 1.04), (1.05, 1.52))]
    cord([spot + way * 0.03 for spot, way in mouth], 0.13, plastic("line", look["dark"], 0.5))

    # The hood: a shell around its head, open to the front.
    hood = Clay((-10, -12, -1), (10, 14, 18))
    hood.ball(tuple(at(*tilted(0, 4.3), 6.6)), (6.5 * wide, 4.9, 4.6), 0, turn=turn)
    hood.ball(tuple(at(*tilted(0, 2.35), 11.4)), (5.05 * wide, 4.55, 6.0), 0.35, cut=True, turn=turn)

    def shield(u, v):
        a, b = upright(u, v)
        rim = np.sqrt((a / 5.05) ** 2 + ((b - 2.35) / 4.55) ** 2)
        outer = np.sqrt((a / 6.5) ** 2 + ((b - 4.3) / 4.9) ** 2)
        spots = sum(np.exp(-(((a - side * 3.3) / 1.0) ** 2) - ((b - 7.0) / 0.6) ** 2) for side in (-1, 1))
        color = mix(dark, np.array(rgb(look["blush"])[:3]), 0.85 * smooth(0.45, 0.7, spots))
        return mix(color, pale, np.maximum(smooth(1.13, 1.05, rim), smooth(0.93, 0.98, outer)))

    dressed(hood.mesh("hood", shell), shield)

    # Feelers of beads, one of them bent.
    feeler = primitive("ball", "feeler", plastic("feeler", look["dark"], 0.4, 0.3), detail=3)
    for way in (((-1.5, 6.1), (-2.2, 8.0), (-3.9, 9.5), (-5.6, 9.4)), ((1.4, 6.2), (1.9, 8.2), (3.3, 10.0), (4.5, 9.0))):
        a, b, c, d = (np.array(at(*tilted(*p), z)) for p, z in zip(way, (11.0, 11.9, 12.0, 11.8)))
        for k in range(11):
            t = k / 10
            place = a * (1 - t) ** 3 + 3 * b * t * (1 - t) ** 2 + 3 * c * t * t * (1 - t) + d * t**3
            put(feeler, tuple(place), 0.46 - 0.012 * k if k < 10 else 0.5)

    # Its body, in plates that lie over each other. The last ones are the lamp.
    body = Clay((-8, -14, 1), (8, 6, 15))
    for v, z, size in ((-1.4, 6.0, (3.6 * wide, 2.6, 3.0)), (-3.9, 6.2, (4.3 * wide, 3.1, 3.7)), (-6.2, 5.8, (3.5 * wide, 2.7, 3.2))):
        body.ball(tuple(at(0, v, z)), size, 1.3, turn=way_(0))
    lamp = painted("lamp", rough=0.42, coat=0.2, glow=0.5)
    # It lights what is near it more than it shines itself, or it would only be white.
    tree = lamp.node_tree
    path, much = tree.nodes.new("ShaderNodeLightPath"), tree.nodes.new("ShaderNodeMapRange")
    (much.inputs["To Min"].default_value, much.inputs["To Max"].default_value) = (2.4, 0.16)
    tree.links.new(path.outputs["Is Camera Ray"], much.inputs["Value"])
    tree.links.new(much.outputs["Result"], tree.nodes["Principled BSDF"].inputs["Emission Strength"])
    high = 1.62

    def plate(u, v):
        down = (-1.75 - (v + 0.045 * u**2)) / high
        return np.floor(down), down - np.floor(down)

    def rings(u, v):
        number, along = plate(u, v)
        # Lit from inside: brightest in the middle of each plate, and deep where one goes under the next.
        far = np.sqrt((u / (4.5 * wide)) ** 2 + ((v + 5.0) / 4.6) ** 2)
        color = mix(glow, deep, 0.15 + 0.85 * smooth(0.35, 1.0, far) + 0.8 * smooth(0.4, 0.0, along) + 0.35 * smooth(0.8, 1.0, along))
        return mix(dark, color, smooth(-0.04, 0.06, number + along))

    dressed(body.mesh("body", lamp), rings, lambda u, v: 0.42 * plate(u, v)[1] ** 1.5 * smooth(1.0, 0.93, plate(u, v)[1]))

    # Wing cases, half open.
    for side in (-1, 1):
        case, a = Clay((-12, -14, -2), (12, 10, 12)), 15 if side > 0 else 19
        middle = (side * 5.1 * wide, -1.9)
        case.ball(tuple(at(*middle, 4.7)), (2.35, 5.7, 1.35), 0, turn=way_(side * a))

        def cover(u, v, a=math.radians(side * a), middle=middle):
            p, q = u - middle[0], v - middle[1]
            across, along = p * math.cos(a) + q * math.sin(a), -p * math.sin(a) + q * math.cos(a)
            return across, along

        def striped(u, v):
            across, along = cover(u, v)
            return mix(dark * 1.25, pale, smooth(0.76, 0.86, np.sqrt((across / 2.35) ** 2 + (along / 5.7) ** 2)))

        dressed(case.mesh("case", shell), striped, lambda u, v: 0.1 * np.sin(cover(u, v)[0] * 4.6))

    # Three pairs of thin legs. The hands hold the lamp, one higher than the other, and the feet stand on the edge.
    limbs, tips = Clay((-10, -16, 0), (10, 5, 17)), []
    for side, lift in ((-1, 0.75), (1, 0.0)):
        for joints, thick in (
            (((3.3, -0.2, 7.6), (5.3, -1.9 + 0.5 * lift, 9.0), (2.5, -3.1 + lift, 10.3)), 0.46),
            (((3.5, -1.6, 6.8), (6.1, -3.9 + 0.3 * lift, 8.2), (3.9, -5.2 + 0.6 * lift, 9.4)), 0.42),
            (((2.6, -5.6, 6.0), (5.7, -5.6 + 0.4 * lift, 7.4), (4.7 + 0.4 * lift, -8.4, 7.0)), 0.5),
        ):
            places = [at(side * u * wide, v, z) for u, v, z in joints]
            limbs.cord([(*p, thick * r) for p, r in zip(places, (1.25, 1.0, 0.85))], 0.2)
            limbs.ball(tuple(places[1]), thick * 1.2, 0.15)
            limbs.ball(tuple(places[2]), thick * 1.32, 0.2)
            tips.append(seen(np.array(places[2])))
    dressed(limbs.mesh("limbs", flesh), lambda u, v: mix(skin * 0.95, dark, smooth(1.5, 0.8, np.min([np.hypot(u - a, v - b) for a, b in tips], axis=0))))

    # The wings it flies with, folded out from under the cases.
    glass = plastic("wing", look["wing"], 0.12, 0.8, glow=0.12)
    glass.node_tree.nodes["Principled BSDF"].inputs["Alpha"].default_value = 0.62
    vein = plastic("vein", look["edge"], 0.4, glow=0.1)
    for side, a, long in ((-1, 31, 7.2), (1, 25, 6.9)):
        root, a, face = at(side * 3.0 * wide, 0.9, 4.4), math.radians(a), Vector(TOWARD)
        way, across = FACING @ Vector((side * math.cos(a), math.sin(a), 0)), FACING @ Vector((-side * math.sin(a), math.cos(a), 0))
        # On a narrow key they are folded in.
        long *= 1 - 1.7 * (1 - wide)

        def leaf(along, off):
            """A place on a wing: how far out, and from its lower edge to its upper one."""
            broad = 0.36 * long * math.sin(math.pi * along**0.8) ** 0.7 if 0 < along < 1 else 0
            return root + way * long * along + across * off * broad + face * (0.5 * math.sin(math.pi * along) + 0.12 * math.sin(9 * along + 4 * off))

        count, rows = 22, 9
        verts = [tuple(leaf(i / count, -1 + 2 * j / (rows - 1))) for i in range(count + 1) for j in range(rows)]
        mesh = bpy.data.meshes.new("wing")
        mesh.from_pydata(verts, [], [(i * rows + j, i * rows + j + 1, (i + 1) * rows + j + 1, (i + 1) * rows + j) for i in range(count) for j in range(rows - 1)])
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
        add(mesh, glass)
        for edge in (-1, 1):
            cord([leaf(t, edge) for t in np.linspace(0.02, 0.98, 12)], 0.12, vein, 0.4)
        for off, reach in ((-0.45, 0.8), (0.1, 0.92), (0.55, 0.85)):
            cord([leaf(t, off * t) + face * 0.06 for t in np.linspace(0.1, reach, 6)], 0.09, vein, 0.6)
