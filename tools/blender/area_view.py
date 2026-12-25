"""Render one area of a Moonveil island offline from a Studio dump (tools/moonveil2/AreaDump.luau).

    blender -b -P tools/blender/area_view.py -- <outdir> <name> <view> [<view> ...]

<name> picks the dump files tools/blender/out/area_<name>_*.txt (joined in order). Each <view> is
`label:cx,cy,cz:lx,ly,lz` (camera and look-at, Roblox world coordinates). Parts render as their shapes, meshes
from their real vertices, terrain as a coloured heightfield with a water sheet; neon parts glow and get a small
warm light. Night lighting like the game's moonlit dusk: cool moon, deep blue sky, soft fill.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix
import nimlib as N

a = N.args()
outdir, name, views = a[0], a[1], a[2:]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "tools", "blender", "out")
N.reset()
sc = bpy.context.scene

C = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
Ci = C.inverted()


def rb(v):
    return Vector((v[0], -v[2], v[1]))


files = sorted([f for f in os.listdir(OUT) if f.startswith("area_%s_" % name) and f.endswith(".txt")],
               key=lambda f: int(f.rsplit("_", 1)[1].split(".")[0]))
rows = []
for fn in files:
    rows += open(os.path.join(OUT, fn), encoding="utf-8").read().split("\n")

verts, tris = {}, {}
parts, meshparts, blend = [], [], []
hm, grid = None, {}
for r in rows:
    if not r:
        continue
    cont = r.startswith("+")
    if cont:
        r = r[1:]
    kind = r[0]
    if kind in "VT":
        _, key, body = r.split(",", 2)
        target = verts if kind == "V" else tris
        lst = target.setdefault(key, [])
        for item in body.split(";"):
            if item:
                lst.append(tuple((float if kind == "V" else int)(x) for x in item.split(" ")))
    elif kind == "P":
        f = r.split(",")
        parts.append((f[1], [float(x) for x in f[2:]]))
    elif kind == "M":
        f = r.split(",")
        meshparts.append((f[1], [float(x) for x in f[2:]]))
    elif kind == "B":
        f = r.split(",")
        sc_ = float(f[15]) if len(f) > 15 else 1.0
        blend.append((f[1], [x for x in f[2].split(";") if x], [float(x) for x in f[3:15]], sc_))
    elif kind == "H":
        f = r.split(",")
        hm = (float(f[1]), float(f[2]), float(f[3]), int(f[4]), int(f[5]))
    elif kind == "G":
        _, j, body = r.split(",", 2)
        grid[int(j)] = body.split(";")

mats = {}


def lin(c):
    # Roblox colours are sRGB; Blender's Base Color is linear
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4



def material(r, g, b, neon, tr):
    key = (round(r, 2), round(g, 2), round(b, 2), neon, round(tr, 1))
    m = mats.get(key)
    if m:
        return m
    m = bpy.data.materials.new("m%d" % len(mats))
    m.use_nodes = True
    bs = m.node_tree.nodes["Principled BSDF"]
    bs.inputs["Base Color"].default_value = (lin(r), lin(g), lin(b), 1)
    bs.inputs["Roughness"].default_value = 0.85
    if neon:
        bs.inputs["Emission Color"].default_value = (lin(r), lin(g), lin(b), 1)
        bs.inputs["Emission Strength"].default_value = 4.0
    if tr > 0.05:
        bs.inputs["Alpha"].default_value = max(0.05, 1 - tr)
        try:
            m.surface_render_method = "BLENDED"
        except Exception:
            pass
    mats[key] = m
    return m


def place(ob, c, scale):
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = c[:12]
    M = Matrix(((r00, r01, r02, x), (r10, r11, r12, y), (r20, r21, r22, z), (0, 0, 0, 1)))
    S = Matrix.Diagonal((scale[0], scale[1], scale[2], 1))
    ob.matrix_world = C @ M @ S @ Ci


# unit primitives built in Roblox axes then stored in Blender axes (so C @ M @ S @ Ci applies)
def unit_mesh(shape):
    bm = bmesh.new()
    if shape == "Ball":
        bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=0.5)
    elif shape == "Cylinder":
        # Roblox cylinder axis is X
        bmesh.ops.create_cone(bm, cap_ends=True, segments=20, radius1=0.5, radius2=0.5, depth=1)
        bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, "Y"))
        # now along X in Blender axes == X in Roblox axes
    elif shape == "Wedge":
        # Roblox wedge: slope rises toward -Z; full height at the back (+Z)... vertices in Roblox axes
        pts = [(-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, -0.5, 0.5), (-0.5, -0.5, 0.5), (-0.5, 0.5, 0.5), (0.5, 0.5, 0.5)]
        vs = [bm.verts.new(tuple(rb(p))) for p in pts]
        for fc in ((0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)):
            bm.faces.new([vs[i] for i in fc])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    else:
        bmesh.ops.create_cube(bm, size=1)
    me = bpy.data.meshes.new("u_" + shape)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = shape in ("Ball", "Cylinder")
    return me


units = {}
lights = []
coll = sc.collection
for shape, c in parts:
    if shape not in units:
        units[shape] = unit_mesh(shape)
    me = units[shape]
    if len(me.materials) == 0:
        me.materials.append(None)
    ob = bpy.data.objects.new(shape, me)
    coll.objects.link(ob)
    sx, sy, sz = c[12:15]
    place(ob, c, (sx, sy, sz))
    r, g, b, neon, tr = c[15], c[16], c[17], int(c[18]), c[19]
    # per-object material (shared unit meshes keep separate colours)
    ob.material_slots[0].link = "OBJECT"
    ob.material_slots[0].material = material(r, g, b, neon, tr)
    if neon and max(sx, sy, sz) > 0.35:
        lights.append((Vector(c[:3]), (r, g, b)))

mesh_data = {}
for key, c in meshparts:
    if key == "box":
        me = units.setdefault("Block", unit_mesh("Block"))
    else:
        me = mesh_data.get(key)
        if me is None:
            me = bpy.data.meshes.new(key)
            me.from_pydata([tuple(rb(v)) for v in verts.get(key, [])], [], [(t[0] - 1, t[1] - 1, t[2] - 1) for t in tris.get(key, [])])
            for p in me.polygons:
                p.use_smooth = True
            me.update()
            mesh_data[key] = me
    ob = bpy.data.objects.new(key, me)
    coll.objects.link(ob)
    place(ob, c, c[12:15])
    if len(me.materials) == 0:
        me.materials.append(None)
    ob.material_slots[0].link = "OBJECT"
    r_, g_, b_ = c[15], c[16], c[17]
    if min(r_, g_, b_) > 0.98:
        # pure white MeshParts are textured in game (rock outcrops): draw them as moss-grey stone
        r_, g_, b_ = 0.46, 0.47, 0.5
    ob.material_slots[0].material = material(r_, g_, b_, int(c[18]), c[19])

# Blender-made models (trees): decode their data modules from src/shared/Meshes, as the game does
import re
B64D = {ch: i for i, ch in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")}


def dn(s, i, w):
    v = 0
    for k in range(w):
        v = v * 64 + B64D[s[i + k]]
    return v


bmeshes = {}
vcmat = None


def blender_mesh(name):
    if name in bmeshes:
        return bmeshes[name]
    path = os.path.join(ROOT, "src", "shared", "Meshes", name + ".luau")
    if not os.path.exists(path):
        bmeshes[name] = None
        return None
    txt = open(path, encoding="utf-8").read()
    get = lambda k: (re.search(r'\b%s = "([^"]*)"' % k, txt) or [None, ""])[1]
    pal = [tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)) for h in get("pal").split(";") if h]
    v, t, nn = get("v"), get("t"), get("n")
    P, Cc = [], []
    for i in range(0, len(v), 11):
        x, y, z = [(dn(v, i + 3 * k, 3) - 131072) / 100 for k in range(3)]
        P.append(tuple(rb((x, y, z))))
        Cc.append(pal[dn(v, i + 9, 2) - 1])
    F = [(dn(t, i, 3) - 1, dn(t, i + 3, 3) - 1, dn(t, i + 6, 3) - 1) for i in range(0, len(t), 9)]
    me = bpy.data.meshes.new(name)
    me.from_pydata(P, [], F)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    if nn:
        NS = []
        for i in range(0, len(nn), 6):
            q = [dn(nn, i + 2 * k, 2) / 4095 * 2 - 1 for k in range(3)]
            NS.append(tuple(rb(q)))
        me.normals_split_custom_set_from_vertices(NS)
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me.polygons:
        for li in poly.loop_indices:
            c = Cc[me.loops[li].vertex_index]
            col.data[li].color = (c[0], c[1], c[2], 1)
    global vcmat
    if vcmat is None:
        vcmat = N._material()
    me.materials.append(vcmat)
    bmeshes[name] = me
    return me


for (mesh, plist, c, scl) in blend:
    for full in ([mesh + "_" + pn for pn in plist] if plist else [mesh]):
        me = blender_mesh(full)
        if me is None:
            continue
        ob = bpy.data.objects.new(full, me)
        coll.objects.link(ob)
        place(ob, c, (scl, scl, scl))

# terrain heightfield and water
if hm:
    step, x0, z0, nx, nz = hm
    bm = bmesh.new()
    col = bm.loops.layers.color.new("Col")
    vid = {}
    info = {}
    for j in range(nz):
        cells = grid.get(j, [])
        for i in range(nx):
            s = cells[i] if i < len(cells) else "n"
            if s == "n":
                continue
            y, r, g, b, w = s.split(":")
            info[(i, j)] = (float(y), (float(r), float(g), float(b)), w == "1")
    # dry surface: wet cells use the lake bed colour but sit at the water level; draw the bed a bit lower
    for (i, j), (y, c3, w) in info.items():
        vid[(i, j)] = bm.verts.new(tuple(rb((x0 + i * step, y - (3.0 if w else 0), z0 + j * step))))
    for (i, j) in list(info):
        q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
        if all(k in vid for k in q):
            fc = bm.faces.new([vid[k] for k in q])
            for lp, k in zip(fc.loops, q):
                c3 = info[k][1]
                lp[col] = (lin(c3[0]), lin(c3[1]), lin(c3[2]), 1)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    for fc in bm.faces:
        if fc.normal.z < 0:
            fc.normal_flip()
    me = bpy.data.meshes.new("terrain")
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    tm = bpy.data.materials.new("terrainM")
    tm.use_nodes = True
    nt = tm.node_tree
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    nt.nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    me.materials.append(tm)
    ob = bpy.data.objects.new("terrain", me)
    coll.objects.link(ob)
    wet = [(i, j, y) for (i, j), (y, c3, w) in info.items() if w]
    if wet:
        wy = sorted(y for _, _, y in wet)[len(wet) // 2]
        xs = [x0 + i * step for i, _, _ in wet]
        zs = [z0 + j * step for _, j, _ in wet]
        bpy.ops.mesh.primitive_plane_add(size=1, location=rb(((min(xs) + max(xs)) / 2, wy - 0.05, (min(zs) + max(zs)) / 2)))
        wo = bpy.context.object
        wo.scale = (max(xs) - min(xs) + step * 2, max(zs) - min(zs) + step * 2, 1)
        wm = bpy.data.materials.new("water")
        wm.use_nodes = True
        bs = wm.node_tree.nodes["Principled BSDF"]
        bs.inputs["Base Color"].default_value = (0.12, 0.28, 0.42, 1)
        bs.inputs["Roughness"].default_value = 0.08
        bs.inputs["Alpha"].default_value = 0.7
        try:
            wm.surface_render_method = "BLENDED"
        except Exception:
            pass
        wo.data.materials.append(wm)

# lights: neon glows (capped), moon, sky
lights.sort(key=lambda l: 0)
for pos, c3 in lights[:40]:
    bpy.ops.object.light_add(type="POINT", location=rb(tuple(pos)))
    L = bpy.context.object.data
    L.energy = 900
    L.color = (min(1, c3[0] * 0.5 + 0.5), min(1, c3[1] * 0.5 + 0.45), min(1, c3[2] * 0.5 + 0.35))
    L.shadow_soft_size = 0.5
bpy.ops.object.light_add(type="SUN", rotation=(math.radians(52), math.radians(-18), math.radians(30)))
bpy.context.object.data.energy = 2.2
bpy.context.object.data.color = (0.78, 0.84, 1.0)
w = bpy.data.worlds.new("dusk")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.18, 0.34, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = 0.9
sc.render.engine = "BLENDER_EEVEE"
sc.render.resolution_x, sc.render.resolution_y = 1280, 720
try:
    sc.view_settings.view_transform = "AgX"
except Exception:
    pass

cam_data = bpy.data.cameras.new("cam")
cam_data.lens = 24
cam_data.clip_end = 2000
cam = bpy.data.objects.new("cam", cam_data)
coll.objects.link(cam)
sc.camera = cam
done = []
for v in views:
    label, cpos, look = v.split(":")
    p = rb([float(x) for x in cpos.split(",")])
    t = rb([float(x) for x in look.split(",")])
    cam.location = p
    cam.rotation_euler = (t - p).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(outdir, "area_%s_%s.png" % (name, label))
    bpy.ops.render.render(write_still=True)
    done.append(sc.render.filepath)
print("PARTS", len(parts), "MESHPARTS", len(meshparts), "MESHES", len(mesh_data), "LIGHTS", len(lights), "RENDERS", done)
