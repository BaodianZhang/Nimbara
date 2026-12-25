"""nimlib: shared helpers for Nimbara's headless Blender models (tools/moonveil2/DUNGEON.md).

A model script builds its mesh in Python, paints vertex colours (the only colour the game will show), then calls
render() for moonlit preview images and export_luau() for the game. 1 Blender unit = 1 stud; Z is up in Blender,
Y is up in Roblox (export swaps them).

    blender -b -P tools/blender/<model>.py -- <outdir>
"""
import bpy, bmesh, math, os, sys, random
from mathutils import Vector, noise

def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    return a

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def obj_from_bmesh(bm, name):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob

def apply_mods(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)

def join(obs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.object.join()
    ob = bpy.context.object
    ob.name = name
    return ob

def bevel(ob, width=0.12, segments=2, angle=35):
    m = ob.modifiers.new("bevel", "BEVEL")
    m.width = width
    m.segments = segments
    m.limit_method = "ANGLE"
    m.angle_limit = math.radians(angle)
    return m

# ---------------------------------------------------------------------------------------------------------------
# colour

def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

def rgb(r, g, b):
    return (r / 255.0, g / 255.0, b / 255.0)

def paint(ob, fn):
    """fn(world_pos, normal, face_index, material_tag) -> (r,g,b) in 0..1, per face corner (flat per face)."""
    me = ob.data
    if "Col" not in me.color_attributes:
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    col = me.color_attributes["Col"]
    mw = ob.matrix_world
    for poly in me.polygons:
        n = (mw.to_3x3() @ poly.normal).normalized()
        for li in poly.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            p = mw @ v.co
            c = fn(p, n, poly.index, poly.material_index)
            col.data[li].color = (c[0], c[1], c[2], 1.0)

def paint_flat(ob, fn):
    """Like paint(), but one colour per face, read at the face's centre: crisp edges for painted markings."""
    me = ob.data
    if "Col" not in me.color_attributes:
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    col = me.color_attributes["Col"]
    mw = ob.matrix_world
    for poly in me.polygons:
        n = (mw.to_3x3() @ poly.normal).normalized()
        c = fn(mw @ poly.center, n, poly.index, poly.material_index)
        for li in poly.loop_indices:
            col.data[li].color = (c[0], c[1], c[2], 1.0)

def stone(p, n, base, dark, light, moss=None, moss_amt=0.0, scale=1.6):
    """Weathered stone: base tone broken by soft noise, darker in creases (low), lighter on top edges, moss on up faces."""
    k = noise.noise(Vector((p.x / scale, p.y / scale, p.z / scale)))
    k2 = noise.noise(Vector((p.x * 1.7, p.y * 1.7, p.z * 1.7)))
    c = mix(base, dark, min(1.0, max(0.0, -k) * 1.3 + max(0.0, -k2) * 0.4))
    c = mix(c, light, min(1.0, max(0.0, k) * 0.9))
    if moss and moss_amt > 0 and n.z > 0.35:
        m = noise.noise(Vector((p.x / 2.2, p.y / 2.2, p.z / 2.2 + 7.0)))
        if m + (n.z - 0.35) * 0.9 > 1.0 - moss_amt:
            c = mix(c, moss, 0.85)
    return c

# ---------------------------------------------------------------------------------------------------------------
# preview

def _material():
    mat = bpy.data.materials.get("VertexColour")
    if mat:
        return mat
    mat = bpy.data.materials.new("VertexColour")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    # vertex colours hold the game's sRGB values as-is; decode to linear so previews match what Roblox shows
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs["Gamma"].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gam.inputs["Color"])
    nt.links.new(gam.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    return mat

def _moon(sc, centre, radius):
    # moon key light, a warm lantern fill, a cool rim; deep blue-violet sky
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(55), 0, math.radians(35)))
    bpy.context.object.data.energy = 3.4
    bpy.context.object.data.color = (0.80, 0.86, 1.0)
    bpy.ops.object.light_add(type="AREA", location=(centre.x - radius * 1.5, centre.y - radius * 1.5, centre.z + radius * 0.4))
    bpy.context.object.data.energy = 60 * radius
    bpy.context.object.data.color = (1.0, 0.82, 0.6)
    bpy.context.object.data.size = radius
    bpy.context.object.rotation_euler = (math.radians(70), 0, math.radians(-45))
    w = bpy.data.worlds.new("moon"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.16, 0.17, 0.33, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.55


def render(obs, outdir, name, views=((35, 25), (145, 20), (250, 35)), size=(720, 540), ground=True, dist=None, mood="moon", floor=None):
    """Moonlit preview from several bearings (degrees round, degrees up). Writes <name>_<i>.png in outdir."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = "Standard"
    mat = _material()
    lo = Vector((1e9, 1e9, 1e9)); hi = Vector((-1e9, -1e9, -1e9))
    for ob in obs:
        if not ob.data.materials:
            ob.data.materials.append(mat)
        for c in ob.bound_box:
            w = ob.matrix_world @ Vector(c)
            lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    centre = (lo + hi) / 2
    radius = (hi - lo).length / 2
    if ground:
        bpy.ops.mesh.primitive_plane_add(size=radius * 8, location=(centre.x, centre.y, lo.z if floor is None else floor))
        g = bpy.context.object
        gm = bpy.data.materials.new("ground"); gm.use_nodes = True
        gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.20, 0.32, 0.22, 1)
        g.data.materials.append(gm)
    if mood == "day":
        # soft painted daylight (the user's reference look): warm low sun, pale lavender-blue sky fill, grass bounce
        bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(-30)))
        bpy.context.object.data.energy = 4.2
        bpy.context.object.data.color = (1.0, 0.93, 0.82)
        bpy.context.object.data.angle = math.radians(8)
        w = bpy.data.worlds.new("day"); sc.world = w; w.use_nodes = True
        w.node_tree.nodes["Background"].inputs[0].default_value = (0.62, 0.68, 0.86, 1)
        w.node_tree.nodes["Background"].inputs[1].default_value = 0.55
        if ground:
            g.data.materials[0].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.22, 0.42, 0.16, 1)
    else:
        _moon(sc, centre, radius)
    cam_data = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam); sc.camera = cam
    cam_data.lens = 40
    d = dist or radius * 3.1
    paths = []
    for i, (az, el) in enumerate(views):
        a, e = math.radians(az), math.radians(el)
        cam.location = centre + Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e))) * d
        direction = centre - cam.location
        cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(outdir, "%s_%d.png" % (name, i))
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    return paths

# ---------------------------------------------------------------------------------------------------------------
# export

B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
OFF = 131072  # positions are stored as hundredths of a stud + OFF, 3 base-64 digits (+-1310 studs)


def b64(n, width):
    assert 0 <= n < 64 ** width, n
    s = ""
    for _ in range(width):
        s = B64[n % 64] + s
        n //= 64
    return s


def export_luau(ob, path, name, sharp=30, boxes=None, extra=None, normals=False, origin=None, quant=1):
    """Writes a Luau module: { name, size, v = "x,y,z,rrggbb;...", t = "a,b,c;..." } (Roblox axes, studs, centred
    on the bottom middle). Vertices are split per face corner where the surface turns sharper than `sharp` degrees
    or the colour changes, so hard stone edges stay hard after MeshForge's smooth normals.
    boxes: optional [(lo, hi)] axis-aligned collision boxes in Blender world units; written as
    `boxes = "cx,cy,cz,sx,sy,sz;..."` in the same Roblox frame as the mesh (the game's invisible colliders).
    normals=True: keep the mesh's own corner normals (custom normals, e.g. foliage normals transferred from a hull)
    and write them as `n` (6 base-64 digits per vertex: x, y, z of the unit normal, 2 digits each); the game then
    uses them instead of computing smooth normals, which gives stylised crowns their soft, rounded shading."""
    me = ob.data
    me.calc_loop_triangles()
    col = me.color_attributes["Col"]
    mw = ob.matrix_world
    lo = Vector((1e9, 1e9, 1e9)); hi = Vector((-1e9, -1e9, -1e9))
    for v in me.vertices:
        w = mw @ v.co
        lo = Vector(map(min, lo, w)); hi = Vector(map(max, hi, w))
    # origin: a shared pivot for models exported in parts (a tree's bark and crown), else the bottom middle
    base = Vector(origin) if origin is not None else Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, lo.z))
    cos_sharp = math.cos(math.radians(sharp))
    # one output vertex per (vertex, smoothing cluster, colour)
    out_v = []
    out_n = []
    keyed = {}
    clusters = {}  # vertex index -> list of (normal, id)
    rot = mw.to_3x3()
    cn = me.corner_normals if normals else None
    def vid(vi, fnormal, c, li=None):
        lst = clusters.setdefault(vi, [])
        if cn is not None:
            n = (rot @ cn[li].vector).normalized()
            for (nrm, cc, idx) in lst:
                if nrm.dot(n) >= 0.995 and cc == c:
                    return idx
            p = mw @ me.vertices[vi].co - base
            idx = len(out_v)
            out_v.append((p.x, p.z, -p.y, c))
            out_n.append((n.x, n.z, -n.y))
            lst.append((n, c, idx))
            return idx
        for (nrm, cc, idx) in lst:
            if nrm.dot(fnormal) >= cos_sharp and cc == c:
                return idx
        p = mw @ me.vertices[vi].co - base
        idx = len(out_v)
        out_v.append((p.x, p.z, -p.y, c))
        lst.append((fnormal, c, idx))
        return idx
    tris = []
    for lt in me.loop_triangles:
        fn = (mw.to_3x3() @ me.polygons[lt.polygon_index].normal).normalized()
        ids = []
        for li in lt.loops:
            c = col.data[li].color
            # quant > 1 snaps colours to steps (smooth gradients would otherwise give every vertex its own palette slot)
            qc = [min(255, int(round(x * 255 / quant)) * quant) for x in c[:3]]
            hexc = "%02x%02x%02x" % tuple(qc)
            ids.append(vid(me.loops[li].vertex_index, fn, hexc, li))
        # (x, y, z) -> (x, z, -y) is a rotation (Blender Z-up to Roblox Y-up), not a mirror: winding is kept
        tris.append((ids[0] + 1, ids[1] + 1, ids[2] + 1))
    size = hi - lo
    # compact: positions in hundredths of a stud (integers), colours as 1-based indices into a palette
    pal, pal_i = [], {}
    rows = []
    for (x, y, z, c) in out_v:
        if c not in pal_i:
            pal.append(c); pal_i[c] = len(pal)
        rows.append(b64(round(x * 100) + OFF, 3) + b64(round(y * 100) + OFF, 3) + b64(round(z * 100) + OFF, 3)
                    + b64(pal_i[c], 2))
    with open(path, "w", encoding="utf-8") as f:
        f.write("-- generated by tools/blender (%s); do not edit by hand\n" % name)
        f.write("return {\n\tname = %r,\n" % name)
        f.write("\tsize = Vector3.new(%.2f, %.2f, %.2f),\n" % (size.x, size.z, size.y))
        if origin is not None:   # where the mesh's bounding box sits relative to the pivot (Roblox axes)
            mn = lo - base
            f.write("\tlo = Vector3.new(%.2f, %.2f, %.2f),\n" % (mn.x, mn.z, -(mn.y + size.y)))
        f.write('\tenc = "b64",\n')
        f.write('\tpal = "' + ";".join(pal) + '",\n')
        f.write('\tv = "' + "".join(rows) + '",\n')
        f.write('\tt = "' + "".join(b64(t[0], 3) + b64(t[1], 3) + b64(t[2], 3) for t in tris) + '",\n')
        if out_n:
            q = lambda c: b64(max(0, min(4095, round((c + 1) / 2 * 4095))), 2)
            f.write('\tn = "' + "".join(q(x) + q(y) + q(z) for (x, y, z) in out_n) + '",\n')
        if boxes:
            brows = []
            for (bl, bh) in boxes:
                c = (Vector(bl) + Vector(bh)) / 2 - base
                s = Vector(bh) - Vector(bl)
                brows.append("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f" % (c.x, c.z, -c.y, s.x, s.z, s.y))
            f.write('\tboxes = "' + ";".join(brows) + '",\n')
        for k, v in (extra or {}).items():
            f.write("\t%s = %s,\n" % (k, v))
        f.write("}\n")
    assert len(pal) < 4096, "palette overflow: %d colours (raise quant)" % len(pal)
    if os.path.getsize(path) > 195000:
        print("WARNING: %s is %d bytes; Studio caps a script at 200000" % (path, os.path.getsize(path)))
    return len(out_v), len(tris)
