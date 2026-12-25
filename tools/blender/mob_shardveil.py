"""Shardveil v2: the Starglass Orrery's monster, re-sculpted (the "monster looks 1/10" note, 2026-12-24).

A celestial maiden made of moonglass that lives in mirrors. v1 was lathes and slabs: stick arms, a flat ribbon, one
colour per face. v2 is sculpted on a skeleton and painted with baked occlusion:
- body: a slender torso built on a skin-modifier skeleton, subdivided, then cut into crystal facets (the Elden Ring
  Crystalians: an anatomical figure that is visibly cut stone), each facet its own sparkle; glowing cracks run out
  from a heart crystal (kintsugi light) under a silver gorget with Art Nouveau scrolls;
- face: an oval porcelain mirror-mask in a silver frame, crescent eye slits, a thin violet tear line from each;
  swept-back glass hair in flat tapering strands; a fan crown of crystal points;
- gown: two layers of folded glass cloth (the outer opens at the front), the back a longer train, the hem tearing
  into points and breaking into crystals that float below it (it has no legs);
- arms: faceted, with long blade fingers, silver bracelets and the tennyo's hanging sleeves;
- the hagoromo: the celestial maiden's long scarf (Horyuji murals; the Noh play Hagoromo) looping over the halo and
  trailing to the floor, twisting as it goes; a broken silver halo of five arcs with crystals in its gaps.

Pieces in their bone frames (joint at the origin), facing Blender +Y (Roblox -Z), same joints as v1 (Models.luau
SHARDVEIL_JOINTS, MobFx): Body, Head, Halo, ArmL, ArmR, Ribbon.

    blender -b -P tools/blender/mob_shardveil.py -- <outdir> [render] [export <meshdir>]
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

GLASS = N.rgb(150, 134, 230)
GLASS_D = N.rgb(48, 38, 120)
GLASS_L = N.rgb(220, 226, 255)
GLASS_V = N.rgb(122, 84, 214)
SILVER = N.rgb(222, 228, 244)
SILVER_D = N.rgb(96, 100, 150)
PEARL = N.rgb(240, 236, 250)
PEARL_S = N.rgb(170, 160, 214)
ROSE = N.rgb(246, 184, 222)
VERM_ROSE = N.rgb(214, 92, 150)
VIOLET = N.rgb(170, 120, 240)
HAIR = N.rgb(196, 182, 252)
HAIR_D = N.rgb(70, 50, 150)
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


SHADE = N.rgb(58, 34, 128)
RIM = N.rgb(236, 214, 255)


def shade_of(c, k=0.55):
    """The anime shadow tone of a colour: darker and pushed toward a saturated blue-violet, not grey."""
    return N.mix(c, SHADE, k)


def toon(c, n, ao, k=0.55, rim=True):
    return K.cel(c, shade_of(c, k), n, ao, rim=RIM if rim else None)


def hashf(i, s=0):
    h = math.sin(i * 12.9898 + s * 78.233) * 43758.5453
    return h - math.floor(h)


def glass_facets(p, n, ao, fi):
    """Cut glass: the core deep violet, facets turned up catch pale light, the side facets go violet, every facet
    jittered so the surface sparkles; occlusion darkens the creases."""
    up = 0.5 + 0.5 * n.z
    c = N.mix(GLASS_D, GLASS, 0.1 + 0.9 * up ** 1.4)
    if n.z > 0.45:
        c = N.mix(c, GLASS_L, 0.5 * (n.z - 0.45) / 0.55 + 0.15)
    if abs(n.x) > 0.7:
        c = N.mix(c, GLASS_V, 0.3)
    j = (hashf(fi) - 0.5) * 0.36
    c = N.mix(c, GLASS_L if j > 0 else GLASS_D, abs(j))
    return toon(c, n, ao, 0.5)


def silver(p, n, ao, fi):
    # polished silver: a hard bright band where it faces the key light, cool blue in shadow
    c = K.cel(SILVER, SILVER_D, n, ao, edge=0.06)
    spec = max(0.0, n.dot(K.KEY)) ** 12
    return N.mix(c, (1, 1, 1), spec * 0.8)


def glow_tube(piece, pts, r=0.008, sides=5):
    glows[piece].append(K.tube(pts, r, sides=sides, name="glow"))


def catmull(points, n=80):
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
# Body: torso, gorget, girdle, gown, floating shards

torso = K.skin(
    [(0, 0, 0.12), (0, 0.01, 0.42), (0, 0.02, 0.78), (0, 0.03, 1.05), (0, 0.02, 1.32), (0, 0.04, 1.58), (-0.3, 0.0, 1.2), (0.3, 0.0, 1.2)],
    [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (3, 6), (3, 7)],
    [(0.2, 0.15), (0.13, 0.105), (0.2, 0.145), (0.23, 0.15), (0.085, 0.08), (0.04, 0.04), (0.085, 0.08), (0.085, 0.08)],
    subdiv=2, name="torso")
K.facet(torso, 0.2)
K.paint_faces(torso, glass_facets, dist=0.35)
pieces["Body"].append(torso)

# a smooth glass neck over the faceted one (decimation boxed the thin neck)
neck = K.skin([(0, 0.035, 1.3), (0, 0.045, 1.62)], [(0, 1)], [(0.078, 0.07), (0.06, 0.058)], subdiv=2, name="neck")
K.paint(neck, lambda p, n, ao, fi: toon(N.mix(GLASS, GLASS_L, 0.35), n, ao, 0.5), dist=0.2)
pieces["Body"].append(neck)

# the heart crystal and its cracks of light, snapped onto the torso
heart = Vector((0, 0.17, 0.98))
hc = K.crystal(heart - Vector((0, 0, 0.07)), (0, 0, 1), 0.15, 0.05, sides=4, name="heart", seed=3)
glows["Body"].append(hc)
for k in range(7):
    a = -1.2 + 2.4 * k / 6 + rr.uniform(-0.12, 0.12)
    pts = [heart]
    r = 0.0
    while r < 0.34:
        r += rr.uniform(0.05, 0.09)
        pts.append(heart + Vector((math.sin(a) * r * 1.1, 0.0, -math.cos(a) * r * 0.9 + 0.08 * (1 if k % 2 else -1) * r)) + Vector((rr.uniform(-0.02, 0.02), 0, rr.uniform(-0.02, 0.02))))
    pts = K.surface_path(torso, [p + Vector((0, 0.1, 0)) for p in pts], lift=0.004)
    glow_tube("Body", pts, r=0.0065 * (1.2 - k * 0.04), sides=4)

# the gorget: a silver collar with scrolls down the breastbone
neck_ring = [Vector((math.sin(t) * 0.12, math.cos(t) * 0.1 + 0.02, 1.33 - 0.03 * math.cos(t))) for t in [2 * math.pi * i / 28 for i in range(29)]]
pieces["Body"].append(K.paint(K.tube(neck_ring, 0.022, sides=6, name="gorget"), silver, dist=0.2))
for s in (-1, 1):
    curl = K.bez((s * 0.05, 0.16, 1.3), (s * 0.2, 0.2, 1.24), (s * 0.18, 0.21, 1.1), (s * 0.07, 0.2, 1.12), n=18)
    curl = K.surface_path(torso, curl, lift=0.01)
    pieces["Body"].append(K.paint(K.tube(curl, lambda t: 0.012 * (1 - 0.6 * t), sides=5, name="scroll"), silver, dist=0.15))

# crystal clusters growing from each shoulder (the Crystalian read: the body is cut stone)
for s_ in (-1, 1):
    sh = Vector((s_ * 0.27, 0.0, 1.28))
    for q, (dx, dz, L, w) in enumerate(((0.35, 1.0, 0.24, 0.045), (0.8, 0.6, 0.17, 0.035), (0.1, 1.0, 0.13, 0.03), (0.9, 0.2, 0.11, 0.028))):
        d = Vector((s_ * dx, -0.25 + 0.15 * q, dz)).normalized()
        c = K.crystal(sh - d * 0.05 + Vector((0, 0.03 * q - 0.04, 0)), d, L, w, sides=5, name="shouldershard", seed=200 + q + (10 if s_ > 0 else 0))
        if q == 2:
            glows["Body"].append(c)
        else:
            pieces["Body"].append(K.paint_faces(c, glass_facets, occlusion=False))
# a bodice in silver filigree: two lines sweeping from the collar to the girdle, a gem where they cross the heart
for s_ in (-1, 1):
    line = K.bez((s_ * 0.11, 0.12, 1.3), (s_ * 0.2, 0.2, 1.08), (s_ * 0.02, 0.21, 0.78), (s_ * 0.1, 0.16, 0.48), n=20)
    line = K.surface_path(torso, [Vector(p) + Vector((0, 0.06, 0)) for p in line], lift=0.008)
    pieces["Body"].append(K.paint(K.tube(line, 0.0075, sides=4, name="filigree"), silver, occlusion=False))
    for t in (0.3, 0.75):
        pp = line[int(t * (len(line) - 1))]
        glows["Body"].append(K.crystal(pp - Vector((0, 0, 0.015)), (0, 0.3, 1), 0.03, 0.012, sides=4, name="beadgem", seed=300 + int(t * 10) + (5 if s_ > 0 else 0)))

# the girdle: a silver band with a crescent clasp and crystal drops on chains
waist = [Vector((math.sin(t) * 0.16, math.cos(t) * 0.13 + 0.01, 0.45 - 0.02 * math.cos(t))) for t in [2 * math.pi * i / 32 for i in range(33)]]
pieces["Body"].append(K.paint(K.tube(waist, 0.03, sides=6, name="girdle"), silver, dist=0.2))
clasp = [Vector((math.sin(t) * 0.07, 0.16, 0.45 + math.cos(t) * 0.07)) for t in [math.pi * (0.15 + 1.7 * i / 16) for i in range(17)]]
pieces["Body"].append(K.paint(K.tube(clasp, lambda t: 0.012 + 0.012 * math.sin(math.pi * t), sides=6, name="clasp"), silver, dist=0.15))
for k in range(7):
    a = -1.0 + 2.0 * k / 6
    top = Vector((math.sin(a) * 0.17, math.cos(a) * 0.14 + 0.01, 0.43))
    drop = 0.18 + 0.12 * (1 - abs(a))
    chain = [top + Vector((0, 0.02 * math.sin(i), -drop * i / 6)) for i in range(7)]
    pieces["Body"].append(K.paint(K.tube(chain, 0.005, sides=4, name="chain"), silver, occlusion=False))
    c = K.crystal(chain[-1] + Vector((0, 0, 0.01)), (0, 0, -1), 0.09, 0.022, sides=4, name="drop", seed=k)
    if k % 2 == 0:
        glows["Body"].append(c)
    else:
        pieces["Body"].append(K.paint_faces(c, glass_facets, occlusion=False))


def gown_layer(r_top, r_hem, length, train, open_front, folds, amp, z0, segs, rows, tear, name, tint):
    th0 = open_front
    th1 = 2 * math.pi - open_front
    grid = []
    for j in range(rows + 1):
        v = j / rows
        row = []
        for i in range(segs + 1):
            th = th0 + (th1 - th0) * i / segs
            L = length + train * (1 - math.cos(th)) / 2
            r = r_top + (r_hem - r_top) * v ** 1.25
            r *= 1 + (0.02 + amp * v) * math.sin(folds * th + v * 2.4)
            z = z0 - v * L
            if j == rows and tear:
                z -= tear * (0.35 + 0.65 * hashf(i, 3)) * (1 if i % 2 == 0 else 0.35)
            x = math.sin(th) * r + 0.08 * v * v
            y = math.cos(th) * r * 0.86
            row.append((x, y, z))
        grid.append(row)
    ob = K.sheet(grid, name=name, thick=0.022)

    def col(p, n, ao, fi):
        v = max(0.0, min(1.0, (z0 - p.z) / (length + train)))
        # deep violet at the waist clearing to pale moonglass at the hem
        c = N.mix(N.mix(GLASS_D, GLASS_V, 0.6), N.mix(GLASS_L, VIOLET, 0.3), v ** 1.3)
        c = N.mix(c, tint, 0.3)
        c = N.mix(c, GLASS_V, max(0.0, -n.z) * 0.3)
        return toon(c, n, ao, 0.6)
    K.paint(ob, col, dist=0.4)
    return ob, grid


inner, gi = gown_layer(0.13, 0.82, 1.95, 0.35, 0.0, 9, 0.06, 0.46, 30, 13, 0.12, "gown_in", GLASS_V)
outer, go = gown_layer(0.15, 1.05, 2.15, 0.55, 0.42, 7, 0.09, 0.47, 36, 15, 0.28, "gown_out", GLASS)
pieces["Body"] += [inner, outer]
# a thin line of light along the outer hem, a silver trim a little above it
glow_tube("Body", [Vector(p) for p in go[-1]], r=0.007, sides=4)
trim = [Vector(p) * 1.012 + Vector((0, 0, 0.12)) for p in go[-3]]
pieces["Body"].append(K.paint(K.tube(trim, 0.012, sides=4, name="trim"), silver, occlusion=False))
# constellations embroidered in light across the outer gown: small four-point stars linked by faint threads
for cst in range(6):
    i0 = 4 + cst * 6 + rr.randint(0, 2)
    j0 = 6 + rr.randint(0, 6)
    stars = []
    for q in range(rr.randint(3, 5)):
        ii = max(1, min(len(go[0]) - 2, i0 + rr.randint(-2, 2)))
        jj = max(2, min(len(go) - 3, j0 + rr.randint(-1, 3)))
        p0 = Vector(go[jj][ii]) * 1.025
        stars.append(p0)
        sz = rr.uniform(0.018, 0.032)
        glows["Body"].append(K.crystal(p0 - Vector((0, 0, sz)), (0, 0, 1), sz * 2, sz * 0.35, sides=4, name="star", seed=cst * 10 + q))
    for a_, b_ in zip(stars, stars[1:]):
        glows["Body"].append(K.tube([a_ + (b_ - a_) * t for t in (0, 0.5, 1)], 0.0022, sides=3, name="thread"))

# crystals breaking off the hem and floating below it
for k in range(24):
    a = rr.uniform(0, 2 * math.pi)
    r = rr.uniform(0.55, 1.2)
    z = rr.uniform(-2.45, -1.6)
    base = Vector((math.sin(a) * r, math.cos(a) * r * 0.86, z))
    d = Vector((math.sin(a) * 0.4, math.cos(a) * 0.35, -1.0)).normalized()
    c = K.crystal(base, d, rr.uniform(0.12, 0.3), rr.uniform(0.025, 0.05), sides=rr.choice((4, 5)), name="hemshard", seed=k + 40)
    if k % 5 == 0:
        glows["Body"].append(c)
    else:
        pieces["Body"].append(K.paint_faces(c, glass_facets, occlusion=False))

# ---------------------------------------------------------------------------------------------------------------
# Head (frame at the head joint): cranium, mirror mask, frame, eyes, hair, crown

HC = Vector((0, -0.01, 0.12))
cran = K.skin([(0, -0.03, 0.04), (0, -0.02, 0.2)], [(0, 1)], [(0.12, 0.13), (0.13, 0.13)], subdiv=2, name="cranium")
K.paint(cran, lambda p, n, ao, fi: toon(N.mix(HAIR_D, HAIR, 0.55), n, ao, 0.6), dist=0.2)
pieces["Head"].append(cran)

ER = Vector((0.138, 0.135, 0.152))


def mask_point(u, v, lift=0.0):
    # u: -1..1 across the face, v: -1 (chin) .. 1 (brow); an ellipsoid's front, the chin drawn to a soft point
    au = u * 1.05
    av = v * 1.15
    x = math.sin(au) * math.cos(av) * (ER.x + lift)
    y = math.cos(au) * math.cos(av) * (ER.y + lift) + 0.02
    z = math.sin(av) * (ER.z + lift) * (1.0 if v > 0 else 1.12)
    if v < -0.3:
        x *= 1 - 0.5 * ((-v - 0.3) / 0.7) ** 1.2
    return Vector((x, y, z)) + HC


mgrid = [[tuple(mask_point(-1 + 2 * i / 16, -1 + 2 * j / 18, 0.012)) for i in range(17)] for j in range(19)]
mask = K.sheet(mgrid, name="mask", thick=0.012)
def mask_col(p, n, ao, fi):
    c = K.cel(N.mix(PEARL, PEARL_S, 0.25), N.mix(PEARL_S, GLASS_V, 0.35), n, ao, key=Vector((0.3, 0.8, 0.5)).normalized(), edge=0.2)
    # a soft rose blush under each eye
    q = p - HC
    for s_ in (-1, 1):
        d2 = ((q.x - s_ * 0.08) / 0.042) ** 2 + ((q.z + 0.035) / 0.024) ** 2
        c = N.mix(c, N.mix(ROSE, VIOLET, 0.2), 0.8 * math.exp(-d2 * 0.6))
    return c


K.paint(mask, mask_col, dist=0.12)
pieces["Head"].append(mask)
rim = [mask_point(-1, -1 + 2 * j / 18, 0.016) for j in range(19)] + [mask_point(-1 + 2 * i / 16, 1, 0.016) for i in range(1, 17)] + [mask_point(1, 1 - 2 * j / 18, 0.016) for j in range(1, 19)] + [mask_point(1 - 2 * i / 16, -1, 0.016) for i in range(1, 17)]
pieces["Head"].append(K.paint(K.tube(rim + [rim[0]], 0.011, sides=5, name="maskframe"), silver, dist=0.1))
for s in (-1, 1):
    # temple filigree: a curl at each side of the frame
    c = K.bez(mask_point(s * 1.0, 0.35, 0.02), mask_point(s * 1.25, 0.6, 0.03), mask_point(s * 1.35, 0.15, 0.03), mask_point(s * 1.18, 0.05, 0.03), n=14)
    pieces["Head"].append(K.paint(K.tube(c, lambda t: 0.009 * (1 - 0.5 * t), sides=4, name="curl"), silver, occlusion=False))
    # crescent eye slit and a tear line
    # closed eyes, drawn the anime way: a downward crescent with three lashes flicking out at the outer corner
    eye = [mask_point(s * (0.2 + 0.36 * t), 0.06 - 0.1 * math.sin(math.pi * t) + 0.05 * t, 0.019) for t in [i / 10 for i in range(11)]]
    glows["Head"].append(K.tube(eye, lambda t: 0.007 + 0.01 * math.sin(math.pi * min(1.0, t * 1.1)), sides=4, name="eye"))
    for q in range(3):
        u0 = 0.48 + 0.04 * q
        lash = [mask_point(s * (u0 + 0.09 * t), 0.06 + 0.03 * q - 0.08 * t * (1 + q * 0.4), 0.02) for t in (0, 0.5, 1)]
        glows["Head"].append(K.tube(lash, lambda t: 0.0045 * (1 - t) + 0.0006, sides=3, name="lash"))
    tear = [mask_point(s * 0.4, -0.06 - 0.34 * t, 0.018) for t in [i / 8 for i in range(9)]]
    glows["Head"].append(K.tube(tear, lambda t: 0.004 * (1 - 0.7 * t), sides=4, name="tear"))
# a small calm mouth: a short rose curve
mouth = [mask_point(-0.09 + 0.18 * t, -0.5 - 0.04 * math.sin(math.pi * t), 0.016) for t in [i / 6 for i in range(7)]]
pieces["Head"].append(K.paint(K.tube(mouth, lambda t: 0.004 * math.sin(math.pi * t) + 0.001, sides=4, name="mouth"), lambda p, n, ao, fi: N.mix(ROSE, VERM_ROSE, 0.5), occlusion=False))
# a crescent gem on the brow
gem = [mask_point(0.09 * math.cos(t), 0.62 + 0.1 * math.sin(t), 0.02) for t in [math.pi * (0.2 + 1.6 * i / 10) for i in range(11)]]
glows["Head"].append(K.tube(gem, lambda t: 0.006 + 0.008 * math.sin(math.pi * t), sides=5, name="gem"))

# hair (rev 3): wide flat clumps the way anime hair is drawn (a few big locks, pointed tips, an S-curve in the
# wind), not many thin strands; dark violet at the root clearing to pale glowing glass at the tip
HAIR_T = N.rgb(214, 226, 255)
for k in range(11):
    sgn = -1 if k % 2 == 0 else 1
    a = sgn * (1.45 + 1.6 * (k // 2) / 5) if k < 10 else math.pi
    root = HC + Vector((math.sin(a) * 0.11, math.cos(a) * 0.11 - 0.02, 0.18 + 0.05 * math.cos(a)))
    length = 1.05 + 0.35 * math.cos(a * 0.5) ** 2 + rr.uniform(-0.1, 0.1)
    side = math.sin(a)
    wind = rr.uniform(0.06, 0.14)
    p1 = root + Vector((side * 0.2, -0.2, 0.06))
    p2 = root + Vector((side * 0.3 + wind, -0.36, -length * 0.42))
    p3 = root + Vector((side * 0.2 + wind * 2.2, -0.5 - wind, -length))
    pts = K.bez(root, p1, p2, p3, n=14)
    w = 0.07 - 0.012 * (k // 2) / 5
    strand = K.tube(pts, lambda t, w=w: w * math.sin(math.pi * min(1.0, 0.18 + t * 0.95)) ** 0.7 + 0.002, sides=6,
                    name="hair", flat=0.22, twist=rr.uniform(-0.5, 0.5))
    def hcol(p, n, ao, fi, root=root, length=length):
        t = max(0.0, min(1.0, (root.z - p.z) / length))
        c = N.mix(HAIR_D, HAIR, 0.25 + 0.75 * t ** 0.8)
        c = N.mix(c, HAIR_T, max(0.0, t - 0.7) * 2.0)
        c = toon(c, n, ao, 0.62)
        # the anime "angel ring": a bright band of sheen across the hair near the crown
        ring = math.exp(-((t - 0.16) / 0.05) ** 2) * max(0.0, n.y * 0.5 + n.z * 0.5 + 0.2)
        return N.mix(c, HAIR_T, min(0.85, ring))
    K.paint(strand, hcol, dist=0.15, rays=6)
    pieces["Head"].append(strand)
    if k % 3 == 1:
        glows["Head"].append(K.tube(pts[-4:], lambda t: 0.007 * (1 - t), sides=3, name="hairtip"))
# two side locks framing the mask (the anime touch), falling in front of the shoulders
for s_ in (-1, 1):
    root = HC + Vector((s_ * 0.13, 0.02, 0.16))
    pts = K.bez(root, root + Vector((s_ * 0.06, 0.05, -0.1)), root + Vector((s_ * 0.09, 0.07, -0.35)), root + Vector((s_ * 0.06, 0.1, -0.62)), n=14)
    lock = K.tube(pts, lambda t: 0.04 * math.sin(math.pi * min(1.0, 0.2 + t)) ** 0.6 + 0.002, sides=6, name="lock", flat=0.25, twist=0.4 * s_)
    K.paint(lock, lambda p, n, ao, fi: toon(N.mix(HAIR, HAIR_T, max(0.0, min(1.0, (HC.z - p.z) / 0.6))), n, ao, 0.62), dist=0.15, rays=6)
    pieces["Head"].append(lock)

# crown: a fan of crystal points behind the head on a silver band
band = [HC + Vector((math.sin(t) * 0.15, -0.09 + 0.02 * math.cos(t), 0.2 + math.cos(t) * 0.12)) for t in [-1.3 + 2.6 * i / 16 for i in range(17)]]
pieces["Head"].append(K.paint(K.tube(band, 0.013, sides=5, name="crownband"), silver, dist=0.1))
for k in range(9):
    t = -1.15 + 2.3 * k / 8
    base = HC + Vector((math.sin(t) * 0.15, -0.1, 0.2 + math.cos(t) * 0.12))
    d = Vector((math.sin(t) * 0.8, -0.25, math.cos(t))).normalized()
    L = 0.36 - 0.2 * abs(t) / 1.15 + rr.uniform(-0.04, 0.04)
    c = K.crystal(base, d, L, 0.028, sides=4, name="crown", seed=k + 90)
    if k == 4:
        glows["Head"].append(c)
    else:
        pieces["Head"].append(K.paint_faces(c, glass_facets, occlusion=False))

# the veil the monster is named for: sheer glass cloth from the crown band, falling behind the hair to the shoulder
# blades, its hem cut into points, folds rippling
vrows = []
for j in range(12):
    v = j / 11
    row = []
    for i in range(15):
        u = -1 + 2 * i / 14
        th = u * 1.5
        r = 0.17 + 0.24 * v
        z = 0.24 - v * 0.95 - 0.05 * math.cos(u * 6) * v
        if j == 11:
            z -= 0.08 * (1 if i % 2 == 0 else 0.2)
        r *= 1 + 0.06 * v * math.sin(u * 9)
        row.append(tuple(HC + Vector((math.sin(th) * r, -math.cos(th) * r * 0.9 - 0.06 - 0.1 * v, z))))
    vrows.append(row)
veil = K.sheet(vrows, name="veil", thick=0.008)
K.paint(veil, lambda p, n, ao, fi: toon(N.mix(N.mix(GLASS_V, VIOLET, 0.4), PEARL_S, max(0.0, min(1.0, (HC.z + 0.24 - p.z) / 1.0))), n, ao, 0.55), dist=0.2, rays=6)
pieces["Head"].append(veil)
glows["Head"].append(K.tube([Vector(p) for p in vrows[-1]], 0.0045, sides=3, name="veilhem"))

# ---------------------------------------------------------------------------------------------------------------
# Halo (frame at the halo joint, behind the head): five silver arcs, crystals in the gaps

for k in range(5):
    a0 = 2 * math.pi * k / 5 + 0.16
    a1 = 2 * math.pi * (k + 1) / 5 - 0.16
    arc = [Vector((math.cos(a0 + (a1 - a0) * i / 14) * 0.46, 0, math.sin(a0 + (a1 - a0) * i / 14) * 0.46)) for i in range(15)]
    pieces["Halo"].append(K.paint(K.tube(arc, lambda t: 0.011 + 0.008 * math.sin(math.pi * t), sides=5, name="halo"), silver, occlusion=False))
    inner_arc = [p * 0.93 for p in arc[2:-2]]
    glows["Halo"].append(K.tube(inner_arc, 0.004, sides=4, name="haloglow"))
    g = 2 * math.pi * (k + 1) / 5
    c = K.crystal(Vector((math.cos(g) * 0.42, 0, math.sin(g) * 0.42)), (math.cos(g), 0, math.sin(g)), 0.11, 0.022, sides=4, name="halocrystal", seed=k + 70)
    pieces["Halo"].append(K.paint_faces(c, glass_facets, occlusion=False))

# ---------------------------------------------------------------------------------------------------------------
# Arms (frame at the shoulder joint)


def arm(piece, s):
    pts = [(0, 0, 0), (s * 0.1, 0.06, -0.5), (s * 0.13, 0.14, -0.96), (s * 0.14, 0.17, -1.06)]
    a = K.skin(pts, [(0, 1), (1, 2), (2, 3)], [(0.068, 0.062), (0.048, 0.044), (0.034, 0.03), (0.044, 0.02)], subdiv=2, name="arm")
    K.facet(a, 0.42)
    K.paint_faces(a, glass_facets, dist=0.25)
    pieces[piece].append(a)
    wrist = Vector(pts[2])
    palm = Vector(pts[3])
    # blade fingers: long crystal claws curving in
    for f in range(4):
        spread = (f - 1.5) * 0.035
        thumb = f == 0
        d0 = Vector((s * (0.02 + spread * 0.4) - (s * 0.05 if thumb else 0), 0.06 + (0.05 if thumb else 0), -1.0)).normalized()
        L = 0.2 if thumb else 0.34 - abs(f - 2) * 0.03
        p0 = palm + Vector((spread * s, 0.01, -0.02))
        p3 = p0 + d0 * L + Vector((0, 0.08, 0))
        fpts = K.bez(p0, p0 + d0 * L * 0.4, p3 - Vector((0, 0.06, -0.06)), p3, n=10)
        fin = K.tube(fpts, lambda t: 0.014 * (1 - t) + 0.001, sides=4, name="claw", flat=0.6)
        K.paint_faces(fin, glass_facets, occlusion=False)
        pieces[piece].append(fin)
        if not thumb:
            glows[piece].append(K.tube(fpts[-3:], lambda t: 0.004 * (1 - t), sides=3, name="clawtip"))
    # bracelet and a hanging crystal
    br = [wrist + Vector((math.sin(t) * 0.045, math.cos(t) * 0.04, 0.02 * math.sin(t * 2))) for t in [2 * math.pi * i / 16 for i in range(17)]]
    pieces[piece].append(K.paint(K.tube(br, 0.012, sides=5, name="bracelet"), silver, occlusion=False))
    c = K.crystal(wrist + Vector((s * 0.05, 0.0, -0.03)), (s * 0.2, 0, -1), 0.08, 0.018, sides=4, name="charm", seed=5 if s > 0 else 6)
    glows[piece].append(c)
    # a light vein down the forearm
    vein = K.surface_path(a, [Vector(pts[1]) + (Vector(pts[2]) - Vector(pts[1])) * t + Vector((0, 0.06, 0)) for t in [i / 8 for i in range(9)]], lift=0.004)
    glow_tube(piece, vein, r=0.005, sides=4)
    # the tennyo's sleeve (rev 3): a bell that opens from the upper arm and flares out past the wrist, its hem
    # scalloped, the back hanging longer; it swings outward like it caught the wind
    elbow = Vector(pts[1])
    top = Vector(pts[0]) + (elbow - Vector(pts[0])) * 0.6
    rows = []
    for j in range(11):
        v = j / 10
        row = []
        for i in range(17):
            th = 2 * math.pi * i / 16
            back = 0.5 - 0.5 * math.cos(th - math.pi)  # 1 at the back of the arm
            r = 0.062 + 0.23 * v ** 1.5 * (0.7 + 0.3 * back)
            drop = v * (0.62 + 0.3 * back)
            if j == 10:
                drop += 0.05 * (0.5 + 0.5 * math.cos(th * 4))
            x = top.x + s * (0.02 + 0.12 * v * v) + math.sin(th) * r
            y = top.y + math.cos(th) * r * 0.9 - 0.05 * v
            z = top.z - drop
            row.append((x, y, z))
        rows.append(row)
    sl = K.sheet(rows, name="sleeve", thick=0.012)
    def scol(p, n, ao, fi):
        v = max(0.0, min(1.0, (top.z - p.z) / 0.9))
        c = N.mix(N.mix(GLASS_D, GLASS_V, 0.7), N.mix(PEARL_S, ROSE, 0.3), v ** 1.2)
        return toon(c, n, ao, 0.6)
    K.paint(sl, scol, dist=0.25)
    pieces[piece].append(sl)
    glow_tube(piece, [Vector(p) for p in rows[-1]], r=0.005, sides=4)


arm("ArmL", -1)
arm("ArmR", 1)

# ---------------------------------------------------------------------------------------------------------------
# Ribbon (frame at the ribbon joint): the hagoromo

JR = J["Ribbon"]
path_body = [(-0.92, 0.3, 0.05), (-0.95, 0.05, 0.55), (-0.78, -0.3, 1.0), (-0.45, -0.52, 1.36), (-0.05, -0.5, 1.42),
             (0.35, -0.42, 1.3), (0.62, -0.18, 1.08), (0.82, 0.12, 0.7), (0.98, 0.22, 0.2), (1.18, 0.0, -0.35),
             (1.05, -0.35, -0.85), (1.28, -0.62, -1.35), (1.02, -0.86, -1.85), (0.7, -0.8, -2.15)]
path = catmull([Vector(p) - JR for p in path_body], n=96)
rows = []
edge_a = []
for i, p in enumerate(path):
    t = i / (len(path) - 1)
    a = path[max(0, i - 1)]
    b = path[min(len(path) - 1, i + 1)]
    tan = (b - a).normalized()
    o2 = Vector((p.x, p.y + 0.3, 0))
    out = o2.normalized() if o2.length > 1e-3 else Vector((1, 0, 0))
    side = tan.cross(out).normalized()
    tw = math.sin(t * math.pi * 3.2) * 0.9
    side = Matrix.Rotation(tw, 3, tan) @ side
    w = 0.05 + 0.015 * math.sin(t * math.pi * 5) + 0.02 * t
    rows.append([tuple(p - side * w), tuple(p - side * w * 0.33), tuple(p + side * w * 0.33), tuple(p + side * w)])
    edge_a.append(p + side * w)
rib = K.sheet([[r[k] for r in rows] for k in range(4)], name="hagoromo", thick=0.01)


def rib_col(p, n, ao, fi):
    q = p + JR
    t = max(0.0, min(1.0, (2.1 - q.z) / 4.3))
    c = N.mix(N.mix(VIOLET, GLASS_D, 0.3), N.mix(GLASS_D, ROSE, 0.25), t ** 0.9)
    c = N.mix(c, ROSE, 0.35 * max(0.0, -n.z))
    return toon(c, n, ao, 0.55)


K.paint(rib, rib_col, dist=0.2, rays=6)
pieces["Ribbon"].append(rib)
# light only gathers at the two trailing ends (a full neon edge made the scarf read as a hoop)
glow_tube("Ribbon", edge_a[:10], r=0.006, sides=4)
glow_tube("Ribbon", edge_a[-16:], r=0.006, sides=4)

# ---------------------------------------------------------------------------------------------------------------

counts = {k: sum(K.tris(o) for o in v) for k, v in pieces.items()}
gcounts = {k: sum(K.tris(o) for o in v) for k, v in glows.items()}
print("TRIS", counts, "GLOW", gcounts, "TOTAL", sum(counts.values()) + sum(gcounts.values()))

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
    N.paint(g, S.flat(N.rgb(26, 24, 52)))
    allp.append(g)
    c = Vector((0, 0, 3.0))
    views = [("front", c + Vector((1.6, 7.2, 0.5)), c), ("side", c + Vector((7.4, 1.2, 0.4)), c), ("back", c + Vector((-3.2, -6.8, 1.0)), c),
             ("face", c + Vector((0.32, 1.35, 1.42)), c + Vector((0, 0, 1.3)))]
    S.render_set(allp, {"violet": (allg, (0.78, 0.62, 1.0))}, outdir, "shardveil", views, size=(720, 720),
                 lights=[((4, 6, 8), (0.85, 0.9, 1.0), 1500, 2), ((-5, -3, 5), (0.6, 0.5, 1.0), 700, 2), ((0, 3, 1.5), (0.8, 0.6, 1.0), 260, 2)], world=0.35, lens=40)
