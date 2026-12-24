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


mask = shell(0.82, 0.42, 0.98, segs_u=56, segs_v=40, fn=mask_shape)


def mask_paint(p, n, fi, mi):
    # plain glaze in two cel steps, a gold rim, ink inside; the markings are decals (below), not paint
    x, y, z = p.x, p.y, p.z
    if n.y < -0.3 and y < 0.3:
        return INK2
    if y < 0.1 and n.y > -0.3:
        return GOLD
    return PORCELAIN if n.z > -0.35 else PORC_SH


N.paint_flat(mask, mask_paint)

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
# ears: curved triangular plates, white with a vermillion inner face
for sgn in (-1, 1):
    bm = bmesh.new()
    base_l = Vector((sgn * 0.25, 0.05, 0.78))
    base_r = Vector((sgn * 0.7, 0.0, 0.55))
    tip = Vector((sgn * 0.72, 0.18, 1.55))
    mid = (base_l + base_r) / 2 + Vector((0, 0.16, 0))
    for off, flip in ((0.0, False), (-0.08, True)):
        o = Vector((0, off, 0))
        vs = [bm.verts.new(q + o) for q in (base_l, mid, base_r, tip)]
        f1 = bm.faces.new((vs[0], vs[1], vs[3]) if not flip else (vs[3], vs[1], vs[0]))
        f2 = bm.faces.new((vs[1], vs[2], vs[3]) if not flip else (vs[3], vs[2], vs[1]))
    ear = N.obj_from_bmesh(bm, "ear")
    N.paint(ear, lambda p, n, fi, mi: VERM if n.y > 0.3 and abs(p.x) < 0.66 and p.z < 1.35 else S.cel(PORCELAIN, PORC_SH, bands=2, scale=2)(p, n, fi, mi))
    parts_mask.append(ear)
# little gold tassel ornaments hanging from the mask's sides
for sgn in (-1, 1):
    parts_mask.append(S.lathe([(0.001, 0.0), (0.07, -0.05), (0.07, -0.25), (0.001, -0.32)], 6, S.flat(GOLD), at=Vector((sgn * 0.8, 0.1, -0.05)), name="bead", closed=False))
    parts_mask.append(S.boxo((sgn * 0.8 - 0.03, 0.07, -0.75), (sgn * 0.8 + 0.03, 0.13, -0.35), S.flat(VERM), bev=0.0, name="cord"))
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
# the hood behind the mask: ink, rising to two soft points behind the ears
# the hood: the back half of a shell close round the mask, peaked a little, open at the front
hood = shell(0.84, 0.24, 1.0, front_only=True, fn=lambda p: Vector((p.x, -p.y - 0.06, p.z + max(0, p.z - 0.6) * 0.35 * (1 - abs(p.x)))))
N.paint(hood, lambda p, n, fi, mi: N.mix(INK, INK2, max(0, min(1, (p.z + 1) / 2)) * 0.8))
parts_mask.append(hood)
MASK_C = Vector((0, 0.55, 1.65))  # where the mask's centre sits in the body frame
for ob in parts_mask:
    ob.matrix_world = Matrix.Translation(MASK_C - J["Mask"]) @ ob.matrix_world
for ob in glows["Mask"]:
    ob.matrix_world = Matrix.Translation(MASK_C - J["Mask"]) @ ob.matrix_world
pieces["Mask"] = parts_mask

# --- the cloak: ink ribbons from the shoulders fraying into wisps --------------------------------------------------
rr = random.Random(3)
cloak = []
NR = 14
for k in range(NR):
    a = 2 * math.pi * k / NR
    length = rr.uniform(2.4, 3.2)
    width = rr.uniform(0.42, 0.6)
    pts = []
    for s in range(9):
        t = s / 8
        r = 0.95 + 0.55 * math.sin(t * math.pi * 0.8) - 0.5 * t
        swirl = a + 0.35 * t * (1 if k % 2 else -1)
        pts.append(Vector((math.cos(swirl) * r, math.sin(swirl) * r * 0.85, -t * length)))
    # a flat ribbon: the sweep's section is wide along the tangent of the cloak's circle and thin across
    bm = bmesh.new()
    rows = []
    for s, p in enumerate(pts):
        t = s / 8
        tangent = Vector((-math.sin(a), math.cos(a), 0))
        w = width * (1 - t * 0.85)
        outward = Vector((math.cos(a), math.sin(a), 0)) * 0.03
        rows.append([bm.verts.new(p - tangent * w / 2 + outward), bm.verts.new(p + tangent * w / 2 + outward),
                     bm.verts.new(p + tangent * w / 2 - outward), bm.verts.new(p - tangent * w / 2 - outward)])
    for s in range(len(rows) - 1):
        r0, r1 = rows[s], rows[s + 1]
        for q in range(4):
            bm.faces.new((r0[q], r0[(q + 1) % 4], r1[(q + 1) % 4], r1[q]))
    rib = N.obj_from_bmesh(bm, "ribbon")
    N.paint(rib, lambda p, n, fi, mi, L=length: N.mix(INK2, INK, min(1, -p.z / L * 1.4)) if p.z > -L * 0.8 else N.mix(INK, VIOLET, 0.35))
    cloak.append(rib)
    # a thin glowing edge down one side of every other ribbon (the cyan "magic" line)
    if k % 4 == 1:
        bmg = bmesh.new()
        for s in range(len(pts) - 2):
            t0, t1 = s / 8, (s + 1) / 8
            tangent = Vector((-math.sin(a), math.cos(a), 0))
            p0 = pts[s] + tangent * width * (1 - t0 * 0.85) / 2 + Vector((math.cos(a), math.sin(a), 0)) * 0.05
            p1 = pts[s + 1] + tangent * width * (1 - t1 * 0.85) / 2 + Vector((math.cos(a), math.sin(a), 0)) * 0.05
            S.quad(bmg, p0, p1, p1 - tangent * 0.06, p0 - tangent * 0.06)
        glows["Cloak"].append(S.glow_obj(bmg))
# the body under the ribbons: a dark cone so you never see through the gaps
cloak.append(S.lathe([(0.001, 0.25), (0.95, 0.05), (1.05, -0.6), (0.75, -1.6), (0.25, -2.3), (0.001, -2.4)], 16, lambda p, n, fi, mi: INK, closed=False, name="core"))
# a vermillion cord tied at the collar, gold clasp
cloak.append(S.sweep([Vector((math.cos(a) * 0.9, math.sin(a) * 0.8, 0.0)) for a in [i * 2 * math.pi / 24 for i in range(24)]], [(-0.09, -0.09), (0.09, -0.09), (0.09, 0.09), (-0.09, 0.09)], S.flat(VERM), name="collar", closed=True))
# a big bow at the back of the collar, its two ends trailing
for sgn in (-1, 1):
    cloak.append(S.sweep([Vector((0, -0.82, 0.0)), Vector((sgn * 0.32, -0.95, 0.18)), Vector((sgn * 0.42, -0.98, -0.05)), Vector((0, -0.84, -0.02))], [(-0.12, -0.03), (0.12, -0.03), (0.12, 0.03), (-0.12, 0.03)], S.flat(VERM), name="bow"))
    cloak.append(S.sweep([Vector((sgn * 0.05, -0.86, -0.05)), Vector((sgn * 0.18, -1.0, -0.6)), Vector((sgn * 0.3, -1.05, -1.2))], [(-0.08, -0.02), (0.08, -0.02), (0.08, 0.02), (-0.08, 0.02)], S.flat(VERM_D), name="bowtail"))
cloak.append(S.lathe([(0.001, 0.12), (0.14, 0.06), (0.14, -0.06), (0.001, -0.12)], 8, S.flat(GOLD), at=Vector((0, 0.9, 0.0)), name="clasp", closed=False))
pieces["Cloak"] = cloak


# --- hands: a slim palm, four long jointed fingers ending in claws, a thumb; tips glow ----------------------------
def hand(sgn):
    out, gl = [], []
    palm = S.lathe([(0.001, 0.32), (0.22, 0.25), (0.28, 0.0), (0.22, -0.25), (0.001, -0.3)], 10, S.cel(INK2, INK, None, bands=2, scale=1), closed=False, name="palm")
    palm.matrix_world = Matrix.Scale(0.55, 4, (0, 0, 1)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    out.append(palm)
    # cuff: wisps of ink trailing from the wrist
    for k in range(5):
        a = 2 * math.pi * k / 5
        out.append(S.sweep([Vector((math.cos(a) * 0.18, -0.05 - 0.4 * t, math.sin(a) * 0.12 - 0.15 * t * t)) for t in (0, 0.33, 0.66, 1.0)], [(-0.06, 0), (0.06, 0), (0.0, 0.05)], S.flat(INK), name="wisp"))
    for f in range(4):
        spread = (f - 1.5) * 0.22
        base = Vector((spread * 0.9, 0.28, 0.0))
        pts = [base]
        d = Vector((spread * 0.5, 1, 0)).normalized()
        seg = [0.42, 0.34, 0.3]
        curl = 0.0
        p = base
        for s, L in enumerate(seg):
            curl += 0.35
            dd = Vector((d.x, d.y * math.cos(curl), -math.sin(curl) * 0.9)).normalized()
            p = p + dd * L
            pts.append(p)
        out.append(S.sweep(pts, [(-0.055, -0.05), (0.055, -0.05), (0.04, 0.05), (-0.04, 0.05)], S.cel(INK2, INK, bands=2, scale=1), name="finger"))
        # claw: a curved cone, pale violet, its tip glowing
        tip_dir = (pts[-1] - pts[-2]).normalized()
        claw_tip = pts[-1] + tip_dir * 0.28 + Vector((0, 0, -0.08))
        bmc = bmesh.new()
        side = tip_dir.cross(Vector((0, 0, 1))).normalized() * 0.05
        b0, b1, b2 = pts[-1] + side, pts[-1] - side, pts[-1] + Vector((0, 0, 0.06))
        vt = bmc.verts.new(claw_tip)
        vb = [bmc.verts.new(q) for q in (b0, b2, b1)]
        bmc.faces.new((vb[0], vb[1], vt)); bmc.faces.new((vb[1], vb[2], vt)); bmc.faces.new((vb[2], vb[0], vt)); bmc.faces.new((vb[2], vb[1], vb[0]))
        claw = N.obj_from_bmesh(bmc, "claw")
        N.paint(claw, S.flat(N.rgb(200, 190, 236)))
        out.append(claw)
        bmg = bmesh.new()
        q = claw_tip
        s2 = side * 0.6
        S.quad(bmg, q - s2 - tip_dir * 0.12, q + s2 - tip_dir * 0.12, q + s2 * 0.2, q - s2 * 0.2)
        gl.append(S.glow_obj(bmg))
    # thumb
    tb = Vector((-0.24, 0.1, 0.0))
    tpts = [tb, tb + Vector((-0.2, 0.18, -0.05)), tb + Vector((-0.24, 0.42, -0.14))]
    out.append(S.sweep(tpts, [(-0.05, -0.05), (0.05, -0.05), (0.04, 0.05), (-0.04, 0.05)], S.flat(INK2), name="thumb"))
    # a vermillion cord bound round the wrist (it ties the hands to the mask's colours)
    out.append(S.sweep([Vector((math.cos(a) * 0.2, -0.12, math.sin(a) * 0.14)) for a in [i * 2 * math.pi / 12 for i in range(12)]], [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat(VERM), name="cord", closed=True, up=Vector((0, 1, 0))))
    if sgn > 0:
        for ob in out + gl:
            ob.matrix_world = Matrix.Scale(-1, 4, (1, 0, 0)) @ ob.matrix_world
    return out, gl


pieces["HandL"], glows["HandL"] = hand(-1)
pieces["HandR"], glows["HandR"] = hand(1)


# --- tails: flowing fox-tail ribbons, ink to violet, a cyan line along the spine ---------------------------------
def tail(sgn):
    out, gl = [], []
    pts = []
    for s in range(12):
        t = s / 11
        pts.append(Vector((sgn * (0.2 + 0.6 * t), -0.2 - 2.4 * t, 0.2 + 1.2 * math.sin(t * math.pi * 0.9) - 0.5 * t)))
    bm = bmesh.new()
    rows = []
    K = 10
    for s, p in enumerate(pts):
        t = s / 11
        # a fox tail: thin at the root, a full brush in the middle, drawn to a point at the tip
        bulge = math.sin(math.pi * min(1, t * 1.05 + 0.04)) ** 0.7
        w = 0.55 * bulge + 0.05
        th = 0.34 * bulge + 0.04
        nxt = pts[min(s + 1, 11)] - pts[max(s - 1, 0)]
        side = nxt.cross(Vector((0, 0, 1))).normalized()
        up = side.cross(nxt).normalized()
        ring = []
        for q in range(K):
            a_ = 2 * math.pi * q / K
            tuft = 1 + 0.12 * (q % 2)  # a soft scallop: fur tufts under cel light
            ring.append(bm.verts.new(p + side * math.cos(a_) * w * tuft + up * math.sin(a_) * th * tuft))
        rows.append(ring)
    for s in range(len(rows) - 1):
        for q in range(K):
            bm.faces.new((rows[s][q], rows[s][(q + 1) % K], rows[s + 1][(q + 1) % K], rows[s + 1][q]))
    tl = N.obj_from_bmesh(bm, "tail")
    # ink at the root, deepening to violet, and a white brush tip with a vermillion band (a kitsune's tail)
    def tail_col(p, n, fi, mi):
        t = (-p.y - 0.2) / 2.4
        if t > 0.74:
            return PORCELAIN
        if t > 0.66:
            return VERM
        return N.mix(INK, VIOLET, max(0, min(1, (t - 0.3) / 0.5)) * 0.7)
    N.paint_flat(tl, tail_col)
    out.append(tl)
    # the tip: a vermillion-and-white brush flick
    bmg = bmesh.new()
    for s in range(1, 8):
        p0, p1 = pts[s], pts[s + 1]
        upv = Vector((0, 0, 0.34 * math.sin(math.pi * min(1, s / 11 * 1.05 + 0.04)) ** 0.7 + 0.06))
        side = (p1 - p0).cross(Vector((0, 0, 1))).normalized() * 0.035
        S.quad(bmg, p0 + upv - side, p1 + upv - side, p1 + upv + side, p0 + upv + side)
    gl.append(S.glow_obj(bmg))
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
