"""Render the Moonwell Sanctum as the game lays it out: Studio's viewport captures blank, so this is how it is seen.

    blender -b -P tools/blender/sanctum_view.py -- <outdir> <layout.txt> [view names...]

layout.txt comes from Studio (SanctumLayout.pieces() uploaded through the Nimbara Builder plugin): one row per piece,
`Mesh,x,y,z,R00..R22` (the piece's CFrame), then `CEIL` and the ceiling slabs `x,y,z,sx,sy,sz`. The meshes are read
from the exported data modules in src/shared/Meshes (the same bytes the game builds), lantern flames get warm point
lights, the oculi let the moon in. Views are named eye-height cameras (VIEWS below).
"""
import sys, os, math, re
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix
import nimlib as N

a = N.args()
outdir, layout = a[0], a[1]
want = a[2:]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MESHES = os.path.join(ROOT, "src", "shared", "Meshes")
B64 = {c: i for i, c in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")}
OFF = 131072
N.reset()

# Roblox (x, y up, z) -> Blender (x, -z, y up)
C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
Ci = C.inverted()


def rb(v):
    return Vector((v[0], -v[2], v[1]))


def read_mesh(name):
    src = open(os.path.join(MESHES, name + ".luau"), encoding="utf-8").read()
    field = lambda k: re.search(r'\b' + k + r' = "([^"]*)"', src).group(1)
    pal = [tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) for h in field("pal").split(";")]
    v, t = field("v"), field("t")
    d3 = lambda s, i: B64[s[i]] * 4096 + B64[s[i + 1]] * 64 + B64[s[i + 2]]
    pts, cols = [], []
    for i in range(0, len(v), 11):
        pts.append(rb(((d3(v, i) - OFF) / 100, (d3(v, i + 3) - OFF) / 100, (d3(v, i + 6) - OFF) / 100)))
        cols.append(pal[B64[v[i + 9]] * 64 + B64[v[i + 10]] - 1])
    tris = [(d3(t, i) - 1, d3(t, i + 3) - 1, d3(t, i + 6) - 1) for i in range(0, len(t), 9)]
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in pts], [], tris)
    attr = me.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for i, c in enumerate(cols):
        attr.data[i].color = (c[0], c[1], c[2], 1)
    me.update()
    light = re.search(r"light = Vector3\.new\(([-\d.]+), ([-\d.]+), ([-\d.]+)\)", src)
    return me, (Vector((float(light.group(1)), float(light.group(2)), float(light.group(3)))) if light else None)


sc = bpy.context.scene
mat = N._material()
meshes = {}
pieces, ceilings = [], []
mode = "p"
for line in open(layout, encoding="utf-8"):
    line = line.strip()
    if not line:
        continue
    if line == "CEIL":
        mode = "c"
        continue
    f = line.split(",")
    if mode == "p":
        pieces.append((f[0], [float(x) for x in f[1:]]))
    else:
        ceilings.append([float(x) for x in f])

lights = 0
for name, c in pieces:
    if name not in meshes:
        me, lp = read_mesh(name)
        me.materials.append(mat)
        meshes[name] = (me, lp)
    me, lp = meshes[name]
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = c
    M = Matrix(((r00, r01, r02, x), (r10, r11, r12, y), (r20, r21, r22, z), (0, 0, 0, 1)))
    ob = bpy.data.objects.new(name, me)
    # mesh vertices are stored already in Blender axes; the CFrame acts in Roblox axes
    ob.matrix_world = C @ M @ Ci
    sc.collection.objects.link(ob)
    if lp is not None:
        w = M @ Vector((lp.x, lp.y, lp.z, 1))
        bpy.ops.object.light_add(type="POINT", location=rb((w.x, w.y, w.z)))
        L = bpy.context.object.data
        L.energy = 2600
        L.color = (1.0, 0.80, 0.55)
        L.shadow_soft_size = 0.6
        try:
            L.use_custom_distance = True
            L.cutoff_distance = 40
        except Exception:
            pass
        lights += 1

cm = bpy.data.materials.new("ceiling")
cm.use_nodes = True
cm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.045, 0.05, 0.08, 1)
for (x, y, z, sx, sy, sz) in ceilings:
    bpy.ops.mesh.primitive_cube_add(size=1, location=rb((x, y, z)))
    o = bpy.context.object
    o.scale = (sx, sz, sy)
    o.data.materials.append(cm)

# moonlight: a cool sun high overhead (it only reaches in through the oculi), a deep night sky
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(14), math.radians(8), 0))
bpy.context.object.data.energy = 3.0
bpy.context.object.data.color = (0.72, 0.8, 1.0)
w = bpy.data.worlds.new("night")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.12, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.6

sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 960, 540
sc.view_settings.view_transform = "AgX" if "AgX" in [i.identifier for i in sc.view_settings.bl_rna.properties["view_transform"].enum_items] else "Filmic"
try:
    sc.eevee.use_shadows = True
except Exception:
    pass

O = Vector((1480, 300, 2900))  # SanctumLayout.ORIGIN
# eye-height views in sanctum coordinates: (name, camera x, y, z, look-at x, y, z)
VIEWS = [
    ("landing", 0, 8, 4, 0, 8, 48),
    ("gallery", 0, 8, 84, 0, 7, 190),
    ("cistern", -30, 10, 230, 20, 6, 300),
    ("mirrors", 30, 10, 342, -20, 6, 410),
    ("bloom", 0, 9, 452, 0, 9, 528),
    ("heart", -44, 14, 566, 20, 8, 660),
    ("hall", 0, 8, 196, 0, 8, 230),
]
cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 22
cam = bpy.data.objects.new("cam", cam_data)
sc.collection.objects.link(cam)
sc.camera = cam
done = []
for (name, cx, cy, cz, lx, ly, lz) in VIEWS:
    if want and name not in want:
        continue
    p = rb(tuple(O + Vector((cx, cy, cz))))
    t = rb(tuple(O + Vector((lx, ly, lz))))
    cam.location = p
    cam.rotation_euler = (t - p).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(outdir, "sanctum_%s.png" % name)
    bpy.ops.render.render(write_still=True)
    done.append(sc.render.filepath)
print("PIECES", len(pieces), "LIGHTS", lights, "RENDERS", done)
