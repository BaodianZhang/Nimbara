"""Nimbara's lanterns (2026-12-27): nine designs, each its own shape, for the lantern system (src/shared/Lanterns.luau).

    blender -b -P tools/blender/lanterns.py -- <outdir> <Kind> [--export] [--tag rNN]

Carried (hang from the belt; origin = the hang point, the lantern below it):
  Paper      a ribbed red chochin: black caps, brass rims, frame rings over glowing paper, a red tassel
  Sakura     a round paper globe under a five-petal blossom cap, meridian ribs, a blossom charm below
  Firefly    a glass jar with a wooden lid, twine at the neck, a rope loop and fireflies inside
  Moonglass  a glass orb cradled by a silver crescent moon, a little star charm on a chain
  Ember      a six-sided iron cage with a pointed roof on chain links, a flame and coals inside
Shrine (set down with L, they float; origin = the middle of the lantern):
  Hearth     an andon: a wooden frame with kumiko lattice over paper, a small hip roof, corner tassels
  Warding    a six-sided bronze tsuri-doro: curled roof with bells at its corners, a spirit crystal inside
  Valor      crimson lacquer and gold: a two-tier roof with upswept corners, a flame finial, tassels
  Moonlit    a filigree orb cage on a lotus cup, a crescent moon on top, three ribbons below

Each design exports two meshes that share one origin: Lantern<Kind> (the frame, vertex colours, lit by the world)
and Lantern<Kind>Glow (paper, glass, crystal, flame: the game draws it in Neon so it really glows). The frame
module also carries `light`, the glow's centre (where the game puts the point light and the halo).
Designs are Nimbara's own, drawn from real Japanese lantern types (chochin, bonbori, andon, tsuri-doro).
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N
from nimfoliage import srgb, mix

a = N.args()
outdir, kind = a[0], a[1]
EXPORT = "--export" in a
TAG = a[a.index("--tag") + 1] if "--tag" in a else "preview"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = random.Random(sum(map(ord, kind)))
N.reset()
sc = bpy.context.scene
TAU = math.tau


# ------------------------------------------------------------------------------------------------- helpers
def select_only(ob):
    bpy.context.view_layer.objects.active = ob
    for o in sc.objects:
        o.select_set(o == ob)


def apply_tf(ob):
    select_only(ob)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def smooth(ob, on=True):
    for p in ob.data.polygons:
        p.use_smooth = on
    return ob


def paint(ob, fn):
    me = ob.data
    col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            c = fn(v.co, p.normal if not p.use_smooth else v.normal, p)
            col.data[li].color = (c[0], c[1], c[2], 1)
    return ob


def flat(color):
    c = srgb(color)
    return lambda co, n, p: c


def shaded(base, dark=None, light=None, z0=None, z1=None):
    """a material colour with soft shading baked in: darker underneath and in the lower part, a highlight on top"""
    b = srgb(base)
    d = srgb(dark) if dark else mix(b, (0, 0, 0), 0.45)
    l = srgb(light) if light else mix(b, (1, 1, 1), 0.3)

    def fn(co, n, p):
        c = b
        c = mix(c, l, max(0.0, n.z) * 0.55)
        c = mix(c, d, max(0.0, -n.z) * 0.6)
        if z0 is not None:
            t = min(1.0, max(0.0, (co.z - z0) / max(1e-6, z1 - z0)))
            c = mix(d, c, 0.55 + 0.45 * t)
        return c
    return fn


def metal(base, shine=(255, 236, 190), seed=0.0):
    """brass, bronze, silver: banded highlights like a polished curve"""
    b = srgb(base)
    s = srgb(shine)
    d = mix(b, (0, 0, 0), 0.5)

    def fn(co, n, p):
        k = 0.5 + 0.5 * math.sin(co.z * 9.0 + co.x * 4.0 + seed)
        c = mix(d, b, 0.55 + 0.45 * k)
        c = mix(c, s, max(0.0, n.z) ** 2 * 0.6 + max(0.0, n.x * 0.5 + n.y * -0.3) * 0.25 * k)
        return c
    return fn


def prim(kind_, **kw):
    bm = bmesh.new()
    if kind_ == "cyl":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=kw.get("seg", 16), radius1=kw["r1"], radius2=kw.get("r2", kw["r1"]), depth=kw["h"])
    elif kind_ == "box":
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=Vector(kw["size"]), verts=bm.verts)
    elif kind_ == "ico":
        bmesh.ops.create_icosphere(bm, subdivisions=kw.get("sub", 2), radius=kw["r"])
    elif kind_ == "uv":
        bmesh.ops.create_uvsphere(bm, u_segments=kw.get("u", 16), v_segments=kw.get("v", 10), radius=kw["r"])
    ob = N.obj_from_bmesh(bm, kw.get("name", kind_))
    if "scale" in kw:
        ob.scale = kw["scale"]
    if "rot" in kw:
        ob.rotation_euler = kw["rot"]
    ob.location = kw.get("loc", (0, 0, 0))
    apply_tf(ob)
    if kw.get("bevel"):
        N.bevel(ob, width=kw["bevel"], segments=kw.get("bseg", 2), angle=kw.get("bangle", 35))
        N.apply_mods(ob)
    if kw.get("smooth"):
        smooth(ob)
    return ob


def lathe(profile, seg=24, name="lathe", loc=(0, 0, 0), caps=True, ribs=0, rib_depth=0.0):
    """a surface of revolution round Z from (radius, z) points, bottom to top"""
    bm = bmesh.new()
    rings = []
    for i, (r, z) in enumerate(profile):
        rr = r * (1 - rib_depth if (ribs and i % 2) else 1)
        rings.append([bm.verts.new((loc[0] + math.cos(j / seg * TAU) * rr, loc[1] + math.sin(j / seg * TAU) * rr, loc[2] + z)) for j in range(seg)])
    for i in range(len(rings) - 1):
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    if caps:
        if profile[0][0] > 1e-4:
            bm.faces.new(list(reversed(rings[0])))
        if profile[-1][0] > 1e-4:
            bm.faces.new(rings[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return smooth(N.obj_from_bmesh(bm, name))


def torus(R, r, loc=(0, 0, 0), rot=(0, 0, 0), seg=24, rseg=8, name="torus"):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, major_segments=seg, minor_segments=rseg, location=loc, rotation=rot)
    ob = bpy.context.object
    ob.name = name
    apply_tf(ob)
    return smooth(ob)


def tube(points, radius, seg=8, name="tube", taper=None):
    """a round tube along a polyline; radius may change along it (taper(t) -> scale)"""
    bm = bmesh.new()
    rings = []
    n = len(points)
    for i, p in enumerate(points):
        a_ = points[max(0, i - 1)]
        b_ = points[min(n - 1, i + 1)]
        t = (b_ - a_).normalized()
        side = t.cross(Vector((0, 0, 1)))
        if side.length < 1e-3:
            side = t.cross(Vector((1, 0, 0)))
        side.normalize()
        up = side.cross(t).normalized()
        rr = radius * (taper(i / (n - 1)) if taper else 1)
        rings.append([bm.verts.new(p + (side * math.cos(j / seg * TAU) + up * math.sin(j / seg * TAU)) * rr) for j in range(seg)])
    for i in range(n - 1):
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return smooth(N.obj_from_bmesh(bm, name))


def ribbon(points, width, thick=0.015, name="ribbon"):
    """a flat strip along points (facing +y-ish), for streamers"""
    bm = bmesh.new()
    rows = []
    for i, p in enumerate(points):
        rows.append([bm.verts.new(p + Vector((-width / 2, -thick, 0))), bm.verts.new(p + Vector((width / 2, -thick, 0))),
                     bm.verts.new(p + Vector((width / 2, thick, 0))), bm.verts.new(p + Vector((-width / 2, thick, 0)))])
    for i in range(len(rows) - 1):
        for j in range(4):
            k = (j + 1) % 4
            bm.faces.new((rows[i][j], rows[i][k], rows[i + 1][k], rows[i + 1][j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return smooth(N.obj_from_bmesh(bm, name))


def curled_roof(sides, r_eave, r_top, z_eave, z_top, curl=0.6, thick=0.08, name="roof", sub=2):
    """a pyramid roof whose corners sweep up (warabite), sides = 4 or 6"""
    bm = bmesh.new()
    off = 0.5 if sides == 4 else 0.0
    rim = [bm.verts.new((math.cos((k + off) / sides * TAU) * r_eave, math.sin((k + off) / sides * TAU) * r_eave, z_eave)) for k in range(sides)]
    mid = [bm.verts.new((math.cos((k + off) / sides * TAU) * (r_eave + r_top) * 0.5, math.sin((k + off) / sides * TAU) * (r_eave + r_top) * 0.5, z_eave + (z_top - z_eave) * 0.62)) for k in range(sides)]
    top = bm.verts.new((0, 0, z_top))
    under = [bm.verts.new((v.co.x * 0.9, v.co.y * 0.9, z_eave - thick)) for v in rim]
    for k in range(sides):
        j = (k + 1) % sides
        bm.faces.new((rim[k], rim[j], mid[j], mid[k]))
        bm.faces.new((mid[k], mid[j], top))
        bm.faces.new((under[j], under[k], rim[k], rim[j]))
    bm.faces.new(list(reversed(under)))
    ob = N.obj_from_bmesh(bm, name)
    m = ob.modifiers.new("s", "SUBSURF")
    m.levels = sub
    N.apply_mods(ob)
    for v in ob.data.vertices:
        r = Vector((v.co.x, v.co.y)).length
        ang = math.atan2(v.co.y, v.co.x) - off / sides * TAU
        corner = abs(math.cos(sides / 2 * ang))
        if r > r_eave * 0.6:
            v.co.z += (corner ** 6) * (r - r_eave * 0.6) / (r_eave * 0.4) * curl * r_eave * 0.35
    return smooth(ob)


def flower(c, R, petals=5, thick=0.03, cup=0.25, name="flower", normal_up=True):
    """a flat-ish five-petal blossom (each petal a squashed sphere with a notch), centred at c"""
    obs = []
    for k in range(petals):
        ang = k / petals * TAU
        p = prim("uv", r=R * 0.5, u=12, v=8, loc=(0, 0, 0), smooth=True)
        for v in p.data.vertices:
            v.co.x *= 1.0
            v.co.y *= 0.62
            v.co.z *= thick / (R * 0.5)
            # the petal's notch at its tip
            if v.co.x > R * 0.38 and abs(v.co.y) < R * 0.08:
                v.co.x -= R * 0.08
            v.co.z += cup * (v.co.x / R) ** 2 * R
        p.location = Vector((math.cos(ang) * R * 0.5, math.sin(ang) * R * 0.5, 0))
        p.rotation_euler = (0, 0, ang)
        apply_tf(p)
        obs.append(p)
    ob = N.join(obs, name)
    for v in ob.data.vertices:
        v.co += Vector(c)
    return ob


def star(c, R, r, thick=0.04, points=5, name="star"):
    bm = bmesh.new()
    top, bot = [], []
    for k in range(points * 2):
        rr = R if k % 2 == 0 else r
        ang = k / (points * 2) * TAU + math.pi / 2
        x, z = math.cos(ang) * rr, math.sin(ang) * rr
        top.append(bm.verts.new((c[0] + x, c[1] - thick, c[2] + z)))
        bot.append(bm.verts.new((c[0] + x, c[1] + thick, c[2] + z)))
    cf = bm.verts.new((c[0], c[1] - thick * 2.2, c[2]))
    cb = bm.verts.new((c[0], c[1] + thick * 2.2, c[2]))
    m = len(top)
    for k in range(m):
        j = (k + 1) % m
        bm.faces.new((top[k], top[j], cf))
        bm.faces.new((bot[j], bot[k], cb))
        bm.faces.new((top[j], top[k], bot[k], bot[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return N.obj_from_bmesh(bm, name)


def tassel(top, length=0.32, r=0.06, colour=(204, 42, 52), name="tassel"):
    """a cord with a knot and a flared fringe"""
    x, y, z = top
    cord = prim("cyl", r1=0.012, h=0.12, loc=(x, y, z - 0.06), seg=6)
    knot = prim("uv", r=r * 0.7, loc=(x, y, z - 0.14), u=10, v=6, smooth=True)
    fringe = lathe([(r * 0.5, 0), (r * 0.8, -length * 0.4), (r * 1.15, -length * 0.85), (r * 0.95, -length)][::-1], seg=12, loc=(x, y, z - 0.17))
    for v in fringe.data.vertices:
        ang = math.atan2(v.co.y - y, v.co.x - x)
        k = 1 + 0.08 * math.sin(ang * 12)
        v.co.x = x + (v.co.x - x) * k
        v.co.y = y + (v.co.y - y) * k
    ob = N.join([cord, knot, fringe], name)
    c = srgb(colour)
    paint(ob, lambda co, n, p: mix(c, mix(c, (0, 0, 0), 0.4), max(0.0, min(1.0, (z - co.z) / (length + 0.2)))))
    return ob


def chain(top, links=3, R=0.05, r=0.012, name="chain"):
    obs = []
    for i in range(links):
        rot = (math.pi / 2, 0, 0) if i % 2 == 0 else (math.pi / 2, 0, math.pi / 2)
        obs.append(torus(R, r, loc=(top[0], top[1], top[2] - R * 1.5 * i - R), rot=rot, seg=12, rseg=6))
    return N.join(obs, name)


# ------------------------------------------------------------------------------------------------- designs
body, glow = [], []
def shide(top, length=0.34, w=0.07, steps=4, face=0.0, name="shide"):
    """A zigzag paper streamer hanging from `top`, facing angle `face` (radians round z)."""
    pts = []
    for i in range(steps + 1):
        z = top[2] - length * i / steps
        x = (w * 0.5) * (1 if i % 2 else -1) if 0 < i < steps else 0.0
        pts.append(Vector((x, 0, z - top[2])))
    rb = ribbon(pts, w, thick=0.006, name=name)
    rb.rotation_euler = (0, 0, face)
    rb.location = top
    apply_tf(rb)
    return paint(rb, lambda co, n, p: srgb((250, 248, 240)))


def ofuda(top, h=0.34, w=0.11, face=0.0, ink=(186, 30, 40), name="ofuda"):
    """A paper talisman strip with an ink seal and two brush strokes, hanging from `top`, facing out at `face`."""
    ob = prim("box", size=(w, 0.008, h), loc=(0, 0, -h / 2))
    ink_ = srgb(ink)
    paper = srgb((246, 238, 214))
    def col(co, n, p):
        z = -co.z / h
        if abs(co.x) < w * 0.3 and (0.14 < z < 0.3 or 0.42 < z < 0.46 or 0.58 < z < 0.8):
            return ink_ if z < 0.3 else srgb((40, 28, 30))
        return paper
    # subdivide so the brush marks have vertices to land on
    select_only(ob)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.subdivide(number_cuts=5)
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.rotation_euler = (0, 0, face)
    ob.location = top
    apply_tf(ob)
    # paint in local terms: undo the placement for the lookup
    inv = Matrix.Translation(Vector(top)) @ Matrix.Rotation(face, 4, "Z")
    inv = inv.inverted()
    return paint(ob, lambda co, n, p: col(inv @ co, n, p))


def vgrad(lo_col, hi_col, z0, z1, mid=None):
    """Paint by height: lo_col at z0, hi_col at z1 (mid: optional colour at the middle)."""
    a_, b_ = srgb(lo_col), srgb(hi_col)
    m_ = srgb(mid) if mid else None
    def f(co, n, p):
        t = min(1.0, max(0.0, (co.z - z0) / (z1 - z0)))
        if m_:
            return mix(a_, m_, t * 2) if t < 0.5 else mix(m_, b_, (t - 0.5) * 2)
        return mix(a_, b_, t)
    return f


def rgrad(core, edge, c, R_):
    """Paint by distance from point c: core colour at the middle, edge colour at radius R_."""
    a_, b_ = srgb(core), srgb(edge)
    cv = Vector(c)
    return lambda co, n, p: mix(a_, b_, min(1.0, (Vector(co) - cv).length / R_) ** 1.5)


GLOW_ALPHA = 0.08
light = Vector((0, 0, 0))
GLOW_RGB = (255, 200, 130)
dist = None

if kind == "Paper":
    H, R = 1.0, 0.5
    cz = -0.78
    prof = []
    rings = 24
    for i in range(rings + 1):
        t = i / rings
        prof.append((R * math.sin(math.pi * (0.13 + 0.74 * t)), cz - H / 2 + H * t))
    paper = lathe(prof, seg=32, name="paper", ribs=1, rib_depth=0.02)
    glow.append(paper)
    for i in range(1, 8):
        t = i / 8
        z = cz - H / 2 + H * t
        r = R * math.sin(math.pi * (0.13 + 0.74 * t)) + 0.006
        body.append(paint(torus(r, 0.011, loc=(0, 0, z), seg=32, rseg=5), flat((110, 28, 40))))
    # black bands near top and bottom, like a real chochin
    for z in (cz + H * 0.36, cz - H * 0.36):
        t = (z - (cz - H / 2)) / H
        r = R * math.sin(math.pi * (0.13 + 0.74 * t)) + 0.008
        body.append(paint(torus(r, 0.022, loc=(0, 0, z), seg=32, rseg=5), flat((30, 24, 28))))
    for zc, s in ((cz + H / 2 + 0.02, 1), (cz - H / 2 - 0.02, -1)):
        cap = lathe([(0.0, 0.0), (0.27, 0.0), (0.28, 0.05 * s), (0.22, 0.11 * s), (0.0, 0.12 * s)] if s > 0 else
                    [(0.0, -0.12), (0.22, -0.11), (0.28, -0.05), (0.27, 0.0), (0.0, 0.0)], seg=24, loc=(0, 0, zc))
        body.append(paint(cap, shaded((36, 30, 34))))
        body.append(paint(torus(0.275, 0.018, loc=(0, 0, zc), seg=28, rseg=6), metal((196, 140, 70))))
    body.append(paint(torus(0.09, 0.018, loc=(0, 0, -0.06), rot=(math.pi / 2, 0, 0), seg=16, rseg=6), metal((180, 130, 70))))
    body.append(paint(prim("cyl", r1=0.03, h=0.1, loc=(0, 0, cz + H / 2 + 0.17), seg=8), shaded((36, 30, 34))))
    body.append(tassel((0, 0, cz - H / 2 - 0.13), length=0.3, r=0.055, colour=(210, 44, 54)))
    paint(paper, vgrad((196, 46, 42), (196, 46, 42), cz - H / 2, cz + H / 2, mid=(255, 196, 136)))
    # a yumihari bow: a bamboo arc behind the lantern, cap to cap, that holds it taut
    bow = []
    for i in range(21):
        t = i / 20
        ang = math.pi * (t - 0.5)
        bow.append(Vector((0, 0.16 + (R + 0.16) * math.cos(ang) * 0.92, cz + (H / 2 + 0.1) * math.sin(ang) * 1.02)))
    body.append(paint(tube(bow, 0.026, seg=8), lambda co, n, p: mix(srgb((150, 110, 60)), srgb((214, 180, 110)), 0.5 + 0.5 * math.sin(co.z * 60))))
    for z in (cz + H / 2 + 0.1, cz - H / 2 - 0.1):
        body.append(paint(prim("cyl", r1=0.035, h=0.07, loc=(0, 0.16 + 0.02, z), rot=(math.pi / 2, 0, 0), seg=10), metal((196, 140, 70))))
    # a small brass bell on a red cord and an ofuda paper strip beside the tassel
    body.append(paint(prim("cyl", r1=0.008, h=0.16, loc=(0.16, -0.05, cz - H / 2 - 0.1), seg=6), flat((200, 40, 50))))
    bell = lathe([(0.0, 0.07), (0.03, 0.065), (0.05, 0.02), (0.055, -0.02), (0.0, -0.025)][::-1], seg=12, loc=(0.16, -0.05, cz - H / 2 - 0.22))
    body.append(paint(bell, metal((226, 186, 96), shine=(255, 240, 200))))
    body.append(ofuda((-0.15, -0.02, cz - H / 2 - 0.05), h=0.3, w=0.09, face=0.3))
    # a family crest (mon) on the front: a ring with a five-petal flower inside, in dark ink
    fy = -R * 0.985
    body.append(paint(torus(0.15, 0.012, loc=(0, fy - 0.004, cz), rot=(math.pi / 2, 0, 0), seg=28, rseg=5), flat((40, 20, 24))))
    mon = flower((0, 0, 0), 0.2, petals=5, thick=0.006, cup=0.0, name="mon")
    mon.rotation_euler = (math.pi / 2, 0, 0)
    mon.location = (0, fy - 0.006, cz)
    apply_tf(mon)
    body.append(paint(mon, flat((40, 20, 24))))
    # a fringe of small red-and-gold beads under the top cap, and a rope wrap round the hook stem
    for k in range(12):
        a_ = k / 12 * TAU
        bx, by = math.cos(a_) * 0.27, math.sin(a_) * 0.27
        bz = cz + H / 2 - 0.02
        body.append(paint(prim("cyl", r1=0.005, h=0.08, loc=(bx, by, bz - 0.04), seg=4), flat((120, 30, 40))))
        body.append(paint(prim("uv", r=0.02, loc=(bx, by, bz - 0.09), u=6, v=4), metal((226, 186, 96)) if k % 2 else flat((200, 40, 50))))
    for j in range(5):
        body.append(paint(torus(0.04, 0.012, loc=(0, 0, cz + H / 2 + 0.13 + j * 0.022), seg=10, rseg=4), shaded((200, 170, 110))))
    light = Vector((0, 0, cz))
    GLOW_RGB = (255, 112, 78)
    dist = 3.2

elif kind == "Sakura":
    R = 0.46
    cz = -0.8
    globe = prim("uv", r=R, u=32, v=18, loc=(0, 0, cz), smooth=True)
    for v in globe.data.vertices:
        v.co.z = cz + (v.co.z - cz) * 0.9
    glow.append(paint(globe, rgrad((255, 246, 250), (246, 150, 190), (0, -R * 0.4, cz), R * 1.5)))
    # a blossom branch that curls round the globe, with little five-petal flowers along it
    br = []
    for i in range(19):
        t = i / 18
        ang = -1.9 + 2.6 * t
        br.append(Vector((math.cos(ang) * (R + 0.04), math.sin(ang) * (R + 0.04), cz + 0.25 - 0.55 * t + 0.08 * math.sin(t * 7))))
    body.append(paint(tube(br, 0.022, seg=6, taper=lambda t: 1.0 - 0.6 * t), shaded((86, 54, 50))))
    for j, i in enumerate((3, 7, 10, 14, 17)):
        pt = br[i]
        out_ = Vector((pt.x, pt.y, 0)).normalized()
        fl = flower((0, 0, 0), 0.09 if j % 2 else 0.11, petals=5, thick=0.012, cup=0.25, name="bloom")
        fl.rotation_euler = (math.pi / 2, 0, math.atan2(out_.y, out_.x) - math.pi / 2)
        fl.location = pt + out_ * 0.02
        apply_tf(fl)
        body.append(paint(fl, lambda co, n, p: srgb((255, 214, 230)) if n.length > 0 else srgb((255, 214, 230))))
        body.append(paint(prim("uv", r=0.018, loc=pt + out_ * 0.035, u=6, v=4), metal((240, 200, 100))))
    # three loose petals hanging on silk threads at different lengths
    for k, (ang, ln) in enumerate(((0.6, 0.22), (2.7, 0.34), (4.6, 0.16))):
        x0, y0 = math.cos(ang) * R * 0.62, math.sin(ang) * R * 0.62
        zt_ = cz - R * 0.62
        body.append(paint(prim("cyl", r1=0.004, h=ln, loc=(x0, y0, zt_ - ln / 2), seg=4), flat((250, 220, 235))))
        pet = prim("uv", r=0.06, u=8, v=6, smooth=True)
        for v in pet.data.vertices:
            v.co.y *= 0.2
            v.co.z *= 1.3
            v.co.x *= 0.7 + 0.3 * (v.co.z > 0)
        pet.rotation_euler = (0.3, 0, ang)
        pet.location = (x0, y0, zt_ - ln - 0.06)
        apply_tf(pet)
        body.append(paint(pet, vgrad((236, 120, 170), (255, 222, 236), zt_ - ln - 0.14, zt_ - ln)))
    # meridian ribs
    for k in range(6):
        ang = k / 12 * TAU
        rib = torus(R + 0.006, 0.009, loc=(0, 0, cz), rot=(math.pi / 2, 0, ang), seg=28, rseg=4)
        for v in rib.data.vertices:
            v.co.z = cz + (v.co.z - cz) * 0.9
        body.append(paint(rib, flat((150, 70, 96))))
    body.append(paint(torus(R + 0.008, 0.016, loc=(0, 0, cz), seg=40, rseg=6), metal((214, 170, 96))))
    # the blossom cap: five pink petals curling up round a gold heart
    capz = cz + R * 0.9 - 0.02
    pink, deep, pale = srgb((246, 164, 198)), srgb((196, 86, 132)), srgb((255, 226, 238))
    for layer, (RR, rot0, droop, lift) in enumerate(((0.62, 0.0, -0.55, 0.0), (0.44, math.pi / 5, -0.3, 0.07))):
        cap = flower((0, 0, 0), RR, petals=5, thick=0.03, cup=0.0, name="cap")
        for v in cap.data.vertices:
            r = Vector((v.co.x, v.co.y)).length
            v.co.z += droop * (r / RR) ** 1.6 * RR * 0.75   # petals curve down over the globe
        cap.rotation_euler = (0, 0, rot0)
        cap.location = (0, 0, capz + lift)
        apply_tf(cap)
        paint(cap, lambda co, n, p, RR=RR, layer=layer: mix(mix(deep, pink, min(1.0, Vector((co.x, co.y)).length / (RR * 0.7))), pale, 0.35 if layer else 0.0))
        smooth(cap)
        body.append(cap)
    body.append(paint(prim("uv", r=0.075, loc=(0, 0, capz + 0.04), u=12, v=8, smooth=True), metal((226, 182, 96))))
    body.append(paint(prim("cyl", r1=0.02, h=0.2, loc=(0, 0, capz + 0.14), seg=8), shaded((70, 46, 40))))
    body.append(paint(torus(0.07, 0.016, loc=(0, 0, -0.06), rot=(math.pi / 2, 0, 0), seg=16, rseg=6), metal((214, 170, 96))))
    # bottom cup and a blossom charm on a short cord
    botz = cz - R * 0.9
    body.append(paint(lathe([(0.0, -0.06), (0.12, -0.05), (0.16, 0.0)], seg=20, loc=(0, 0, botz)), metal((214, 170, 96))))
    body.append(paint(prim("cyl", r1=0.01, h=0.16, loc=(0, 0, botz - 0.14), seg=6), shaded((150, 70, 96))))
    charm = flower((0, 0, 0), 0.16, petals=5, thick=0.02, cup=0.1, name="charm")
    charm.rotation_euler = (math.pi / 2, 0, 0)
    charm.location = (0, 0, botz - 0.3)
    apply_tf(charm)
    paint(charm, flat((250, 186, 212)))
    body.append(charm)
    body.append(paint(prim("uv", r=0.03, loc=(0, -0.03, botz - 0.3), u=8, v=6), metal((226, 182, 96))))
    # tiny gold bells hanging from the tips of the big petals
    for k in range(5):
        a_ = k / 5 * TAU + math.pi / 2
        bx, by = math.cos(a_) * 0.6, math.sin(a_) * 0.6
        bz = capz - 0.34
        body.append(paint(prim("cyl", r1=0.004, h=0.09, loc=(bx, by, bz + 0.03), seg=4), flat((180, 80, 110))))
        bell = lathe([(0.0, 0.045), (0.02, 0.04), (0.032, 0.012), (0.035, -0.012), (0.0, -0.015)][::-1], seg=10, loc=(bx, by, bz - 0.04))
        body.append(paint(bell, metal((236, 196, 106), shine=(255, 240, 200))))
    light = Vector((0, 0, cz))
    GLOW_RGB = (255, 150, 196)
    dist = 3.2

elif kind == "Firefly":
    cz = -0.78
    jar = lathe([(0.0, -0.5), (0.34, -0.5), (0.4, -0.44), (0.43, -0.2), (0.42, 0.15), (0.36, 0.32), (0.27, 0.4), (0.26, 0.45), (0.0, 0.45)], seg=28, loc=(0, 0, cz))
    hl = srgb((240, 255, 230))
    base_ = vgrad((110, 190, 120), (210, 250, 200), cz - 0.5, cz + 0.45)
    # a woven rope net over the jar, diamond-wise, following its curve
    prof_ = [(-0.5, 0.34), (-0.44, 0.4), (-0.2, 0.43), (0.15, 0.42), (0.32, 0.36)]
    def jr(z):
        for (z0, r0), (z1, r1) in zip(prof_, prof_[1:]):
            if z0 <= z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return prof_[-1][1]
    for dirn in (-1, 1):
        for k in range(7):
            pts_ = []
            for i in range(15):
                t = i / 14
                zz = -0.46 + 0.76 * t
                a_ = k / 7 * TAU + dirn * t * 1.6
                rr = jr(zz) + 0.018
                pts_.append(Vector((math.cos(a_) * rr, math.sin(a_) * rr, cz + zz)))
            body.append(paint(tube(pts_, 0.011, seg=5), shaded((176, 140, 90))))
    for zz in (-0.46, 0.3):
        body.append(paint(torus(jr(zz) + 0.02, 0.016, loc=(0, 0, cz + zz), seg=28, rseg=5), shaded((176, 140, 90))))
    glow.append(paint(jar, lambda co, n, p: mix(base_(co, n, p), hl, 0.7) if (0.55 < math.atan2(co.y, co.x) < 0.8 and cz - 0.3 < co.z < cz + 0.25) else base_(co, n, p)))
    # a moss bed with a tiny mushroom and a fern curl on the jar floor
    moss = prim("uv", r=0.33, u=16, v=8, loc=(0, 0, cz - 0.46), smooth=True)
    for v in moss.data.vertices:
        v.co.z = cz - 0.46 + max(-0.02, (v.co.z - (cz - 0.46)) * 0.32) + 0.02 * noise.noise(v.co * 9)
    body.append(paint(moss, lambda co, n, p: mix(srgb((40, 90, 50)), srgb((96, 160, 80)), 0.5 + 2 * noise.noise(co * 7))))
    body.append(paint(prim("cyl", r1=0.02, r2=0.016, h=0.1, loc=(0.12, 0.05, cz - 0.36), seg=8), flat((236, 226, 206))))
    body.append(paint(lathe([(0.0, 0.05), (0.06, 0.03), (0.07, 0.0), (0.0, 0.005)], seg=12, loc=(0.12, 0.05, cz - 0.31)), lambda co, n, p: srgb((214, 90, 70)) if co.z > cz - 0.29 else srgb((240, 220, 200))))
    fern = [Vector((-0.12 + 0.02 * math.sin(t * 5), -0.04, cz - 0.42 + 0.25 * t)) for t in [i / 10 for i in range(11)]]
    body.append(paint(tube(fern, 0.012, seg=5, taper=lambda t: 1 - 0.7 * t), flat((70, 150, 80))))
    glow.append(paint(prim("uv", r=0.1, loc=(0, 0, cz - 0.05), u=12, v=8, smooth=True), flat((255, 255, 200))))
    # fireflies: bright beads inside the jar
    for k in range(9):
        ang = k * 2.4
        rr = 0.12 + 0.18 * ((k * 37) % 10) / 10
        z = cz - 0.35 + 0.65 * ((k * 53) % 10) / 10
        glow.append(paint(prim("ico", r=0.04, sub=1, loc=(math.cos(ang) * rr, math.sin(ang) * rr, z)), flat((255, 250, 150))))
    wood, dark = (150, 98, 58), (92, 58, 36)
    body.append(paint(prim("cyl", r1=0.3, r2=0.29, h=0.1, loc=(0, 0, cz + 0.5), seg=24, bevel=0.02), shaded(wood)))
    body.append(paint(prim("cyl", r1=0.32, h=0.04, loc=(0, 0, cz + 0.56), seg=24, bevel=0.01), shaded(dark)))
    body.append(paint(prim("uv", r=0.06, loc=(0, 0, cz + 0.6), u=10, v=6, smooth=True), shaded(wood)))
    for z in (cz + 0.4, cz + 0.43):
        body.append(paint(torus(0.275, 0.016, loc=(0, 0, z), seg=24, rseg=5), shaded((196, 168, 112))))
    cloth = lathe([(0.0, 0.2), (0.2, 0.18), (0.33, 0.1), (0.35, 0.02), (0.3, -0.04)], seg=24, loc=(0, 0, cz + 0.46))
    for v in cloth.data.vertices:
        a_ = math.atan2(v.co.y, v.co.x)
        v.co.z += 0.015 * math.sin(a_ * 8)
    body.append(paint(cloth, lambda co, n, p: mix(srgb((58, 86, 150)), srgb((96, 130, 200)), 0.5 + 0.5 * math.sin(math.atan2(co.y, co.x) * 8)) if (int((math.atan2(co.y, co.x) + 4) * 6) % 3) else srgb((236, 232, 220))))
    # three fireflies that got out, drifting round the jar
    for k, (a_, rr, z) in enumerate(((0.8, 0.56, cz + 0.2), (2.9, 0.6, cz - 0.15), (4.6, 0.52, cz + 0.42))):
        glow.append(paint(prim("ico", r=0.045, sub=1, loc=(math.cos(a_) * rr, math.sin(a_) * rr, z)), flat((255, 250, 150))))
    body.append(paint(prim("cyl", r1=0.36, r2=0.34, h=0.06, loc=(0, 0, cz - 0.52), seg=24, bevel=0.015), shaded(dark)))
    # rope loop from the lid to the hang point
    loop = [Vector((math.sin(t * math.pi) * 0.16 * (1 if t < 0.5 else 1), 0, cz + 0.6 + math.sin(t * math.pi) * (-cz - 0.66) + 0.0)) for t in [i / 16 for i in range(17)]]
    loop = [Vector((-0.2 + 0.4 * i / 16, 0, cz + 0.62 + math.sin(i / 16 * math.pi) * (-cz - 0.66))) for i in range(17)]
    body.append(paint(tube(loop, 0.018, seg=6), shaded((196, 168, 112))))
    # a wire bail over the lid and a sprig of two leaves tucked in the twine
    bail = [Vector((-0.3, 0, cz + 0.42 + 0.0)), Vector((-0.31, 0, cz + 0.6)), Vector((-0.2, 0, cz + 0.74)), Vector((0, 0, cz + 0.78)), Vector((0.2, 0, cz + 0.74)), Vector((0.31, 0, cz + 0.6)), Vector((0.3, 0, cz + 0.42))]
    body.append(paint(tube(bail, 0.012, seg=6), metal((150, 150, 160))))
    for k, ang in enumerate((-0.5, 0.35)):
        leaf = prim("uv", r=0.09, u=10, v=6, smooth=True)
        for v in leaf.data.vertices:
            v.co.x *= 1.0; v.co.y *= 0.4; v.co.z *= 0.12
            v.co.x += 0.09
            v.co.z += 0.25 * (v.co.x) ** 2
        leaf.rotation_euler = (0.2, -0.5, ang + math.pi * 1.5)
        leaf.location = (0.05 * k, -0.27, cz + 0.42)
        apply_tf(leaf)
        body.append(paint(leaf, lambda co, n, p: mix(srgb((52, 120, 70)), srgb((130, 190, 100)), max(0.0, n.z))))
    GLOW_ALPHA = 0.5
    # a little wooden ema tag tied to the twine with a red cord, a firefly painted on it
    tag = prim("box", size=(0.16, 0.02, 0.13), loc=(0, 0, 0), bevel=0.01)
    for v in tag.data.vertices:
        if v.co.z > 0.03:
            v.co.x *= 0.55 if abs(v.co.x) > 0.05 else 1.0
            v.co.z += 0.025 * (1 - abs(v.co.x) / 0.08)
    tag.rotation_euler = (0.15, 0.0, -0.5)
    tag.location = (0.2, -0.34, cz + 0.22)
    apply_tf(tag)
    body.append(paint(tag, lambda co, n, p: srgb((214, 170, 110)) if n.y > -0.5 else srgb((236, 200, 140))))
    body.append(paint(prim("cyl", r1=0.006, h=0.2, loc=(0.18, -0.32, cz + 0.36), rot=(0.2, 0, 0), seg=4), flat((200, 40, 50))))
    body.append(paint(prim("uv", r=0.018, loc=(0.2, -0.36, cz + 0.22), u=6, v=4), flat((255, 240, 140))))
    light = Vector((0, 0, cz))
    GLOW_RGB = (190, 255, 120)
    dist = 3.2

elif kind == "Moonglass":
    cz = -0.72
    orb = prim("uv", r=0.36, u=32, v=18, loc=(0, 0, cz), smooth=True)
    glow.append(paint(orb, vgrad((70, 100, 200), (236, 244, 255), cz - 0.36, cz + 0.36, mid=(150, 190, 255))))
    # a small glowing crescent floating inside the orb
    ip = [Vector((math.cos(math.radians(110 + 170 * t)) * 0.16, -0.02, cz + math.sin(math.radians(110 + 170 * t)) * 0.16)) for t in [i / 14 for i in range(15)]]
    inner = tube(ip, 0.05, seg=8, taper=lambda t: 0.2 + 0.8 * math.sin(t * math.pi))
    glow.append(paint(inner, flat((255, 252, 230))))
    # a tilted silver orbit ring carrying three tiny stars
    tilt = (math.radians(70), math.radians(18), 0)
    body.append(paint(torus(0.46, 0.008, loc=(0, 0, cz), rot=tilt, seg=40, rseg=4), metal((206, 214, 232))))
    Mt = Matrix.Rotation(tilt[2], 4, "Z") @ Matrix.Rotation(tilt[1], 4, "Y") @ Matrix.Rotation(tilt[0], 4, "X")
    for k in range(3):
        a_ = k / 3 * TAU + 0.6
        pos = Vector((0, 0, cz)) + (Mt @ Vector((math.cos(a_) * 0.46, math.sin(a_) * 0.46, 0)))
        glow.append(paint(star(tuple(pos), 0.05, 0.02, thick=0.015), flat((255, 240, 170))))
    # the crescent: an arc round the orb's left and bottom, thick in the middle, fine at the tips
    pts = []
    for i in range(29):
        t = i / 28
        ang = math.radians(70 + 220 * t)
        pts.append(Vector((math.cos(ang) * 0.5 - 0.05 * math.sin(t * math.pi), 0, cz + math.sin(ang) * 0.5)))
    moon = tube(pts, 0.09, seg=10, taper=lambda t: 0.18 + 0.82 * math.sin(t * math.pi) ** 0.8, name="crescent")
    for v in moon.data.vertices:
        v.co.y *= 0.55
    body.append(paint(moon, metal((206, 214, 232), shine=(255, 255, 255))))
    # the arm the crescent hangs from, and the hook
    body.append(paint(tube([Vector((0.17, 0, cz + 0.47)), Vector((0.1, 0, cz + 0.6)), Vector((0, 0, -0.08))], 0.016, seg=6), metal((206, 214, 232))))
    body.append(paint(torus(0.07, 0.015, loc=(0, 0, -0.05), rot=(math.pi / 2, 0, 0), seg=16, rseg=6), metal((206, 214, 232))))
    # a cradle ring under the orb and a star charm on a chain
    body.append(paint(torus(0.2, 0.018, loc=(0, 0, cz - 0.3), seg=24, rseg=6), metal((206, 214, 232))))
    body.append(chain((0, 0, cz - 0.32), links=3, R=0.035, r=0.008))
    paint(body[-1], metal((206, 214, 232)))
    body.append(paint(star((0, 0, cz - 0.52), 0.11, 0.045, thick=0.02), metal((240, 210, 120), shine=(255, 246, 210))))
    # silver filigree curls along the crescent and a teardrop moonstone on a second chain
    for k in range(4):
        t0 = 0.18 + 0.2 * k
        ang = math.radians(70 + 220 * t0)
        cx_, cz_ = math.cos(ang) * 0.5, cz + math.sin(ang) * 0.5
        curl = [Vector((cx_ + math.cos(ang) * (0.03 + 0.05 * u) + math.cos(u * 7) * 0.03 * u, -0.05, cz_ + math.sin(ang) * (0.03 + 0.05 * u) + math.sin(u * 7) * 0.03 * u)) for u in [i / 10 for i in range(11)]]
        body.append(paint(tube(curl, 0.008, seg=4, taper=lambda t: 1 - 0.7 * t), metal((226, 232, 246), shine=(255, 255, 255))))
    body.append(chain((0.24, 0, cz - 0.38), links=2, R=0.03, r=0.007))
    paint(body[-1], metal((206, 214, 232)))
    drop = lathe([(0.0, -0.1), (0.04, -0.06), (0.05, -0.02), (0.03, 0.03), (0.0, 0.05)], seg=8, loc=(0.24, 0, cz - 0.56))
    smooth(drop, False)
    glow.append(paint(drop, flat((180, 210, 255))))
    light = Vector((0, 0, cz))
    GLOW_RGB = (170, 206, 255)
    GLOW_ALPHA = 0.22
    dist = 3.2

elif kind == "Ember":
    top = -0.26
    body.append(chain((0, 0, -0.02), links=3, R=0.045, r=0.011))
    paint(body[-1], metal((74, 66, 64), shine=(180, 160, 140)))
    iron = (58, 52, 54)
    roof = curled_roof(6, 0.42, 0.0, top - 0.12, top + 0.1, curl=0.5, thick=0.04, sub=2)
    body.append(paint(roof, shaded(iron, light=(120, 104, 96))))
    body.append(paint(prim("uv", r=0.045, loc=(0, 0, top + 0.12), u=10, v=6, smooth=True), metal((180, 120, 70))))
    zt, zb = top - 0.18, top - 0.86
    for k in range(6):
        ang = (k + 0.5) / 6 * TAU
        body.append(paint(prim("box", size=(0.04, 0.04, zt - zb), loc=(math.cos(ang) * 0.3, math.sin(ang) * 0.3, (zt + zb) / 2), rot=(0, 0, ang), bevel=0.008), shaded(iron)))
    for z, r in ((zt, 0.33), (zb, 0.33), ((zt + zb) / 2, 0.31)):
        body.append(paint(prim("cyl", r1=r, h=0.035, loc=(0, 0, z), seg=6, bevel=0.008), shaded(iron, light=(140, 110, 90))))
    # a dish under it and a drip finial
    body.append(paint(lathe([(0.0, -0.12), (0.06, -0.1), (0.26, -0.02), (0.3, 0.0)], seg=6, loc=(0, 0, zb)), shaded(iron)))
    body.append(paint(lathe([(0.0, -0.14), (0.03, -0.06), (0.05, 0.0)], seg=8, loc=(0, 0, zb - 0.1)), metal((180, 120, 70))))
    # the flame and coals
    fz = zb + 0.12
    flame = lathe([(0.0, 0.0), (0.12, 0.05), (0.15, 0.14), (0.11, 0.28), (0.05, 0.4), (0.0, 0.48)], seg=16, loc=(0, 0, fz))
    for v in flame.data.vertices:
        h = (v.co.z - fz) / 0.48
        v.co.x += math.sin(h * 3.0) * 0.02 * h
    glow.append(paint(flame, vgrad((255, 236, 170), (255, 90, 40), fz, fz + 0.48, mid=(255, 160, 60))))
    for k in range(7):
        ang = k * 0.9
        glow.append(paint(prim("ico", r=0.045, sub=1, loc=(math.cos(ang) * 0.13, math.sin(ang) * 0.13, zb + 0.06)), lambda co, n, p: srgb((255, 150, 60)) if n.z > 0.3 else srgb((150, 30, 20))))
    # a small iron flame crest on the roof peak and short drip chains with ember beads off each eave
    crest = lathe([(0.0, 0.0), (0.06, 0.04), (0.07, 0.1), (0.04, 0.18), (0.0, 0.24)], seg=8, loc=(0, 0, top + 0.13))
    for v in crest.data.vertices:
        h = (v.co.z - top - 0.13) / 0.24
        v.co.x += math.sin(h * 3.5) * 0.025 * h
    body.append(paint(crest, metal((180, 120, 70))))
    for k in range(6):
        ang = k / 6 * TAU
        ex, ey = math.cos(ang) * 0.4, math.sin(ang) * 0.4
        body.append(paint(prim("cyl", r1=0.006, h=0.12, loc=(ex, ey, top - 0.18), seg=4), metal((74, 66, 64))))
        glow.append(paint(prim("ico", r=0.022, sub=1, loc=(ex, ey, top - 0.26)), flat((255, 130, 50))))
    # diagonal braces across the cage panels and an iron charm with an ember bead hanging below
    for k in range(6):
        a0 = (k + 0.5) / 6 * TAU
        a1 = (k + 1.5) / 6 * TAU
        p0 = Vector((math.cos(a0) * 0.3, math.sin(a0) * 0.3, (zt + zb) / 2 + 0.02))
        p1 = Vector((math.cos(a1) * 0.3, math.sin(a1) * 0.3, zt - 0.02))
        body.append(paint(tube([p0, p1], 0.008, seg=4), shaded(iron)))
    body.append(chain((0, 0, zb - 0.22), links=2, R=0.03, r=0.007))
    paint(body[-1], metal((74, 66, 64)))
    body.append(paint(torus(0.05, 0.012, loc=(0, 0, zb - 0.38), rot=(math.pi / 2, 0, 0), seg=12, rseg=4), metal((180, 120, 70))))
    glow.append(paint(prim("ico", r=0.03, sub=1, loc=(0, 0, zb - 0.38)), flat((255, 130, 50))))
    light = Vector((0, 0, fz + 0.18))
    GLOW_RGB = (255, 136, 56)
    dist = 3.0

elif kind == "Hearth":
    W, Hh = 1.3, 1.9
    zb, zt = -Hh / 2, Hh / 2
    wood, dark = (122, 74, 44), (70, 42, 28)
    paperbox = prim("box", size=(W - 0.08, W - 0.08, Hh - 0.08), loc=(0, 0, 0), bevel=0.02)
    glow.append(paint(paperbox, vgrad((236, 140, 70), (255, 236, 196), zb, zt)))
    # a twisted shimenawa rope round the middle with zigzag shide paper hanging from it
    rz = -Hh * 0.12
    rope = []
    for i in range(65):
        t = i / 64 * 4
        side = int(t) % 4
        f = t - int(t)
        corners = [(-1, -1), (1, -1), (1, 1), (-1, 1), (-1, -1)]
        a0, b0 = corners[side], corners[side + 1]
        x = (a0[0] + (b0[0] - a0[0]) * f) * (W / 2 + 0.07)
        y = (a0[1] + (b0[1] - a0[1]) * f) * (W / 2 + 0.07)
        rope.append(Vector((x, y, rz)))
    rp = tube(rope, 0.065, seg=8, name="rope")
    body.append(paint(rp, lambda co, n, p: mix(srgb((176, 146, 86)), srgb((230, 206, 140)), 0.5 + 0.5 * math.sin(co.x * 40 + co.y * 40 + co.z * 70))))
    for face in range(4):
        ang = face / 4 * TAU
        nx, ny = math.cos(ang), math.sin(ang)
        for u in (-0.25, 0.25):
            tx, ty = -ny, nx
            body.append(shide((nx * (W / 2 + 0.12) + tx * u, ny * (W / 2 + 0.12) + ty * u, rz - 0.04), length=0.55, w=0.13, face=ang + math.pi / 2))
    w2 = W / 2
    for sx in (-1, 1):
        for sy in (-1, 1):
            body.append(paint(prim("box", size=(0.09, 0.09, Hh + 0.08), loc=(sx * w2, sy * w2, 0), bevel=0.015), shaded(wood)))
    for z in (zb, zt):
        for ax in range(2):
            for s in (-1, 1):
                size = (W + 0.06, 0.08, 0.08) if ax == 0 else (0.08, W + 0.06, 0.08)
                loc = (0, s * w2, z) if ax == 0 else (s * w2, 0, z)
                body.append(paint(prim("box", size=size, loc=loc, bevel=0.012), shaded(wood)))
    # kumiko lattice on every face: two uprights, three rails (thin, dark)
    for face in range(4):
        ang = face / 4 * TAU
        nx, ny = math.cos(ang), math.sin(ang)
        tx, ty = -ny, nx
        for u in (-W / 6, W / 6):
            body.append(paint(prim("box", size=(0.025 + abs(tx) * 0.0, 0.025, Hh - 0.1), loc=(nx * (w2 - 0.01) + tx * u, ny * (w2 - 0.01) + ty * u, 0), rot=(0, 0, ang)), flat(dark)))
        for z in (-Hh / 4, 0, Hh / 4):
            body.append(paint(prim("box", size=(0.025, W - 0.1, 0.025), loc=(nx * (w2 - 0.01), ny * (w2 - 0.01), z), rot=(0, 0, ang)), flat(dark)))
    roof = curled_roof(4, W * 0.95, 0.0, zt + 0.12, zt + 0.62, curl=0.55, thick=0.06)
    body.append(paint(roof, shaded((60, 52, 58), light=(120, 110, 120))))
    body.append(paint(prim("uv", r=0.09, loc=(0, 0, zt + 0.66), u=12, v=8, smooth=True), metal((210, 160, 80))))
    body.append(paint(prim("cyl", r1=W * 0.62, r2=W * 0.5, h=0.12, loc=(0, 0, zb - 0.08), seg=4, rot=(0, 0, math.pi / 4), bevel=0.02), shaded(dark)))
    for sx in (-1, 1):
        for sy in (-1, 1):
            body.append(tassel((sx * w2, sy * w2, zb - 0.14), length=0.34, r=0.06, colour=(214, 120, 50)))
    # cloud-curl brackets under each roof corner and a wooden plaque on the front with an ink mark
    for sx in (-1, 1):
        for sy in (-1, 1):
            curl = [Vector((sx * (w2 + 0.02 + 0.18 * u), sy * (w2 + 0.02 + 0.18 * u), zt + 0.05 - 0.12 * math.sin(u * math.pi) + 0.08 * u)) for u in [i / 10 for i in range(11)]]
            body.append(paint(tube(curl, 0.025, seg=6, taper=lambda t: 1 - 0.5 * t), shaded(wood)))
            body.append(paint(prim("uv", r=0.035, loc=tuple(curl[-1]), u=8, v=6, smooth=True), metal((210, 160, 80))))
    plq = prim("box", size=(0.36, 0.03, 0.26), loc=(0, -(w2 + 0.06), zt - 0.3), bevel=0.012)
    body.append(paint(plq, lambda co, n, p: srgb((40, 26, 22)) if (abs(co.x) < 0.05 and abs(co.z - (zt - 0.3)) < 0.08 and n.y < -0.5) else srgb((196, 150, 96))))
    body.append(paint(torus(0.05, 0.008, loc=(0, -(w2 + 0.06), zt - 0.12), rot=(math.pi / 2, 0, 0), seg=10, rseg=4), flat((200, 40, 50))))
    light = Vector((0, 0, 0))
    GLOW_RGB = (255, 176, 96)
    dist = 5.6

elif kind == "Warding":
    bronze = (96, 132, 118)
    zt, zb = 0.55, -0.6
    r = 0.62
    for k in range(6):
        ang = (k + 0.5) / 6 * TAU
        body.append(paint(prim("box", size=(0.09, 0.09, zt - zb), loc=(math.cos(ang) * r, math.sin(ang) * r, (zt + zb) / 2), rot=(0, 0, ang), bevel=0.015), metal(bronze, shine=(200, 236, 210))))
    for z in (zt, zb, zb + 0.32):
        body.append(paint(prim("cyl", r1=r + 0.06, h=0.08, loc=(0, 0, z), seg=6, bevel=0.015), metal(bronze, shine=(200, 236, 210))))
    # lattice windows: a lower band of small bars, the upper part open
    for k in range(6):
        ang = (k) / 6 * TAU
        for u in (-0.12, 0.0, 0.12):
            tx, ty = -math.sin(ang), math.cos(ang)
            nx, ny = math.cos(ang), math.sin(ang)
            d = r * math.cos(math.pi / 6)
            body.append(paint(prim("box", size=(0.02, 0.02, 0.3), loc=(nx * d + tx * u, ny * d + ty * u, zb + 0.16), rot=(0, 0, ang)), metal(bronze)))
    roof = curled_roof(6, 1.05, 0.0, zt + 0.12, zt + 0.72, curl=0.75, thick=0.07)
    rm = metal((78, 120, 104), shine=(170, 220, 196))
    trim = srgb((226, 186, 96))
    body.append(paint(roof, lambda co, n, p: trim if co.z < zt + 0.17 else rm(co, n, p)))
    body.append(paint(lathe([(0.0, 0.0), (0.1, 0.02), (0.13, 0.12), (0.06, 0.24), (0.0, 0.34)], seg=16, loc=(0, 0, zt + 0.68)), metal((216, 178, 96))))
    body.append(paint(torus(0.1, 0.022, loc=(0, 0, zt + 1.08), rot=(math.pi / 2, 0, 0), seg=16, rseg=6), metal(bronze)))
    # bells at the roof's curled corners
    for k in range(6):
        ang = k / 6 * TAU
        bx, by = math.cos(ang) * 1.0, math.sin(ang) * 1.0
        bz = zt + 0.16
        body.append(paint(prim("cyl", r1=0.01, h=0.14, loc=(bx, by, bz - 0.07), seg=6), metal((216, 178, 96))))
        bell = lathe([(0.0, 0.13), (0.035, 0.12), (0.06, 0.06), (0.08, 0.0), (0.07, -0.01), (0.0, -0.01)][::-1], seg=14, loc=(bx, by, bz - 0.27))
        body.append(paint(bell, metal((226, 186, 96), shine=(255, 240, 200))))
    body.append(paint(lathe([(0.0, -0.2), (0.14, -0.14), (0.42, -0.03), (0.68, 0.0)], seg=6, loc=(0, 0, zb - 0.04)), metal(bronze)))
    body.append(tassel((0, 0, zb - 0.26), length=0.38, r=0.07, colour=(70, 150, 220)))
    # the spirit crystal and six window panes
    cry = lathe([(0.0, -0.42), (0.17, -0.08), (0.17, 0.1), (0.0, 0.44)], seg=6, loc=(0, 0, 0.0))
    smooth(cry, False)
    glow.append(paint(cry, vgrad((90, 150, 255), (230, 250, 255), -0.42, 0.44)))
    for k in range(6):
        ang = (k) / 6 * TAU
        d = 0.6
        a2 = ang + math.pi / 6
        body.append(ofuda((math.cos(a2) * d, math.sin(a2) * d, zb - 0.08), h=0.42, w=0.12, face=a2 + math.pi / 2, ink=(40, 90, 190)))
    for k in range(6):
        ang = (k) / 6 * TAU
        d = r * math.cos(math.pi / 6) - 0.03
        pane = prim("box", size=(0.015, r * 0.95, zt - (zb + 0.36)), loc=(math.cos(ang) * d, math.sin(ang) * d, (zt + zb + 0.36) / 2), rot=(0, 0, ang))
        glow.append(paint(pane, vgrad((70, 140, 240), (210, 240, 255), zb + 0.36, zt)))
        # an asanoha-like lattice over each pane: two diagonals and a middle rail, thin bronze
        ph = zt - (zb + 0.36)
        pz = (zt + zb + 0.36) / 2
        pw = r * 0.95
        dd = d + 0.035
        tx, ty = -math.sin(ang), math.cos(ang)
        for sgn in (-1, 1):
            tilt_ = math.atan2(ph, pw) * sgn
            bar = prim("box", size=(0.018, math.hypot(pw, ph) * 0.95, 0.018), loc=(0, 0, 0))
            bar.rotation_euler = (tilt_, 0, ang)
            bar.location = (math.cos(ang) * dd, math.sin(ang) * dd, pz)
            apply_tf(bar)
            body.append(paint(bar, metal(bronze)))
        body.append(paint(prim("box", size=(0.018, pw, 0.018), loc=(math.cos(ang) * dd, math.sin(ang) * dd, pz), rot=(0, 0, ang)), metal(bronze)))
    light = Vector((0, 0, 0.0))
    GLOW_RGB = (110, 196, 255)
    dist = 5.6

elif kind == "Valor":
    W, Hh = 1.1, 1.45
    zb, zt = -0.75, 0.7
    lac, gold = (170, 30, 40), (232, 186, 88)
    glow.append(paint(prim("box", size=(W - 0.06, W - 0.06, Hh - 0.08), loc=(0, 0, (zb + zt) / 2), bevel=0.03), vgrad((230, 60, 40), (255, 214, 150), zb, zt)))
    for sx, sy in ((1, -1), (-1, 1)):
        cx_, cy_ = sx * W * 0.72, sy * W * 0.72
        for j in range(5):
            body.append(paint(prim("uv", r=0.03 if j < 4 else 0.05, loc=(cx_, cy_, zt + 0.1 - 0.09 * j), u=8, v=6, smooth=True), metal(gold, shine=(255, 240, 180))))
        body.append(paint(lathe([(0.0, 0.0), (0.05, -0.03), (0.0, -0.12)], seg=4, loc=(cx_, cy_, zt + 0.1 - 0.45)), metal(gold)))
    flame = lathe([(0.0, 0.0), (0.1, 0.06), (0.12, 0.16), (0.07, 0.3), (0.0, 0.42)], seg=14, loc=(0, 0, -0.25))
    glow.append(paint(flame, flat((255, 210, 150))))
    w2 = W / 2
    for sx in (-1, 1):
        for sy in (-1, 1):
            body.append(paint(prim("box", size=(0.11, 0.11, Hh + 0.06), loc=(sx * w2, sy * w2, (zb + zt) / 2), bevel=0.02), shaded(lac, light=(230, 80, 80))))
            body.append(paint(prim("box", size=(0.14, 0.14, 0.08), loc=(sx * w2, sy * w2, zt + 0.02), bevel=0.015), metal(gold)))
            body.append(paint(prim("box", size=(0.14, 0.14, 0.08), loc=(sx * w2, sy * w2, zb - 0.02), bevel=0.015), metal(gold)))
    for z in (zb, zt, (zb + zt) / 2 - 0.2):
        for ax in range(2):
            for s in (-1, 1):
                size = (W, 0.07, 0.07) if ax == 0 else (0.07, W, 0.07)
                loc = (0, s * w2, z) if ax == 0 else (s * w2, 0, z)
                body.append(paint(prim("box", size=size, loc=loc, bevel=0.012), shaded(lac) if z != zt else metal(gold)))
    # a cloud-scroll cut on each face: a gold ring and bar
    for face in range(4):
        ang = face / 4 * TAU
        nx, ny = math.cos(ang), math.sin(ang)
        # a gold mitsudomoe crest: a ring with three swirling commas, the old sign of fire and courage
        parts_ = [torus(0.24, 0.018, loc=(0, 0, 0), seg=32, rseg=5)]
        for c in range(3):
            a0 = c / 3 * TAU
            pts_ = [Vector((math.cos(a0 + u * 2.2) * (0.06 + 0.1 * u), math.sin(a0 + u * 2.2) * (0.06 + 0.1 * u), 0)) for u in [i / 12 for i in range(13)]]
            parts_.append(tube(pts_, 0.05, seg=6, taper=lambda t: 1.0 - 0.85 * t))
            parts_.append(prim("uv", r=0.055, u=10, v=6, loc=tuple(pts_[0]), smooth=True))
        crest = N.join(parts_, "crest")
        for v in crest.data.vertices:
            v.co.z *= 0.3
        crest.rotation_euler = (math.pi / 2, 0, ang + math.pi / 2)
        crest.location = (nx * (w2 + 0.015), ny * (w2 + 0.015), 0.1)
        apply_tf(crest)
        body.append(paint(crest, metal(gold, shine=(255, 240, 180))))
    r1 = curled_roof(4, W * 1.05, 0.0, zt + 0.12, zt + 0.48, curl=0.95, thick=0.06)
    r2 = curled_roof(4, W * 0.72, 0.0, zt + 0.5, zt + 0.86, curl=0.95, thick=0.05)
    gold_ = srgb(gold)
    dk = shaded((40, 30, 36), light=(110, 70, 70))
    body.append(paint(r1, lambda co, n, p: gold_ if co.z < zt + 0.17 else dk(co, n, p)))
    body.append(paint(r2, lambda co, n, p: gold_ if co.z < zt + 0.54 else dk(co, n, p)))
    body.append(paint(prim("cyl", r1=0.12, h=0.1, loc=(0, 0, zt + 0.47), seg=4, rot=(0, 0, math.pi / 4)), metal(gold)))
    # flame finial
    fin = lathe([(0.0, 0.0), (0.08, 0.04), (0.1, 0.12), (0.06, 0.24), (0.02, 0.32), (0.0, 0.36)], seg=12, loc=(0, 0, zt + 0.84))
    for v in fin.data.vertices:
        h = (v.co.z - zt - 0.84) / 0.36
        v.co.x += math.sin(h * 3.2) * 0.03 * h
    body.append(paint(fin, metal(gold, shine=(255, 240, 180))))
    for sx, sy in ((-1, -1), (1, 1)):
        body.append(tassel((sx * W * 0.62, sy * W * 0.62, zt + 0.14), length=0.4, r=0.065, colour=(214, 36, 46)))
    body.append(paint(lathe([(0.0, -0.16), (0.06, -0.12), (0.12, 0.0)], seg=4, loc=(0, 0, zb - 0.05)), metal(gold)))
    # gold scroll brackets at the top of each post and two crimson streamers flowing from the upper roof
    for sx in (-1, 1):
        for sy in (-1, 1):
            curl = [Vector((sx * (w2 + 0.06 + 0.1 * math.sin(u * 3)), sy * (w2 + 0.06 + 0.1 * math.sin(u * 3)), zt - 0.05 - 0.25 * u)) for u in [i / 10 for i in range(11)]]
            body.append(paint(tube(curl, 0.02, seg=5, taper=lambda t: 1 - 0.6 * t), metal(gold, shine=(255, 240, 180))))
    for k, (sx, sy) in enumerate(((1, -1), (-1, 1))):
        pts_ = [Vector((sx * 0.3 + sx * 0.05 * i, sy * 0.3 + sy * 0.05 * i, zt + 0.6 - 0.09 * i + 0.04 * math.sin(i * 0.9 + k))) for i in range(12)]
        st = ribbon(pts_, 0.09, thick=0.01)
        body.append(paint(st, lambda co, n, p: srgb((196, 30, 44)) if int((co.z - zt) * 30) % 4 else srgb((236, 196, 100))))
    light = Vector((0, 0, -0.05))
    GLOW_RGB = (255, 120, 84)
    dist = 5.6

elif kind == "Moonlit":
    silver, gold = (222, 226, 240), (238, 206, 120)
    cz = 0.0
    R = 0.62
    glow.append(paint(prim("uv", r=R * 0.82, u=32, v=18, loc=(0, 0, cz), smooth=True), vgrad((130, 100, 230), (246, 240, 255), cz - R, cz + R, mid=(200, 180, 255))))
    for k in range(3):
        a_ = k / 3 * TAU + 0.9
        glow.append(paint(prim("uv", r=0.06, u=12, v=8, loc=(math.cos(a_) * (R + 0.02), math.sin(a_) * (R + 0.02), cz + 0.18 * (k - 1)), smooth=True), flat((255, 250, 220))))
    glow.append(paint(star((0, 0, cz), 0.2, 0.08, thick=0.03), flat((255, 255, 255))))
    for k in range(3):
        body.append(paint(torus(R, 0.024, loc=(0, 0, cz), rot=(math.pi / 2, 0, k / 3 * math.pi), seg=48, rseg=6), metal(silver, shine=(255, 255, 255))))
    body.append(paint(torus(R + 0.01, 0.03, loc=(0, 0, cz), seg=48, rseg=6), metal(gold)))
    for z in (0.35, -0.35):
        rr = math.sqrt(R * R - z * z)
        body.append(paint(torus(rr, 0.016, loc=(0, 0, cz + z), seg=40, rseg=5), metal(silver)))
    # lotus cup under the cage
    petals = []
    for k in range(8):
        ang = k / 8 * TAU
        p = prim("uv", r=0.26, u=12, v=8, smooth=True)
        for v in p.data.vertices:
            v.co.y *= 0.55
            v.co.z *= 0.18
            v.co.z += 0.5 * (v.co.x / 0.26 + 1) ** 2 * 0.06
        p.rotation_euler = (0, -0.75, ang)
        p.location = (math.cos(ang) * 0.24, math.sin(ang) * 0.24, cz - R - 0.02)
        apply_tf(p)
        petals.append(p)
    lotus = N.join(petals, "lotus")
    w, pk = srgb((248, 244, 255)), srgb((200, 176, 236))
    paint(lotus, lambda co, n, p: mix(pk, w, min(1.0, max(0.0, (co.z - (cz - R - 0.1)) / 0.3))))
    body.append(lotus)
    body.append(paint(prim("uv", r=0.12, loc=(0, 0, cz - R - 0.08), u=12, v=8, smooth=True), metal(gold)))
    # crescent moon on top
    pts = []
    for i in range(25):
        t = i / 24
        ang = math.radians(200 + 220 * t)
        pts.append(Vector((math.cos(ang) * 0.22, 0, cz + R + 0.3 + math.sin(ang) * 0.22)))
    moon = tube(pts, 0.07, seg=10, taper=lambda t: 0.15 + 0.85 * math.sin(t * math.pi) ** 0.8, name="moon")
    for v in moon.data.vertices:
        v.co.y *= 0.5
    body.append(paint(moon, metal(gold, shine=(255, 246, 210))))
    body.append(paint(prim("cyl", r1=0.03, h=0.12, loc=(0, 0, cz + R + 0.05), seg=8), metal(gold)))
    body.append(paint(prim("uv", r=0.05, loc=(0, 0, cz + R + 0.12), u=10, v=6, smooth=True), metal(gold)))
    # three ribbons below, waving
    for k in range(3):
        ang = k / 3 * TAU + 0.5
        bx, by = math.cos(ang) * 0.1, math.sin(ang) * 0.1
        pts = [Vector((bx + math.sin(i * 0.7 + k) * 0.05, by, cz - R - 0.15 - i * 0.07)) for i in range(11)]
        rb = ribbon(pts, 0.12, thick=0.01)
        rb.rotation_euler = (0, 0, ang)
        apply_tf(rb)
        vio, lil = srgb((150, 110, 220)), srgb((214, 196, 255))
        paint(rb, lambda co, n, p, lil=lil, vio=vio: mix(lil, vio, min(1.0, max(0.0, (cz - R - 0.15 - co.z) / 0.7))))
        body.append(rb)
    # four star-tipped spires rising from the cage and small silver bells hung from the gold band
    for k in range(4):
        a_ = k / 4 * TAU + math.pi / 4
        base_ = Vector((math.cos(a_) * R * 0.62, math.sin(a_) * R * 0.62, cz + R * 0.78))
        tip = base_ + Vector((math.cos(a_) * 0.12, math.sin(a_) * 0.12, 0.3))
        body.append(paint(tube([base_, (base_ + tip) / 2 + Vector((0, 0, 0.03)), tip], 0.014, seg=5, taper=lambda t: 1 - 0.6 * t), metal(silver)))
        glow.append(paint(star(tuple(tip + Vector((0, 0, 0.04))), 0.055, 0.022, thick=0.015), flat((255, 246, 200))))
    for k in range(6):
        a_ = k / 6 * TAU
        bx, by = math.cos(a_) * (R + 0.01), math.sin(a_) * (R + 0.01)
        body.append(paint(prim("cyl", r1=0.004, h=0.08, loc=(bx, by, cz - 0.05), seg=4), metal(silver)))
        bell = lathe([(0.0, 0.045), (0.02, 0.04), (0.032, 0.012), (0.035, -0.012), (0.0, -0.015)][::-1], seg=10, loc=(bx, by, cz - 0.12))
        body.append(paint(bell, metal(silver, shine=(255, 255, 255))))
    light = Vector((0, 0, cz))
    GLOW_RGB = (196, 176, 255)
    dist = 5.0

else:
    raise SystemExit("unknown kind " + kind)

# ------------------------------------------------------------------------------------------------- preview and export
bodyob = N.join(body, "Lantern" + kind)
glowob = N.join(glow, "Lantern" + kind + "Glow")

# a glowing preview material on the glow mesh, a point light at its heart
gm = bpy.data.materials.new("glow")
gm.use_nodes = True
nt = gm.node_tree
for nd in list(nt.nodes):
    nt.nodes.remove(nd)
out = nt.nodes.new("ShaderNodeOutputMaterial")
em = nt.nodes.new("ShaderNodeEmission")
vc = nt.nodes.new("ShaderNodeVertexColor")
vc.layer_name = "Col"
gm_ = nt.nodes.new("ShaderNodeGamma")
gm_.inputs["Gamma"].default_value = 2.2
nt.links.new(vc.outputs["Color"], gm_.inputs["Color"])
nt.links.new(gm_.outputs["Color"], em.inputs[0])
em.inputs[1].default_value = 1.15
nt.links.new(em.outputs[0], out.inputs[0])
glowob.data.materials.append(gm)
bpy.ops.object.light_add(type="POINT", location=light)
pl = bpy.context.object
pl.data.energy = 60 if dist and dist > 4.5 else 25
pl.data.color = srgb(GLOW_RGB)
pl.data.shadow_soft_size = 0.2

lo = min((bodyob.matrix_world @ Vector(c)).z for c in bodyob.bound_box)
paths = N.render([bodyob, glowob], outdir, "Lantern%s_%s" % (kind, TAG), views=((30, 12), (120, 22), (210, 8)), size=(640, 640), ground=False, dist=dist)
print("RENDERED", paths)

if EXPORT:
    lx, ly, lz = light.x, light.z, -light.y
    extra = {"light": "Vector3.new(%.2f, %.2f, %.2f)" % (lx, ly, lz), "glow": "Color3.fromRGB(%d, %d, %d)" % GLOW_RGB, "glowAlpha": "%.2f" % GLOW_ALPHA}
    for ob, name in ((bodyob, "Lantern" + kind), (glowob, "Lantern" + kind + "Glow")):
        path = os.path.join(ROOT, "src", "shared", "Meshes", name + ".luau")
        nv, nt_ = N.export_luau(ob, path, name, origin=(0, 0, 0), quant=4, sharp=40, extra=extra if ob is bodyob else None)
        print("EXPORT", name, nv, nt_, os.path.getsize(path))
