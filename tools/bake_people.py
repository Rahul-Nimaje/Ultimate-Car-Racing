"""First half of making the spectators: poses Rocketbox people with Rocketbox motion clips.

blender -b -P tools/bake_people.py -- <library> <output> [person ...]

<library> holds who/<person>/*.fbx|tga and anim/<clip>.fbx from github.com/microsoft/Microsoft-Rocketbox
(MIT licence). <output> gets one .bin, .json and _skin.png per person; godot_game/tools/bake_people.gd
turns the first two into game resources.
"""
import glob
import json
import os
import sys

import bpy
import numpy as np

CAST = {
    "Female_Adult_03": "f_cheer_01", "Female_Adult_05": "f_claphands_01", "Female_Adult_08": "f_cheer_04",
    "Female_Adult_06": "f_wave_01", "Female_Adult_15": "f_cheer_03", "Male_Adult_06": "m_cheer_03",
    "Male_Adult_12": "m_cheer_04", "Male_Adult_13": "m_claphands_01", "Male_Adult_17": "m_cheer_05",
    "Male_Adult_04": "m_cheer_01", "Female_Child_01": "f_cheer_03", "Male_Child_01": "m_wave_01",
}
TRIANGLES = 2000
FRAMES, FPS, BLEND = 40, 15, 8


def load(path):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    rig = next(o for o in new if o.type == "ARMATURE")
    return rig, [o for o in new if o.type == "MESH"]


def plain(name):
    return name.split(" ", 1)[1]  # drops "Bip01" or "Bip02"


def bake(person, clip, library, out):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    folder = os.path.join(library, "who", person)
    rig, meshes = load(os.path.join(folder, person + ".fbx"))
    rig.animation_data_clear()
    body = max(meshes, key=lambda m: len(m.data.polygons))

    # Fewer triangles, keeping bone weights.
    body.modifiers.clear()
    count = sum(len(p.vertices) - 2 for p in body.data.polygons)
    m = body.modifiers.new("d", "DECIMATE")
    m.ratio, m.use_collapse_triangulate = TRIANGLES / count, True
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.modifier_apply(modifier="d")
    mesh = body.data

    bones = [b for b in rig.data.bones]
    index = {b.name: i for i, b in enumerate(bones)}
    rest = np.array([np.array(rig.matrix_world @ b.matrix_local) for b in bones])
    parent = [index[b.parent.name] if b.parent else -1 for b in bones]

    # Vertices split where texture coordinates or normals differ.
    uv = mesh.uv_layers.active.data
    to_world = np.array(body.matrix_world)
    turn = np.linalg.inv(to_world[:3, :3]).T
    seen, points, triangles = {}, [], []
    slots = [("body" if "body" in s.name else "head" if "head" in s.name else "opacity") for s in mesh.materials]
    for poly in mesh.polygons:
        ids = []
        slot = slots[poly.material_index]
        for li in poly.loop_indices:
            v = mesh.loops[li].vertex_index
            u, w = uv[li].uv[0] % 1.0001, uv[li].uv[1] % 1.0001
            ax, ay = {"body": (0, 0), "head": (0.5, 0), "opacity": (0, 0.5)}[slot]
            key = (v, round(u, 3), round(w, 3), slot)
            if key not in seen:
                seen[key] = len(points)
                points.append((v, ax + u / 2, ay + (1 - w) / 2))
            ids.append(seen[key])
        triangles.append(ids[::-1])  # Godot wants clockwise
    source = [p[0] for p in points]
    at = np.array([to_world[:3, :3] @ np.array(mesh.vertices[v].co) + to_world[:3, 3] for v in source])
    normal = np.array([turn @ np.array(mesh.vertices[v].normal) for v in source])
    groups = {g.index: index.get(g.name) for g in body.vertex_groups}
    weights = np.zeros((len(points), len(bones)))
    for i, v in enumerate(source):
        for g in mesh.vertices[v].groups:
            if groups[g.group] is not None:
                weights[i, groups[g.group]] += g.weight
    weights /= np.maximum(weights.sum(1, keepdims=True), 1e-6)

    # The clip's skeleton has other proportions, so take only its rotations, and the pelvis path scaled.
    actor, _ = load(os.path.join(library, "anim", clip + ".fbx"))
    names = {plain(b.name): b.name for b in actor.data.bones if " " in b.name}
    start, end = actor.animation_data.action.frame_range
    step = 30 / FPS
    total = int((end - start) / step)
    pelvis = next(i for i, b in enumerate(bones) if plain(b.name) == "Pelvis")
    actor_rest = np.array(actor.matrix_world @ actor.data.bones[names["Pelvis"]].matrix_local)
    scale = rest[pelvis][2, 3] / actor_rest[2, 3]
    unit = lambda m: m / np.linalg.norm(m, axis=0)
    local_rest = [np.linalg.inv(rest[parent[i]]) @ rest[i] if parent[i] >= 0 else rest[i] for i in range(len(bones))]
    size = np.linalg.norm(rest[pelvis][:3, 0])
    poses = []
    for k in range(total):
        t = start + k * step
        scene.frame_set(int(t), subframe=t % 1)
        live = {n: np.array(actor.matrix_world @ actor.pose.bones[full].matrix) for n, full in names.items()}
        world = np.zeros_like(rest)
        for i, b in enumerate(bones):
            n = plain(b.name)
            if parent[i] < 0:
                m = np.eye(4)
                m[:3, :3] = unit(live[n][:3, :3]) * size if n in live else rest[i][:3, :3]
                m[:3, 3] = live[n][:3, 3] * scale if n in live else rest[i][:3, 3]
                world[i] = m
                continue
            local = local_rest[i].copy()
            up = plain(bones[parent[i]].name)
            if n in live and up in live:
                local[:3, :3] = unit(np.linalg.inv(unit(live[up][:3, :3])) @ unit(live[n][:3, :3]))
            world[i] = world[parent[i]] @ local
        poses.append(world)
    poses = np.array(poses)

    # Liveliest stretch whose end resembles its start.
    hands = [i for i, b in enumerate(bones) if plain(b.name) in ("L Hand", "R Hand")]
    spots = poses[:, :, :3, 3]
    length = min(FRAMES + BLEND, total)
    best = max(range(total - length + 1), key=lambda s: spots[s:s + length, hands, 2].mean()
               + 0.6 * np.abs(np.diff(spots[s:s + length, hands], axis=0)).mean() * FPS
               - 1.5 * np.linalg.norm(spots[s] - spots[s + length - BLEND], axis=1).mean())
    poses = poses[best:best + length]
    frames = length - BLEND
    poses[:, :, :2, 3] -= poses[:, pelvis, :2, 3].mean(0)

    move = poses @ np.linalg.inv(rest)
    where, facing = [], []
    for f in range(length):
        blend = np.einsum("vb,bij->vij", weights, move[f])
        where.append(np.einsum("vij,vj->vi", blend[:, :3, :3], at) + blend[:, :3, 3])
        n = np.einsum("vij,vj->vi", blend[:, :3, :3], normal)
        facing.append(n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-6))
    where, facing = np.array(where), np.array(facing)
    for k in range(BLEND):  # ease the first frames in from what follows the last one
        share = (k + 0.5) / BLEND
        where[k] = where[k] * share + where[frames + k] * (1 - share)
        facing[k] = facing[k] * share + facing[frames + k] * (1 - share)
    where, facing = where[:frames], facing[:frames]
    where[:, :, 2] -= np.percentile(where[:, :, 2].min(1), 20)
    swap = lambda a: np.stack([a[..., 0], a[..., 2], -a[..., 1]], -1)  # to Y up
    where, facing = swap(where), swap(facing)

    texture = np.zeros((frames * 2, len(points), 4), np.float16)
    texture[:frames, :, :3], texture[frames:, :, :3] = where, facing
    with open(os.path.join(out, person + ".bin"), "wb") as f:
        f.write(np.array(triangles, np.int32).tobytes())
        f.write(np.array([p[1:] for p in points], np.float32).tobytes())
        f.write(texture.tobytes())
    with open(os.path.join(out, person + ".json"), "w") as f:
        json.dump({"triangles": len(triangles), "vertices": len(points), "frames": frames, "fps": FPS}, f)
    print("PERSON", person, clip, len(triangles), "triangles", len(points), "vertices", frames, "frames, height",
          round(float(where[..., 1].max()), 2), "width", np.round(np.ptp(where, axis=(0, 1)), 2),
          "uv", np.round([min(d.uv[0] for d in uv), max(d.uv[0] for d in uv)], 2))


library, out, *only = sys.argv[sys.argv.index("--") + 1:]
for who in only or CAST:
    bake(who, CAST[who], library, out)
