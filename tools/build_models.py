"""Models the car's bumper parts and cockpit, the houses and the trees.

blender -b -P tools/build_models.py -- [car|cockpit|houses|trees ...]

Writes godot_game/assets/models/*.glb. Only shapes and material names are stored; ModelKit in
godot_game/view/model_kit.gd supplies the materials. UVs are in metres unless noted.
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot_game", "assets")
parts = []


def material(name):
    return bpy.data.materials.get(name) or bpy.data.materials.new(name)


def add_mesh(verts, faces, mat, uvs=None, bevel=0.0, segments=2, subdivide=0, smooth=35, slope=False):
    """Adds a part. `uvs` is one list per face; otherwise faces are projected in metres."""
    mesh = bpy.data.meshes.new("part")
    mesh.from_pydata([tuple(v) for v in verts], [], faces)
    mesh.update()
    mats = mat if isinstance(mat, list) else None
    for name in (dict.fromkeys(mats) if mats else [mat]):
        mesh.materials.append(material(name))
    if mats:
        names = list(dict.fromkeys(mats))
        for poly, name in zip(mesh.polygons, mats):
            poly.material_index = names.index(name)
    obj = bpy.data.objects.new("part", mesh)
    bpy.context.collection.objects.link(obj)
    if bevel:
        m = obj.modifiers.new("b", "BEVEL")
        m.width, m.segments, m.limit_method = bevel, segments, "ANGLE"
    if subdivide:
        m = obj.modifiers.new("s", "SUBSURF")
        m.levels = m.render_levels = subdivide
    if bevel or subdivide:
        done = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
        obj.modifiers.clear()
        obj.data = mesh = done
    layer = mesh.uv_layers.new(name="UVMap") if not mesh.uv_layers else mesh.uv_layers[0]
    for f, poly in enumerate(mesh.polygons):
        n = poly.normal
        if slope and abs(n.z) < 0.99:
            u = Vector((0, 0, 1)).cross(n).normalized()
            v = n.cross(u)
        else:
            axis = max(range(3), key=lambda i: abs(n[i]))
            u = Vector((0, 1, 0)) if axis == 0 else Vector((1, 0, 0))
            v = Vector((0, 1, 0)) if axis == 2 else Vector((0, 0, 1))
        for k, li in enumerate(poly.loop_indices):
            p = mesh.vertices[mesh.loops[li].vertex_index].co
            layer.data[li].uv = uvs[f][k] if uvs else (p.dot(u), p.dot(v))
        poly.use_smooth = True
    mesh.set_sharp_from_angle(angle=math.radians(smooth))
    parts.append(obj)
    return obj


def box(at, size, mat, bevel=0.0, turn=(0, 0, 0), segments=2):
    rot = Euler(turn).to_matrix()
    verts = [Vector(at) + rot @ Vector((x * size[0] / 2, y * size[1] / 2, z * size[2] / 2))
             for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)]
    faces = [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
    return add_mesh(verts, faces, mat, bevel=bevel, segments=segments)


def tube(points, radius, mat, closed=False, sides=8, flat=1.0):
    """Round section along a path. `radius` may be a list. `flat` squashes it across the path's plane."""
    points = [Vector(p) for p in points]
    n = len(points)
    radii = radius if isinstance(radius, list) else [radius] * n
    verts, faces = [], []
    side = None
    for i, p in enumerate(points):
        ahead = points[(i + 1) % n] if closed or i < n - 1 else p
        behind = points[i - 1] if closed or i > 0 else p
        along = (ahead - behind).normalized()
        if side is None:
            side = along.cross(Vector((0, 0, 1)) if abs(along.z) < 0.9 else Vector((1, 0, 0)))
        side = (side - along * side.dot(along)).normalized()
        up = along.cross(side)
        for k in range(sides):
            a = math.tau * k / sides
            verts.append(p + (side * math.cos(a) * flat + up * math.sin(a)) * radii[i])
    for i in range(n if closed else n - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            c, d = ((i + 1) % n) * sides + (k + 1) % sides, ((i + 1) % n) * sides + k
            faces.append((a, b, c, d))
    if not closed:
        faces += [tuple(reversed(range(sides))), tuple(range((n - 1) * sides, n * sides))]
    return add_mesh(verts, faces, mat, smooth=50)


def pipe(a, b, radius, thick, mat, inside="Black", sides=24):
    """Open pipe from a to b with a visible bore at b."""
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    side = along.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(along)
    rings = [(a, radius), (b - along * 0.006, radius), (b, radius - 0.004), (b, radius - thick), (b - along * 0.09, radius - thick)]
    verts, faces, mats = [], [], []
    for at, r in rings:
        verts += [at + (side * math.cos(math.tau * k / sides) + up * math.sin(math.tau * k / sides)) * r for k in range(sides)]
    for i in range(len(rings) - 1):
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((i * sides + k, i * sides + j, (i + 1) * sides + j, (i + 1) * sides + k))
            mats.append(inside if i == 3 else mat)
    faces.append(tuple(range(4 * sides, 5 * sides)))
    mats.append(inside)
    return add_mesh(verts, faces, mats, smooth=40)


def quad(corners, mat):
    """Picture surface: UV runs 0..1 from the first corner (top left), clockwise."""
    return add_mesh(corners, [(3, 2, 1, 0)], mat, uvs=[[(0, 0), (1, 0), (1, 1), (0, 1)]])


def text(words, at, size, turn, mat, depth=0.002):
    curve = bpy.data.curves.new("t", "FONT")
    curve.body, curve.size, curve.extrude = words, size, depth
    curve.align_x, curve.align_y, curve.resolution_u = "CENTER", "CENTER", 2
    obj = bpy.data.objects.new("t", curve)
    bpy.context.collection.objects.link(obj)
    obj.rotation_euler, obj.location = turn, at
    bpy.context.view_layer.update()
    mesh = bpy.data.meshes.new_from_object(obj.evaluated_get(bpy.context.evaluated_depsgraph_get()))
    verts = [obj.matrix_world @ v.co for v in mesh.vertices]
    faces = [tuple(p.vertices) for p in mesh.polygons]
    bpy.data.objects.remove(obj)
    return add_mesh(verts, faces, mat)


def finish(name, origin=(0, 0, 0)):
    """Joins the parts made since the last call into one object."""
    global parts
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = obj.data.name = name
    obj.data.transform(__import__("mathutils").Matrix.Translation(-Vector(origin)))
    obj.location = origin
    mesh = obj.data
    mesh.calc_loop_triangles()
    print("MODEL", name, len(mesh.loop_triangles), "triangles", [m.name for m in mesh.materials])
    parts = []
    return obj


def export(filename, objects):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objects:
        o.select_set(True)
    path = os.path.join(ROOT, "models", filename)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_yup=True, export_animations=False)


# --- Car. Forward f, left l, up u, in metres, in the source model's own frame. ---

def P(f, l, u):
    return Vector((l, -f, u))


# Openings in the bumpers as (|left|, up). view/car_paint.gdshader cuts the same shapes.
FRONT_GRILLE = [(-0.47, 0.185), (0.47, 0.185), (0.37, 0.385), (-0.37, 0.385)]
FRONT_DUCT = [(0.68, 0.30), (0.97, 0.25), (1.00, 0.44), (0.74, 0.42)]
REAR_GRILLE = [(-0.60, 0.64), (0.60, 0.64), (0.72, 0.80), (-0.72, 0.80)]
REAR_DUCT = [(0.76, 0.46), (0.96, 0.49), (0.98, 0.66), (0.83, 0.62)]


def car():
    bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "car", "car_concept.glb"))
    body = bmesh.new()
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and o.name.startswith(("BodyHood", "BodyRearPanels", "BodyPanels")):
            piece = o.data.copy()
            piece.transform(o.matrix_world)
            body.from_mesh(piece)
    from mathutils.bvhtree import BVHTree
    tree = BVHTree.FromBMesh(body)

    def skin(l, u, front, lift=0.0):
        """Point on the painted surface seen straight from the front or back."""
        way = 1 if front else -1
        hit = None
        for du in (0, 0.01, -0.01, 0.025, -0.025, 0.05, -0.05):
            hit = tree.ray_cast(P(4 * way, l, u + du), P(-way, 0, 0))[0]
            if hit and -hit.y * way > 1.2:
                break
        return P(-hit.y + lift * way, l, u)

    def outline(shape, front, mat, radius, step=0.03, inset=0.0):
        points = []
        for i, a in enumerate(shape):
            b = shape[(i + 1) % len(shape)]
            a, b = Vector(a), Vector(b)
            count = max(2, int((b - a).length / step))
            for k in range(count):
                # Skip the very corner, which rounds it off.
                p = a.lerp(b, (k + 0.5) / count)
                points.append(skin(p.x, p.y, front, 0.001))
        tube(points, radius, mat, closed=True, sides=6)

    mirror = lambda shape: [(-l, u) for l, u in shape]
    outline(FRONT_GRILLE, True, "Gloss", 0.009)
    outline(REAR_GRILLE, False, "Gloss", 0.008)
    for shape in (FRONT_DUCT, mirror(FRONT_DUCT)):
        outline(shape, True, "Gloss", 0.008)
    for shape in (REAR_DUCT, mirror(REAR_DUCT)):
        outline(shape, False, "Gloss", 0.007)

    for s in (-1, 1):
        # Daytime light along the inner edge of each front duct, and a blade across it.
        tube([skin(s * (0.70 + 0.055 * t), 0.31 + 0.10 * t, True, -0.002) for t in (0, 0.25, 0.5, 0.75, 1)], 0.007, "Headlight", sides=6)
        tube([skin(s * l, 0.345, True, -0.012) for l in (0.74, 0.80, 0.86, 0.92, 0.97)], 0.008, "Carbon", sides=6, flat=1.6)
        # Rear reflectors.
        tube([skin(s * l, 0.435, False, 0.002) for l in (0.62, 0.70, 0.78, 0.86)], 0.009, "Brakelight", sides=6)
    # Light bar joining the rear lamps.
    tube([skin(l / 100, 0.845, False, 0.003) for l in range(-78, 79, 6)], 0.008, "Brakelight", sides=6)

    # Splitter that follows the nose.
    rim = [skin(l / 100, 0.17, True) for l in range(-96, 97, 8)]
    verts, faces = [], []
    for p in rim:
        reach = 0.075 * (1 - 0.5 * abs(p.x) ** 3)
        verts += [(p.x, p.y + 0.18, 0.118), (p.x, p.y - reach, 0.112), (p.x, p.y - reach, 0.126), (p.x, p.y + 0.18, 0.134)]
    n = len(rim)
    for i in range(n - 1):
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, (i + 1) * 4 + (k + 1) % 4, (i + 1) * 4 + k))
    faces += [(3, 2, 1, 0), tuple((n - 1) * 4 + k for k in range(4))]
    add_mesh(verts, faces, "Carbon", bevel=0.003, segments=1)
    for s in (-1, 1):
        end = rim[0] if s < 0 else rim[-1]
        box((end.x + s * 0.01, end.y + 0.05, 0.155), (0.012, 0.17, 0.075), "Carbon", 0.004)

    # Diffuser, exhausts and plates.
    tail = -skin(0, 0.30, False).y
    for l in (-0.3, -0.1, 0.1, 0.3):
        box(P(tail + 0.09, l, 0.185), (0.012, 0.30, 0.075), "Carbon", 0.003)
    box(P(tail + 0.07, 0, 0.225), (0.84, 0.30, 0.012), "Carbon", 0.003, turn=(math.radians(-8), 0, 0))
    for s in (-1, 1):
        for l in (0.47, 0.585):
            back = -skin(s * l, 0.29, False).y
            pipe(P(back + 0.14, s * l, 0.285), P(back - 0.035, s * l, 0.285), 0.05, 0.007, "Chrome")
    for front, u in ((True, 0.455), (False, 0.535)):
        way = 1 if front else -1
        at = skin(0, u, front, 0.012)
        tilt = math.atan2(abs(skin(0, u + 0.04, front).y) - abs(skin(0, u - 0.04, front).y), 0.08)
        turn = (tilt if front else -tilt, 0, 0)
        box(at, (0.50, 0.014, 0.112), "Black", 0.004, turn)
        box(at - Vector((0, way * 0.006, 0)), (0.476, 0.008, 0.092), "Plate", 0.002, turn)
        text("HBR 207", at - Vector((0, way * 0.0115, 0)), 0.092, (math.pi / 2 + turn[0], 0, 0 if front else math.pi), "Black", 0.001)
    # Badge on the nose: a ring with a V.
    at = skin(0, 0.575, True, 0.006)
    lean = (skin(0, 0.60, True) - skin(0, 0.55, True)).normalized()
    ring = [at + Vector((1, 0, 0)) * math.cos(a) * 0.036 + lean * math.sin(a) * 0.036 for a in [math.tau * k / 24 for k in range(24)]]
    tube(ring, 0.004, "Chrome", closed=True, sides=6)
    tube([at + Vector((x, -0.001, 0)) + lean * y for x, y in ((-0.02, 0.018), (0, -0.02), (0.02, 0.018))], 0.004, "Chrome", sides=6)
    return [finish("Trim")]


def vent(at, w, h, turn=(0, 0, 0)):
    rot = Euler(turn).to_matrix()
    place = lambda x, y, z: Vector(at) + rot @ Vector((x, y, z))
    box(place(0, -0.02, 0), (w, 0.05, h), "Black", 0.004, turn)
    ring = []
    r = h * 0.28
    for cx, cz, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
        ring += [place(cx + r * math.cos(math.radians(a0 + d)), 0.008, cz + r * math.sin(math.radians(a0 + d))) for d in (0, 30, 60, 90)]
    tube(ring, 0.0045, "Chrome", closed=True, sides=8)
    for k in range(4):
        z = (k - 1.5) * h / 4.6
        box(place(0, 0.004, z), (w * 0.93, 0.020, 0.0035), "Satin", 0.001, (turn[0] + 0.35, turn[1], turn[2]), 1)
    box(place(0, 0.016, 0), (0.014, 0.010, h * 0.35), "Chrome", 0.002, turn)


def cockpit():
    """Left-hand drive. The driver looks along +f; +Y in Blender points back at them."""
    D = 0.36  # driver's middle
    # Dashboard: a cross-section swept from door to door, dipping between driver and passenger.
    profile = [(1.60, 0.775), (1.25, 0.795), (0.98, 0.800), (0.885, 0.792), (0.862, 0.768), (0.872, 0.742),
               (0.878, 0.735), (0.872, 0.690), (0.866, 0.684), (0.835, 0.665), (0.826, 0.630), (0.86, 0.56), (0.95, 0.42), (1.05, 0.25)]
    mats = ["Leather"] * 5 + ["Black"] + ["Carbon"] + ["Black"] + ["Accent"] * 3 + ["Leather"] * 2
    verts, faces, face_mats = [], [], []
    stations = [i / 24 * 2 - 1 for i in range(25)]
    for t in stations:
        l = t * 0.95
        wrap = 0.17 * max(0, abs(t) - 0.55) ** 1.5 / 0.45 ** 1.5  # ends curve back to the doors
        swell = 0.012 * math.exp(-((l - D) / 0.22) ** 2) + 0.006 * math.exp(-((l + D) / 0.25) ** 2)
        for i, (f, u) in enumerate(profile):
            verts.append(P(f - (wrap if i > 1 else 0), l, u + (swell if 0 < i < 5 else 0)))
    m = len(profile)
    for i in range(len(stations) - 1):
        for k in range(m - 1):
            faces.append((i * m + k, i * m + k + 1, (i + 1) * m + k + 1, (i + 1) * m + k))
            face_mats.append(mats[k])
    add_mesh(verts, faces, face_mats, subdivide=1, smooth=180)
    # Double stitching along the leather's edge, and an ambient light line under the trim.
    edge = lambda l: 0.17 * max(0, abs(l / 0.95) - 0.55) ** 1.5 / 0.45 ** 1.5
    for i in range(-90, 91):
        l = i / 100
        swell = 0.012 * math.exp(-((l - D) / 0.22) ** 2) + 0.006 * math.exp(-((l + D) / 0.25) ** 2)
        box(P(0.905 - edge(l), l, 0.7965 + swell), (0.006, 0.0016, 0.0016), "Thread")
    tube([P(0.866 - edge(l / 100), l / 100, 0.684) for l in range(-90, 91, 5)], 0.0022, "Ambient", sides=6)

    # Instrument binnacle: hooded screen behind the wheel.
    f0, u0 = 0.80, 0.800
    hood = []
    for f, w, top in ((1.05, 0.15, 0.835), (0.92, 0.185, 0.868), (0.80, 0.195, 0.880), (0.755, 0.197, 0.881)):
        row = []
        for k in range(13):
            a = math.pi * k / 12
            x = math.copysign(abs(math.cos(a)) ** 0.45, math.cos(a)) * w
            row.append(P(f, D + x, 0.725 + (top - 0.725) * math.sin(a) ** 0.45))
        hood.append(row)
    inner = [[P(f, D + (p.x - D) * 0.955, 0.725 + (p.z - 0.725) * 0.935) for p in hood[-1]] for f in (0.757, 0.825)]
    rows = hood + inner
    verts = [p for row in rows for p in row]
    faces = [(i * 13 + k, i * 13 + k + 1, (i + 1) * 13 + k + 1, (i + 1) * 13 + k) for i in range(len(rows) - 1) for k in range(12)]
    add_mesh(verts, faces, ["Leather"] * 48 + ["Black"] * 12, subdivide=1, smooth=180)
    box(P(0.79, D, 0.722), (0.37, 0.10, 0.02), "Black", 0.004)
    lean = 0.012
    box(P(0.838, D, 0.795), (0.362, 0.012, 0.142), "Black", 0.003)
    quad([P(0.815 + lean, D + 0.165, 0.857), P(0.815 + lean, D - 0.165, 0.857), P(0.805, D - 0.165, 0.738), P(0.805, D + 0.165, 0.738)], "Cluster")

    # Middle screen, turned a little to the driver, with keys and vents below.
    turn = 0.16
    rot = Euler((0, 0, turn)).to_matrix()
    middle = P(0.80, 0.0, 0.775)
    on = lambda x, y, z: middle + rot @ Vector((x, y, z))
    box(middle, (0.29, 0.016, 0.170), "Black", 0.007, (0, 0, turn), 3)
    box(on(0, -0.004, 0), (0.296, 0.012, 0.176), "Chrome", 0.006, (0, 0, turn), 3)
    quad([on(0.136, 0.0088, 0.076), on(-0.136, 0.0088, 0.076), on(-0.136, 0.0088, -0.076), on(0.136, 0.0088, -0.076)], "Screen")
    for l in (0.075, -0.075):
        vent(P(0.838, l, 0.652), 0.125, 0.046)
    for l in (0.80, -0.80):
        vent(P(0.775, l, 0.715), 0.115, 0.052, (0, 0, -0.35 if l > 0 else 0.35))
    vent(P(0.862, -0.42, 0.712), 0.17, 0.040)
    text("VENTO", P(0.868, -0.62, 0.712), 0.030, (math.pi / 2, 0, math.pi), "Chrome", 0.0015)

    # Centre console with switches, start button and selector.
    verts, faces = [], []
    sections = [(0.86, 0.615, 0.150), (0.70, 0.560, 0.140), (0.45, 0.475, 0.125), (0.10, 0.455, 0.120), (-0.30, 0.455, 0.120)]
    for f, u, w in sections:
        verts += [P(f, w, 0.14), P(f, w, u - 0.02), P(f, w - 0.02, u), P(f, -w + 0.02, u), P(f, -w, u - 0.02), P(f, -w, 0.14)]
    c_mats = []
    for i in range(len(sections) - 1):
        for k in range(5):
            faces.append((i * 6 + k, i * 6 + k + 1, (i + 1) * 6 + k + 1, (i + 1) * 6 + k))
            c_mats.append("Leather" if k in (0, 4) else "Carbon" if k == 2 else "Black")
    add_mesh(verts, faces, c_mats, smooth=40)
    pitch = math.atan2(0.055, 0.16)
    def key(f, l, w, d, mat="Satin", lift=0.004):
        u = 0.615 - (0.86 - f) * 0.055 / 0.16 if f > 0.70 else 0.560 - (0.70 - f) * 0.085 / 0.25
        return box(P(f, l, u + lift), (w, d, 0.010), mat, 0.0025, (pitch if f > 0.70 else 0.33, 0, 0))
    for row, f in enumerate((0.80, 0.765)):
        for k in range(6):
            key(f, (k - 2.5) * 0.038, 0.034, 0.024, "Satin" if (k + row) % 5 else "Accent")
            key(f + 0.006, (k - 2.5) * 0.038, 0.010, 0.002, "Ambient", 0.0095)
    slope_u = 0.560 - (0.70 - 0.635) * 0.34
    tube([P(0.635 + 0.030 * math.cos(a), 0.06 + 0.030 * math.sin(a), slope_u + 0.006 + 0.011 * math.cos(a)) for a in [math.tau * k / 24 for k in range(24)]], 0.004, "Chrome", True)
    cap = [P(0.635 + 0.026 * math.cos(a), 0.06 + 0.026 * math.sin(a), slope_u + 0.009 + 0.0095 * math.cos(a)) for a in [math.tau * k / 24 for k in range(24)]]
    add_mesh(cap, [tuple(range(24))], "Start")
    box(P(0.53, -0.02, 0.512), (0.085, 0.13, 0.014), "Chrome", 0.005, (0.33, 0, 0))
    tube([P(0.53, -0.02, 0.51), P(0.515, -0.02, 0.56), P(0.505, -0.02, 0.60)], [0.012, 0.010, 0.012], "Chrome", sides=12)
    box(P(0.50, -0.02, 0.625), (0.045, 0.070, 0.055), "Leather", 0.018, (0.25, 0, 0), 4)

    # Door tops and pulls, windscreen pillars and the mirror.
    for s in (-1, 1):
        box(P(0.36, s * 0.90, 0.80), (0.10, 1.02, 0.09), "Leather", 0.028, (0.02, 0, 0), 4)
        box(P(0.36, s * 0.895, 0.66), (0.05, 1.00, 0.20), "Accent", 0.02, (0, 0, 0), 3)
        box(P(0.42, s * 0.862, 0.715), (0.03, 0.42, 0.018), "Carbon", 0.005)
        tube([P(0.60, s * 0.87, 0.60), P(0.58, s * 0.825, 0.62), P(0.36, s * 0.82, 0.62), P(0.34, s * 0.87, 0.60)], 0.011, "Chrome", sides=10)
        tube([P(1.42, s * 0.80, 0.78), P(1.0, s * 0.775, 0.905), P(0.6, s * 0.72, 1.015), P(0.2, s * 0.665, 1.09), P(-0.2, s * 0.65, 1.115)], 0.034, "Cloth", sides=12, flat=1.3)
    box(P(-0.05, 0, 1.128), (1.30, 0.62, 0.02), "Cloth", 0.008)
    tube([P(0.24, -0.02, 1.115), P(0.30, -0.02, 1.075)], 0.009, "Black")
    box(P(0.315, -0.02, 1.045), (0.225, 0.026, 0.062), "Black", 0.012, (0.10, 0, 0.18), 4)
    glass = Euler((0.10, 0, 0.18)).to_matrix()
    c = P(0.315, -0.02, 1.045)
    quad([c + glass @ Vector(v) for v in ((0.103, 0.0138, 0.024), (-0.103, 0.0138, 0.024), (-0.103, 0.0138, -0.024), (0.103, 0.0138, -0.024))], "Mirror")
    dash = finish("Dash")

    # Steering wheel, built flat facing the driver and tilted by the game. Origin on its axis.
    R = 0.172
    rim = []
    grip = []
    for k in range(56):
        a = math.tau * k / 56
        x, z = R * math.cos(a), R * 0.96 * math.sin(a)
        rim.append(Vector((x, 0, max(z, -R * 0.80))))
        grip.append(0.0155 + 0.0030 * max(0, math.cos(2 * a) - 0.3))
    tube(rim, grip, "Leather", closed=True, sides=12)
    tube([Vector((p.x * 0.935, 0.0125, p.z * 0.935)) for p in rim], 0.0012, "Thread", closed=True, sides=4)
    box((0, 0.0005, R * 0.96), (0.026, 0.034, 0.034), "Accent", 0.012, (0, 0, 0), 3)
    # Hub and spokes.
    hub = [(-0.062, 0.040), (0.062, 0.040), (0.070, 0.010), (0.046, -0.050), (-0.046, -0.050), (-0.070, 0.010)]
    verts = [(x, y, z) for y in (-0.022, 0.022) for x, z in hub]
    faces = [tuple(range(6)), tuple(reversed(range(6, 12)))] + [(k, k + 6, (k + 1) % 6 + 6, (k + 1) % 6) for k in range(6)]
    add_mesh(verts, faces, "Leather", bevel=0.012, segments=4)
    for s in (-1, 1):
        box((s * 0.112, 0.002, 0.004), (0.098, 0.016, 0.044), "Black", 0.006, (0, s * 0.10, 0), 3)
        box((s * 0.112, 0.006, 0.026), (0.100, 0.014, 0.006), "Chrome", 0.002, (0, s * 0.10, 0))
        box((s * 0.112, 0.006, -0.019), (0.100, 0.014, 0.005), "Chrome", 0.002, (0, s * 0.10, 0))
        for k, x in enumerate((0.086, 0.104, 0.122)):
            box((s * x, 0.012, 0.010 - k * 0.001), (0.014, 0.006, 0.012), "Satin", 0.002)
            box((s * x, 0.012, -0.007 - k * 0.001), (0.014, 0.006, 0.012), "Accent" if k == 1 else "Satin", 0.002)
        # Shift paddles.
        box((s * 0.125, -0.030, 0.045), (0.052, 0.005, 0.105), "Carbon", 0.002, (0, s * 0.25, 0))
        box((s * 0.022, 0.001, -0.092), (0.010, 0.014, 0.100), "Chrome", 0.003, (0, s * 0.12, 0))
    box((0, 0.0, -0.092), (0.030, 0.012, 0.095), "Black", 0.004)
    tube([Vector((0.019 * math.cos(a), 0.0235, 0.002 + 0.019 * math.sin(a))) for a in [math.tau * k / 24 for k in range(24)]], 0.0018, "Chrome", True, 6)
    tube([(-0.010, 0.0235, 0.011), (0, 0.0235, -0.008), (0.010, 0.0235, 0.011)], 0.002, "Chrome", sides=6)
    tube([(0, -0.02, 0), (0, -0.22, 0)], 0.036, "Black", sides=16)
    wheel = finish("Wheel")
    return [dash, wheel]


# --- Houses. The street is on the -Y side; the middle of the plot is the origin. ---

def window(x, y, z, w, h, lit, face=0.0, bars=1):
    """Window whose sill height is z, on a wall seen from direction `face` (0 = street)."""
    rot = Euler((0, 0, face)).to_matrix()
    at = lambda a, b, c: rot @ Vector((a, b, c)) + Vector((x, y, z))
    size = lambda a, b, c: (a, b, c)
    t = (0, 0, face)
    quad([at(-w / 2, -0.015, h), at(w / 2, -0.015, h), at(w / 2, -0.015, 0), at(-w / 2, -0.015, 0)], "Lit" if lit else "Dark")
    for a in (-w / 2, w / 2):
        box(at(a, -0.03, h / 2), size(0.09, 0.10, h + 0.09), "Frame", 0, t)
    for c in (0, h):
        box(at(0, -0.03, c), size(w + 0.09, 0.10, 0.09), "Frame", 0, t)
    for k in range(bars):
        box(at(-w / 2 + w * (k + 1) / (bars + 1), -0.025, h / 2), size(0.045, 0.06, h), "Frame", 0, t)
    box(at(0, -0.025, h * 0.62), size(w, 0.06, 0.045), "Frame", 0, t)
    box(at(0, -0.08, -0.08), size(w + 0.34, 0.24, 0.09), "Stone", 0, t)
    box(at(0, -0.02, h + 0.15), size(w + 0.30, 0.10, 0.20), "Stone", 0, t)


def door(x, y, z=0.35):
    box((x, y - 0.03, z + 1.05), (1.16, 0.10, 2.20), "Frame")
    box((x, y - 0.07, z + 1.03), (0.96, 0.08, 2.08), "Door", 0.01)
    for a in (-0.22, 0.22):
        for c, h in ((0.50, 0.70), (1.35, 0.70)):
            box((x + a, y - 0.115, z + c), (0.32, 0.025, h), "Door", 0.012)
    quad([Vector((x + a, y - 0.085, z + c)) for a, c in ((-0.48, 2.45), (0.48, 2.45), (0.48, 2.18), (-0.48, 2.18))], "Lit")
    tube([(x + 0.38, y - 0.16, z + 0.95), (x + 0.38, y - 0.16, z + 1.2)], 0.018, "Metal", sides=6)
    for k in range(2):
        box((x, y - 0.55 - 0.32 * k, z - 0.09 - 0.17 * k), (1.9 + 0.3 * k, 1.1, 0.18), "Stone", 0.01)
    box((x + 0.85, y - 0.10, z + 1.85), (0.12, 0.14, 0.24), "Lamp", 0.02)


def gable(x0, x1, y0, y1, base, rise, mat="Roof", wall=None, over=0.45, along_x=True):
    """Pitched roof over a rectangle; the ridge runs along X or Y."""
    def at(a, b, c):
        return (a, b, c) if along_x else (b, a, c)
    if not along_x:
        x0, x1, y0, y1 = y0, y1, x0, x1
    mid, half = (y0 + y1) / 2, (y1 - y0) / 2
    drop = rise * over / half
    if wall:
        for x in (x0, x1):
            tri = [at(x, y0, base), at(x, y1, base), at(x, mid, base + rise)]
            add_mesh(tri, [(0, 1, 2)], wall)
            add_mesh(tri, [(2, 1, 0)], wall)
    a, b = x0 - over, x1 + over
    for s in (-1, 1):
        eave, ridge = mid + s * (half + over), mid
        top = [at(a, eave, base - drop + 0.10), at(b, eave, base - drop + 0.10), at(b, ridge, base + rise + 0.10), at(a, ridge, base + rise + 0.10)]
        low = [(p[0], p[1], p[2] - 0.16) for p in top]
        faces = [(0, 1, 2, 3), (7, 6, 5, 4)]
        if (s > 0) == along_x:
            faces = [tuple(reversed(f)) for f in faces]
        add_mesh(top + low, faces, [mat, "Frame"], slope=True)
        # Fascia along the edges, and a gutter.
        for p, q in ((0, 1), (0, 3), (1, 2)):
            u, v = Vector(top[p]), Vector(top[q])
            tube([u - Vector((0, 0, 0.09)), v - Vector((0, 0, 0.09))], 0.085, "Frame", sides=4)
        u, v = Vector(top[0]), Vector(top[1])
        out = Vector(at(0, s * 0.12, -0.10))
        tube([u + out, v + out], 0.07, "Metal", sides=6)
    tube([at(a, mid, base + rise + 0.11), at(b, mid, base + rise + 0.11)], 0.11, mat, sides=8)


def hip(x0, x1, y0, y1, base, rise, over=0.5):
    x0, x1, y0, y1 = x0 - over, x1 + over, y0 - over, y1 + over
    half = (y1 - y0) / 2
    r0, r1, m = x0 + half, x1 - half, (y0 + y1) / 2
    v = [(x0, y0, base), (x1, y0, base), (x1, y1, base), (x0, y1, base), (r0, m, base + rise), (r1, m, base + rise)]
    add_mesh(v, [(0, 1, 5, 4), (1, 2, 5), (2, 3, 4, 5), (3, 0, 4)], "Roof", slope=True)
    box(((x0 + x1) / 2, (y0 + y1) / 2, base - 0.09), (x1 - x0, y1 - y0, 0.18), "Frame")
    for a, b in ((0, 4), (3, 4), (1, 5), (2, 5), (4, 5)):
        tube([v[a], v[b]], 0.09, "Roof", sides=6)
    for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
        tube([Vector(v[a]) - Vector((0, 0, 0.03)), Vector(v[b]) - Vector((0, 0, 0.03))], 0.08, "Metal", sides=6)


def chimney(x, y, top, wall):
    box((x, y, top - 1.6), (0.85, 0.65, 3.2), wall)
    box((x, y, top), (1.02, 0.82, 0.16), "Stone")
    for a in (-0.2, 0.2):
        tube([(x + a, y, top), (x + a, y, top + 0.42)], 0.12, "Roof", sides=10)


def garage(x, y, w=2.8, h=2.3):
    box((x, y - 0.02, h / 2 + 0.05), (w + 0.24, 0.10, h + 0.14), "Frame")
    for k in range(5):
        box((x, y - 0.07, 0.10 + h * (k + 0.5) / 5), (w, 0.07, h / 5 - 0.025), "Frame", 0.012)
    box((x, y - 3.2, 0.02), (w + 0.4, 6.4, 0.08), "Paving")
    box((x, y - 0.12, h + 0.42), (0.16, 0.16, 0.24), "Lamp", 0.02)


def garden(w, front, gate_x, drive_x=None):
    """Low wall with a hedge along the pavement, open at the path and the drive."""
    openings = [(gate_x - 0.8, gate_x + 0.8)] + ([(drive_x - 1.7, drive_x + 1.7)] if drive_x is not None else [])
    x = -w / 2
    for a, b in sorted(openings) + [(w / 2, w / 2)]:
        if a - x > 0.4:
            box(((x + a) / 2, front, 0.30), (a - x, 0.24, 0.60), "Wall")
            box(((x + a) / 2, front, 0.63), (a - x + 0.06, 0.32, 0.07), "Stone")
            box(((x + a) / 2, front + 0.55, 0.62), (a - x - 0.1, 0.62, 1.10), "Hedge", 0.14, segments=2)
        x = b


def houses():
    out = []
    # A: two-storey brick house with a street gable and a garage.
    box((-1.5, 0, 2.85), (8.6, 8.0, 5.7), "Wall")
    box((-1.5, 0, 0.17), (8.72, 8.12, 0.34), "Stone")
    gable(-5.8, 2.8, -4, 4, 5.7, 2.9, wall="Wall")
    box((-3.6, -4.5, 2.85), (3.6, 1.2, 5.7), "Wall")
    gable(-5.4, -1.8, -5.1, 0, 5.7, 1.75, wall="Wall", along_x=False)
    window(-3.6, -5.1, 0.95, 2.2, 1.5, True, bars=2)
    window(-3.6, -5.1, 3.75, 1.7, 1.35, False, bars=1)
    window(1.45, -4, 0.95, 1.3, 1.45, True)
    window(1.45, -4, 3.75, 1.3, 1.35, True)
    window(-0.55, -4, 3.75, 0.9, 1.35, False, bars=0)
    door(-0.55, -4)
    box((-0.55, -4.75, 2.95), (2.0, 1.5, 0.12), "Frame", 0.02)
    for a in (-1.42, 0.32):
        tube([(a, -5.35, 0.3), (a, -5.35, 2.9)], 0.07, "Frame", sides=8)
    box((4.55, 0.6, 1.4), (3.5, 6.4, 2.8), "Wall")
    gable(2.8, 6.3, -2.6, 3.8, 2.8, 1.5, wall="Wall")
    garage(4.55, -2.6)
    for y in (-1.8, 1.4):
        window(-5.8, y, 0.95, 1.1, 1.4, y > 0, -math.pi / 2)
        window(-5.8, y, 3.75, 1.1, 1.3, y < 0, -math.pi / 2)
        window(2.8, y, 3.75, 1.1, 1.3, y > 0, math.pi / 2)
    chimney(1.7, 1.5, 9.3, "Wall")
    garden(14, -9.2, -0.55, 4.55)
    box((-0.55, -7.0, 0.02), (1.3, 4.6, 0.07), "Paving")
    out.append(finish("HouseA"))

    # B: rendered villa with a hipped roof, a porch and a balcony.
    box((0, 0.5, 3.0), (10.4, 8.4, 6.0), "Wall")
    box((0, 0.5, 0.17), (10.52, 8.52, 0.34), "Stone")
    box((0, 0.5, 3.05), (10.5, 8.5, 0.16), "Stone")
    hip(-5.2, 5.2, -3.7, 4.7, 6.05, 2.6)
    door(0, -3.7)
    box((0, -4.9, 3.05), (4.2, 2.4, 0.24), "Stone", 0.02)
    for a in (-1.85, 1.85):
        tube([(a, -5.85, 0.16), (a, -5.85, 0.36), (a, -5.85, 0.37), (a, -5.85, 2.93)], [0.22, 0.22, 0.14, 0.12], "Frame", sides=12)
        tube([(a, -5.85, 3.17), (a, -5.85, 4.1)], 0.06, "Metal", sides=6)
    tube([(-1.85, -4.0, 4.1), (-1.85, -5.85, 4.1), (1.85, -5.85, 4.1), (1.85, -4.0, 4.1)], 0.035, "Metal", sides=6)
    for k in range(17):
        tube([(-1.7 + k * 0.2125, -5.85, 3.17), (-1.7 + k * 0.2125, -5.85, 4.1)], 0.014, "Metal", sides=4)
    window(0, -3.7, 3.35, 1.7, 2.1, True, bars=1)
    for a, low, high in ((-3.5, True, False), (3.5, True, True)):
        window(a, -3.7, 0.9, 1.9, 1.65, low, bars=2)
        window(a, -3.7, 3.85, 1.6, 1.45, high, bars=1)
    for y in (-1.6, 2.4):
        for s in (-1, 1):
            window(s * 5.2, y, 0.95, 1.2, 1.5, s * y > 0, s * math.pi / 2)
            window(s * 5.2, y, 3.85, 1.2, 1.4, s * y < 0, s * math.pi / 2)
    chimney(-3.0, 1.6, 9.0, "Wall")
    garden(14, -9.2, 0)
    box((0, -7.4, 0.02), (1.6, 3.6, 0.07), "Paving")
    out.append(finish("HouseB"))

    # C: low cottage with dormers.
    box((0, 0, 1.6), (11.0, 7.6, 3.2), "Wall")
    box((0, 0, 0.17), (11.12, 7.72, 0.34), "Stone")
    gable(-5.5, 5.5, -3.8, 3.8, 3.2, 3.7, wall="Wall")
    door(0.6, -3.8)
    box((0.6, -4.5, 2.95), (2.0, 1.4, 0.10), "Frame", 0.02)
    gable(-0.4, 1.6, -5.1, -3.6, 2.98, 0.65, wall="Frame", along_x=False, over=0.18)
    for a in (-0.25, 1.45):
        tube([(a, -5.0, 0.3), (a, -5.0, 2.95)], 0.06, "Frame", sides=8)
    window(-3.2, -3.8, 0.9, 2.4, 1.5, True, bars=3)
    window(3.8, -3.8, 0.9, 1.7, 1.5, True, bars=1)
    for a, lit in ((-3.0, False), (3.0, True)):
        box((a, -1.9, 4.75), (1.7, 2.4, 1.7), "Wall")
        gable(a - 0.85, a + 0.85, -3.1, 0.6, 5.6, 0.75, wall="Wall", along_x=False, over=0.22)
        window(a, -3.1, 4.25, 1.05, 1.1, lit)
    for s in (-1, 1):
        window(s * 5.5, 0, 0.95, 1.3, 1.4, s > 0, s * math.pi / 2)
        window(s * 5.5, 0, 3.9, 1.1, 1.2, s < 0, s * math.pi / 2)
    chimney(4.2, 0.9, 8.0, "Wall")
    garden(14, -9.2, 0.6)
    box((0.6, -7.1, 0.02), (1.3, 4.4, 0.07), "Paving")
    out.append(finish("HouseC"))
    return out


# --- Trees: a branching trunk and leaf cards whose normals point out of the crown. ---

def tree(name, seed, height, spread):
    rnd = random.Random(seed)
    tips = []

    def branch(start, way, length, radius, depth):
        points, at = [start], start.copy()
        for k in range(3):
            way = (way + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.2, 0.6))) * 0.16).normalized()
            at = at + way * length / 3
            points.append(at.copy())
        end = radius * (0.6 if depth else 0.25)
        tube(points, [radius, radius * 0.85, radius * 0.7, end], "Bark", sides=max(4, 9 - (3 - depth) * 2))
        if depth <= 1:
            tips.extend(points[1:])
        if depth == 0:
            return
        count = rnd.randint(3, 4) if depth > 1 else 3
        offset = rnd.uniform(0, math.tau)
        for k in range(count):
            a = offset + math.tau * k / count + rnd.uniform(-0.4, 0.4)
            out = Vector((math.cos(a), math.sin(a), 0)) * spread + Vector((0, 0, rnd.uniform(0.35, 0.8)))
            branch(at if k else points[2], (way * 0.45 + out).normalized(), length * rnd.uniform(0.62, 0.8), end, depth - 1)

    tube([(0, 0, -0.1), (0, 0, 0.15), (0.02, 0, 0.6)], [0.036 * height, 0.026 * height, 0.02 * height], "Bark", sides=9)
    branch(Vector((0.02, 0, 0.55)), Vector((0, 0, 1)), height * 0.34, 0.02 * height, 3)
    centre = sum(tips, Vector()) / len(tips)
    verts, faces, uvs, normals = [], [], [], []
    for tip in tips:
        for _ in range(3 if len(tips) < 150 else 2):
            at = tip + Vector([rnd.gauss(0, 0.32) for _ in range(3)])
            size = rnd.uniform(0.55, 0.95) * height / 8
            rot = Euler([rnd.uniform(-0.9, 0.9), rnd.uniform(-0.9, 0.9), rnd.uniform(0, math.tau)]).to_matrix()
            base = len(verts)
            corners = [Vector((x * size, 0, z * size)) for x, z in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for c in corners:
                p = at + rot @ c
                verts.append(p)
                normals.append((p - centre + Vector((0, 0, 0.6))).normalized())
            faces.append((base, base + 1, base + 2, base + 3))
            uvs.append([(0, 0), (1, 0), (1, 1), (0, 1)])
    obj = add_mesh(verts, faces, "Leaves", uvs=uvs, smooth=180)
    done = finish(name)
    # Joining drops custom normals, so set them on the joined mesh by position.
    lookup = {tuple(round(c, 4) for c in v): n for v, n in zip(verts, normals)}
    mesh = done.data
    leaf = [m.name for m in mesh.materials].index("Leaves")
    custom = [Vector(n.vector) for n in mesh.corner_normals]
    for poly in mesh.polygons:
        if poly.material_index == leaf:
            for li in poly.loop_indices:
                key = tuple(round(c, 4) for c in mesh.vertices[mesh.loops[li].vertex_index].co)
                custom[li] = lookup.get(key, custom[li])
    mesh.normals_split_custom_set(custom)
    return done


def trees():
    return [tree("TreeA", 4, 8.5, 0.95), tree("TreeB", 11, 7.0, 1.15)]


if __name__ == "__main__":
    wanted = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["car", "cockpit", "houses", "trees"]
    for job in wanted:
        bpy.ops.wm.read_factory_settings(use_empty=True)
        export({"car": "car_trim.glb"}.get(job, job + ".glb"), globals()[job]())
