"""The Lotus Knight: the Bloom Court's mini-boss (DUNGEON.md, room 5).

A guardian of the moon garden in ceremonial armour that is half porcelain, half lotus. References: Tang-dynasty
mingguang armour (the round "bright light" mirror plates on the chest, the layered lamellar skirt, the lion-mouth
shoulder guards), Song temple guardian statues (the flowing sash, the planted stance), Genshin's lotus motifs
(Nilou, the Sumeru padisarah) and Black Myth: Wukong's armoured yaoguai silhouettes (a big upper body, narrow
waist, long weapon). Porcelain white plates, jade trims, gold edging, a deep indigo undersuit; the lotus parts
glow pink. The left arm carries the Petal Shield (eight petals round a moon mirror: it turns blades from the
front), the right a crescent guandao glaive.

Pieces in their bone frames (joint at the origin), facing Blender +Y (Roblox -Z): Body, Head, ArmL, ArmR, LegL,
LegR, Cape (Models.LOTUSKNIGHT_JOINTS, MobFx).

    blender -b -P tools/blender/mob_lotusknight.py -- <outdir> [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

PORC = N.rgb(240, 238, 248)
PORC_S = N.rgb(150, 150, 206)
JADE = N.rgb(84, 182, 160)
JADE_S = N.rgb(30, 84, 104)
GOLD = N.rgb(240, 200, 120)
GOLD_S = N.rgb(150, 96, 84)
INDIGO = N.rgb(56, 52, 110)
INDIGO_S = N.rgb(22, 20, 54)
PINK = N.rgb(250, 178, 214)
PINK_S = N.rgb(170, 90, 150)
SASH = N.rgb(214, 72, 104)
SASH_S = N.rgb(110, 30, 76)
RIM = N.rgb(255, 226, 244)

J = {
    "Body": Vector((0, 0, 0)),
    "Head": Vector((0, 0.06, 5.55)),
    "ArmL": Vector((-1.08, 0.0, 5.0)),
    "ArmR": Vector((1.08, 0.0, 5.0)),
    "LegL": Vector((-0.46, 0.0, 3.05)),
    "LegR": Vector((0.46, 0.0, 3.05)),
    "Cape": Vector((0, -0.55, 5.15)),
}
pieces = {k: [] for k in J}
glows = {k: [] for k in J}


def toon(light, shadow, rim=True):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, rim=RIM if rim else None)


def porcelain(p, n, ao, fi):
    c = K.cel(PORC, PORC_S, n, ao, rim=RIM)
    spec = max(0.0, n.dot(K.KEY)) ** 18
    return N.mix(c, (1, 1, 1), spec * 0.7)


def gold(p, n, ao, fi):
    c = K.cel(GOLD, GOLD_S, n, ao, edge=0.07)
    spec = max(0.0, n.dot(K.KEY)) ** 10
    return N.mix(c, (1, 0.97, 0.88), spec * 0.8)


def add(piece, ob, fn, ao=True, dist=0.25):
    """Put an object (built in world space round the joint) into its piece, painted."""
    K.paint(ob, fn, occlusion=ao, rays=6, dist=dist)
    ob.matrix_world = Matrix.Translation(-J[piece]) @ ob.matrix_world
    pieces[piece].append(ob)
    return ob


def glow(piece, ob):
    N.paint(ob, S.flat((1, 1, 1)))
    ob.matrix_world = Matrix.Translation(-J[piece]) @ ob.matrix_world
    glows[piece].append(ob)
    return ob


def petal(base, fwd, up, length, width, cup=0.25, curl=0.2, thick=0.05, rows=6, cols=5, tip=1.0):
    """A cupped petal plate: a grid along fwd (length) and across (width), its edges lifted toward up (cupping) and
    its tip curling back; pointed at the tip, rounded at the base."""
    fwd, up = Vector(fwd).normalized(), Vector(up).normalized()
    side = fwd.cross(up).normalized()
    up = side.cross(fwd).normalized()
    bm = bmesh.new()
    grid = []
    for i in range(rows + 1):
        t = i / rows
        w = width * (math.sin(math.pi * min(1.0, t * 0.92 + 0.08)) ** 0.8) * (1 - 0.6 * t ** 3 * tip)
        row = []
        for j in range(cols + 1):
            s = j / cols * 2 - 1
            lift = cup * s * s * w / max(width, 1e-3) + curl * t * t
            row.append(bm.verts.new(base + fwd * (t * length) + side * (s * w / 2) + up * lift * length * 0.5))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    ob = S.obj(bm, "petal", None)
    if thick:
        K.solidify(ob, thick, 0)
        N.apply_mods(ob)
    return ob


def ring_band(c, r, z0, z1, segs=20, axis=None):
    ob = S.lathe([(r, z0), (r + 0.04, (z0 + z1) / 2), (r, z1)], segs, None, at=c, name="band", closed=False)
    return ob


# ---------------------------------------------------------------------------------------------------------------
# Body: the indigo undersuit torso on a skin skeleton, the mingguang cuirass, a jade belt, the lamellar skirt of
# lotus petal tassets in two rings

def body():
    pts = [(0, 0, 3.0), (0, 0.02, 3.6), (0, 0.06, 4.3), (0, 0.04, 5.0), (0, 0.04, 5.45), (-0.95, 0.0, 5.05), (0.95, 0.0, 5.05)]
    edges = [(0, 1), (1, 2), (2, 3), (3, 4), (3, 5), (3, 6)]
    radii = [(0.5, 0.4), (0.4, 0.32), (0.66, 0.44), (0.9, 0.52), (0.24, 0.24), (0.34, 0.3), (0.34, 0.3)]
    torso = K.skin([Vector(p) for p in pts], edges, radii, subdiv=2, name="torso")
    add("Body", torso, toon(INDIGO, INDIGO_S))
    # the cuirass: a porcelain shell over the chest, a ridged keel down the middle, two round mirror plates
    cuir = S.lathe([(0.46, 3.75), (0.5, 3.95), (0.74, 4.35), (0.98, 4.85), (0.96, 5.15), (0.66, 5.38), (0.32, 5.5)], 26, None, name="cuirass", closed=False)
    for v in cuir.data.vertices:
        v.co.y *= 0.72
        v.co.y += 0.06
    add("Body", cuir, porcelain)
    for sx in (-1, 1):
        c = Vector((sx * 0.38, 0.68, 4.72))
        m = S.lathe([(0.01, 0.0), (0.3, 0.0), (0.33, 0.04), (0.28, 0.08), (0.01, 0.1)], 20, None, name="mirror")
        m.matrix_world = Matrix.Translation(c) @ Matrix.Rotation(-math.pi / 2 + 0.12, 4, "X") @ Matrix.Rotation(sx * 0.25, 4, "Y")
        add("Body", m, gold, ao=False)
        # a thin ring of light round each mirror and an engraved lotus in its face (gold on gold)
        mw = Matrix.Translation(c + Vector((0, 0.09, 0))) @ Matrix.Rotation(-math.pi / 2 + 0.12, 4, "X") @ Matrix.Rotation(sx * 0.25, 4, "Y")
        ring = [mw @ Vector((math.cos(2 * math.pi * k / 24) * 0.25, math.sin(2 * math.pi * k / 24) * 0.25, 0.0)) for k in range(25)]
        glow("Body", K.tube(ring, 0.018, 4, "mirrorring"))
        for k in range(6):
            a_ = 2 * math.pi * k / 6
            q = [mw @ Vector((0, 0, 0.01)), mw @ Vector((math.cos(a_ + 0.25) * 0.1, math.sin(a_ + 0.25) * 0.1, 0.012)), mw @ Vector((math.cos(a_) * 0.17, math.sin(a_) * 0.17, 0.01))]
            add("Body", K.tube(q, 0.014, 3, "engrave"), toon(GOLD_S, N.rgb(90, 56, 60)), ao=False)
    # the keel and its gold edge
    keel = [Vector((0, 0.66, 4.05)), Vector((0, 0.72, 4.5)), Vector((0, 0.66, 5.05)), Vector((0, 0.45, 5.4))]
    add("Body", K.tube(K_spline(keel, 16), 0.05, 6, "keel"), gold, ao=False)
    # the gorget: a stand-up collar of three jade plates
    for k in range(3):
        a = (k - 1) * 0.6
        b = Vector((math.sin(a) * 0.36, math.cos(a) * 0.3 + 0.02, 5.35))
        add("Body", petal(b, (math.sin(a) * 0.2, math.cos(a) * 0.4, 1.0), (math.sin(a), math.cos(a), 0), 0.45, 0.42, cup=0.4, curl=-0.2, thick=0.04), toon(JADE, JADE_S))
    # the belt: a jade band with a gold lotus buckle
    add("Body", S.lathe([(0.6, 3.55), (0.66, 3.62), (0.66, 3.8), (0.6, 3.86)], 22, None, name="belt", closed=False), toon(JADE, JADE_S))
    bk = S.lathe([(0.01, 0), (0.22, 0.0), (0.24, 0.05), (0.01, 0.09)], 12, None, name="buckle")
    bk.matrix_world = Matrix.Translation(Vector((0, 0.58, 3.7))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    add("Body", bk, gold, ao=False)
    g = S.lathe([(0.01, 0.0), (0.13, 0.0), (0.01, 0.02)], 10, None, name="buckleglow")
    g.matrix_world = Matrix.Translation(Vector((0, 0.68, 3.7))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    glow("Body", g)
    # the skirt: an outer ring of long petal tassets (porcelain, gold-edged) over an inner ring (jade), open at the
    # front between two so the legs can stride
    for ring, (n, L, W, z, col) in enumerate(((10, 1.5, 0.62, 3.6, porcelain), (12, 1.2, 0.5, 3.5, toon(JADE, JADE_S)))):
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * ring) / n
            if ring == 0 and abs(math.sin(a)) < 0.2 and math.cos(a) > 0:
                pass
            d = Vector((math.sin(a), math.cos(a), 0))
            r0 = 0.6 + 0.05 * ring
            base = Vector((d.x * r0, d.y * r0 * 0.82, z))
            fwd = (d * (0.42 - 0.1 * ring) + Vector((0, 0, -1))).normalized()
            pl = petal(base, fwd, d, L, W, cup=0.35, curl=0.25, thick=0.05, tip=0.9)
            add("Body", pl, col, dist=0.2)
            if ring == 0:
                # a gold rib down the petal's middle and a pink glow at its tip
                tip = base + fwd * L * 0.97 + d * 0.12
                add("Body", K.tube([base + d * 0.04, base + fwd * L * 0.5 + d * 0.1, tip], 0.022, 4, "rib"), gold, ao=False)
                glow("Body", K.tube([base + fwd * L * 0.78 + d * 0.11, tip + d * 0.02], 0.03, 4, "tipglow"))
    # a front apron: the long sash end hanging between the legs (crimson, gold-hemmed)
    ap = K.sheet([[Vector((x * 0.32 * (1 - 0.15 * t), 0.62 + 0.08 * math.sin(t * 2), 3.62 - t * 2.0)) for x in (-1, -0.5, 0, 0.5, 1)] for t in [i / 8 for i in range(9)]], "apron", 0.03)
    add("Body", ap, toon(SASH, SASH_S))


def K_spline(points, n):
    P = [Vector(p) for p in points]
    P = [P[0]] + P + [P[-1]]
    out = []
    segs = len(P) - 3
    for s in range(segs):
        p0, p1, p2, p3 = P[s], P[s + 1], P[s + 2], P[s + 3]
        m = max(2, n // segs)
        for i in range(m):
            t = i / m
            t2, t3 = t * t, t * t * t
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2 + (-p0 + 3 * p1 - 3 * p2 + p3) * t3))
    out.append(P[-2])
    return out


# ---------------------------------------------------------------------------------------------------------------
# Head: a porcelain helm shaped like a closed lotus bud, a jade brow band, a T visor glowing pink, a crest of three
# tall petals, cheek guards like folded leaves, a long crimson plume streaming back

def head():
    c = J["Head"]
    neck = K.skin([c + Vector((0, 0, -0.2)), c + Vector((0, 0, 0.1))], [(0, 1)], [0.2, 0.22], subdiv=1, name="neck")
    add("Head", neck, toon(INDIGO, INDIGO_S))
    helm = S.lathe([(0.01, -0.05), (0.3, -0.02), (0.38, 0.18), (0.4, 0.45), (0.37, 0.68), (0.27, 0.86), (0.12, 0.98), (0.01, 1.02)], 8, None, at=c, name="helm")
    for v in helm.data.vertices:
        d = v.co - c
        # a keel down the front (the face plate meets in a ridge) and a flattened back
        ang = math.atan2(d.x, d.y)
        keel = max(0.0, math.cos(ang)) ** 6 * 0.1
        v.co.y = c.y + d.y * (1.05 if d.y > 0 else 0.86) + keel * (1 if d.y > 0 else 0)
    add("Head", helm, porcelain)
    # the brow peak: a jutting gold-edged visor brim
    pk = petal(c + Vector((0, 0.3, 0.62)), (0, 1, -0.12), (0, 0, 1), 0.3, 0.86, cup=-0.15, curl=-0.1, thick=0.05, tip=0.0)
    add("Head", pk, gold, ao=False)
    # the eye slit: one narrow curved band of light under the brim, a gold nose bar down the middle
    sl = [c + Vector((math.sin(a) * 0.4, math.cos(a) * 0.42 + 0.04, 0.48 - 0.04 * abs(a))) for a in [(-0.75 + 1.5 * k / 10) for k in range(11)]]
    glow("Head", K.tube(sl, 0.03, 4, "slit", flat=0.5))
    add("Head", K.tube([c + Vector((0, 0.5, 0.56)), c + Vector((0, 0.53, 0.3)), c + Vector((0, 0.5, 0.12))], 0.035, 5, "nosebar"), gold, ao=False)
    # breaths of the face plate: three gold lines on each cheek
    for sx in (-1, 1):
        for k in range(3):
            z = 0.28 - k * 0.08
            add("Head", K.tube([c + Vector((sx * 0.14, 0.47, z)), c + Vector((sx * 0.28, 0.4, z - 0.02))], 0.012, 3, "vent"), gold, ao=False)
    # the brow band of jade with a gold lotus medallion
    add("Head", S.lathe([(0.455, 0.55), (0.49, 0.6), (0.49, 0.68), (0.44, 0.72)], 22, None, at=c, name="brow", closed=False), toon(JADE, JADE_S))
    md = S.lathe([(0.01, 0), (0.12, 0.0), (0.13, 0.03), (0.01, 0.06)], 12, None, name="medal")
    md.matrix_world = Matrix.Translation(c + Vector((0, 0.5, 0.64))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    add("Head", md, gold, ao=False)
    # crest: three tall petals rising from the crown, the middle tallest, glowing at the tips
    for k, (a, L) in enumerate(((-0.35, 0.9), (0.0, 1.25), (0.35, 0.9))):
        base = c + Vector((math.sin(a) * 0.12, -0.02, 1.0))
        fwd = Vector((math.sin(a) * 0.5, -0.25, 1.0))
        add("Head", petal(base, fwd, (0, 1, 0), L, 0.34, cup=0.5, curl=-0.35, thick=0.04), porcelain)
        tip = base + fwd.normalized() * L * 0.95
        glow("Head", K.tube([base + fwd.normalized() * L * 0.55 + Vector((0, 0.06, 0)), tip + Vector((0, 0.05, 0))], 0.035, 4, "crestglow"))
    # cheek guards: folded jade leaves
    for sx in (-1, 1):
        base = c + Vector((sx * 0.38, 0.12, 0.45))
        add("Head", petal(base, (sx * 0.15, 0.25, -1), (sx, 0.3, 0), 0.62, 0.36, cup=0.3, curl=0.3, thick=0.04), toon(JADE, JADE_S))
    # the plume: a crimson tail streaming back and down from the crown (a flattened tube, twisting)
    pl = [c + Vector((0, -0.2, 1.0)), c + Vector((0, -0.6, 1.1)), c + Vector((0.05, -1.1, 0.9)), c + Vector((0.12, -1.5, 0.4)), c + Vector((0.1, -1.75, -0.2)), c + Vector((0.0, -1.9, -0.8))]
    add("Head", K.tube(K_spline(pl, 20), lambda t: 0.14 * (1 - 0.6 * t) + 0.03, 8, "plume", flat=0.45, twist=0.8), toon(SASH, SASH_S))


# ---------------------------------------------------------------------------------------------------------------
# Arms: indigo sleeves, lotus pauldrons (three layered petals and a lion-mouth boss), porcelain bracers, gauntlets.
# ArmL carries the Petal Shield, ArmR the crescent glaive

def arm(side):
    nm = "ArmL" if side < 0 else "ArmR"
    s0 = J[nm]
    sh = s0
    el = s0 + Vector((side * 0.22, 0.12, -1.1))
    wr = el + Vector((side * 0.02, 0.5, -0.75))
    hand = wr + Vector((0, 0.18, -0.12))
    limb = K.skin([sh, el, wr, hand], [(0, 1), (1, 2), (2, 3)], [0.33, 0.25, 0.2, 0.17], subdiv=2, name="arm")
    add(nm, limb, toon(INDIGO, INDIGO_S))
    # the pauldron: three petals fanning over the shoulder, largest outside
    # three lames stepping down the upper arm (each a broad cupped petal plate), the top one biggest, a lotus
    # bloom of small petals standing up where the pauldron meets the collar
    for k, (L, W, z, out_) in enumerate(((1.15, 1.25, 0.5, 0.25), (1.0, 1.1, 0.18, 0.42), (0.85, 0.95, -0.12, 0.55))):
        base = sh + Vector((side * (0.05 + 0.1 * k), 0.0, z))
        fwd = Vector((side * 1.0, 0.0, -0.55 - 0.25 * k))
        pl = petal(base, fwd, (side * 0.35, 0.0, 1), L, W, cup=0.55, curl=0.28, thick=0.07, rows=7, cols=7)
        add(nm, pl, porcelain if k != 1 else toon(JADE, JADE_S))
        tip = base + fwd.normalized() * L * 0.96
        add(nm, K.tube([base + Vector((0, 0, 0.08)), base + fwd.normalized() * L * 0.5 + Vector((0, 0, 0.2)), tip + Vector((0, 0, 0.12))], 0.028, 4, "rib"), gold, ao=False)
        if k == 0:
            glow(nm, K.tube([base + fwd.normalized() * L * 0.72 + Vector((0, 0, 0.15)), tip + Vector((0, 0, 0.13))], 0.034, 4, "tipglow"))
    for k in range(5):
        a = (k - 2) * 0.45
        base = sh + Vector((-side * 0.05, math.sin(a) * 0.28, 0.62))
        add(nm, petal(base, (side * 0.25 + math.sin(a) * 0.1, math.sin(a) * 0.5, 1), (side, math.sin(a), 0.2), 0.5, 0.3, cup=0.45, curl=-0.25, thick=0.04), toon(PINK, PINK_S))
    # the lion-mouth boss on the shoulder (a gold disc with a jade bead)
    bs = S.lathe([(0.01, 0), (0.2, 0.0), (0.22, 0.06), (0.12, 0.12), (0.01, 0.14)], 12, None, name="boss")
    bs.matrix_world = Matrix.Translation(sh + Vector((side * 0.42, 0.1, 0.2))) @ Matrix.Rotation(side * math.pi / 2, 4, "Y")
    add(nm, bs, gold, ao=False)
    # bracer on the forearm: a porcelain cuff with jade bands
    d = (wr - el)
    mid = el + d * 0.5
    br = S.lathe([(0.2, -0.32), (0.27, -0.25), (0.26, 0.25), (0.22, 0.32)], 14, None, name="bracer", closed=False)
    br.matrix_world = Matrix.Translation(mid) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    add(nm, br, porcelain)
    for t in (-0.22, 0.22):
        bd = S.lathe([(0.27, -0.03), (0.29, 0.0), (0.27, 0.03)], 14, None, name="cuff", closed=False)
        bd.matrix_world = Matrix.Translation(mid + d.normalized() * t) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        add(nm, bd, toon(JADE, JADE_S), ao=False)
    # gauntlet: a gold-plated fist
    fist = K.skin([hand, hand + Vector((0, 0.12, -0.1))], [(0, 1)], [0.19, 0.17], subdiv=1, name="fist")
    add(nm, fist, gold)
    if side > 0:
        glaive(nm, hand + Vector((0, 0.1, -0.08)))
    else:
        shield(nm, wr + Vector((side * 0.28, 0.25, 0.0)))


def glaive(nm, grip):
    """The crescent guandao: a long jade-wrapped haft held upright, a broad crescent blade of moon-steel with a
    lotus guard, a gold butt spike, a crimson tassel at the blade's neck."""
    up = Vector((0, 0.18, 1)).normalized()
    lo = grip - up * 2.6
    hi = grip + up * 2.4
    add(nm, K.tube([lo, grip, hi], 0.075, 8, "haft"), toon(INDIGO, INDIGO_S), ao=False)
    for k in range(9):
        t = -2.2 + k * 0.5
        add(nm, S.lathe([(0.085, -0.06), (0.095, 0.0), (0.085, 0.06)], 8, None, at=grip + up * t, name="wrap", closed=False), toon(JADE, JADE_S), ao=False)
    add(nm, S.lathe([(0.01, -0.5), (0.09, -0.15), (0.11, 0.0), (0.01, 0.05)], 8, None, at=lo, name="spike"), gold, ao=False)
    # the lotus guard at the blade's root
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = Vector((math.cos(a), math.sin(a), 0))
        add(nm, petal(hi + d * 0.05, d * 0.6 + up * 0.8, up, 0.35, 0.2, cup=0.3, curl=0.3, thick=0.03), gold, ao=False)
    # the blade: a crescent sheet, sharp edge facing forward (+Y), back edge with a notched spine
    bm = bmesh.new()
    rows = 14
    outer, inner = [], []
    side = Vector((1, 0, 0))
    fwd = up.cross(side).normalized() * -1
    for i in range(rows + 1):
        t = i / rows
        h = t * 2.3
        bulge = math.sin(t * math.pi) ** 0.8 * 0.95 + 0.12
        back = 0.12 + 0.14 * math.sin(t * math.pi)
        curve = -0.35 * t * t  # the tip sweeps back
        p_edge = hi + up * h + fwd * (bulge + curve)
        p_back = hi + up * h * 0.96 - fwd * (back - curve * 0.6) + fwd * curve
        outer.append(p_edge)
        inner.append(p_back)
    tip = hi + up * 2.55 - fwd * 0.4
    vo = [bm.verts.new(p + side * 0.0) for p in outer]
    vi = [bm.verts.new(p) for p in inner]
    vt = bm.verts.new(tip)
    for i in range(rows):
        bm.faces.new((vi[i], vi[i + 1], vo[i + 1], vo[i]))
    bm.faces.new((vi[-1], vt, vo[-1]))
    bl = S.obj(bm, "blade", None)
    K.solidify(bl, 0.07, 0)
    N.apply_mods(bl)

    def steel(p, n, ao, fi):
        c = K.cel(N.rgb(214, 226, 246), N.rgb(96, 104, 160), n, ao, edge=0.05, rim=RIM)
        return N.mix(c, (1, 1, 1), max(0.0, n.dot(K.KEY)) ** 14 * 0.8)
    add(nm, bl, steel, ao=False)
    # the edge glows faint pink (the moon on it); engraved lotus vine along the blade in gold
    glow(nm, K.tube([p + fwd * 0.02 for p in outer[1:]] + [tip], 0.022, 4, "edge"))
    vine = [hi + up * (0.2 + 1.8 * k / 10) + fwd * (0.4 + 0.18 * math.sin(k * 1.3)) for k in range(11)]
    add(nm, K.tube([v + side * 0.045 for v in vine], 0.02, 4, "vine"), gold, ao=False)
    add(nm, K.tube([v - side * 0.045 for v in vine], 0.02, 4, "vine"), gold, ao=False)
    # the tassel
    t0 = hi + up * 0.1 - fwd * 0.12
    add(nm, K.tube([t0, t0 - fwd * 0.15 + Vector((0, 0, -0.4)), t0 - fwd * 0.28 + Vector((0, 0, -0.95))], lambda t: 0.06 + 0.06 * t, 6, "tassel"), toon(SASH, SASH_S), ao=False)


def shield(nm, c):
    """The Petal Shield: eight porcelain petals round a gold moon mirror, carried on the forearm facing out."""
    out = Vector((-0.75, 0.66, 0)).normalized()  # facing forward-left
    upv = Vector((0, 0, 1))
    side = out.cross(upv).normalized()
    disc = S.lathe([(0.01, 0.0), (0.42, 0.0), (0.46, 0.05), (0.4, 0.1), (0.01, 0.12)], 24, None, name="mirror")
    rot = out.to_track_quat("Z", "Y").to_matrix().to_4x4()
    disc.matrix_world = Matrix.Translation(c) @ rot
    add(nm, disc, gold, ao=False)
    g = S.lathe([(0.01, 0.0), (0.32, 0.0), (0.01, 0.02)], 20, None, name="moonglow")
    g.matrix_world = Matrix.Translation(c + out * 0.13) @ rot
    glow(nm, g)
    for k in range(8):
        a = 2 * math.pi * k / 8
        d = side * math.cos(a) + upv * math.sin(a)
        base = c + d * 0.34 - out * 0.02
        add(nm, petal(base, d + out * 0.25, out, 0.95, 0.62, cup=0.35, curl=0.25, thick=0.05), porcelain, dist=0.2)
        tip = base + (d + out * 0.25).normalized() * 0.9
        glow(nm, K.tube([base + d * 0.55 + out * 0.12, tip + out * 0.08], 0.03, 4, "petalglow"))
    # an inner ring of small jade petals
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        d = side * math.cos(a) + upv * math.sin(a)
        add(nm, petal(c + d * 0.3 + out * 0.04, d + out * 0.6, out, 0.5, 0.36, cup=0.3, curl=0.2, thick=0.04), toon(JADE, JADE_S), dist=0.2)


# ---------------------------------------------------------------------------------------------------------------
# Legs: indigo trousers bloused into porcelain greaves, petal knee guards, cloud-toed boots

def leg(side):
    nm = "LegL" if side < 0 else "LegR"
    hip = J[nm]
    knee = hip + Vector((side * 0.08, 0.12, -1.45))
    ank = knee + Vector((side * 0.02, -0.1, -1.3))
    toe = ank + Vector((0, 0.42, -0.2))
    limb = K.skin([hip, knee, ank, toe], [(0, 1), (1, 2), (2, 3)], [0.36, 0.27, 0.2, 0.18], subdiv=2, name="leg")
    add(nm, limb, toon(INDIGO, INDIGO_S))
    d = ank - knee
    mid = knee + d * 0.55
    gr = S.lathe([(0.24, -0.55), (0.3, -0.3), (0.3, 0.3), (0.26, 0.6)], 14, None, name="greave", closed=False)
    gr.matrix_world = Matrix.Translation(mid) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    add(nm, gr, porcelain)
    add(nm, petal(knee + Vector((0, 0.18, 0.25)), (0, 0.35, -1), (0, 1, 0.1), 0.6, 0.45, cup=0.4, curl=0.3, thick=0.04), porcelain)
    # the boot: a gold cloud-toe (ruyi) curling up
    bt = K.skin([ank + Vector((0, -0.05, -0.05)), toe + Vector((0, 0.05, 0.0)), toe + Vector((0, 0.22, 0.14))], [(0, 1), (1, 2)], [0.24, 0.2, 0.08], subdiv=1, name="boot")
    add(nm, bt, gold)


# ---------------------------------------------------------------------------------------------------------------
# Cape: the long crimson sash (pibo) looping from the shoulders behind and trailing to the floor, plus a short
# porcelain back plate with the lotus seal glowing

def cape():
    c = J["Cape"]
    rows = []
    n = 18
    xs = [-1 + 2 * j / 12 for j in range(13)]
    for i in range(n + 1):
        t = i / n
        z = c.z - t * 4.7
        sway = 0.15 * math.sin(t * 4.0)
        w = 0.8 + 0.55 * t
        y0 = c.y - 0.12 - 0.75 * t * t
        row = []
        for x in xs:
            fold = 0.13 * t * math.sin(x * 9.0 + t * 2.0)  # vertical folds deepening toward the hem
            split = 0.45 * max(0.0, t - 0.62) * (1 - abs(x) * 0.0) * (1 if abs(x) < 0.12 else 0)  # the tails part
            row.append(Vector((x * w + sway, y0 - 0.14 * x * x + fold, z + split + 0.12 * math.cos(x * 3.0) * t)))
        rows.append(row)
    sh = K.sheet(rows, "cape", 0.04)
    add("Cape", sh, toon(SASH, SASH_S))
    # gold hem along the bottom and both edges
    add("Cape", K.tube([r[0] + Vector((0, -0.02, 0)) for r in rows], 0.03, 4, "hem"), gold, ao=False)
    add("Cape", K.tube([r[-1] + Vector((0, -0.02, 0)) for r in rows], 0.03, 4, "hem"), gold, ao=False)
    add("Cape", K.tube([p + Vector((0, -0.02, 0)) for p in rows[-1]], 0.035, 4, "hem"), gold, ao=False)
    # a lotus seal glowing on the cape's back
    sc = Vector((0, c.y - 0.45, c.z - 1.6))
    for k in range(8):
        a = 2 * math.pi * k / 8
        p = sc + Vector((math.cos(a) * 0.32, -0.05, math.sin(a) * 0.32))
        glow("Cape", K.tube([sc + Vector((math.cos(a) * 0.1, -0.05, math.sin(a) * 0.1)), p], 0.035, 4, "seal"))
    g = S.lathe([(0.01, 0.0), (0.1, 0.0), (0.01, 0.02)], 10, None, name="sealcore")
    g.matrix_world = Matrix.Translation(sc + Vector((0, -0.06, 0))) @ Matrix.Rotation(math.pi / 2, 4, "X")
    glow("Cape", g)


body()
head()
arm(-1)
arm(1)
leg(-1)
leg(1)
cape()

counts = {k: sum(K.tris(o) for o in v) for k, v in pieces.items()}
gcounts = {k: sum(K.tris(o) for o in v) for k, v in glows.items()}
print("TRIS", counts, "GLOW", gcounts, "TOTAL", sum(counts.values()) + sum(gcounts.values()))

if meshdir:
    for k in J:
        nm = "LotusKnight" + k
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(pieces[k]))
        print("piece", nm, v, "verts", t, "tris", size)
        if glows[k]:
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + "Glow.luau"), nm + "Glow", S._tris_of(glows[k]))
            print("glow", nm, t, "tris", size)

if do_render:
    allp, allg = [], []
    for k, off in J.items():
        for ob in pieces[k]:
            ob.matrix_world = Matrix.Translation(off) @ ob.matrix_world
            allp.append(ob)
        for ob in glows[k]:
            ob.matrix_world = Matrix.Translation(off) @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(26, 24, 52)))
    allp.append(g)
    c = Vector((0, 0, 3.9))
    views = [("front", c + Vector((2.6, 11.5, 0.6)), c), ("side", c + Vector((11.5, 1.5, 0.5)), c), ("back", c + Vector((-4.0, -11.0, 1.2)), c),
             ("face", c + Vector((0.6, 3.0, 2.2)), c + Vector((0, 0, 2.0)))]
    S.render_set(allp, {"rose": (allg, (1.0, 0.72, 0.88))}, outdir, "lotusknight", views, size=(720, 720),
                 lights=[((5, 8, 10), (0.85, 0.9, 1.0), 2200, 2), ((-6, -4, 6), (0.7, 0.6, 1.0), 900, 2), ((0, 4, 2), (1.0, 0.7, 0.85), 400, 2)], world=0.35, lens=40)
