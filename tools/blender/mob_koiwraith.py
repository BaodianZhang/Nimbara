"""Koi Wraith: the Tidewheel Cistern's monster (DUNGEON.md "Redesign v2", new monsters).

The ghost of a great temple koi: a porcelain body with kohaku vermillion patches and showa ink flecks, every scale
outlined in thin gold, moon-cyan eyes, long gold barbels, and fins that have become spirit veils, wide translucent
ribbons that trail and glow. Toward the tail the body thins into light. It lives under the water and leaps at
whoever stands near the edge (the server's Koi brain), and it lies stranded for a moment where it lands.

References: kohaku/showa koi patterns and scale rows; the yurei ghost in ukiyo-e (the body fading away below);
Genshin's Oceanid water creatures for the glowing fins; Spirited Away's river spirit for the flowing ribbons.

Pieces in their bone frames (joint at the origin), facing Blender +Y (Roblox -Z):
Body (the root), Head, Tail (the rear body and tail fan, it sweeps), FinL/FinR (pectoral veils), Veil (dorsal).

    blender -b -P tools/blender/mob_koiwraith.py -- <outdir> [render] [export <meshdir>]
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

PORC = N.rgb(246, 242, 236)
PORC_SH = N.rgb(196, 200, 222)
VERM = N.rgb(230, 82, 54)
VERM_D = N.rgb(176, 46, 50)
INK = N.rgb(28, 26, 48)
GOLD = S.GOLD
VEIL = N.rgb(170, 220, 255)
rr = random.Random(5)

J = {
    "Body": Vector((0, 0, 0)),
    "Head": Vector((0, 1.5, 0.05)),
    "Tail": Vector((0, -1.5, 0)),
    "FinL": Vector((-0.75, 0.75, -0.35)),
    "FinR": Vector((0.75, 0.75, -0.35)),
    "Veil": Vector((0, 0.2, 0.85)),
}
pieces = {k: [] for k in J}
glows = {k: [] for k in J}

# the spine (body frame): from the snout (y 3.1) to the tail root (y -3.2), a gentle S so it reads alive
LEN_F, LEN_B = 3.1, -3.4


def width(y):
    """half width and half height of the body at y (a koi: blunt head, deep shoulders, a long taper)."""
    t = (LEN_F - y) / (LEN_F - LEN_B)  # 0 snout .. 1 tail root
    w = 0.95 * math.sin(math.pi * min(1, (t + 0.06) / 1.0)) ** 0.55 * (1 - 0.55 * t) + 0.08
    h = 1.08 * math.sin(math.pi * min(1, (t + 0.05) / 1.0)) ** 0.5 * (1 - 0.45 * t) + 0.1
    return w, h


# patches: a few vermillion blobs on the back (kohaku), ink flecks (showa)
PATCH = [(1.9, 0.2, 0.75), (0.4, -0.3, 0.95), (-1.3, 0.25, 0.7), (2.75, 0.0, 0.45)]
FLECK = [(rr.uniform(-2.6, 2.4), rr.uniform(-0.7, 0.7), rr.uniform(0.08, 0.18)) for _ in range(7)]


def body_col(p, n, fi, mi):
    # p in the body frame (before moving to the joint)
    y, x, z = p.y, p.x, p.z
    w, h = width(y)
    # scales: a scallop pattern in rows along the body; rims drawn darker gold
    u = y * 4.2
    v = math.atan2(z, x) * 4.0 + (0.5 if int(math.floor(u)) % 2 else 0.0)
    fu, fv = u - math.floor(u), v - math.floor(v)
    # a scale's curved rear edge: the scallop where the next row overlaps it
    rim = fu < 0.16 + 0.22 * (1 - math.sin(math.pi * fv))
    c = PORC
    if z > 0.0:
        for (py, px, pr) in PATCH:
            if math.hypot((y - py) / 1.3, x - px) < pr:
                c = VERM
        for (py, px, pr) in FLECK:
            if math.hypot(y - py, x - px) < pr:
                c = INK
    if z < -0.35 * h:
        c = N.mix(c, PORC_SH, 0.55)  # the belly in shade
    if rim and c is not INK:
        c = N.mix(c, GOLD if c is PORC else VERM_D, 0.28)
    if n.z > 0.6:
        c = N.mix(c, (1, 1, 1), 0.25)
    return c


def loft(y0, y1, steps, K=40, fade=False):
    """The body between y0 and y1 (y0 > y1), elliptical rings with a slight S bend."""
    bm = bmesh.new()
    rows = []
    for s in range(steps + 1):
        y = y0 + (y1 - y0) * s / steps
        w, h = width(y)
        cx = 0.12 * math.sin(y * 0.8)
        ring = []
        for q in range(K):
            a = 2 * math.pi * q / K
            # a flatter belly, a ridge along the back
            zz = math.sin(a) * h * (1.0 if math.sin(a) > 0 else 0.8)
            ring.append(bm.verts.new((cx + math.cos(a) * w, y, zz)))
        rows.append(ring)
    for s in range(steps):
        for q in range(K):
            k = (q + 1) % K
            bm.faces.new((rows[s][q], rows[s + 1][q], rows[s + 1][k], rows[s][k]))
    return bm, rows


def ribbon(points, widths, up, name, col=None, glow=False):
    """A fin veil: a strip along points, its width along `up`-ish, two-sided."""
    bm = bmesh.new()
    for i in range(len(points) - 1):
        a, b = points[i], points[i + 1]
        wa, wb = widths[i], widths[i + 1]
        S.quad(bm, a, b, b + up[i + 1] * wb, a + up[i] * wa)
        S.quad(bm, a + up[i] * wa + Vector((0, 0, 0.001)), b + up[i + 1] * wb + Vector((0, 0, 0.001)), b + Vector((0, 0, 0.001)), a + Vector((0, 0, 0.001)))
    if glow:
        return S.glow_obj(bm, name)
    return S.obj(bm, name, col or S.flat(VEIL))


# --- Body: the middle of the fish, y 1.5 .. -1.5 (its joint at the origin) ------------------------------------
bm, rows = loft(1.55, -1.55, 40)
b = N.obj_from_bmesh(bm, "body")
N.paint_flat(b, body_col)
pieces["Body"].append(b)
# a gold line along the lateral line, both sides
for sgn in (-1, 1):
    pts = []
    for s in range(13):
        y = 1.5 - 3.0 * s / 12
        w, h = width(y)
        pts.append(Vector((sgn * (w + 0.01) + 0.12 * math.sin(y * 0.8), y, 0.05 * h)))
    pieces["Body"].append(S.sweep(pts, [(-0.012, -0.025), (0.012, -0.025), (0.012, 0.025), (-0.012, 0.025)], S.flat(GOLD), name="lateral"))
# the pelvic fins: small paired veils under the belly
for sgn in (-1, 1):
    base = Vector((sgn * 0.45, -0.6, -0.75))
    pts = [base + Vector((sgn * 0.25 * i, -0.45 * i, -0.18 * i)) for i in range(5)]
    up = [Vector((0, 0.5, -0.2)).normalized()] * 5
    pieces["Body"].append(ribbon(pts, [0.45, 0.55, 0.5, 0.38, 0.2], up, "pelvic", S.flat(N.mix(VEIL, PORC, 0.4))))

# --- Head: snout, mouth, eyes, barbels (joint at y 1.5) -----------------------------------------------------------
JH = J["Head"]
bm, rows = loft(LEN_F + 0.05, 1.45, 22)
# close the snout: a cap ring to a point, the mouth a dark round opening
tip = bm.verts.new((0.12 * math.sin(LEN_F * 0.8), LEN_F + 0.18, -0.05))
for q in range(40):
    bm.faces.new((rows[0][(q + 1) % 40], rows[0][q], tip))
for v in bm.verts:
    v.co -= JH
h = N.obj_from_bmesh(bm, "head")


def head_col(p, n, fi, mi):
    q = p + JH
    c = body_col(q, n, fi, mi)
    # a vermillion crown (tancho) on top of the head, the snout porcelain, a dark lip line
    if q.z > 0.35 and math.hypot(q.y - 2.35, q.x) < 0.5:
        c = VERM
    if q.y > LEN_F + 0.02 and abs(q.z + 0.05) < 0.12 and abs(q.x) < 0.14:
        c = INK
    return c


N.paint_flat(h, head_col)
pieces["Head"].append(h)
for sgn in (-1, 1):
    # eyes: a gold ring with a glowing cyan iris, set on the head's side
    y = 2.45
    w, hh = width(y)
    e = Vector((sgn * (w + 0.02) + 0.12 * math.sin(y * 0.8), y, 0.22)) - JH
    pieces["Head"].append(S.lathe([(0.01, -0.06), (0.34, -0.02), (0.38, 0.06), (0.28, 0.12)], 14, S.flat(GOLD), at=Vector((0, 0, 0)), name="eyering", closed=False))
    ob = pieces["Head"][-1]
    ob.rotation_euler = (0, sgn * math.pi / 2, 0)
    ob.location = e
    iris = S.lathe([(0.01, 0.0), (0.27, 0.05), (0.15, 0.16), (0.01, 0.2)], 14, S.flat((1, 1, 1)), name="iris")
    iris.rotation_euler = (0, sgn * math.pi / 2, 0)
    iris.location = e + Vector((sgn * 0.04, 0, 0))
    glows["Head"].append(iris)
    # barbels: two long gold whiskers from the mouth corners, curling back
    pts = [Vector((sgn * 0.25, LEN_F - 0.05, -0.15)) - JH]
    for i in range(1, 9):
        t = i / 8
        pts.append(Vector((sgn * (0.25 + 0.7 * t), LEN_F - 0.05 - 1.0 * t + 0.3 * t * t, -0.15 - 0.55 * t + 0.35 * t * t)) - JH)
    pieces["Head"].append(S.sweep(pts, [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat(GOLD), name="barbel"))
    glows["Head"].append(S.lathe([(0.01, -0.06), (0.07, 0.0), (0.01, 0.06)], 6, S.flat((1, 1, 1)), at=pts[-1], name="barbeltip"))
    # gill covers: a gold crescent line
    gp = []
    for i in range(8):
        a = -1.0 + 2.0 * i / 7
        y = 1.75 + 0.18 * math.cos(a)
        w, hh = width(y)
        gp.append(Vector((sgn * (w + 0.02), y, math.sin(a) * hh * 0.7)) - JH)
    pieces["Head"].append(S.sweep(gp, [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)], S.flat(GOLD), name="gill"))

# --- Tail: the rear body thinning to light, and the great tail fan (joint at y -1.5) ------------------------------
JT = J["Tail"]
bm, rows = loft(-1.45, LEN_B, 26)
for v in bm.verts:
    v.co -= JT
tb = N.obj_from_bmesh(bm, "tailbody")


def tail_col(p, n, fi, mi):
    q = p + JT
    c = body_col(q, n, fi, mi)
    # the yurei fade: toward the tail root the porcelain goes to pale spirit blue
    t = max(0.0, min(1.0, (-q.y - 1.9) / 1.5))
    return N.mix(c, VEIL, t * 0.7)


N.paint_flat(tb, tail_col)
pieces["Tail"].append(tb)
# the tail fan: two great lobes of veil, wide and long, ribbed in gold, glowing at the edges
root = Vector((0.12 * math.sin(LEN_B * 0.8), LEN_B + 0.05, 0.0)) - JT
for sgn in (-1, 1):
    pts, ws, ups = [], [], []
    for i in range(10):
        t = i / 9
        pts.append(root + Vector((0.25 * math.sin(t * 2.4) * sgn * 0.4, -2.6 * t, sgn * (0.05 + 0.2 * t))))
        ws.append(0.25 + 1.5 * math.sin(math.pi * min(1, t * 0.85 + 0.1)) ** 0.8 * (1 - 0.25 * t))
        ups.append(Vector((0, -0.25 * t, sgn)).normalized())
    pieces["Tail"].append(ribbon(pts, ws, ups, "tailfan", S.flat(N.mix(VEIL, PORC, 0.35 if sgn > 0 else 0.15))))
    # the fan's glowing trailing edge and gold ribs
    edge = [pts[i] + ups[i] * ws[i] for i in range(10)]
    glows["Tail"].append(S.sweep(edge, [(-0.018, -0.018), (0.018, -0.018), (0.018, 0.018), (-0.018, 0.018)], S.flat((1, 1, 1)), name="fanedge"))
    for k in range(1, 5):
        f = k / 5
        rib = [pts[i] + ups[i] * ws[i] * f for i in range(0, 10, 2)]
        pieces["Tail"].append(S.sweep(rib, [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(GOLD), name="fanrib"))
# a vermillion streak on the upper lobe (a koi's tail markings)
pts = [root + Vector((0, -0.4 - 0.4 * i, 0.4 + 0.25 * i)) for i in range(5)]
pieces["Tail"].append(ribbon(pts, [0.15, 0.3, 0.35, 0.3, 0.15], [Vector((0, 0, 1))] * 5, "tailmark", S.flat(VERM)))

# --- pectoral fins: long spirit veils that sweep like sleeves ----------------------------------------------------
for name, sgn in (("FinL", -1), ("FinR", 1)):
    pts, ws, ups = [], [], []
    for i in range(10):
        t = i / 9
        pts.append(Vector((sgn * (0.1 + 1.9 * t), -0.8 * t * t - 0.2 * t, -0.25 * t - 0.4 * t * t)))
        ws.append(0.2 + 1.0 * math.sin(math.pi * min(1, t * 0.9 + 0.08)) ** 0.7)
        ups.append(Vector((0, -1, 0.15)).normalized())
    pieces[name].append(ribbon(pts, ws, ups, "pectoral", S.flat(N.mix(VEIL, PORC, 0.25))))
    edge = [pts[i] + ups[i] * ws[i] for i in range(10)]
    glows[name].append(S.sweep(edge, [(-0.018, -0.018), (0.018, -0.018), (0.018, 0.018), (-0.018, 0.018)], S.flat((1, 1, 1)), name="finedge"))
    for k in (0.35, 0.7):
        rib = [pts[i] + ups[i] * ws[i] * k for i in range(0, 10, 3)]
        pieces[name].append(S.sweep(rib, [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(GOLD), name="finrib"))

# --- the dorsal veil: a tall flowing crest along the back that trails off behind like a banner ------------------
pts, ws, ups = [], [], []
for i in range(14):
    t = i / 13
    y = 1.1 - 4.2 * t
    w, hh = width(y + J["Veil"].y)
    pts.append(Vector((0.12 * math.sin((y + J["Veil"].y) * 0.8), y, hh - J["Veil"].z - 0.05 + (-0.3 * t * t))))
    ws.append(0.12 + 0.72 * math.sin(math.pi * min(1, t * 0.8 + 0.1)) ** 0.6)
    ups.append(Vector((0, -0.55 * t, 1)).normalized())
pieces["Veil"].append(ribbon(pts, ws, ups, "dorsal", S.flat(N.mix(VEIL, PORC, 0.3))))
edge = [pts[i] + ups[i] * ws[i] for i in range(14)]
glows["Veil"].append(S.sweep(edge, [(-0.018, -0.018), (0.018, -0.018), (0.018, 0.018), (-0.018, 0.018)], S.flat((1, 1, 1)), name="dorsaledge"))
for k in range(2, 13, 2):
    pieces["Veil"].append(S.sweep([pts[k], pts[k] + ups[k] * ws[k] * 0.92], [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(GOLD), name="dorsalrib"))

print("pieces", {k: len(v) for k, v in pieces.items()})

if meshdir:
    for k in J:
        nm = "KoiWraith" + k
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(pieces[k]))
        print("piece", nm, v, "verts", t, "tris", size)
        if glows[k]:
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + "Glow.luau"), nm + "Glow", S._tris_of(glows[k]))
            print("glow", nm, t, "tris", size)

if do_render:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, 3.0)) @ Matrix.Rotation(0.25, 4, "X")
    for k, off in J.items():
        for ob in pieces[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allp.append(ob)
        for ob in glows[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(30, 110, 124)))
    allp.append(g)
    c = Vector((0, 0, 3.0))
    views = [("side", c + Vector((9.5, 0.5, 1.0)), c), ("front", c + Vector((3.0, 8.5, 1.5)), c), ("top", c + Vector((1.5, -2.0, 10.0)), c), ("back", c + Vector((-5.0, -8.0, 2.5)), c)]
    S.render_set(allp, {"cyan": (allg, (0.45, 0.9, 1.0))}, outdir, "koiwraith", views, size=(720, 720),
                 lights=[((4, 6, 8), (0.85, 0.9, 1.0), 2400, 2), ((-5, -3, 5), (0.5, 0.6, 1.0), 900, 2), ((0, 0, -0.5), (0.4, 1.0, 0.9), 500, 3)], world=0.7, lens=40)
