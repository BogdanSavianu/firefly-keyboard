"""What a cat and a dog share: bodies along a spine, heads modeled in their own directions, and a coat of single hairs."""
import math

import bpy
import numpy as np
from mathutils import Matrix, Vector

from common import *  # noqa: F403
from food import points_of


def curve(points, apart=0.6):
    """A soft line through (x, y, z, radius), as muscles have no corners."""
    p = np.array(points, dtype=float)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for k in range(1, len(p) - 2):
        a, b, c, d = p[k - 1 : k + 3]
        count = max(int(np.linalg.norm((c - b)[:3]) / apart), 2)
        for t in np.arange(count) / count:
            out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t**2 + (3 * b - a - 3 * c + d) * t**3))
    out = np.array(out + [p[-2]])
    out[:, 3] = np.maximum(out[:, 3], 0.05)
    return out


class Limbs:
    """The lines a body is built along. They know which way the hair lies, and where a stripe is."""

    def __init__(self, clay, move=lambda p: p):
        self.clay, self.lines, self.move = clay, {}, move

    def add(self, name, points, soft=0.5):
        line = curve(self.move(np.array(points, dtype=float)))
        self.lines[name] = line
        self.clay.cord(line, soft)
        return line

    def paw(self, name, wide=1.0):
        """Four toes at the end of a leg, as they show when it rests."""
        line = self.lines[name]
        end, r = line[-1, :3], line[-1, 3]
        way = Vector(end - line[-4, :3])
        way.z = 0
        way.normalize()
        side = way.cross(Vector((0, 0, 1)))
        for across, ahead, size in ((-0.78, 0.5, 0.42), (-0.27, 0.85, 0.46), (0.27, 0.85, 0.46), (0.78, 0.5, 0.42)):
            self.clay.ball(Vector(end) + side * across * r * wide + way * ahead * r + Vector((0, 0, -0.12 * r)), size * r, 0.09)

    def find(self, places, only=None):
        """For each place: the number of its line, how far along that is (mm, and 0 to 1), the line's way there, and the way out from it."""
        count = len(places)
        best, number = np.full(count, 1e9), np.zeros(count, dtype=int)
        far, share, way, out = np.zeros(count), np.zeros(count), np.zeros((count, 3)), np.zeros((count, 3))
        for n, (name, line) in enumerate(self.lines.items()):
            if only and name not in only:
                continue
            steps = np.linalg.norm(np.diff(line[:, :3], axis=0), axis=1)
            along = np.concatenate([[0], np.cumsum(steps)])
            ways = np.gradient(line[:, :3], axis=0)
            ways /= np.maximum(np.linalg.norm(ways, axis=1), 1e-9)[:, None]
            for part in np.array_split(np.arange(count), max(count // 20000, 1)):
                d = np.linalg.norm(places[part, None, :] - line[None, :, :3], axis=2)
                score = d - line[None, :, 3]
                k = score.argmin(axis=1)
                low = score[np.arange(len(part)), k]
                nearer = low < best[part]
                who, k = part[nearer], k[nearer]
                best[who], number[who] = low[nearer], n
                # Between two points of the line.
                shift = ((places[who] - line[k, :3]) * ways[k]).sum(axis=1)
                far[who], way[who] = along[k] + np.clip(shift, -0.4, 0.4), ways[k]
                share[who] = far[who] / along[-1]
                out[who] = places[who] - line[k, :3] - shift[:, None] * ways[k]
        return number, far, share, way, out / np.maximum(np.linalg.norm(out, axis=1), 1e-6)[:, None]

    def number(self, name):
        return list(self.lines).index(name)


def facing(place, size, pitch=0.0, yaw=0.0, roll=0.0, way=0.0):
    """Where a head is and where it looks: right, up and out of its face. Without angles it looks straight at the camera. In degrees: pitch lowers
    the nose, yaw turns it to the right, roll tilts it to the left. - way: how far the whole body is turned where it lies. The head leans towards the camera
    then, or of one that lies the other way around one would only see the back of its head."""
    turn = Matrix.Rotation(math.radians(roll), 4, "Z") @ Matrix.Rotation(math.radians(yaw), 4, "Y") @ Matrix.Rotation(math.radians(pitch), 4, "X")
    return Matrix.Translation(place) @ Matrix.Rotation(math.radians(way), 4, Vector((0, 0, 0.7)) + Vector(TOWARD)) @ FACING.to_4x4() @ turn @ Matrix.Scale(size, 4)


def turned(places, way):
    """Around the middle of a body, against the clock, in degrees."""
    a, q = math.radians(way), places.copy()
    q[:, 0], q[:, 1] = places[:, 0] * math.cos(a) - places[:, 1] * math.sin(a), places[:, 0] * math.sin(a) + places[:, 1] * math.cos(a)
    return q


def moved(matrix, points, ways=False):
    m = np.array(matrix)
    return points @ m[:3, :3].T + (0 if ways else m[:3, 3])


def onto(clay, x, y):
    """Where one sees the face at a place in front of it, in its own directions."""
    # In small steps from the last layer of the clay: where nothing lies near, the distance isn't known, and a large step would end inside the head.
    z = clay.low[2] + (clay.count[2] - 2) * clay.step
    while z > -1.5:
        d = clay.value((x, y, z))
        if d < 0.004:
            e = 0.05
            way = np.array([clay.value(np.array((x, y, z)) + e * n) - clay.value(np.array((x, y, z)) - e * n) for n in np.eye(3)])
            return np.array((x, y, z)), way / max(np.linalg.norm(way), 1e-6)
        z -= min(max(d * 0.6, 0.004), 0.05)
    return None


def stroke(points, widths, material):
    """A round line whose thickness changes."""
    curve_ = strands.get(material.name)
    if curve_ is None:
        cord([points[0], points[1]], 0.0001, material)
        curve_ = strands[material.name]
    line = curve_.splines.new("BEZIER")
    line.bezier_points.add(len(points) - 1)
    for point, at_, width in zip(line.bezier_points, points, widths):
        point.co, point.radius = at_, width
        point.handle_left_type = point.handle_right_type = "AUTO"


def flap(name, spine, across, widths, cups, thick, material, around=13):
    """An ear: a leaf along a line, hollow toward the front. Returns it, and for each vertex how far along and across it is and whether it is the front.
    - across: the way to its one side, for each point. - cups: how far its edges stand forward."""
    rings, marks = [], []
    spine = [np.array(p, dtype=float) for p in spine]
    for k, (p, side, wide, cup) in enumerate(zip(spine, across, widths, cups)):
        way = spine[min(k + 1, len(spine) - 1)] - spine[max(k - 1, 0)]
        side = np.array(side, dtype=float)
        front = np.cross(side, way)
        front /= max(np.linalg.norm(front), 1e-9)
        ring = []
        for face, turn in ((1, 1), (0, -1)):
            for s in np.linspace(-1, 1, around)[:: turn]:
                if abs(s) == 1 and face == 0:
                    s *= 0.985
                ring.append(tuple(p + side * wide * s + front * (cup * s * s + (0.5 if face else -0.5) * thick * math.sqrt(max(1 - s * s, 0.02)))))
                marks.append((k / (len(spine) - 1), s, face))
        rings.append(ring)
    return loft(name, rings, material), np.array(marks)


def hair():
    """How light goes along a hair and through it."""
    import bpy

    material = bpy.data.materials.get("hair")
    if material is None:
        material = bpy.data.materials.new("hair")
        material.use_nodes = True
        tree = material.node_tree
        tree.nodes.clear()
        shader, color, out = (tree.nodes.new(n) for n in ("ShaderNodeBsdfHairPrincipled", "ShaderNodeAttribute", "ShaderNodeOutputMaterial"))
        color.attribute_name = "paint"
        shader.inputs["Roughness"].default_value = 0.42
        shader.inputs["Radial Roughness"].default_value = 0.6
        shader.inputs["Random Roughness"].default_value = 0.2
        shader.inputs["IOR"].default_value = 1.45
        tree.links.new(color.outputs["Color"], shader.inputs["Color"])
        tree.links.new(shader.outputs[0], out.inputs["Surface"])
    return material


def coat(thing, matrix, tones, flow, long, dense=70, thick=0.042, lift=0.5, seed=1, lock=0.35, lit=0.22, only=None, material=None):
    """Hair on a thing that is modeled in its own directions. Of each vertex: its color, the way the hair lies, and how long it is (mm).
    - dense: hairs on a square millimeter. - lift: how far they stand off. - lock: how much neighbors lean together. - lit: how much paler the tips are."""
    chance, noise = np.random.default_rng(seed), Noise(seed)
    mesh = thing.data
    mesh.calc_loop_triangles()
    corners = np.empty(len(mesh.loop_triangles) * 3, dtype=np.int32)
    mesh.loop_triangles.foreach_get("vertices", corners)
    corners = corners.reshape(-1, 3)
    places, ways = points_of(thing)
    places, ways = moved(matrix, places), moved(matrix, ways, True)
    ways /= np.maximum(np.linalg.norm(ways, axis=1), 1e-9)[:, None]
    flow = moved(matrix, np.asarray(flow, dtype=float), True)
    a, b, c = (places[corners[:, k]] for k in range(3))
    area = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2
    # Nobody sees the hair underneath.
    area = area * (ways[corners].mean(axis=1) @ TOWARD > -0.3) * (long[corners].mean(axis=1) > 0.02)
    if only is not None:
        area = area * only[corners].all(axis=1)
    count = int(area.sum() * dense)
    if count < 1:
        return None
    which = np.searchsorted(np.cumsum(area) / area.sum(), chance.uniform(0, 1, count)).clip(0, len(area) - 1)
    u, v = chance.uniform(0, 1, (2, count))
    over = u + v > 1
    u[over], v[over] = 1 - u[over], 1 - v[over]
    parts = np.stack([1 - u - v, u, v], axis=1)
    mean = lambda values: (values[corners[which]] * (parts[..., None] if values.ndim == 2 else parts)).sum(axis=1)  # noqa: E731
    root, out, way, tone_, size = mean(places), mean(ways), mean(flow), mean(np.asarray(tones, dtype=float)), mean(long)
    unit = lambda x: x / np.maximum(np.linalg.norm(x, axis=1), 1e-6)[:, None]  # noqa: E731
    out = unit(out)
    way = unit(way - (way * out).sum(axis=1)[:, None] * out)
    side = np.cross(out, way)
    # Hairs next to each other lean the same way, and those of the next lock a little differently.
    u, v = seen(root)
    f = 1.5
    lean = lock * noise(u * f, v * f, 2) + 0.4 * lock * noise(u * f * 3 + 9, v * f * 3, 1) + chance.normal(0, 0.12, count)
    way = unit(way + side * lean[:, None])
    size = size * chance.uniform(0.75, 1.2, count) * (1 + 0.35 * lock * noise(u * 1.1 + 40, v * 1.1, 2))
    raise_ = lift * chance.uniform(0.6, 1.4, count)
    steps = np.linspace(0, 1, 5)
    points = np.stack([root - out * 0.03 + (way * s + out * (raise_ * (s - 0.55 * s * s))[:, None]) * size[:, None] for s in steps], axis=1)
    hairs = bpy.data.hair_curves.new("coat")
    hairs.add_curves([len(steps)] * count)
    hairs.attributes["position"].data.foreach_set("vector", points.astype(np.float32).ravel())
    radius = np.outer(chance.uniform(0.75, 1.2, count) * thick, [1, 1, 0.9, 0.65, 0.12])
    hairs.attributes.new("radius", "FLOAT", "POINT").data.foreach_set("value", radius.astype(np.float32).ravel())
    shade = chance.normal(1, 0.07, count).clip(0.8, 1.2)[:, None, None] * np.array([0.8, 0.92, 1.0, 1.03, 1.05])[None, :, None]
    color = tone_[:, None, :] * shade
    color = color + (1 - color) * lit * np.array([0, 0, 0.1, 0.45, 0.8])[None, :, None] * tone_.max(axis=1)[:, None, None]
    whole = np.ones((count, len(steps), 4), dtype=np.float32)
    whole[..., :3] = np.clip(color, 0, 1)
    hairs.attributes.new("paint", "FLOAT_COLOR", "POINT").data.foreach_set("color", whole.ravel())
    hairs.materials.append(material or hair())
    thing_ = bpy.data.objects.new("coat", hairs)
    bpy.context.collection.objects.link(thing_)
    return thing_


def near(places, line, width):
    """How close to a line on a flat picture, 1 on it and 0 far off. Takes (x, y) and the line's corners."""
    best = np.full(len(places), 1e9)
    for p, q in zip(line, line[1:]):
        p, q = np.array(p, dtype=float), np.array(q, dtype=float)
        way = q - p
        t = np.clip(((places - p) @ way) / max(way @ way, 1e-9), 0, 1)
        best = np.minimum(best, np.linalg.norm(places - p - t[:, None] * way, axis=1))
    return smooth(width * 1.5, width * 0.5, best)
