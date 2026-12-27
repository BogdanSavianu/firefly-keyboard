"""Draws the small microphone for the bar, with fur that moves. One unit is one point on the screen.

    Blender -b --factory-startup -P Tools/Artisans/microphone.py -- <shape> <color> <out folder> [--winds 0,0.35,0.7,1] [--steps 8] [--dots 8] [--samples 48]

Shapes: lean, lying, foam, ball. A picture for each strength of the wind and each step around its loop.
"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *  # noqa: E402,F403

# Roots, tips, the lighter hairs among them, and the metal.
COLORS = {
    "gray": (0x0C0B0B, 0x7C7876, 0xFFFFFF, 0xC9CBD1), "black": (0x020202, 0x121214, 0x5C5C66, 0xB9BBC2), "cream": (0x7A5F40, 0xE3CFB0, 0xFFFAF0, 0xD9B978),
    "pink": (0x8E1F55, 0xF07FB2, 0xFFE3EF, 0xE6E3EA), "blue": (0x173F78, 0x5F9FE0, 0xE2F2FF, 0xD5DBE4), "red": (0x4A060C, 0xD5202C, 0xFF8A7E, 0xC9CBD1),
}
ROOM = {"lean": (46, 44), "foam": (46, 44), "ball": (46, 44), "lying": (80, 44)}


def noise(p, seed):
    """Smooth, from -1 to 1, one number for each place. A few waves in all directions."""
    rng = np.random.default_rng(seed)
    out = np.zeros(len(p))
    for _ in range(7):
        k = rng.normal(size=3) * 0.32
        out += np.sin(p @ k + rng.uniform(0, 6.28))
    return out / 4


def fur(middle, axis, half, radius, length, count, colors, wind, turn, seed=1):
    """Hair on a body with round ends. - half: from its middle to where the ends begin."""
    rng = np.random.default_rng(seed)
    axis = np.array(Vector(axis).normalized())
    side = np.cross(axis, (0, 0, 1.0)) if abs(axis[2]) < 0.9 else np.cross(axis, (1.0, 0, 0))
    side /= np.linalg.norm(side)
    up = np.cross(side, axis)
    # Even over the surface: the round ends together are a ball.
    ball = rng.normal(size=(count, 3))
    ball /= np.linalg.norm(ball, axis=1, keepdims=True)
    along = np.where(rng.uniform(size=count) < half / (half + radius), rng.uniform(-half, half, count), np.sign(ball[:, 0]) * half)
    straight = np.abs(along) < half
    normal = ball.copy()
    normal[straight, 0] = 0
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    way = normal[:, :1] * axis + normal[:, 1:2] * side + normal[:, 2:] * up
    root = np.array(middle) + along[:, None] * axis + way * radius
    long = length * rng.uniform(0.6, 1.15, count) * (1 + 0.25 * noise(root * 1.6, 5))
    # Tufts: hairs that begin near each other lean the same way.
    lean = np.stack([noise(root * 2.2, 11 + k) for k in range(3)], axis=1) * 0.8 + rng.normal(size=(count, 3)) * 0.2
    # Combed along the body, toward its end.
    fall = np.array((0.05, -0.2, -0.2)) + 0.45 * axis
    if wind:
        a = 2 * math.pi * turn
        gust = np.stack([noise(root * 1.3 + 2.3 * np.array((math.cos(a), math.sin(a), math.sin(a + 1))), 31 + k) for k in range(3)], axis=1)
        lean = lean + wind * (gust * 1.15 + np.array((0.55 * math.sin(a), 0.4 * math.cos(a), 0)) * (0.7 + 0.5 * noise(root, 41))[:, None])
    points = 7
    t = np.linspace(0, 1, points)
    places = root[:, None] + way[:, None] * (long[:, None] * t)[..., None] + ((lean + fall)[:, None] * long[:, None, None]) * (t**1.7)[None, :, None]
    # As long as it was, though it bends.
    first, step = places[:, :1], np.diff(places, axis=1)
    step *= (long[:, None] / (points - 1) / np.linalg.norm(step, axis=2))[..., None]
    places = np.concatenate([first, first + np.cumsum(step, axis=1)], axis=1)
    hair = bpy.data.hair_curves.new("fur")
    hair.add_curves([points] * count)
    hair.attributes["position"].data.foreach_set("vector", places.reshape(-1).astype(np.float32))
    thick = hair.attributes.get("radius") or hair.attributes.new("radius", "FLOAT", "POINT")
    thick.data.foreach_set("value", np.tile(0.075 * (1 - 0.75 * t**1.5), count).astype(np.float32))
    material = bpy.data.materials.new("fur")
    material.use_nodes = True
    tree = material.node_tree
    tree.nodes.clear()
    info, ramp, pick, mix = (tree.nodes.new("ShaderNode" + n) for n in ("HairInfo", "ValToRGB", "Math", "MixRGB"))
    shader, end = tree.nodes.new("ShaderNodeBsdfHairPrincipled"), tree.nodes.new("ShaderNodeOutputMaterial")
    (roots, tips, light_, _) = colors
    ramp.color_ramp.elements[0].color, ramp.color_ramp.elements[1].color = rgb(roots), rgb(tips)
    ramp.color_ramp.elements[1].position = 0.9
    ramp.color_ramp.elements[0].position = 0.25
    pick.operation, pick.inputs[1].default_value = "GREATER_THAN", 0.6
    mix.inputs[2].default_value = rgb(light_)
    tree.links.new(info.outputs["Intercept"], ramp.inputs[0])
    tree.links.new(info.outputs["Random"], pick.inputs[0])
    tip = tree.nodes.new("ShaderNodeMapRange")
    tip.inputs["From Min"].default_value, tip.inputs["From Max"].default_value = 0.35, 0.75
    both = tree.nodes.new("ShaderNodeMath")
    both.operation = "MULTIPLY"
    tree.links.new(info.outputs["Intercept"], tip.inputs["Value"])
    tree.links.new(tip.outputs["Result"], both.inputs[0])
    tree.links.new(pick.outputs[0], both.inputs[1])
    tree.links.new(both.outputs[0], mix.inputs[0])
    tree.links.new(ramp.outputs[0], mix.inputs[1])
    shader.parametrization = "COLOR"
    shader.inputs["Roughness"].default_value = 0.42
    shader.inputs["Radial Roughness"].default_value = 0.55
    tree.links.new(mix.outputs[0], shader.inputs["Color"])
    tree.links.new(shader.outputs[0], end.inputs[0])
    hair.materials.append(material)
    thing = bpy.data.objects.new("fur", hair)
    bpy.context.collection.objects.link(thing)
    # What is under it, so that nothing shines through.
    under = put(primitive("ball", "under", plastic("under", roots, 0.9, shine=0.1), detail=4), middle, (half + radius, radius, radius), None)
    under.rotation_quaternion = Vector(axis).to_track_quat("X", "Z")


def tube(start, way, parts):
    """Turned metal: rings of (how far along, radius, material), from the start."""
    turn = Vector(way).to_track_quat("Z", "Y").to_matrix()
    for (a, r, material), (b, q, _) in zip(parts, parts[1:]):
        if material is None:
            continue
        soft = min(0.35, (b - a) * 0.3)
        rings = []
        for z, radius in ((a, r - soft), (a + soft * 0.3, r - soft * 0.3), (a + soft, r), (b - soft, q), (b - soft * 0.3, q - soft * 0.3), (b, q - soft)):
            rings.append([tuple(Vector(start) + turn @ Vector((radius * math.cos(k * math.tau / 64), radius * math.sin(k * math.tau / 64), z))) for k in range(64)])
        loft("tube", rings, material)


def foam(middle, radius, colors):
    mesh = primitive("ball", "foam", None, detail=7)
    material = plastic("foam", colors[1], 0.95, shine=0.15)
    tree = material.node_tree
    shader = tree.nodes["Principled BSDF"]
    shader.inputs["Sheen Weight"].default_value = 0.5
    where, cells, ramp, bump, shades = (tree.nodes.new("ShaderNode" + n) for n in ("TexCoord", "TexVoronoi", "ValToRGB", "Bump", "ValToRGB"))
    cells.inputs["Scale"].default_value = 13
    ramp.color_ramp.elements[0].position, ramp.color_ramp.elements[1].position = 0.12, 0.42
    shades.color_ramp.elements[0].color, shades.color_ramp.elements[1].color = rgb(colors[0]), rgb(colors[1])
    shades.color_ramp.elements[0].position, shades.color_ramp.elements[1].position = 0.1, 0.45
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.9, 0.06
    tree.links.new(where.outputs["Object"], cells.inputs["Vector"])
    tree.links.new(cells.outputs["Distance"], ramp.inputs[0])
    tree.links.new(cells.outputs["Distance"], shades.inputs[0])
    tree.links.new(ramp.outputs[0], bump.inputs["Height"])
    tree.links.new(bump.outputs[0], shader.inputs["Normal"])
    tree.links.new(shades.outputs[0], shader.inputs["Base Color"])
    mesh.materials.append(material)
    put(mesh, middle, (radius, radius, radius * 1.02))


def scene(shape, color, wind, turn):
    begin()
    daylight(1.15)
    colors = COLORS[color]
    steel = plastic("steel", colors[3], 0.24, metal=1.0)
    dark = plastic("dark", 0x1B1C20, 0.45, coat=0.3)
    rubber = plastic("rubber", 0xD8232B if color in ("gray", "black", "red") else 0xF4F4F6, 0.4, coat=0.2)
    hole = plastic("hole", 0x08080A, 0.8, shine=0.1)
    if shape in ("lean", "foam"):
        foot, head = Vector((11, -11.5, 1.2)), Vector((-3.4, 0.6, 12.0))
        way = (head - foot).normalized()
        # The socket it stands in.
        put(primitive("ring", "socket", steel, major=5.0, minor=1.0, squash=0.8), (foot.x, foot.y, 0.5))
        put(primitive("ball", "hole", hole), (foot.x, foot.y, 0.1), (4.8, 4.8, 0.5))
        tube(foot - way * 1.5, way, [(0, 2.5, dark), (3.2, 2.7, steel), (4.0, 3.5, steel), (8.4, 3.8, rubber), (10.6, 4.1, dark), (11.8, 4.0, steel), (13.4, 4.5, steel), (15.2, 4.6, None)])
        if shape == "lean":
            fur(head, way, 3.6, 6.8, 4.6, 30000, colors, wind, turn)
        else:
            foam(head + way * 1.0, 10.0, colors)
    elif shape == "ball":
        put(primitive("ring", "socket", steel, major=11.2, minor=1.7, squash=0.8), (0, 0, 0.8))
        put(primitive("ball", "hole", hole), (0, 0, 0.1), (10.8, 10.8, 0.6))
        fur((0, 0, 7), (0, 0, 1), 0.5, 8.6, 4.9, 30000, colors, wind, turn)
    else:
        way = Vector((1, 0, 0))
        tube(Vector((7, 0, 7.5)), way, [(0, 5.0, steel), (2.4, 5.0, dark), (4.2, 4.6, steel), (14.5, 4.3, dark), (16.2, 4.0, steel), (19.5, 3.2, dark), (21.5, 2.2, None)])
        for x in (13.8, 18.6):
            put(primitive("ring", "clip", rubber, major=4.9, minor=0.8), (x, 0, 7.5), 1, (1, 0, 0))
        put(primitive("ball", "rest", dark), (16.2, 0, 0.8), (5.4, 3.6, 1.8))
        coil = [(27.5 + 1.0 * math.sin(k * 0.8) + k * 0.045, 0.2 + 1.9 * math.cos(k * 0.8), 6.6 - k * 0.07 + 0.6 * math.sin(k * 0.8)) for k in range(70)]
        cord([(26.5, 0, 7.5), (27.2, 0.6, 7.3)] + coil, 0.42, rubber)
        fur((-11, 0, 9.5), way, 10.5, 7.0, 4.9, 42000, colors, wind, turn)


def main():
    words = sys.argv[sys.argv.index("--") + 1:]
    options = {"--winds": "0", "--steps": "1", "--dots": "8", "--samples": "48"}
    given = []
    while words:
        word = words.pop(0)
        if word in options:
            options[word] = words.pop(0)
        else:
            given.append(word)
    shape, color, folder = given
    os.makedirs(folder, exist_ok=True)
    wide, high = ROOM[shape]
    dots = int(options["--dots"])
    for level, wind in enumerate(float(w) for w in options["--winds"].split(",")):
        for step in range(int(options["--steps"]) if wind else 1):
            scene(shape, color, wind, step / int(options["--steps"]))
            take(os.path.join(folder, f"{shape}-{color}-{level}-{step}.png"), wide, high, dots, int(options["--samples"]))


def take(path, wide, high, dots, samples):
    import common

    # The same camera, light and shadow as for the keys, for a picture of this size around the middle.
    common.ABOVE = common.BELOW = common.BESIDE = 0
    common.SEEN = high
    common.UP = common.UP * 0
    common.render(path, wide, dots * high, samples, 0.5)


main()
