"""anime: the Moonwell Sanctum's v2 look (DUNGEON.md, "Redesign v2"): cel-banded moon-white stone, thin gold trim,
glow geometry kept apart (drawn in Neon in the game so Roblox's bloom gives the anime halo), whole-room set pieces
exported in chunks, and cinematic previews with bloom.

Room frame: x across, `along` the sanctum (Roblox +Z = Blender -Y), up. A(x, along, up) gives the Blender point, so a
room is built in its own frame with the origin at its south edge, centred, on the floor (SanctumLayout's L.at(0,0,z0)).
"""
import math, os, random
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N

WHITE = N.rgb(226, 228, 240)
PALE = N.rgb(206, 208, 228)
LAV = N.rgb(160, 164, 204)
SHADE = N.rgb(118, 122, 170)
INDIGO = N.rgb(54, 56, 98)
VOID = N.rgb(24, 26, 52)
GOLD = N.rgb(232, 196, 120)
GOLD_D = N.rgb(170, 128, 76)
CYAN = N.rgb(120, 230, 255)
MOONG = N.rgb(206, 226, 255)
WARMG = N.rgb(255, 206, 130)

rng = random.Random(11)


def A(x, along, up):
    return Vector((x, -along, up))


# ---------------------------------------------------------------------------------------------------------------
# colour: cel bands, not grit

def cel(base, shade=None, light=None, bands=3, scale=7.0, top=True):
    """A flat-shaded painter: colour steps in a few hard bands by a slow noise (big painted patches), a pale band on
    faces looking up (the anime top light), a cooler step on faces looking down."""
    shade = shade or N.mix(base, SHADE, 0.55)
    light = light or N.mix(base, (1, 1, 1), 0.35)
    def f(p, n, fi, mi):
        k = noise.noise(Vector((p.x / scale, p.y / scale, p.z / scale)))
        step = math.floor((k + 1) / 2 * bands) / max(1, bands - 1)
        c = N.mix(shade, base, 0.72 + 0.28 * step)
        if top and n.z > 0.6:
            c = N.mix(c, light, 0.55)
        elif n.z < -0.5:
            c = N.mix(c, shade, 0.6)
        return c
    return f


def flat(colour):
    return lambda p, n, fi, mi: colour


# ---------------------------------------------------------------------------------------------------------------
# building blocks (each returns an object, already painted)

def obj(bm, name, painter, bev=0.0, seg=1, angle=35):
    ob = N.obj_from_bmesh(bm, name)
    if bev > 0:
        N.bevel(ob, bev, seg, angle)
        N.apply_mods(ob)
    if painter:
        N.paint(ob, painter)
    return ob


def quad(bm, a, b, c, d):
    return bm.faces.new([bm.verts.new(a), bm.verts.new(b), bm.verts.new(c), bm.verts.new(d)])


def prism(bm, ring_lo, ring_hi, cap=True):
    """Side faces between two equal-length loops (counter-clockwise seen from above), plus caps."""
    lo = [bm.verts.new(p) for p in ring_lo]
    hi = [bm.verts.new(p) for p in ring_hi]
    n = len(lo)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((lo[i], lo[j], hi[j], hi[i]))
    if cap:
        bm.faces.new(list(reversed(lo)))
        bm.faces.new(hi)


def sector(cx, cy, r0, r1, a0, a1, z0, z1, painter, bev=0.06, steps=None, name="sector"):
    """An annular sector block (a curved floor tile, wall course, ring segment). Angles in radians, Blender XY."""
    steps = steps or max(2, int(abs(a1 - a0) * r1 / 2.2))
    bm = bmesh.new()
    outer = [(cx + math.cos(a0 + (a1 - a0) * i / steps) * r1, cy + math.sin(a0 + (a1 - a0) * i / steps) * r1) for i in range(steps + 1)]
    inner = [(cx + math.cos(a0 + (a1 - a0) * i / steps) * r0, cy + math.sin(a0 + (a1 - a0) * i / steps) * r0) for i in range(steps + 1)]
    loop = outer + list(reversed(inner))
    prism(bm, [(x, y, z0) for x, y in loop], [(x, y, z1) for x, y in loop])
    return obj(bm, name, painter, bev)


def boxo(lo, hi, painter, bev=0.08, name="box", seg=1):
    bm = bmesh.new()
    v = [bm.verts.new((x, y, z)) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([v[i] for i in f])
    return obj(bm, name, painter, bev, seg)


def place(ob, at, yaw=0.0):
    """Move an object built round the origin to `at`, turned by yaw (radians, about Z)."""
    ob.matrix_world = Matrix.Translation(at) @ Matrix.Rotation(yaw, 4, "Z")
    return ob


def lathe(profile, segs, painter, at=Vector((0, 0, 0)), name="lathe", bev=0.0, closed=None):
    """Spin a (radius, height) profile about Z. A profile that never reaches the axis and turns back on itself (a
    ring's cross-section) is closed into a torus-like loop; one that reaches the axis is capped there."""
    bm = bmesh.new()
    rings = []
    for (r, h) in profile:
        rings.append([bm.verts.new((at.x + math.cos(2 * math.pi * i / segs) * r, at.y + math.sin(2 * math.pi * i / segs) * r, at.z + h)) for i in range(segs)])
    if closed is None:
        closed = min(profile[0][0], profile[-1][0]) > 0.2
    last = len(rings) if closed else len(rings) - 1
    for j in range(last):
        r0, r1 = rings[j], rings[(j + 1) % len(rings)]
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((r0[i], r0[k], r1[k], r1[i]))
    if not closed:
        if profile[0][0] > 0.05:
            bm.faces.new(list(reversed(rings[0])))
        if profile[-1][0] > 0.05:
            bm.faces.new(rings[-1])
    return obj(bm, name, painter, bev)


def sweep(points, shape, painter, name="sweep", closed=False, up=Vector((0, 0, 1))):
    """Sweep a 2D cross-section (list of (side, up) offsets, counter-clockwise) along a 3D path."""
    bm = bmesh.new()
    rings = []
    n = len(points)
    for i, p in enumerate(points):
        a = points[(i - 1) % n] if closed or i > 0 else p
        b = points[(i + 1) % n] if closed or i < n - 1 else p
        t = (b - a).normalized()
        side = t.cross(up)
        if side.length < 1e-4:
            side = t.cross(Vector((1, 0, 0)))
        side.normalize()
        u = side.cross(t).normalized()
        rings.append([bm.verts.new(p + side * s + u * h) for (s, h) in shape])
    m = len(shape)
    for j in range(n if closed else n - 1):
        r0, r1 = rings[j], rings[(j + 1) % n]
        for k in range(m):
            q = (k + 1) % m
            bm.faces.new((r0[k], r0[q], r1[q], r1[k]))
    if not closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    return obj(bm, name, painter)


def pointed_arch(span, spring, rise, segs=10):
    """A pointed ('moon') arch: two circular arcs from the springing points meeting at the apex, (x, z) pairs from
    the left springing point over the top to the right one. rise > span/2 gives a lancet, rise = span/2 a round arch."""
    half = span / 2.0
    xc = (rise * rise - half * half) / (2 * half)  # left arc's centre, on the springing line
    r = xc + half
    a_top = math.atan2(rise, -xc)
    left = []
    for i in range(segs + 1):
        a = math.pi + (a_top - math.pi) * i / segs
        left.append((xc + r * math.cos(a), spring + r * math.sin(a)))
    right = [(-x, z) for (x, z) in reversed(left[:-1])]
    return left + right


# ---------------------------------------------------------------------------------------------------------------
# glow geometry: flat strips and discs a hair above the stone

def disk_boxes(cx, cy, R, z0, z1, n=6, yaw=0.0):
    """Collision for a round shape: n parallel strips across the disc, each as wide as the disc at its outer edge,
    so every corner stays inside the circle (no invisible floor past the art; two squares turned 45 degrees make a
    star whose corners stand far outside it). Returns [(centre, size, yaw)] in Blender coordinates."""
    out = []
    Rs = R * math.cos(math.pi / (2 * n))  # the strips span a little less than the disc, so the outer ones keep width
    h = 2 * Rs / n
    for i in range(n):
        y0, y1 = -Rs + h * i, -Rs + h * (i + 1)
        ym = (y0 + y1) / 2
        edge = 0.0 if y0 < 0 < y1 else max(abs(y0), abs(y1))
        w = math.sqrt(max(0.0, R * R - edge * edge))
        c = Vector((cx - math.sin(yaw) * ym, cy + math.cos(yaw) * ym, (z0 + z1) / 2))
        out.append((c, Vector((2 * w, h, z1 - z0)), yaw))
    return out


def strip_arc(cx, cy, r, w, a0, a1, z, steps=None):
    steps = steps or max(4, int(abs(a1 - a0) * r / 1.2))
    bm = bmesh.new()
    prev = None
    for i in range(steps + 1):
        a = a0 + (a1 - a0) * i / steps
        o = bm.verts.new((cx + math.cos(a) * (r + w / 2), cy + math.sin(a) * (r + w / 2), z))
        n = bm.verts.new((cx + math.cos(a) * (r - w / 2), cy + math.sin(a) * (r - w / 2), z))
        if prev:
            bm.faces.new((prev[1], n, o, prev[0]))
        prev = (o, n)
    return bm


def glow_obj(bm, name="glow"):
    return obj(bm, name, flat((1, 1, 1)))


# ---------------------------------------------------------------------------------------------------------------
# export: one manifest (boxes, glow lists, anchors) + stone chunks under the script cap

def _tris_of(obs):
    out = []  # (p1,p2,p3, c1,c2,c3, normal)
    for ob in obs:
        me = ob.data
        me.calc_loop_triangles()
        col = me.color_attributes.get("Col")
        mw = ob.matrix_world
        m3 = mw.to_3x3()
        for lt in me.loop_triangles:
            ps = [mw @ me.vertices[me.loops[li].vertex_index].co for li in lt.loops]
            cs = [tuple(col.data[li].color)[:3] if col else (1, 1, 1) for li in lt.loops]
            nrm = (m3 @ me.polygons[lt.polygon_index].normal).normalized()
            out.append((ps, cs, nrm))
    return out


def _write_chunk(path, name, tris, sharp=30):
    cos_sharp = math.cos(math.radians(sharp))
    pal, pal_i, rows, tri_rows = [], {}, [], []
    verts = {}  # (rounded pos, colour) -> list of (normal, idx)
    count = 0
    for (ps, cs, nrm) in tris:
        ids = []
        for p, c in zip(ps, cs):
            hexc = "%02x%02x%02x" % tuple(int(max(0, min(1, x)) * 255 + 0.5) for x in c)
            key = (round(p.x * 100), round(p.y * 100), round(p.z * 100), hexc)
            hit = None
            for (n0, idx) in verts.get(key, ()):
                if n0.dot(nrm) >= cos_sharp:
                    hit = idx
                    break
            if hit is None:
                if hexc not in pal_i:
                    pal.append(hexc); pal_i[hexc] = len(pal)
                count += 1
                hit = count
                verts.setdefault(key, []).append((nrm, hit))
                # Blender (x, y, z) -> Roblox (x, z, -y)
                rows.append(N.b64(key[0] + N.OFF, 3) + N.b64(key[2] + N.OFF, 3) + N.b64(-key[1] + N.OFF, 3) + N.b64(pal_i[hexc], 2))
            ids.append(hit)
        tri_rows.append(N.b64(ids[0], 3) + N.b64(ids[1], 3) + N.b64(ids[2], 3))
    with open(path, "w", encoding="utf-8") as f:
        f.write("-- generated by tools/blender (%s); do not edit by hand\n" % name)
        f.write("return {\n\tname = %r,\n\tenc = \"b64\",\n\tframe = \"room\",\n" % name)
        f.write('\tpal = "' + ";".join(pal) + '",\n')
        f.write('\tv = "' + "".join(rows) + '",\n')
        f.write('\tt = "' + "".join(tri_rows) + '",\n}\n')
    return count, len(tris), os.path.getsize(path)


SOFT_TRI = 1.2  # sq studs: a glow triangle bigger than this belongs to a sheet, drawn soft


def export_set(outdir, name, stone, glows, boxes, anchors=None, cap=180000):
    """stone: [objects]; glows: {"Cyan": [objects], "Gold": [...]} (drawn Neon in that colour); boxes: [(centre
    Vector, size Vector, yaw radians)] in Blender room coordinates; anchors: {name: Vector}. Writes
    <name>.luau (the manifest) and <name>_<part>.luau chunks, all in the room frame (Roblox axes)."""
    os.makedirs(outdir, exist_ok=True)
    chunks = []

    def emit(prefix, tris):
        # split by count so each module stays under the cap (about 20 bytes a triangle on average)
        per = max(500, int(cap / 24))
        k = 0
        names = []
        i = 0
        while i < len(tris):
            k += 1
            nm = "%s_%s%d" % (name, prefix, k)
            count = per
            # a chunk of many small separate pieces carries more vertices per triangle: shrink it until it fits
            while True:
                v, t, size = _write_chunk(os.path.join(outdir, nm + ".luau"), nm, tris[i:i + count])
                if size <= 190000 or count <= 500:
                    break
                count = int(count * min(0.9, 185000 / size))
            i += count
            names.append(nm)
            print("chunk", nm, v, "verts", t, "tris", size, "bytes")
        return names

    # sort stone triangles spatially so a chunk is one area of the room (culls and streams better)
    st = _tris_of(stone)
    st.sort(key=lambda tr: (round((tr[0][0].y) / 24), math.atan2(tr[0][0].y, tr[0][0].x)))
    stone_names = emit("S", st)
    glow_names = {}
    # big glowing sheets (mist, water light, pools, panes) wash a room out as full Neon: their triangles go to a
    # "<colour>Soft" list the game draws faint; lines, stars and trims (thin or small triangles) keep the colour
    # (tools/moonveil2/glowstats.py and LightMeter measure it)
    def tri_area(tr):
        a, b, c = tr[0]
        return (b - a).cross(c - a).length / 2
    for colour, obs in glows.items():
        sharp, soft = [], []
        for tr in _tris_of(obs):
            (soft if tri_area(tr) > SOFT_TRI else sharp).append(tr)
        if sharp:
            glow_names[colour] = emit("G" + colour, sharp)
        if soft:
            glow_names[colour + "Soft"] = emit("G" + colour + "Soft", soft)
    with open(os.path.join(outdir, name + ".luau"), "w", encoding="utf-8") as f:
        f.write("-- generated by tools/blender (%s set manifest); do not edit by hand\n" % name)
        f.write("return {\n\tname = %r,\n" % name)
        f.write("\tstone = { " + ", ".join(repr(n) for n in stone_names) + " },\n")
        f.write("\tglow = {\n")
        for colour, names in glow_names.items():
            f.write("\t\t%s = { %s },\n" % (colour, ", ".join(repr(n) for n in names)))
        f.write("\t},\n")
        rows = []
        for (c, s, yaw) in boxes:
            # Roblox: centre (x, z, -y), size (sx, sz, sy), yaw: Blender turns about +Z, Roblox about +Y the other way
            rows.append("%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.1f" % (c.x, c.z, -c.y, s.x, s.z, s.y, math.degrees(yaw)))
        f.write('\tboxes = "' + ";".join(rows) + '",\n')
        f.write("\tanchors = {\n")
        for k, p in (anchors or {}).items():
            f.write("\t\t%s = Vector3.new(%.2f, %.2f, %.2f),\n" % (k, p.x, p.z, -p.y))
        f.write("\t},\n}\n")
    return stone_names, glow_names


# ---------------------------------------------------------------------------------------------------------------
# cinematic preview: dark void, emissive glow, bloom (compositor glare), eye-level cameras

def _vc_material(name, emission=None, strength=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Col"
    # the colour attribute holds the sRGB numbers the game shows (written through .color, read back the same way by
    # the exporter); Blender reads them as linear, so decode them here or every preview looks washed out
    gam = nt.nodes.new("ShaderNodeGamma")
    gam.inputs["Gamma"].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gam.inputs["Color"])
    nt.links.new(gam.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    if emission:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1)
        bsdf.inputs["Emission Strength"].default_value = strength
    return mat


def render_set(stone, glows, outdir, name, views, size=(960, 540), lights=(), sun=None, world=0.05, lens=24):
    """views: [(label, eye Vector, target Vector)]. glows: {colour name: (objects, (r,g,b))}. lights: [(pos, (r,g,b),
    watts, radius)]: the game's PointLights. sun: optional (rotation euler, energy) for moonlight through an oculus."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = size
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    m = _vc_material("stone")
    for ob in stone:
        ob.data.materials.clear(); ob.data.materials.append(m)
        # shade like the game: the exporter shares (smooths) vertex normals across edges under 30 degrees
        try:
            ob.data.shade_smooth()
            ob.data.set_sharp_from_angle(angle=math.radians(30))
        except Exception as e:
            print("smooth failed", ob.name, e)
    for cname, (obs, colour) in glows.items():
        gm = _vc_material("glow_" + cname, colour, 9.0)
        for ob in obs:
            ob.data.materials.clear(); ob.data.materials.append(gm)
    w = bpy.data.worlds.new("void"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.14, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = world
    sc.eevee.use_shadows = True if hasattr(sc.eevee, "use_shadows") else None
    for (pos, col, watts, rad) in lights:
        bpy.ops.object.light_add(type="POINT", location=pos)
        L = bpy.context.object.data
        L.color = col; L.energy = watts; L.shadow_soft_size = rad
    if sun:
        bpy.ops.object.light_add(type="SUN", rotation=sun[0])
        bpy.context.object.data.energy = sun[1]
        bpy.context.object.data.color = (0.78, 0.86, 1.0)
        bpy.context.object.data.angle = math.radians(2)
    # bloom: a compositor glare over the render (Blender 5 keeps the compositor in a node group)
    try:
        tree = bpy.data.node_groups.new("bloom", "CompositorNodeTree")
        gin = tree.nodes.new("NodeGroupInput")
        gout = tree.nodes.new("NodeGroupOutput")
        tree.interface.new_socket("Image", in_out="INPUT", socket_type="NodeSocketColor")
        tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        rl = tree.nodes.new("CompositorNodeRLayers")
        g = tree.nodes.new("CompositorNodeGlare")
        for key, val in (("Type", "Bloom"), ("Quality", "High")):
            try:
                g.inputs[key].default_value = val
            except Exception:
                pass
        for key, val in (("Threshold", 0.8), ("Size", 0.55), ("Strength", 0.9)):
            try:
                g.inputs[key].default_value = val
            except Exception:
                pass
        tree.links.new(rl.outputs["Image"], g.inputs["Image"])
        tree.links.new(g.outputs["Image"], gout.inputs[0])
        sc.compositing_node_group = tree
    except Exception as e:
        print("bloom unavailable:", e)
    cam_data = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cam_data)
    sc.collection.objects.link(cam); sc.camera = cam
    cam_data.lens = lens
    cam_data.clip_end = 2000
    paths = []
    for (label, eye, target) in views:
        cam.location = eye
        cam.rotation_euler = (target - eye).to_track_quat("-Z", "Y").to_euler()
        sc.render.filepath = os.path.join(outdir, "%s_%s.png" % (name, label))
        bpy.ops.render.render(write_still=True)
        paths.append(sc.render.filepath)
    return paths
