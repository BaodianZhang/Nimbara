"""slash3d_preview: renders Slash3D (src/client/Slash3D.luau) from a swing recorded in a Studio playtest.

Studio's 3D viewport captures blank on this machine, so this rebuilds the game's geometry exactly: the same
history (with the blade's arc filled in between frames), the same three bands (Codex's SpiritCuts fractions,
lives and palettes), the same lens cross-section, and renders it with stand-ins for the game's materials:
band 1 lit plastic, band 2 ForceField (glow at grazing angles), band 3 Neon. The character is a box proxy from
the recorded part positions.

blender -b -P slash3d_preview.py -- <outdir> [swing.csv] [weapon] [mode]
  mode: each (one image per swing, just after the blade stops) | mid (mid-swing) | all (default: both)
"""
import math, os, sys
import bpy, bmesh
from mathutils import Vector, Matrix, Quaternion

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = os.path.abspath(argv[0] if argv else "out/slash3d")
CSV = argv[1] if len(argv) > 1 else os.path.join(os.path.dirname(__file__), "data", "swing_stoneblade.csv")
WEAPON = argv[2] if len(argv) > 2 else "StoneBlade"
MODE = argv[3] if len(argv) > 3 else "all"
os.makedirs(OUT, exist_ok=True)


def C(r, g, b):
    return (r / 255, g / 255, b / 255)


PALETTES = {
    "StoneBlade": [C(19, 40, 65), C(94, 206, 217), C(245, 255, 250), C(255, 205, 125)],
    "GlimmerBlade": [C(19, 34, 78), C(43, 238, 210), C(219, 255, 255), C(147, 177, 255)],
    "ThornCleaver": [C(21, 46, 37), C(142, 215, 76), C(255, 246, 169), C(255, 97, 98)],
    "StormBlade": [C(39, 32, 104), C(105, 149, 255), C(235, 252, 255), C(245, 196, 91)],
    "Voidrend": [C(10, 6, 27), C(122, 84, 241), C(245, 207, 255), C(250, 74, 156)],
}
LIFE = {"ThornCleaver": 1.25, "StormBlade": 0.76}
BANDS = [
    dict(lo=0.13, hi=0.98, life=0.17, alpha=0.88, thick=0.07, kind="plastic"),
    dict(lo=0.47, hi=1.015, life=0.13, alpha=0.62, thick=0.1, kind="forcefield"),
    dict(lo=0.94, hi=1.02, life=0.1, alpha=0.2, thick=0.5, kind="neon"),
]
COLS, V = 30, 6
RING = 2 * (V - 1)
STEP = math.radians(8)
pal = PALETTES.get(WEAPON, PALETTES["StoneBlade"])
lifeK = LIFE.get(WEAPON, 1.0)


def rb(x, y, z):
    """Roblox (x right, y up, z back) -> Blender (x right, y forward, z up)"""
    return Vector((x, -z, y))


def lerp(a, b, t):
    return a + (b - a) * t


def mixc(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


# ---------------------------------------------------------------------------------------------------------------
frames = []
for line in open(CSV):
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    v = [float(x) for x in line.split(",")]
    frames.append(dict(t=v[0], b=rb(v[1], v[2], v[3]), p=rb(v[4], v[5], v[6]), on=v[7] > 0.5))

# split into cuts like the game: a cut starts when the trail turns on (with the frame before it) and ends when it
# turns off
cuts = []
cur = None
for i, f in enumerate(frames):
    if f["on"] and cur is None:
        cur = dict(samples=[frames[i - 1]] if i > 0 else [], ended=None)
        cuts.append(cur)
    if cur is not None:
        if f["on"]:
            cur["samples"].append(f)
        else:
            cur["ended"] = f["t"]
            cur = None


def history(samples):
    """the game's sample(): fill the arc between frames in steps of at most STEP"""
    hist = []
    for s in samples:
        b, p, t = s["b"], s["p"], s["t"]
        if hist:
            last = hist[-1]
            d0, d1 = last["p"] - last["b"], p - b
            l0, l1 = d0.length, d1.length
            if l0 > 1e-3 and l1 > 1e-3:
                u0, u1 = d0 / l0, d1 / l1
                ang = math.acos(max(-1, min(1, u0.dot(u1))))
                steps = min(12, int(ang / STEP))
                if steps >= 1:
                    axis = u0.cross(u1)
                    if axis.length < 1e-4:
                        axis = u0.cross(Vector((0, 0, 1)))
                    axis.normalize()
                    for k in range(1, steps + 1):
                        f = k / (steps + 1)
                        d = Quaternion(axis, ang * f) @ u0
                        bb = lerp(last["b"], b, f)
                        hist.append(dict(t=last["t"] + (t - last["t"]) * f, b=bb, p=bb + d * (l0 + (l1 - l0) * f)))
        hist.append(dict(t=t, b=b, p=p))
    return hist


def catmull(p0, p1, p2, p3, t):
    t2, t3 = t * t, t * t * t
    return 0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (3 * p1 - p0 - 3 * p2 + p3) * t3)


def band_color(i, v):
    if i == 0:
        a, b, c = pal[1], mixc(pal[1], pal[0], 0.45), pal[0]
    elif i == 1:
        a, b, c = mixc(pal[2], pal[1], 0.5), pal[1], pal[0]
    elif i == 2:
        a, b, c = pal[2], pal[1], mixc(pal[1], pal[0], 0.4)
    else:
        a, b, c = mixc(pal[1], pal[3], 0.55), pal[1], pal[0]
    x = 1 - v
    if x < 0.63:
        return mixc(a, b, x / 0.63)
    return mixc(b, c, (x - 0.63) / 0.37)


def v_at(k):
    if k <= V - 1:
        return k / (V - 1), 1
    return (RING - k) / (V - 1), -1


def layout(hist, band, bi, now, ended, life):
    """the game's layout(): returns grid [c][k] -> (point, colour, alpha)"""
    n = len(hist)
    head_t = ended if ended is not None and now >= ended else now
    drain = now - ended if ended is not None and now >= ended else 0
    grid = []
    prevN = None
    seg = 0
    for c in range(COLS):
        u = c / (COLS - 1)
        age = life * (1 - u)
        tw = head_t - age
        visible = age >= drain and tw >= hist[0]["t"] - 1e-3
        while seg < n - 2 and hist[seg + 1]["t"] < tw:
            seg += 1
        s0, s1 = hist[seg], hist[min(n - 1, seg + 1)]
        span = s1["t"] - s0["t"]
        a = max(0, min(1, (tw - s0["t"]) / span)) if span > 1e-5 else 1
        sm, s2 = hist[max(0, seg - 1)], hist[min(n - 1, seg + 2)]
        b = catmull(sm["b"], s0["b"], s1["b"], s2["b"], a)
        p = catmull(sm["p"], s0["p"], s1["p"], s2["p"], a)
        along = p - b
        inner = b + along * band["lo"]
        outer = b + along * band["hi"]
        q0, q1 = hist[max(0, seg - 1)], hist[min(n - 1, seg + 2)]
        tan = lerp(q1["b"], q1["p"], band["hi"]) - lerp(q0["b"], q0["p"], band["hi"])
        tan = tan.normalized() if tan.length > 1e-4 else Vector((0, 0, 1))
        width = outer - inner
        wl = width.length
        nrm = tan.cross(width)
        nrm = nrm.normalized() if nrm.length > 1e-5 else (prevN or Vector((0, 1, 0)))
        if prevN is not None and nrm.dot(prevN) < 0:
            nrm = -nrm
        prevN = nrm
        wk = 1 - (1 - u) / 0.45 * 0.19 if u > 0.55 else 0.81 * (u / 0.55)
        swell = math.sin(math.pi * 0.5 * max(0, min(1, u / 0.8))) ** 1.6
        if u > 0.94:
            swell *= 1 - (u - 0.94) / 0.06 * 0.45
        thick = band["thick"] * wl * swell
        if u > 0.66:
            tr = band["alpha"] + 0.13 * (1 - u) / 0.34
        else:
            tr = band["alpha"] + 0.13 + (1 - band["alpha"] - 0.13) * (1 - u / 0.66)
        alpha = max(0, min(1, 1 - tr)) if visible else 0
        col = []
        for k in range(RING):
            v, side = v_at(k)
            prof = math.sin(math.pi * v) ** 0.75 * (0.7 + 0.3 * v)
            back = -tan * wl * 0.12 * (1 - v) ** 2 * wk
            pt = lerp(inner, outer, v) + nrm * side * thick * prof + back
            col.append((pt, band_color(bi, v), alpha * (0.25 + 0.75 * v ** 0.6), visible))
        grid.append(col)
    return grid


def mesh_from(grid, name):
    bm = bmesh.new()
    vs = [[bm.verts.new(grid[c][k][0]) for k in range(RING)] for c in range(COLS)]
    lay = bm.loops.layers.color.new("Col")
    for c in range(COLS - 1):
        if not (grid[c][0][3] or grid[c + 1][0][3]):
            continue
        for k in range(RING):
            k2 = (k + 1) % RING
            quad = [(c, k), (c + 1, k), (c + 1, k2), (c, k2)]
            try:
                f = bm.faces.new([vs[a][b] for a, b in quad])
            except ValueError:
                continue
            for loop, (a, b) in zip(f.loops, quad):
                col, al = grid[a][b][1], grid[a][b][2]
                loop[lay] = (*col, al)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.shade_smooth()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ---------------------------------------------------------------------------------------------------------------
def mat_plastic():
    m = bpy.data.materials.new("band_plastic")
    m.use_nodes = True
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(vc.outputs["Alpha"], b.inputs["Alpha"])
    b.inputs["Roughness"].default_value = 0.32
    # Roblox's ambient lifts lit plastic a little at night
    nt.links.new(vc.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.35
    return m


def mat_forcefield(colour):
    m = bpy.data.materials.new("band_forcefield")
    m.use_nodes = True
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    lw = nt.nodes.new("ShaderNodeLayerWeight"); lw.inputs["Blend"].default_value = 0.35
    pw = nt.nodes.new("ShaderNodeMath"); pw.operation = "POWER"; pw.inputs[1].default_value = 1.6
    nt.links.new(lw.outputs["Facing"], pw.inputs[0])
    vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"
    mul = nt.nodes.new("ShaderNodeMath"); mul.operation = "MULTIPLY"
    nt.links.new(pw.outputs[0], mul.inputs[0]); nt.links.new(vc.outputs["Alpha"], mul.inputs[1])
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Color"].default_value = (*colour, 1); em.inputs["Strength"].default_value = 6
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(mul.outputs[0], mix.inputs[0]); nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


def mat_neon():
    m = bpy.data.materials.new("band_neon")
    m.use_nodes = True
    try:
        m.surface_render_method = "BLENDED"
    except Exception:
        m.blend_method = "BLEND"
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    vc = nt.nodes.new("ShaderNodeVertexColor"); vc.layer_name = "Col"
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 9
    nt.links.new(vc.outputs["Color"], em.inputs["Color"])
    tr = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(vc.outputs["Alpha"], mix.inputs[0]); nt.links.new(tr.outputs[0], mix.inputs[1]); nt.links.new(em.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    return m


PARTS = [  # recorded at the end of the combo, root space at the first swing: name, centre, size
    ("Head", (0.04, 0.61, -2.60), (0.70, 0.71, 0.70)), ("UpperTorso", (0.02, -0.20, -2.57), (1.18, 0.94, 0.59)),
    ("LowerTorso", (0.0, -0.79, -2.56), (1.18, 0.24, 0.59)), ("LeftUpperArm", (-0.87, -0.05, -2.47), (0.59, 0.69, 0.59)),
    ("LeftLowerArm", (-0.91, -0.38, -2.51), (0.59, 0.62, 0.59)), ("RightUpperArm", (0.96, 0.0, -2.57), (0.59, 0.69, 0.59)),
    ("RightLowerArm", (1.07, -0.32, -2.49), (0.59, 0.62, 0.59)), ("LeftUpperLeg", (-0.33, -1.15, -2.58), (0.59, 0.72, 0.59)),
    ("LeftLowerLeg", (-0.38, -1.60, -2.58), (0.59, 0.70, 0.59)), ("RightUpperLeg", (0.30, -1.15, -2.62), (0.59, 0.72, 0.59)),
    ("RightLowerLeg", (0.29, -1.60, -2.62), (0.59, 0.70, 0.59)),
]


def scene_setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 960, 600
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    w = bpy.data.worlds.new("night"); sc.world = w; w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.03, 0.04, 0.09, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    # moonlit grass floor and the character proxy
    bpy.ops.mesh.primitive_plane_add(size=60, location=rb(0, -2.05, -2))
    fl = bpy.context.object
    fm = bpy.data.materials.new("grass"); fm.use_nodes = True
    fm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.05, 0.11, 0.08, 1)
    fl.data.materials.append(fm)
    body = bpy.data.materials.new("body"); body.use_nodes = True
    body.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.42, 0.4, 0.46, 1)
    for name, c, s in PARTS:
        bpy.ops.mesh.primitive_cube_add(size=1, location=rb(*c))
        ob = bpy.context.object
        ob.scale = (s[0], s[2], s[1])
        ob.data.materials.append(body)
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(50), 0, math.radians(30)))
    bpy.context.object.data.energy = 0.6
    bpy.context.object.data.color = (0.7, 0.8, 1.0)
    try:
        tree = bpy.data.node_groups.new("bloom", "CompositorNodeTree")
        gout = tree.nodes.new("NodeGroupOutput")
        tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        rl = tree.nodes.new("CompositorNodeRLayers")
        g = tree.nodes.new("CompositorNodeGlare")
        for key, val in (("Type", "Bloom"), ("Quality", "High")):
            try:
                g.inputs[key].default_value = val
            except Exception:
                pass
        for key, val in (("Threshold", 0.9), ("Size", 0.5), ("Strength", 0.8)):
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
    cam_data.lens = 32
    return sc, cam


sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "vfx"))
import anime_slash_frames as ASF  # noqa: E402
import numpy as np  # noqa: E402


def anime_ring(cut, now, ci):
    """AnimeSlash land(): the brush ring fitted to the whole cut, laid when the trail ends"""
    smp = cut["samples"]
    if cut["ended"] is None or len(smp) < 3:
        return
    ts = cut["ended"]
    center = sum((x["b"] for x in smp), Vector((0, 0, 0))) / len(smp)
    nsum = Vector((0, 0, 0))
    for k in range(1, len(smp)):
        nsum += (smp[k - 1]["p"] - center).cross(smp[k]["p"] - center)
    n = nsum.normalized()
    last = smp[-1]["p"] - center
    l = (last - n * last.dot(n)).normalized()
    phi = ASF.ARC * 0.9
    start = l * math.cos(phi) - n.cross(l) * math.sin(phi)
    reach = min(max((x["p"] - center).length for x in smp), 9)
    big = ci == 3
    life = 0.42 * (1.25 if big else 1)
    t = (now - ts) / life
    print("ring cut", ci, "t", round(t, 3))
    if t <= 0 or t >= 1:
        return
    # AnimeSlash.spawn: tip an edge-on plane toward the camera
    view = (EYE[0] - center).normalized()
    facing = abs(n.dot(view))
    if facing < 0.45:
        toward = view if n.dot(view) >= 0 else -view
        blend = (0.45 - facing) / 0.45 * 0.62
        n2 = (n + (toward - n * toward.dot(n)) * blend * 1.4).normalized()
        start = start - n2 * start.dot(n2)
        n = n2
    a = (start - n * start.dot(n)).normalized()
    d = n.cross(a)
    radius = max(reach * 1.02, 2.2) * (1.15 if big else 1)
    diam = radius * 2 / ASF.R1
    m, e, w, shade = ASF.frame(t)
    import colorsys
    body = mixc(pal[1], pal[2], 0.12); edgec = mixc(pal[2], (1, 1, 1), 0.55)
    hh, ss, vv = colorsys.rgb_to_hsv(*pal[1])
    deep = colorsys.hsv_to_rgb((hh + 0.045) % 1, min(1, ss * 1.1 + 0.1), vv * 0.62)
    windc = mixc(deep, pal[0], 0.25)
    N = ASF.N
    rgb = np.zeros((N, N, 3)); alpha = np.zeros((N, N))
    for layer, c, k in ((w, windc, 0.8), (m, body, 1.0), (e, edgec, 1.0)):
        a_ = np.clip(layer * k, 0, 1)
        col = np.array(c)[None, None, :] * (shade[..., None] if layer is m else 1)
        rgb = rgb * (1 - a_[..., None]) + col * a_[..., None]
        alpha = alpha + a_ * (1 - alpha)
    img = bpy.data.images.new("ring%d" % ci, N, N, alpha=True)
    px = np.concatenate([rgb, alpha[..., None]], axis=2)[::-1].astype(np.float32)  # blender rows go bottom-up
    img.pixels = px.ravel()
    mat = bpy.data.materials.new("ringmat%d" % ci); mat.use_nodes = True
    nt = mat.node_tree; nt.nodes.clear()
    o = nt.nodes.new("ShaderNodeOutputMaterial"); tx = nt.nodes.new("ShaderNodeTexImage"); tx.image = img
    em = nt.nodes.new("ShaderNodeEmission"); em.inputs["Strength"].default_value = 5.0
    tr = nt.nodes.new("ShaderNodeBsdfTransparent"); mx = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(tx.outputs["Color"], em.inputs["Color"])
    nt.links.new(tx.outputs["Alpha"], mx.inputs[0])
    nt.links.new(tr.outputs[0], mx.inputs[1]); nt.links.new(em.outputs[0], mx.inputs[2])
    nt.links.new(mx.outputs[0], o.inputs["Surface"])
    try:
        mat.surface_render_method = "BLENDED"
    except Exception:
        pass
    # quad: image right = a, image down = d (uv (0,1) top-left)
    h = diam / 2
    c0 = center
    verts = [c0 - a * h - d * h, c0 + a * h - d * h, c0 + a * h + d * h, c0 - a * h + d * h]
    uvs = [(0, 1), (1, 1), (1, 0), (0, 0)]
    me = bpy.data.meshes.new("ring%d" % ci)
    me.from_pydata([tuple(v) for v in verts], [], [(0, 1, 2, 3)])
    uvl = me.uv_layers.new()
    for li, loop in enumerate(me.loops):
        uvl.data[li].uv = uvs[loop.vertex_index]
    ob = bpy.data.objects.new("ring%d" % ci, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.data.materials.append(mat)


EYE = [Vector((0, 0, 0))]


def render_at(cut_list, now_of, label, eye, target):
    EYE[0] = eye
    sc, cam = scene_setup()
    neon = mat_neon()
    mats = [mat_plastic(), mat_forcefield(mixc(pal[1], pal[2], 0.35)), neon, neon, neon]
    for ci, cut in cut_list:
        hist = history(cut["samples"])
        if len(hist) < 2:
            continue
        now = now_of(cut)
        for bi, band in enumerate(BANDS):
            if os.environ.get("RING_ONLY"):
                break
            life = band["life"] * lifeK
            grid = layout(hist, band, bi, now, cut["ended"], life)
            ob = mesh_from(grid, "cut%d_band%d" % (ci, bi))
            ob.data.materials.append(mats[bi])
        anime_ring(cut, now, ci)
        # the head light
        head = hist[-1]
        bpy.ops.object.light_add(type="POINT", location=head["p"])
        L = bpy.context.object.data
        L.color = pal[1]; L.energy = 60; L.shadow_soft_size = 0.3
    cam.location = eye
    cam.rotation_euler = (target - eye).to_track_quat("-Z", "Y").to_euler()
    sc.render.filepath = os.path.join(OUT, "%s_%s.png" % (WEAPON, label))
    bpy.ops.render.render(write_still=True)
    print("wrote", sc.render.filepath)


eye_back = rb(5.5, 3.2, 6.5)
eye_side = rb(-7.5, 2.0, -3.0)
target = rb(0.2, -0.2, -2.6)
if MODE in ("each", "all"):
    for ci, cut in enumerate(cuts):
        render_at([(ci, cut)], lambda c: c["ended"] + 0.02, "cut%d_end" % (ci + 1), eye_back, target)
if MODE in ("mid", "all"):
    for ci, cut in enumerate(cuts):
        mid = lambda c: (c["samples"][1]["t"] + c["ended"]) / 2
        render_at([(ci, cut)], mid, "cut%d_mid" % (ci + 1), eye_side, target)
if MODE == "swords":
    eye_game = rb(1.5, 8.5, 12.0)
    tg = rb(0, 0.3, -2.5)
    for ci in (1, 3):
        cut = cuts[ci]
        render_at([(ci, cut)], lambda c: (c["samples"][1]["t"] + c["ended"]) / 2 + 0.05, "cut%d_game" % (ci + 1), eye_game, tg)
if MODE == "game":
    eye_game = rb(1.5, 8.5, 12.0)
    tg = rb(0, 0.3, -2.5)
    for ci, cut in enumerate(cuts):
        render_at([(ci, cut)], lambda c: c["ended"] + 0.04, "cut%d_game" % (ci + 1), eye_game, tg)
        render_at([(ci, cut)], lambda c: c["ended"] + 0.16, "cut%d_gamelate" % (ci + 1), eye_game, tg)
print("cuts", len(cuts))
