"""Photo-studio pictures of the car for the app's garage, path traced with Blender.

KIT=kit.obj blender -b -P tools/render_cars.py -- <studio.hdr> <output folder> [samples] [paint ...]

The lighting is "studio_small_09" from polyhaven.com (CC0). Paints match `paints` in
flutter_app/lib/customization/car_screen.dart; "locked" is for cars the player does not own.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Vector

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "tools"))
import build_models as shapes

hdr, out, *rest = sys.argv[sys.argv.index("--") + 1:]
samples = int(rest[0]) if rest else 128
PAINTS = rest[1:] or ["D7263D", "FFB020", "1C6DD0", "1E7A4C", "E9E7E1", "4B515C", "locked"]

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=f"{ROOT}/godot_game/assets/car/car_concept.glb")
bpy.ops.import_scene.gltf(filepath=f"{ROOT}/godot_game/assets/models/car_trim.glb")
scene = bpy.context.scene

# Racing parts, written by godot_game/tools/export_kit.gd.
if os.environ.get("KIT"):
    bpy.ops.wm.obj_import(filepath=os.environ["KIT"], forward_axis="Y", up_axis="Z")
    kit = bpy.context.selected_objects[0]
    gloss = bpy.data.materials.new("Kit")
    gloss.use_nodes = True
    shade = next(n for n in gloss.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
    shade["Base Color"].default_value = (0.012, 0.012, 0.014, 1)
    shade["Roughness"].default_value = 0.2
    kit.data.materials.clear()
    kit.data.materials.append(gloss)

# Khronos logos are not covered by the model's licence.
for obj in list(bpy.data.objects):
    if obj.name.startswith(("License Plate", "InteriorSteeringEmblem")):
        bpy.data.objects.remove(obj)


def linear(hex_color):
    channels = [int(hex_color[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels] + [1]


def principled(name):
    """The material's shader with every texture unplugged."""
    mat = bpy.data.materials[name]
    node = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    for socket in node.inputs:
        for link in list(socket.links):
            mat.node_tree.links.remove(link)
    return node.inputs


def look(name, **values):
    inputs = principled(name)
    for key, value in values.items():
        inputs[key.replace("_", " ")].default_value = value
    return inputs


paint = look("Paint 1 Carmine", Metallic=0.65, Roughness=0.3, Coat_Weight=1.0, Coat_Roughness=0.015)
look("Paint 2 Carmine", Base_Color=(0.006, 0.006, 0.007, 1), Metallic=0.0, Roughness=0.25,
     Coat_Weight=1.0, Coat_Roughness=0.02)
look("Tireside", Base_Color=(0.012, 0.012, 0.013, 1), Metallic=0.0, Roughness=0.6)
look("Interior 3 Carmine", Base_Color=(0.05, 0.01, 0.01, 1), Roughness=0.5)
look("Glass", Base_Color=(0.18, 0.2, 0.22, 1), Metallic=0.0, Roughness=0.0, Transmission_Weight=1.0)
look("Headlight", Emission_Color=(0.8, 0.9, 1, 1), Emission_Strength=9.0)
look("Rim2", Base_Color=(0.6, 0.61, 0.64, 1), Metallic=1.0, Roughness=0.18)

for slot in bpy.data.objects["Trim"].material_slots:
    values = {
        "Gloss": dict(Base_Color=(0.008, 0.008, 0.009, 1), Roughness=0.1),
        "Black": dict(Base_Color=(0.012, 0.012, 0.013, 1), Roughness=0.5),
        "Carbon": dict(Base_Color=(0.015, 0.015, 0.017, 1), Roughness=0.25, Coat_Weight=1.0),
        "Chrome": dict(Base_Color=(0.7, 0.71, 0.74, 1), Metallic=1.0, Roughness=0.12),
        "Plate": dict(Base_Color=(0.7, 0.7, 0.68, 1), Roughness=0.4),
        "Headlight": dict(Emission_Color=(0.8, 0.9, 1, 1), Emission_Strength=7.0),
        "Brakelight": dict(Base_Color=(0.3, 0.01, 0.01, 1), Emission_Color=(1, 0.03, 0.02, 1), Emission_Strength=1.5),
    }[slot.material.name.split(".")[0]]
    slot.material.use_nodes = True
    look(slot.material.name, **values)


def openings(front):
    """Picture of one bumper seen straight on, 2.4 m by 1.2 m: red inside an opening, green on the mesh."""
    x, y = np.meshgrid((np.arange(2400) + 0.5) / 1000 - 1.2, (np.arange(1200) + 0.5) / 1000)
    p = np.stack([np.abs(x), y], -1)
    inside = np.zeros(x.shape, bool)
    for shape in ((shapes.FRONT_GRILLE, shapes.FRONT_DUCT) if front else (shapes.REAR_GRILLE, shapes.REAR_DUCT)):
        part = np.ones(x.shape, bool)
        for a, b in zip(shape, shape[1:] + shape[:1]):  # all shapes are convex, listed anticlockwise
            part &= (b[0] - a[0]) * (p[..., 1] - a[1]) - (b[1] - a[1]) * (p[..., 0] - a[0]) > 0
        inside |= part
    r = np.array([1.0, 3 ** 0.5])
    q = p / 0.030
    a, b = np.mod(q, r) - r / 2, np.mod(q - r / 2, r) - r / 2
    g = np.abs(np.where(((a ** 2).sum(-1) < (b ** 2).sum(-1))[..., None], a, b))
    wall = 0.5 - np.maximum((g * r / 2).sum(-1), g[..., 0])
    pixels = np.zeros((1200, 2400, 4), np.float32)
    pixels[..., 0], pixels[..., 1], pixels[..., 3] = inside, wall < 0.09, 1
    image = bpy.data.images.new("Front" if front else "Rear", 2400, 1200, is_data=True)
    image.pixels.foreach_set(pixels.ravel())
    return image


# Cut the bumper openings into the paint, as view/car_paint.gdshader does in the game.
coat = bpy.data.materials["Paint 1 Carmine"].node_tree
add, link = coat.nodes.new, coat.links.new
output = next(n for n in coat.nodes if n.type == "OUTPUT_MATERIAL")
painted = output.inputs["Surface"].links[0].from_socket
place = add("ShaderNodeNewGeometry")
split, facing = add("ShaderNodeSeparateXYZ"), add("ShaderNodeSeparateXYZ")
link(place.outputs["Position"], split.inputs[0])
link(place.outputs["True Normal"], facing.inputs[0])


def math(kind, a, b, c=0.0):
    node = add("ShaderNodeMath")
    node.operation = kind
    for socket, value in zip(node.inputs, (a, b, c)):
        if isinstance(value, (int, float)):
            socket.default_value = value
        else:
            link(value, socket)
    return node.outputs[0]


spot = add("ShaderNodeCombineXYZ")
link(math("MULTIPLY_ADD", split.outputs["X"], 1 / 2.4, 0.5), spot.inputs["X"])
link(math("MULTIPLY", split.outputs["Z"], 1 / 1.2), spot.inputs["Y"])
for front in (True, False):
    picture = add("ShaderNodeTexImage")
    picture.image, picture.extension = openings(front), "CLIP"
    link(spot.outputs[0], picture.inputs["Vector"])
    channels = add("ShaderNodeSeparateColor")
    link(picture.outputs["Color"], channels.inputs[0])
    way = -1 if front else 1  # the nose points along -Y
    here = math("MULTIPLY", math("GREATER_THAN", math("MULTIPLY", split.outputs["Y"], way), 1.3),
                math("GREATER_THAN", math("MULTIPLY", facing.outputs["Y"], way), 0.12))
    mesh_look = add("ShaderNodeBsdfPrincipled")
    tone = math("MULTIPLY_ADD", channels.outputs["Green"], 0.035, 0.001)
    shade = add("ShaderNodeCombineColor")
    for socket in shade.inputs[:3]:
        link(tone, socket)
    link(shade.outputs[0], mesh_look.inputs["Base Color"])
    link(math("MULTIPLY", channels.outputs["Green"], 0.5), mesh_look.inputs["Specular IOR Level"])
    mesh_look.inputs["Roughness"].default_value = 0.45
    mix = add("ShaderNodeMixShader")
    link(math("MULTIPLY", channels.outputs["Red"], here), mix.inputs[0])
    link(painted, mix.inputs[1])
    link(mesh_look.outputs[0], mix.inputs[2])
    painted = mix.outputs[0]
link(painted, output.inputs["Surface"])

world = bpy.data.worlds.new("Studio")
scene.world = world
world.use_nodes = True
nodes = world.node_tree.nodes
env = nodes.new("ShaderNodeTexEnvironment")
env.image = bpy.data.images.load(os.path.abspath(hdr))
background = next(n for n in nodes if n.type == "BACKGROUND")
background.inputs["Strength"].default_value = 0.35
world.node_tree.links.new(env.outputs["Color"], background.inputs["Color"])


def softbox(at, target, width, height, power, color=(1, 1, 1)):
    data = bpy.data.lights.new("Softbox", "AREA")
    data.shape = "RECTANGLE"
    data.size, data.size_y, data.energy, data.color = width, height, power, color
    obj = bpy.data.objects.new("Softbox", data)
    obj.location = at
    obj.rotation_euler = (Vector(target) - Vector(at)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(obj)


# The car faces -Y; the camera stands off its -X side. Long lights draw the body lines.
softbox((-1.2, 0, 3.6), (0, 0, 0.6), 1.0, 6.5, 330)
softbox((-6.5, -1.0, 2.6), (0, -0.2, 0.6), 5.5, 0.7, 170)
softbox((2.5, -6.0, 1.8), (0, -1.5, 0.5), 2.5, 1.2, 240, (0.75, 0.87, 1))
softbox((1.5, 5.5, 2.2), (0, 1.0, 0.7), 2.5, 1.0, 260, (1, 0.72, 0.42))

# Dark glossy floor, for the light it bounces and reflects under the car. Not in the picture itself.
bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
floor = bpy.context.object
floor.visible_camera = False
floor_mat = bpy.data.materials.new("Floor")
floor_mat.use_nodes = True
floor.data.materials.append(floor_mat)
floor_look = next(n for n in floor_mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED").inputs
floor_look["Base Color"].default_value = (0.01, 0.011, 0.014, 1)
floor_look["Roughness"].default_value = 0.35

camera_data = bpy.data.cameras.new("Camera")
camera_data.lens = 74
camera_data.shift_x = 0.03
camera = bpy.data.objects.new("Camera", camera_data)
camera.location = (-7.0, -7.4, 1.45)
camera.rotation_euler = (Vector((0, -0.12, 0.52)) - camera.location).to_track_quat("-Z", "Y").to_euler()
scene.collection.objects.link(camera)
scene.camera = camera

scene.render.engine = "CYCLES"
scene.cycles.samples = samples
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 10
scene.render.film_transparent = True
scene.render.resolution_x, scene.render.resolution_y = 1160, 480
scene.render.resolution_percentage = int(os.environ.get("SCALE", 100))
scene.render.threads_mode = "FIXED"
scene.render.threads = 3
scene.render.use_persistent_data = True
scene.view_settings.view_transform = "AgX"
scene.view_settings.look = "AgX - Medium High Contrast"
scene.render.image_settings.file_format = "WEBP"
scene.render.image_settings.color_mode = "RGBA"
scene.render.image_settings.quality = 90

for name in PAINTS:
    paint["Base Color"].default_value = linear("15171B" if name == "locked" else name)
    scene.render.filepath = os.path.abspath(f"{out}/{name}.webp")
    bpy.ops.render.render(write_still=True)
