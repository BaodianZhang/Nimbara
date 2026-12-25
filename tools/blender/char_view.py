"""Render a character dumped from Studio (parts, sizes, CFrames relative to the root, colours) from 4 sides.

The dump comes from Studio through the Nimbara Builder upload bridge (ServerStorage.NimbaraDev.Uploads):
a JSON list of {n, shape, s, cf (12 CFrame components), c, m}. Roblox is Y-up and faces -Z; here the
figure is rebuilt Z-up facing -Y, so the "front" camera looks along +Y.

  blender -b -P char_view.py -- <dump.json> <out.png>
"""
import bpy, json, math, sys, os
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = argv[0], argv[1]

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 560, 760
sc.view_settings.view_transform = "AgX"
w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.32, 0.36, 0.42, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.9

R2B = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # roblox (x,y,z) -> blender (x,-z,y)

mats = {}


def mat_for(c, m):
    key = (tuple(round(x, 3) for x in c), m)
    if key in mats:
        return mats[key]
    mt = bpy.data.materials.new(m); mt.use_nodes = True
    p = mt.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*c, 1)
    p.inputs["Roughness"].default_value = 0.35 if m in ("Metal", "Glass") else 0.75
    if m == "Metal":
        p.inputs["Metallic"].default_value = 0.8
    if m == "Neon":
        p.inputs["Emission Color"].default_value = (*c, 1)
        p.inputs["Emission Strength"].default_value = 3
    mats[key] = mt
    return mt


parts = json.load(open(SRC))
for pt in parts:
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = pt["cf"]
    M = Matrix(((r00, r01, r02, x), (r10, r11, r12, y), (r20, r21, r22, z), (0, 0, 0, 1)))
    sx, sy, sz = pt["s"]
    if pt["shape"] == "Cylinder":
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.5, depth=1)
        ob = bpy.context.object
        # blender cylinders run along Z; roblox cylinders along X
        ob.data.transform(Matrix.Rotation(math.pi / 2, 4, "Y"))
        ob.data.transform(Matrix.Diagonal((sx, sy, sz, 1)))
    elif pt["shape"] == "Ball":
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5)
        ob = bpy.context.object
        ob.data.transform(Matrix.Diagonal((sx, sy, sz, 1)))
    else:
        bpy.ops.mesh.primitive_cube_add(size=1)
        ob = bpy.context.object
        ob.data.transform(Matrix.Diagonal((sx, sy, sz, 1)))
        bev = ob.modifiers.new("b", "BEVEL"); bev.width = 0.03; bev.segments = 2
    ob.matrix_world = R2B @ M
    ob.data.materials.append(mat_for(pt["c"], pt["m"]))

bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(-30)))
bpy.context.object.data.energy = 3.2
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(60), 0, math.radians(150)))
bpy.context.object.data.energy = 1.2

cd = bpy.data.cameras.new("c"); cam = bpy.data.objects.new("c", cd); sc.collection.objects.link(cam); sc.camera = cam
cd.type = "ORTHO"; cd.ortho_scale = 6.2
tiles = []
base, ext = os.path.splitext(OUT)
for k, (name, yaw) in enumerate((("front", 180), ("three-quarter", 220), ("side", 270), ("back", 0))):
    a = math.radians(yaw)
    pos = Vector((math.sin(a) * 12, -math.cos(a) * 12, 1.4))
    cam.location = pos
    cam.rotation_euler = (Vector((0, 0, 0.2)) - pos).to_track_quat("-Z", "Y").to_euler()
    f = f"{base}_{k}{ext}"
    sc.render.filepath = f
    bpy.ops.render.render(write_still=True)
    tiles.append(f)
print("TILES", ";".join(tiles))
