"""Hollowmask: the Moonwell Sanctum's shadow yokai (DUNGEON.md "Redesign v2", new monsters).

A floating porcelain fox mask (kitsune: white glaze, vermillion brush markings, gold rim, crescent eyes that glow
moon-cyan) over a hooded cloak of ink ribbons that frays into wisps, two clawed shadow hands with glowing tips, and
two ribbon tails trailing behind like a fox's. Reads at a glance: the white mask on a black silhouette.

Each animated part is its own piece in its bone's frame (the joint at the origin), exported as a data module the
client welds to the bone (Models.hollowmask builds the bones; MobFx animates them). Facing Blender +Y (Roblox -Z).

    blender -b -P tools/blender/mob_hollowmask.py -- <outdir> [render] [export <meshdir>]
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

PORCELAIN = N.rgb(244, 240, 236)
PORC_SH = N.rgb(198, 196, 214)
VERM = N.rgb(222, 58, 64)
VERM_D = N.rgb(160, 34, 52)
GOLD = S.GOLD
INK = N.rgb(20, 18, 34)
INK2 = N.rgb(44, 38, 72)
VIOLET = N.rgb(110, 84, 170)
INK_SH = N.rgb(12, 10, 30)
INK_RIM = N.rgb(126, 110, 220)
FOX = N.rgb(120, 220, 255)
PAPER = N.rgb(238, 226, 196)
PAPER_SH = N.rgb(186, 168, 150)
GOLD_SH = N.rgb(150, 98, 52)


def gold(p, n, ao, fi):
    c = K.cel(GOLD, GOLD_SH, n, ao, edge=0.07)
    return N.mix(c, (1, 0.96, 0.8), max(0.0, n.dot(K.KEY)) ** 14 * 0.8)


def ink(p, n, ao, fi, lift=0.0):
    # the shadow body: near-black ink lit in violet, a cool rim where it turns away (anime "dark" materials are
    # never flat black: they keep a readable light side and a rim)
    return K.cel(N.mix(INK2, VIOLET, 0.25 + lift), INK_SH, n, ao, rim=INK_RIM)
EYE = (1, 1, 1)

# joints (Blender, body frame: root at the origin, facing +Y)
J = {
    "Mask": Vector((0, 0.35, 1.05)),
    "Cloak": Vector((0, 0, 0.95)),
    "HandL": Vector((-1.55, 0.55, 0.25)),
    "HandR": Vector((1.55, 0.55, 0.25)),
    "TailL": Vector((-0.35, -0.65, 0.1)),
    "TailR": Vector((0.35, -0.65, 0.1)),
}
pieces = {k: [] for k in J}
glows = {k: [] for k in J}


def shell(rx, ry, rz, segs_u=28, segs_v=18, front_only=True, fn=None):
    """An ellipsoid shell (two-sided thin), optionally front half only; fn(v) moves each vertex."""
    bm = bmesh.new()
    grid = []
    vmax = math.pi
    for j in range(segs_v + 1):
        th = vmax * j / segs_v  # 0 top .. pi bottom
        row = []
        for i in range(segs_u + 1):
            ph = (math.pi * i / segs_u) if front_only else (2 * math.pi * i / segs_u)
            x = rx * math.sin(th) * math.cos(ph)
            y = ry * math.sin(th) * math.sin(ph)
            z = rz * math.cos(th)
            p = Vector((x, y, z))
            if fn:
                p = fn(p)
            row.append(bm.verts.new(p))
        grid.append(row)
    for j in range(segs_v):
        for i in range(segs_u):
            bm.faces.new((grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]))
    # thickness: solidify
    ob = N.obj_from_bmesh(bm, "shell")
    m = ob.modifiers.new("solid", "SOLIDIFY")
    m.thickness = 0.07
    m.offset = -1
    N.apply_mods(ob)
    return ob


# --- the mask ----------------------------------------------------------------------------------------------------
def mask_shape(p):
    # a kitsune face: broad brow and cheekbones, the lower face drawn forward and down into a long fox muzzle
    x, y, z = p.x, p.y, p.z
    # muzzle: a wedge pulled out of the lower middle, longest at the nose line
    m = max(0.0, 1.0 - (x / 0.38) ** 2) * max(0.0, 1.0 - ((z + 0.3) / 0.5) ** 2)
    y += m * 1.0
    z -= m * 0.12
    if z < -0.25:
        x *= 1.0 - min(0.55, (-0.25 - z) * 0.75)  # the jaw tapers to the muzzle
    if -0.05 < z < 0.45:
        x *= 1.08  # cheekbones
    if z > 0.55:
        y *= 0.85  # a flatter brow
    return Vector((x, y, z))


mask = shell(0.82, 0.42, 0.98, segs_u=50, segs_v=36, fn=mask_shape)


def mask_paint(p, n, fi, mi):
    # plain glaze in two cel steps, a gold rim, ink inside; the markings are decals (below), not paint
    x, y, z = p.x, p.y, p.z
    if n.y < -0.3 and y < 0.3:
        return INK2
    if y < 0.1 and n.y > -0.3:
        return GOLD
    return PORCELAIN if n.z > -0.35 else PORC_SH


def mask_glaze(p, n, ao, fi):
    x, y, z = p.x, p.y, p.z
    if n.y < -0.3 and y < 0.3:
        return INK2
    if y < 0.1 and n.y > -0.3:
        return gold(p, n, ao, fi)
    # porcelain: a warm lit side, a cool lilac shadow, a soft pink at the muzzle and the cheeks
    c = K.cel(PORCELAIN, PORC_SH, n, ao, edge=0.16)
    blush = math.exp(-(((abs(x) - 0.42) / 0.14) ** 2 + ((z + 0.05) / 0.1) ** 2))
    return N.mix(c, N.rgb(246, 196, 206), 0.45 * blush)


K.paint(mask, mask_glaze, dist=0.3, rays=8)

# --- decals: the brush markings as thin meshes laid on the glaze (crisp at any distance) --------------------------
from mathutils.bvhtree import BVHTree
dg = bpy.context.evaluated_depsgraph_get()
bvh = BVHTree.FromObject(mask, dg)


def on_mask(x, z, lift=0.012):
    """The point on the mask's front surface at (x, z), seen from the front; lifted off it along the normal."""
    hit = bvh.ray_cast(Vector((x, 3.0, z)), Vector((0, -1, 0)))
    if hit[0] is None:
        return None
    return hit[0] + hit[1] * lift


def decal_poly(pts2d, colour, lift=0.012, name="decal"):
    """A filled flat-coloured shape (fan from its centre) laid on the mask; pts2d in (x, z) counter-clockwise."""
    cx = sum(p[0] for p in pts2d) / len(pts2d)
    cz = sum(p[1] for p in pts2d) / len(pts2d)
    bm = bmesh.new()
    c = on_mask(cx, cz, lift)
    ring = [on_mask(x, z, lift) for (x, z) in pts2d]
    if c is None or any(r is None for r in ring):
        return None
    vc = bm.verts.new(c)
    vr = [bm.verts.new(r) for r in ring]
    for k in range(len(vr)):
        bm.faces.new((vc, vr[k], vr[(k + 1) % len(vr)]))
    ob = N.obj_from_bmesh(bm, name)
    N.paint(ob, S.flat(colour))
    return ob


def decal_stroke(pts2d, width, colour, lift=0.014, taper=True, name="stroke"):
    """A brush stroke along a path (x, z), tapering at both ends."""
    bm = bmesh.new()
    rows = []
    n = len(pts2d)
    for k, (x, z) in enumerate(pts2d):
        a = pts2d[max(k - 1, 0)]; b = pts2d[min(k + 1, n - 1)]
        tx, tz = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tx, tz) or 1
        nx, nz = -tz / L, tx / L
        t = k / (n - 1)
        w = width * (math.sin(math.pi * t) ** 0.6 if taper else 1) + 0.004
        p0 = on_mask(x + nx * w, z + nz * w, lift)
        p1 = on_mask(x - nx * w, z - nz * w, lift)
        if p0 is None or p1 is None:
            return None
        rows.append((bm.verts.new(p0), bm.verts.new(p1)))
    for k in range(n - 1):
        bm.faces.new((rows[k][0], rows[k][1], rows[k + 1][1], rows[k + 1][0]))
    ob = N.obj_from_bmesh(bm, name)
    N.paint(ob, S.flat(colour))
    return ob


decals = []
for sgn in (-1, 1):
    # eye socket: a slanted crescent of ink
    ex, ez, tilt = 0.34 * sgn, 0.2, 0.42 * sgn
    sock = []
    for k in range(16):
        a = 2 * math.pi * k / 16
        u, v = math.cos(a) * 0.25, math.sin(a) * 0.085 * (1.0 if math.sin(a) > 0 else 0.6)
        sock.append((ex + u * math.cos(tilt) - v * math.sin(tilt), ez + u * math.sin(tilt) + v * math.cos(tilt)))
    if sgn < 0:
        sock.reverse()
    decals.append(decal_poly(sock, INK, 0.01, "socket"))
    # vermillion liner sweeping up and out above the eye
    liner = []
    for k in range(10):
        t = k / 9
        u = -0.16 + 0.5 * t
        v = 0.12 + 0.12 * t * t
        liner.append((ex + sgn * 0 + (u * math.cos(tilt) - v * math.sin(tilt)) * (1 if sgn > 0 else 1), ez + u * math.sin(tilt) + v * math.cos(tilt)))
    liner = [(sgn * abs(x), z) for (x, z) in liner]
    decals.append(decal_stroke(liner, 0.035, VERM, name="liner"))
    # three whiskers fanning back from the muzzle
    for (zz, slope) in ((-0.1, 0.28), (-0.2, 0.05), (-0.3, -0.2)):
        w = [(sgn * (0.3 + 0.36 * t), zz + 0.36 * t * slope) for t in [k / 7 for k in range(8)]]
        decals.append(decal_stroke(w, 0.022, VERM, name="whisker"))
    # a small swirl on each temple
    sw = [(sgn * (0.58 + 0.1 * math.cos(a)), 0.62 + 0.1 * math.sin(a) + 0.02 * a) for a in [k * 0.45 for k in range(12)]]
    decals.append(decal_stroke(sw, 0.022, VERM, name="swirl"))
# the brow flame: a teardrop with a split tip, and a gold jewel at its base
flame = []
for k in range(24):
    t = k / 23
    a = math.pi * 2 * t
    r = 0.11 * (1 - math.sin(a / 2) ** 6 * 0.0)
    x = math.sin(a) * 0.11 * (1 - (math.cos(a) + 1) / 2 * 0.0)
flame_r = [(0.0, 0.92), (0.05, 0.8), (0.11, 0.66), (0.12, 0.56), (0.08, 0.49), (0.0, 0.47), (-0.08, 0.49), (-0.12, 0.56), (-0.11, 0.66), (-0.05, 0.8)]
decals.append(decal_poly(list(reversed(flame_r)), VERM, 0.012, "flame"))
decals.append(decal_poly([(0.0, 0.86), (0.025, 0.76), (0.0, 0.66), (-0.025, 0.76)][::-1], PORCELAIN, 0.02, "flamesplit"))
# nose tip and the smile along the muzzle
decals.append(decal_poly([(0.0, -0.1), (0.07, -0.16), (0.0, -0.24), (-0.07, -0.16)][::-1], INK, 0.015, "nose"))
decals = [d for d in decals if d is not None]
print("decals", len(decals))
parts_mask = [mask] + decals
# ears (rev 3): curved, thick, cupped plates; vermillion inside with white fur tufts, a gold ring at the base
for sgn in (-1, 1):
    rows = []
    for j in range(9):
        v = j / 8
        row = []
        for i in range(9):
            u = -1 + 2 * i / 8
            w = 0.24 * (1 - v ** 1.3)
            x = sgn * (0.47 + 0.18 * v) + u * w
            cup = 0.07 * (1 - u * u) * (1 - v)
            y = 0.06 + 0.12 * v - cup
            z = 0.66 + 0.85 * v + 0.05 * abs(u) * (1 - v)
            row.append((x, y, z))
        rows.append(row)
    ear = K.sheet(rows, name="ear", thick=0.05)
    def ear_col(p, n, ao, fi, sgn=sgn):
        inner = n.y > 0.25 and abs(abs(p.x) - (0.47 + 0.18 * (p.z - 0.66) / 0.85)) < 0.16 * (1.6 - (p.z - 0.66) / 0.85)
        if inner and p.z < 1.38:
            return K.cel(VERM, VERM_D, n, ao)
        return K.cel(PORCELAIN, PORC_SH, n, ao, edge=0.16)
    K.paint(ear, ear_col, dist=0.25, rays=6)
    parts_mask.append(ear)
    for q in range(4):
        b0 = Vector((sgn * (0.42 + 0.06 * q), 0.13, 0.72 + 0.05 * q))
        tuft = K.bez(b0, b0 + Vector((sgn * 0.02, 0.04, 0.12)), b0 + Vector((sgn * 0.05, 0.03, 0.24)), b0 + Vector((sgn * 0.08, 0.0, 0.34 - 0.04 * q)), n=8)
        t_ob = K.tube(tuft, lambda t: 0.022 * (1 - t) + 0.002, sides=4, flat=0.4, name="tuft")
        parts_mask.append(K.paint(t_ob, lambda p, n, ao, fi: K.cel(PORCELAIN, PORC_SH, n, ao), occlusion=False))
    ring = [Vector((sgn * 0.62 + math.cos(t) * 0.05, 0.12, 0.8 + math.sin(t) * 0.07)) for t in [2 * math.pi * i / 12 for i in range(13)]]
    parts_mask.append(K.paint(K.tube(ring, 0.014, sides=5, name="earring"), gold, occlusion=False))
# a suzu bell on a vermillion cord at each side of the mask, an ofuda talisman strip hanging beside it
def suzu(at):
    b = K.skin([at, at + Vector((0, 0, 0.001))], [(0, 1)], [0.085, 0.085], subdiv=2, name="bell")
    K.paint(b, gold, dist=0.1)
    out = [b]
    slot = [at + Vector((math.sin(t) * 0.07, 0.07, -0.035)) for t in [-1.0 + 2.0 * i / 6 for i in range(7)]]
    out.append(K.paint(K.tube(slot, 0.008, sides=4, name="slot"), lambda p, n, ao, fi: INK, occlusion=False))
    return out
for sgn in (-1, 1):
    top = Vector((sgn * 0.8, 0.1, 0.05))
    cord = K.bez(top, top + Vector((sgn * 0.05, 0.02, -0.15)), top + Vector((sgn * 0.02, 0.03, -0.3)), top + Vector((0, 0.02, -0.42)), n=10)
    parts_mask.append(K.paint(K.tube(cord, 0.016, sides=5, name="cord", twist=8), lambda p, n, ao, fi: K.cel(VERM, VERM_D, n, ao), occlusion=False))
    parts_mask += suzu(cord[-1] + Vector((0, 0, -0.08)))
    # the paper strip: slightly curled, ink brush glyphs down it
    ox = sgn * 0.93
    strip = [[(ox + u * 0.045 + 0.02 * math.sin(v * 3), 0.02 + 0.03 * math.sin(v * 2.4 + u), 0.15 - v * 0.75) for u in (-1, 1)] for v in [i / 10 for i in range(11)]]
    paper = K.sheet(strip, name="ofuda", thick=0.006)
    parts_mask.append(K.paint(paper, lambda p, n, ao, fi: K.cel(PAPER, PAPER_SH, n, ao), occlusion=False))
    for g in range(4):
        z0 = 0.06 - g * 0.17
        gl_ = [Vector((ox - 0.022 + 0.044 * t, 0.075 + 0.03 * math.sin((0.15 - z0) * 2.4), z0 - 0.04 * math.sin(t * 3 + g))) for t in (0, 0.5, 1)]
        parts_mask.append(K.paint(K.tube(gl_, 0.007, sides=3, name="glyph"), lambda p, n, ao, fi: VERM_D if g == 0 else INK, occlusion=False))
# the glowing eyes: crescents floating a hair in front of the sockets
for sgn in (-1, 1):
    bm = bmesh.new()
    pts = []
    for k in range(9):
        t = k / 8
        a = -0.9 + 1.8 * t
        pts.append((math.sin(a) * 0.22, math.cos(a) * 0.07 - 0.02 * (1 - (2 * t - 1) ** 2)))
    centre = Vector((sgn * 0.36, 0.0, 0.22))
    rot = 0.45 * sgn
    prev = None
    for (u, v) in pts:
        for wv in (v + 0.035, v - 0.035):
            pass
    ring = []
    for (u, v) in pts:
        x = centre.x + (u * math.cos(rot) - v * math.sin(rot))
        z = centre.z + (u * math.sin(rot) + v * math.cos(rot))
        # project onto the mask surface: front of the ellipsoid there
        yy = 0.42 * math.sqrt(max(0.0, 1 - (x / 0.82) ** 2 - (z / 0.98) ** 2)) + 0.02
        ring.append(Vector((x, yy, z)))
    for k in range(len(ring) - 1):
        a0, a1 = ring[k], ring[k + 1]
        up = Vector((0, 0, 0.05))
        S.quad(bm, a0 - up, a1 - up, a1 + up, a0 + up)
    glows["Mask"].append(S.glow_obj(bm))
# the hood (rev 3): soft cloth falling from a peak behind the ears to the shoulders, folds catching violet light
hrows = []
for j in range(15):
    v = j / 14
    row = []
    for i in range(21):
        th = math.pi * (0.06 + 0.88 * i / 20)
        if j <= 8:
            # a dome over the back of the head, peaking just behind the brow
            phi = 0.18 + (math.pi / 2 - 0.18) * j / 8
            r = 0.8 * math.sin(phi)
            z = 0.1 + 0.62 * math.cos(phi)
        else:
            w = (j - 8) / 6
            r = 0.8 + 0.28 * w ** 1.2
            z = 0.1 - 0.95 * w
        r *= 1 + 0.05 * (j / 14) * math.sin(th * 7)
        x = -math.cos(th) * r
        y = -math.sin(th) * r * 0.6 - 0.02
        row.append((x, y, z))
    hrows.append(row)
hood = K.sheet(hrows, name="hood", thick=0.04)
K.paint(hood, lambda p, n, ao, fi: ink(p, n, ao, fi, 0.1), dist=0.5, rays=8)
parts_mask.append(hood)
MASK_C = Vector((0, 0.55, 1.65))  # where the mask's centre sits in the body frame
for ob in parts_mask:
    ob.matrix_world = Matrix.Translation(MASK_C - J["Mask"]) @ ob.matrix_world
for ob in glows["Mask"]:
    ob.matrix_world = Matrix.Translation(MASK_C - J["Mask"]) @ ob.matrix_world
pieces["Mask"] = parts_mask

# --- the cloak (rev 3): torn layered ink cloth from the collar, the hem curling into wisps tipped with foxfire --
rr = random.Random(3)
cloak = []


def cloak_layer(r0, r1, length, folds, amp, open_front, segs, rows, tear, lift):
    th0, th1 = open_front, 2 * math.pi - open_front
    grid = []
    for j in range(rows + 1):
        v = j / rows
        row = []
        for i in range(segs + 1):
            th = th0 + (th1 - th0) * i / segs
            r = r0 + (r1 - r0) * (v ** 0.8)
            r *= 1 + 0.08 * v * math.sin(th * 2 + 1.3)
            r *= 1 + (0.03 + amp * v) * (math.sin(folds * th + v * 3) * 0.6 + math.sin(folds * 2.3 * th + 1.1) * 0.25 * v)
            L = length * (0.85 + 0.15 * math.cos(th) * -1)
            z = -v * L
            if j == rows:
                z -= tear * (0.3 + 0.7 * ((i * 7919) % 13) / 12) * (1 if i % 2 == 0 else 0.3)
            row.append((math.sin(th) * r, math.cos(th) * r * 0.85, z))
        grid.append(row)
    ob = K.sheet(grid, name="cloak", thick=0.035)
    K.paint(ob, lambda p, n, ao, fi: ink(p, n, ao, fi, lift * (1 + p.z / 3)), dist=0.6, rays=8)
    return ob, grid


inner, gi = cloak_layer(0.62, 1.2, 2.3, 13, 0.1, 0.0, 48, 13, 0.32, 0.0)
outer, go = cloak_layer(0.72, 1.5, 1.85, 9, 0.15, 0.55, 44, 12, 0.5, 0.15)
cloak += [inner, outer]
# wisps: the torn hem's points curl away as ink smoke, foxfire at the ends of a few
for i in range(0, len(gi[-1]), 3):
    b0 = Vector(gi[-1][i])
    out = Vector((b0.x, b0.y, 0)).normalized()
    curl = 1 if i % 4 == 0 else -1
    L = rr.uniform(0.25, 0.45)
    tang = Vector((-out.y, out.x, 0)) * curl
    pts = K.bez(b0, b0 + out * 0.12 + Vector((0, 0, -L * 0.5)), b0 + out * 0.3 + tang * 0.2 + Vector((0, 0, -L * 0.6)), b0 + out * 0.38 + tang * 0.32 + Vector((0, 0, -L * 0.2)), n=10)
    w = K.tube(pts, lambda t: 0.09 * (1 - t) ** 1.1 + 0.003, sides=6, flat=0.3, name="wisp")
    cloak.append(K.paint(w, lambda p, n, ao, fi: ink(p, n, ao, fi, 0.35), occlusion=False))
    if i % 6 == 0:
        glows["Cloak"].append(K.tube(pts[-3:], lambda t: 0.014 * (1 - t) + 0.002, sides=4, name="wisptip"))
# the lining: a thin line of foxfire down both front edges of the outer cloak
for e in (0, -1):
    glows["Cloak"].append(K.tube([Vector(r[e]) * 0.99 for r in go], 0.012, sides=4, name="lining"))
# the core: a smooth dark body so the gaps never show through
core = K.skin([(0, 0, 0.1), (0, 0, -0.8), (0, 0, -1.7), (0, 0, -2.3)], [(0, 1), (1, 2), (2, 3)], [(0.6, 0.52), (0.85, 0.72), (0.6, 0.52), (0.2, 0.2)], subdiv=2, name="core")
cloak.append(K.paint(core, lambda p, n, ao, fi: INK_SH, occlusion=False))
# a twisted vermillion cord at the collar (a shimenawa rope, the shrine's boundary), gold clasp, paper streamers
for k in range(2):
    rope = [Vector((math.cos(a) * (0.76 + 0.035 * math.cos(a * 18 + k * math.pi)), math.sin(a) * 0.66 + 0.035 * math.sin(a * 18 + k * math.pi), 0.02 * math.sin(a * 18 + k * math.pi))) for a in [i * 2 * math.pi / 96 for i in range(97)]]
    cloak.append(K.paint(K.tube(rope, 0.05, sides=5, name="rope"), lambda p, n, ao, fi: K.cel(VERM, VERM_D, n, ao), occlusion=False))
for q in range(6):
    a = math.pi * (0.6 + 0.16 * q) + (math.pi * 0.2 if q >= 3 else 0)
    p0 = Vector((math.cos(a) * 0.78, math.sin(a) * 0.69, -0.04))
    zig = [p0, p0 + Vector((0.07, 0, -0.12)), p0 + Vector((-0.04, 0, -0.24)), p0 + Vector((0.06, 0, -0.38))]
    rows_ = [[tuple(z + Vector((-math.sin(a), math.cos(a), 0)) * w * 0.06) for w in (-1, 1)] for z in zig]
    sh = K.sheet(rows_, name="shide", thick=0.006)
    cloak.append(K.paint(sh, lambda p, n, ao, fi: K.cel(PAPER, PAPER_SH, n, ao), occlusion=False))
clasp = K.skin([(0, 0.7, 0.0), (0, 0.73, 0.001)], [(0, 1)], [(0.13, 0.05), (0.13, 0.05)], subdiv=2, name="clasp")
cloak.append(K.paint(clasp, gold, occlusion=False))
glows["Cloak"].append(K.crystal(Vector((0, 0.78, -0.05)), (0, 0.2, 1), 0.12, 0.04, sides=4, name="claspgem", seed=4))
pieces["Cloak"] = cloak


# --- hands: a slim palm, four long jointed fingers ending in claws, a thumb; tips glow ----------------------------
def hand(sgn):
    """Rev 3: a sculpted shadow hand. A skin-modifier skeleton (palm, four three-jointed fingers curling in, a thumb),
    subdivided smooth, knuckles picked out in violet light, long pale claws, a vermillion cord at the wrist with a
    paper talisman fluttering from it, and ink smoke trailing from the wrist."""
    out, gl = [], []
    P = [(0, -0.2, 0), (0, 0.05, 0), (0, 0.24, 0.02)]
    E = [(0, 1), (1, 2)]
    R = [(0.17, 0.12), (0.2, 0.1), (0.21, 0.09)]
    tips = []
    for f in range(4):
        spread = (f - 1.5) * 0.12
        base = Vector((spread, 0.3, 0.02))
        d = Vector((spread * 0.6, 1, 0)).normalized()
        idx = len(P)
        P.append(tuple(base)); E.append((2, idx)); R.append((0.05, 0.045))
        p = base
        curl = 0.0
        L0 = 0.42 - abs(f - 1.5) * 0.06
        for s_, L in enumerate((L0 * 0.42, L0 * 0.33, L0 * 0.25)):
            curl += 0.38
            dd = Vector((d.x, d.y * math.cos(curl), -math.sin(curl))).normalized()
            p = p + dd * L
            P.append(tuple(p)); E.append((len(P) - 2, len(P) - 1)); R.append((0.042 - 0.008 * s_, 0.038 - 0.008 * s_))
        tips.append((Vector(P[-2]), Vector(P[-1])))
    tb = Vector((-0.17, 0.05, 0.0))
    P += [tuple(tb), tuple(tb + Vector((-0.16, 0.16, -0.04))), tuple(tb + Vector((-0.2, 0.34, -0.12)))]
    n0 = len(P) - 3
    E += [(1, n0), (n0, n0 + 1), (n0 + 1, n0 + 2)]
    R += [(0.06, 0.05), (0.045, 0.04), (0.035, 0.032)]
    tips.append((Vector(P[-2]), Vector(P[-1])))
    hb = K.skin(P, E, R, subdiv=1, name="hand")
    K.paint(hb, lambda p, n, ao, fi: ink(p, n, ao, fi, 0.15), dist=0.2, rays=8)
    out.append(hb)
    for (a, b) in tips:
        d = (b - a).normalized()
        cl = K.bez(b, b + d * 0.1, b + d * 0.2 + Vector((0, 0, -0.06)), b + d * 0.26 + Vector((0, 0, -0.14)), n=8)
        c = K.tube(cl, lambda t: 0.03 * (1 - t) ** 0.9 + 0.002, sides=5, flat=0.7, name="claw")
        out.append(K.paint(c, lambda p, n, ao, fi: K.cel(N.rgb(214, 206, 246), N.rgb(120, 104, 190), n, ao), occlusion=False))
        gl.append(K.tube(cl[-3:], lambda t: 0.01 * (1 - t) + 0.001, sides=3, name="clawtip"))
    # knuckle lights: a short foxfire line over each knuckle
    for f in range(4):
        k0 = Vector(P[4 + f * 4]) + Vector((0, 0.02, 0.05))
        gl.append(K.tube([k0 - Vector((0.025, 0, 0)), k0 + Vector((0.025, 0, 0))], 0.007, sides=3, name="knuckle"))
    cord = [Vector((math.cos(a) * 0.19, -0.14 + 0.02 * math.sin(a * 3), math.sin(a) * 0.14)) for a in [i * 2 * math.pi / 20 for i in range(21)]]
    out.append(K.paint(K.tube(cord, 0.024, sides=5, name="cord", twist=10), lambda p, n, ao, fi: K.cel(VERM, VERM_D, n, ao), occlusion=False))
    strip = [[(0.17 + 0.05 * u, -0.16 - 0.05 * v - 0.03 * math.sin(v * 4), -0.08 - v * 0.42) for u in (-1, 1)] for v in [i / 7 for i in range(8)]]
    out.append(K.paint(K.sheet(strip, name="ofuda", thick=0.005), lambda p, n, ao, fi: K.cel(PAPER, PAPER_SH, n, ao), occlusion=False))
    for k in range(5):
        a = 2 * math.pi * k / 5
        b0 = Vector((math.cos(a) * 0.15, -0.2, math.sin(a) * 0.1))
        w = K.bez(b0, b0 + Vector((0, -0.2, 0)), b0 + Vector((math.cos(a) * 0.1, -0.4, -0.05)), b0 + Vector((math.cos(a) * 0.05, -0.62, -0.18)), n=8)
        out.append(K.paint(K.tube(w, lambda t: 0.045 * (1 - t) + 0.003, sides=5, flat=0.5, name="wisp"), lambda p, n, ao, fi: ink(p, n, ao, fi, 0.3), occlusion=False))
    if sgn > 0:
        for ob in out + gl:
            ob.matrix_world = Matrix.Scale(-1, 4, (1, 0, 0)) @ ob.matrix_world
    return out, gl


pieces["HandL"], glows["HandL"] = hand(-1)
pieces["HandR"], glows["HandR"] = hand(1)


# --- tails: flowing fox-tail ribbons, ink to violet, a cyan line along the spine ---------------------------------
def tail(sgn):
    """Rev 3: a kitsune's tail drawn the anime way: a full brush built from overlapping pointed fur clumps that
    sweep back along the spine, ink at the root through violet to a white tip with a vermillion band, and two
    kitsunebi (foxfire) flames floating beside it."""
    out, gl = [], []
    spine = [Vector((sgn * (0.2 + 0.6 * t), -0.2 - 2.4 * t, 0.2 + 1.2 * math.sin(t * math.pi * 0.9) - 0.5 * t)) for t in [s_ / 15 for s_ in range(16)]]
    def bulge(t):
        return math.sin(math.pi * min(1, t * 1.05 + 0.04)) ** 0.7
    core = K.tube(spine, lambda t: 0.32 * bulge(t) + 0.012, sides=10, flat=0.7, name="tailcore")
    def tcol(p, n, ao, fi):
        t = max(0.0, min(1.0, (-p.y - 0.2) / 2.4))
        if t > 0.76:
            base = PORCELAIN
            sh = PORC_SH
        elif t > 0.66:
            base, sh = VERM, VERM_D
        else:
            base = N.mix(INK2, VIOLET, max(0.0, min(1.0, (t - 0.2) / 0.5)) * 0.8)
            sh = INK_SH
        return K.cel(base, sh, n, ao, rim=INK_RIM if t < 0.66 else None)
    K.paint(core, tcol, dist=0.4, rays=6)
    out.append(core)
    rt = random.Random(11 if sgn > 0 else 12)
    for s_ in range(1, 15):
        t = s_ / 15
        a, b = spine[s_], spine[min(15, s_ + 1)]
        d = (b - a).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(d).normalized()
        for q in range(3):
            ang = 2 * math.pi * q / 3 + s_ * 1.1
            off = (side * math.cos(ang) + up * math.sin(ang) * 0.7) * (0.3 * bulge(t) + 0.03)
            p0 = a + off * 0.7
            L = 0.2 + 0.14 * bulge(t)
            out_d = off.normalized()
            pts = K.bez(p0, p0 + d * L * 0.4 + out_d * 0.03, p0 + d * L * 0.8 + out_d * 0.02, p0 + d * L - out_d * 0.03 + Vector((0, 0, rt.uniform(-0.02, 0.02))), n=6)
            cl = K.tube(pts, lambda tt, w=0.17 * bulge(t) + 0.03: w * math.sin(math.pi * min(1.0, 0.35 + tt * 0.7)) ** 0.5 + 0.004, sides=6, flat=0.55, name="fur")
            out.append(K.paint(cl, tcol, occlusion=False))
    # the brush tip: one long white clump sweeping past the end of the spine
    a, b = spine[13], spine[15]
    d = (b - a).normalized()
    tip = K.bez(a, a + d * 0.2, b, b + d * 0.14 + Vector((0, 0, 0.05)), n=8)
    out.append(K.paint(K.tube(tip, lambda tt: 0.16 * math.sin(math.pi * min(1.0, 0.3 + tt * 0.7)) ** 0.6 + 0.006, sides=8, flat=0.65, name="tailtip"), tcol, occlusion=False))
    # a line of foxfire down the spine's top and two kitsunebi flames riding beside the tail
    gl.append(K.tube([p + Vector((0, 0, 0.24 * bulge(i / 15) + 0.05)) for i, p in enumerate(spine[2:12], 2)], 0.012, sides=4, name="spineglow"))
    for q, t in enumerate((0.45, 0.9)):
        c = spine[int(t * 15)] + Vector((sgn * 0.55, 0.1, 0.35 + 0.2 * q))
        flame = [c + Vector((0.03 * math.sin(z * 9), 0, z)) for z in [i * 0.05 for i in range(8)]]
        gl.append(K.tube(flame, lambda tt: 0.11 * math.sin(math.pi * min(1.0, 0.15 + tt * 0.9)) ** 0.6 * (1 - tt) ** 0.5 + 0.004, sides=8, name="kitsunebi"))
    return out, gl


pieces["TailL"], glows["TailL"] = tail(-1)
pieces["TailR"], glows["TailR"] = tail(1)

total = sum(len(v) for v in pieces.values())
print("pieces", {k: len(v) for k, v in pieces.items()})

if meshdir:
    names = {}
    for k in J:
        stone_tris = S._tris_of(pieces[k])
        glow_tris = S._tris_of(glows[k]) if glows[k] else []
        nm = "Hollowmask" + k
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, stone_tris)
        print("piece", nm, v, "verts", t, "tris", size)
        if glow_tris:
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + "Glow.luau"), nm + "Glow", glow_tris)
            print("glow", nm, t, "tris")

if do_render:
    # assemble: each piece moved from its bone frame to the body, the body lifted to hover over the ground
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, 3.0))
    for k, off in J.items():
        for ob in pieces[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allp.append(ob)
        for ob in glows[k]:
            ob.matrix_world = lift @ Matrix.Translation(off) @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 152, 190)))
    allp.append(g)
    c = Vector((0, 0, 3.2))
    views = [("front", c + Vector((1.6, 7.5, 0.6)), c), ("side", c + Vector((7.5, 1.0, 0.8)), c), ("back", c + Vector((-3.5, -6.5, 1.6)), c), ("face", c + Vector((0.6, 4.0, 1.6)), c + Vector((0, 0, 1.6)))]
    S.render_set(allp, {"cyan": (allg, (0.45, 0.85, 1.0))}, outdir, "hollowmask", views, size=(720, 720),
                 lights=[((4, 6, 8), (0.85, 0.9, 1.0), 2200, 2), ((-5, -3, 5), (0.5, 0.6, 1.0), 900, 2), ((0, 4, 1), (1.0, 0.8, 0.7), 300, 1)], world=0.7, lens=50)
