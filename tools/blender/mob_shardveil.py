"""Shardveil: the Starglass Orrery's monster (DUNGEON.md "Redesign v2", new monsters).

A dancer of moonglass that lives in mirrors. Where a face should be there is an oval hand mirror in a silver frame,
two thin violet slits of light for eyes; a crown of glass shards floats behind it like a broken halo. The body is
faceted glass, pale lavender going clear toward the edges, bound at the waist with silver filigree; instead of legs a
skirt of long hanging shards that chime as it drifts. Slender arms end in blade fingers, and a celestial maiden's
ribbon (hagoromo) loops behind it and trails from its wrists.

References: the tennyo / hagoromo celestial maidens of Japanese art (the ribbon that lets them fly); Genshin's
abyss heralds and the crystal "Ruin" constructs for faceted bodies; the Snow Queen's mirror shards; Art Nouveau
silverwork (the filigree). It fights with glass shard rain and by slipping into the hall's mirror statues.

Pieces in their bone frames (joint at the origin), facing Blender +Y (Roblox -Z):
Body (the root: torso and shard skirt), Head (the mirror mask and hair), Halo (the floating shard crown),
ArmL / ArmR, Ribbon (the hagoromo loop).

    blender -b -P tools/blender/mob_shardveil.py -- <outdir> [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix
import nimlib as N
import anime as S

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

GLASS = N.rgb(156, 142, 236)
GLASS_D = N.rgb(64, 52, 146)
GLASS_L = N.rgb(214, 222, 255)
SILVER = N.rgb(218, 224, 242)
SILVER_S = N.rgb(120, 126, 176)
VIOLET = N.rgb(170, 120, 240)
ROSE = N.rgb(246, 186, 222)
NIGHT = N.rgb(24, 22, 54)
rr = random.Random(17)

J = {
    "Body": Vector((0, 0, 0)),
    "Head": Vector((0, 0.05, 1.62)),
    "Halo": Vector((0, -0.42, 1.85)),
    "ArmL": Vector((-0.52, 0.0, 1.18)),
    "ArmR": Vector((0.52, 0.0, 1.18)),
    "Ribbon": Vector((0, -0.32, 1.05)),
}
pieces = {k: [] for k in J}
glows = {k: [] for k in J}


def glass_col(p, n, fi, mi):
    """Faceted glass in anime bands: facets facing up and toward the viewer catch pale light, the rest deepen."""
    k = 0.5 + 0.5 * n.z
    side = abs(n.x)
    c = N.mix(GLASS_D, GLASS, 0.4 + 0.6 * k)
    if n.z > 0.55:
        c = N.mix(c, GLASS_L, 0.55)
    if side > 0.8:
        c = N.mix(c, VIOLET, 0.25)
    return c


def facet_lathe(profile, segs, at, painter=glass_col, name="glass", twist=0.0):
    """A lathe with few sides and each ring turned a little: a cut-crystal look."""
    bm = bmesh.new()
    rings = []
    for j, (r, h) in enumerate(profile):
        off = twist * j
        rings.append([bm.verts.new((at.x + math.cos(2 * math.pi * i / segs + off) * r, at.y + math.sin(2 * math.pi * i / segs + off) * r * 0.72, at.z + h)) for i in range(segs)])
    for j in range(len(rings) - 1):
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    if profile[0][0] > 0.02:
        bm.faces.new(list(reversed(rings[0])))
    if profile[-1][0] > 0.02:
        bm.faces.new(rings[-1])
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return S.obj(bm, name, painter)


def shard(base, direction, length, width, thick=0.06, painter=glass_col, name="shard", roll=0.0):
    """A long pointed glass shard: a flat diamond prism from base toward direction."""
    d = direction.normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = Vector((1, 0, 0))
    side.normalize()
    side = Matrix.Rotation(roll, 3, d) @ side
    nrm = side.cross(d).normalized()
    bm = bmesh.new()
    tip = bm.verts.new(base + d * length)
    root = bm.verts.new(base - d * length * 0.08)
    mid = base + d * length * 0.32
    l = bm.verts.new(mid - side * width)
    r = bm.verts.new(mid + side * width)
    f = bm.verts.new(mid + nrm * thick)
    b = bm.verts.new(mid - nrm * thick)
    for (a, c) in ((l, f), (f, r), (r, b), (b, l)):
        bm.faces.new((root, a, c))
        bm.faces.new((tip, c, a))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return S.obj(bm, name, painter)


def edge_glow(points, w=0.014):
    return S.sweep(points, [(-w, -w), (w, -w), (w, w), (-w, w)], S.flat((1, 1, 1)), name="edge")


# ---------------------------------------------------------------------------------------------------------------
# Body: a faceted glass bust (ribs to shoulders), a silver filigree girdle, and the skirt of hanging shards
O = Vector((0, 0, 0))
pieces["Body"].append(facet_lathe([(0.12, -0.15), (0.34, 0.0), (0.3, 0.35), (0.38, 0.75), (0.48, 1.05), (0.42, 1.25), (0.2, 1.4), (0.12, 1.5)], 8, O, name="torso", twist=0.12))
# a collarbone of silver and a violet heart-gem
pieces["Body"].append(S.sweep([Vector((-0.42, 0.05, 1.22)), Vector((-0.2, -0.2, 1.3)), Vector((0, -0.26, 1.24)), Vector((0.2, -0.2, 1.3)), Vector((0.42, 0.05, 1.22))], [(-0.04, -0.03), (0.04, -0.03), (0.04, 0.03), (-0.04, 0.03)], S.flat(SILVER), name="collar"))
glows["Body"].append(S.lathe([(0.01, -0.12), (0.09, -0.05), (0.1, 0.0), (0.09, 0.05), (0.01, 0.12)], 6, S.flat((1, 1, 1)), at=Vector((0, -0.33, 0.85)), name="heart", closed=False))
# shoulder guards: fans of three shards over each shoulder, and glowing seams down the torso's facets
for sgn in (-1, 1):
    for f in range(3):
        d = Vector((sgn * (0.6 + 0.25 * f), -0.1 + 0.1 * f, 0.55 - 0.3 * f))
        pieces["Body"].append(shard(Vector((sgn * 0.4, 0.0, 1.2)), d, 0.5 - 0.08 * f, 0.1, thick=0.04, roll=0.4 * sgn))
for sgn in (-1, 1):
    glows["Body"].append(edge_glow([Vector((sgn * 0.13, -0.3, 0.1)), Vector((sgn * 0.2, -0.33, 0.6)), Vector((sgn * 0.1, -0.33, 0.85))], 0.012))
# the girdle: a silver band with whiplash scrolls hanging from it
pieces["Body"].append(S.lathe([(0.36, 0.0), (0.4, 0.06), (0.36, 0.12)], 16, S.flat(SILVER), at=Vector((0, 0, 0.02)), name="girdle"))
for i in range(6):
    a = 2 * math.pi * i / 6 + 0.26
    p0 = Vector((math.cos(a) * 0.4, math.sin(a) * 0.29, 0.02))
    pts = [p0]
    for j in range(1, 10):
        t = j / 9
        ang = 2.4 * t ** 2 * math.pi
        pts.append(p0 + Vector((math.cos(a), math.sin(a) * 0.72, 0)) * (0.18 * math.sin(ang)) + Vector((0, 0, -0.42 * t + 0.08 * (1 - math.cos(ang)))))
    pieces["Body"].append(S.sweep(pts, [(-0.025, -0.025), (0.025, -0.025), (0.025, 0.025), (-0.025, 0.025)], S.flat(SILVER), name="scroll"))
# the shard skirt: three rings of long shards, each a little longer and wider out, hanging and flaring
for ring, (n, r0, length, width, flare) in enumerate(((10, 0.3, 1.5, 0.16, 0.25), (12, 0.38, 2.0, 0.19, 0.42), (14, 0.46, 2.35, 0.17, 0.6))):
    for i in range(n):
        a = 2 * math.pi * (i + 0.5 * ring) / n + rr.uniform(-0.08, 0.08)
        base = Vector((math.cos(a) * r0, math.sin(a) * r0 * 0.75, -0.1 - 0.08 * ring))
        d = Vector((math.cos(a) * flare, math.sin(a) * flare * 0.75, -1.0))
        L_ = length * rr.uniform(0.8, 1.08) * (0.85 if abs(math.sin(a)) > 0.8 and math.sin(a) < 0 else 1.0)
        pieces["Body"].append(shard(base, d, L_, width, painter=glass_col, roll=rr.uniform(-0.3, 0.3)))
        if (i + ring) % 3 == 0:
            tip = base + d.normalized() * L_
            glows["Body"].append(edge_glow([base + d.normalized() * L_ * 0.35, tip]))
# a few small shards drifting below (they hang free, a little apart)
for i in range(5):
    a = rr.uniform(0, 2 * math.pi)
    base = Vector((math.cos(a) * 0.5, math.sin(a) * 0.4, -2.35 - rr.uniform(0, 0.4)))
    pieces["Body"].append(shard(base, Vector((0, 0, -1)), rr.uniform(0.3, 0.5), 0.07))

# ---------------------------------------------------------------------------------------------------------------
# Head: a neck, the oval mirror mask (silver frame, night glass, violet eye slits), hair of long glass ribbons
H = Vector((0, 0, 0))
pieces["Head"].append(facet_lathe([(0.12, -0.25), (0.11, 0.0), (0.0, 0.05)], 6, H + Vector((0, 0, -0.05)), name="neck"))
# the back of the head: a smooth glass skull
pieces["Head"].append(S.lathe([(0.01, -0.05), (0.24, 0.02), (0.3, 0.22), (0.27, 0.45), (0.15, 0.6), (0.01, 0.64)], 14, S.cel(GLASS, GLASS_D, GLASS_L, scale=0.6), at=H + Vector((0, 0.06, 0)), name="skull", closed=False))
# the mask: an oval mirror tilted a touch down, its face toward +y
mc = H + Vector((0, 0.33, 0.3))
n = 22
rx, rz = 0.3, 0.4
ring = [mc + Vector((math.cos(2 * math.pi * i / n) * rx, 0, math.sin(2 * math.pi * i / n) * rz)) for i in range(n)]
pieces["Head"].append(S.sweep(ring, [(-0.035, -0.03), (0.035, -0.03), (0.035, 0.03), (-0.035, 0.03)], S.flat(SILVER), name="maskrim", closed=True, up=Vector((0, 1, 0))))
bm = bmesh.new()
vs = [bm.verts.new(mc + Vector((math.cos(2 * math.pi * i / n) * (rx - 0.03), 0.02, math.sin(2 * math.pi * i / n) * (rz - 0.03)))) for i in range(n)]
cen = bm.verts.new(mc + Vector((0, 0.04, 0)))
for i in range(n):
    bm.faces.new((cen, vs[(i + 1) % n], vs[i]))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def mask_col(p, nn, fi, mi):
    h = (p.z - (mc.z - rz)) / (2 * rz)
    if 0.62 < h < 0.72:
        return N.mix(GLASS_L, (1, 1, 1), 0.4)
    return N.mix(NIGHT, N.rgb(120, 110, 200), h * 0.9)


pieces["Head"].append(S.obj(bm, "mask", mask_col))
# eye slits: two thin crescents of violet light, a small tear-shard under the left one
for sgn in (-1, 1):
    bme = bmesh.new()
    pts_o = [mc + Vector((sgn * 0.12 + math.cos(t) * 0.09, 0.06, 0.06 + math.sin(t) * 0.035)) for t in [math.pi * i / 8 for i in range(9)]]
    pts_i = [mc + Vector((sgn * 0.12 + math.cos(t) * 0.09, 0.06, 0.06 + math.sin(t) * 0.012)) for t in [math.pi * i / 8 for i in range(9)]]
    vo = [bme.verts.new(p) for p in pts_o]
    vi = [bme.verts.new(p) for p in pts_i]
    for i in range(8):
        bme.faces.new((vi[i], vi[i + 1], vo[i + 1], vo[i]))
    glows["Head"].append(S.glow_obj(bme))
glows["Head"].append(S.lathe([(0.01, -0.06), (0.025, 0.0), (0.01, 0.02)], 4, S.flat((1, 1, 1)), at=mc + Vector((-0.13, 0.06, -0.05)), name="tear", closed=False))
# frame ornament: silver crescent horns curling up from the mask's sides
for sgn in (-1, 1):
    pts = [mc + Vector((sgn * (rx + 0.02), 0, 0.05))]
    for j in range(1, 11):
        t = j / 10
        ang = t * 1.7 * math.pi
        pts.append(mc + Vector((sgn * (rx + 0.06 + 0.12 * math.sin(ang * 0.6)), -0.03 * t, 0.05 + 0.5 * t - 0.12 * math.sin(ang) * t)))
    pieces["Head"].append(S.sweep(pts, [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)], S.flat(SILVER), name="horn"))
# hair: six long ribbons of glass from the crown, falling back and down past the shoulders, rose at the tips
for i in range(6):
    a = math.pi * (0.15 + 0.7 * i / 5)
    root = H + Vector((math.cos(a) * 0.26, -0.05 + 0.08 * math.sin(a * 2), 0.5))
    pts = []
    for j in range(12):
        t = j / 11
        sway = 0.12 * math.sin(t * 3.2 + i)
        pts.append(root + Vector((math.cos(a) * (0.05 + 0.35 * t) + sway, -0.28 - 0.5 * t, -1.7 * t ** 1.2)))
    w0 = 0.09
    bmh = bmesh.new()
    rows = []
    for j, p in enumerate(pts):
        t = j / 11
        w = w0 * (1 - 0.6 * t) + 0.03
        side = Vector((math.cos(a), 0, 0)).normalized() if abs(math.cos(a)) > 0.2 else Vector((1, 0, 0))
        rows.append((bmh.verts.new(p - side * w), bmh.verts.new(p + side * w)))
    for j in range(11):
        bmh.faces.new((rows[j][0], rows[j][1], rows[j + 1][1], rows[j + 1][0]))
    tipcol = lambda p_, n_, f_, m_, z0=root.z: N.mix(GLASS, ROSE, max(0.0, min(1.0, (z0 - p_.z) / 1.6)))
    pieces["Head"].append(S.obj(bmh, "hair", tipcol))

# ---------------------------------------------------------------------------------------------------------------
# Halo: a broken crown of shards floating in a ring behind the head, points outward, a thin violet circle threading
# them
for i in range(11):
    a = 2 * math.pi * i / 11 + math.pi / 2
    if i in (5,):
        continue  # the broken gap, low on the left
    c = Vector((math.cos(a) * 0.62, 0, math.sin(a) * 0.62))
    d = Vector((math.cos(a), 0, math.sin(a)))
    L_ = 0.34 + (0.18 if i % 2 == 0 else 0.0) + (0.2 if i == 0 else 0.0)
    pieces["Halo"].append(shard(c, d, L_, 0.08, thick=0.03))
glows["Halo"].append(S.glow_obj(S.strip_arc(0, 0, 0.6, 0.016, 0, 2 * math.pi, 0, steps=40)))
# the strip is flat in XY: turn it upright (into the XZ plane)
glows["Halo"][-1].matrix_world = Matrix.Rotation(math.pi / 2, 4, "X") @ glows["Halo"][-1].matrix_world

# ---------------------------------------------------------------------------------------------------------------
# Arms: glass from shoulder to wrist (a faceted taper), a silver bracelet, five blade fingers fanned out
for k, sgn in (("ArmL", -1), ("ArmR", 1)):
    sh = Vector((0, 0, 0))
    el = Vector((sgn * 0.35, 0.18, -0.55))
    wr = Vector((sgn * 0.55, 0.45, -0.95))
    for (p, q, r0, r1) in ((sh, el, 0.12, 0.09), (el, wr, 0.09, 0.065)):
        d = q - p
        L_ = d.length
        ob = facet_lathe([(r0, 0.0), (r1 * 1.1, L_ * 0.5), (r1, L_)], 6, Vector((0, 0, 0)), name="arm")
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        ob.matrix_world = Matrix.Translation(p) @ rot
        pieces[k].append(ob)
    pieces[k].append(S.lathe([(0.1, -0.04), (0.12, 0.0), (0.1, 0.04)], 10, S.flat(SILVER), at=Vector((0, 0, 0)), name="bracelet"))
    pieces[k][-1].matrix_world = Matrix.Translation(wr - (wr - el).normalized() * 0.05) @ Vector((0, 0, 1)).rotation_difference((wr - el).normalized()).to_matrix().to_4x4()
    hand_d = (wr - el).normalized()
    for f in range(5):
        spread = (f - 2) * 0.22
        d = Matrix.Rotation(spread * sgn, 3, Vector((0, 1, 0))) @ hand_d
        d = (d + Vector((0, 0, -0.15))).normalized()
        pieces[k].append(shard(wr, d, 0.42 + 0.08 * (2 - abs(f - 2)), 0.035, thick=0.018))
    glows[k].append(edge_glow([wr + hand_d * 0.05, wr + hand_d * 0.48], 0.014))

# ---------------------------------------------------------------------------------------------------------------
# Ribbon: the hagoromo. A wide loop arching high behind the shoulders, its two long ends falling and curling below
# the skirt; pale rose shading to violet, a glowing hem
pts, ups = [], []
for j in range(41):
    t = j / 40
    u = -1 + 2 * t
    if abs(u) < 0.55:
        x = u / 0.55 * 1.15
        z = 0.55 + 0.75 * math.cos(u / 0.55 * math.pi / 2)
        y = -0.15 - 0.2 * math.cos(u / 0.55 * math.pi / 2)
    else:
        f = (abs(u) - 0.55) / 0.45
        x = math.copysign(1.15 + 0.35 * math.sin(f * math.pi * 1.25), u)
        z = 0.55 - 3.0 * f
        y = -0.15 + 0.45 * math.sin(f * math.pi * 1.6)
    pts.append(Vector((x, y, z)))
ws = [0.2 - 0.07 * abs(-1 + 2 * j / 40) for j in range(41)]
bmr = bmesh.new()
rows = []
hem = []
for j, p in enumerate(pts):
    a = pts[max(0, j - 1)]
    b = pts[min(40, j + 1)]
    t = (b - a).normalized()
    side = t.cross(Vector((0, 1, 0)))
    if side.length < 1e-3:
        side = Vector((0, 0, 1))
    side.normalize()
    rows.append((bmr.verts.new(p - side * ws[j]), bmr.verts.new(p + side * ws[j])))
    hem.append(p + side * ws[j])
for j in range(40):
    bmr.faces.new((rows[j][0], rows[j][1], rows[j + 1][1], rows[j + 1][0]))
pieces["Ribbon"].append(S.obj(bmr, "hagoromo", lambda p, n, f, m: N.mix(ROSE, VIOLET, max(0.0, min(1.0, (0.9 - p.z) / 3.2)))))
glows["Ribbon"].append(edge_glow(hem, 0.01))

print("pieces", {k: len(v) for k, v in pieces.items()})
tri = sum(sum(len(pl.vertices) - 2 for pl in o.data.polygons) for v in pieces.values() for o in v)
print("TOTAL TRIS", tri)

if meshdir:
    for k in J:
        nm = "Shardveil" + k
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(pieces[k]))
        print("piece", nm, v, "verts", t, "tris", size)
        if glows[k]:
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + "Glow.luau"), nm + "Glow", S._tris_of(glows[k]))
            print("glow", nm, t, "tris", size)

if do_render:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, 2.6))
    for k, off in J.items():
        for ob in pieces[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allp.append(ob)
        for ob in glows[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(34, 30, 70)))
    allp.append(g)
    c = Vector((0, 0, 3.2))
    views = [("front", c + Vector((1.5, 7.5, 0.6)), c), ("side", c + Vector((7.5, 1.0, 0.4)), c), ("back", c + Vector((-3.0, -7.0, 1.0)), c), ("face", c + Vector((0.4, 3.2, 1.2)), c + Vector((0, 0, 1.6)))]
    S.render_set(allp, {"violet": (allg, (0.78, 0.6, 1.0))}, outdir, "shardveil", views, size=(720, 720),
                 lights=[((4, 6, 8), (0.85, 0.9, 1.0), 2200, 2), ((-5, -3, 5), (0.6, 0.5, 1.0), 900, 2), ((0, 3, 1), (0.8, 0.6, 1.0), 400, 2)], world=0.7, lens=40)
