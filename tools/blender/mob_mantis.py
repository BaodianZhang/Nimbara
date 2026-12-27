"""Camellia Mantis, remade (Moonveil cast): an orchid-mantis-like flower spirit in camellia pinks.

The old body was a handful of stick cylinders. This one is grown from smooth tubes and petals, in the same bone
frames as the rig in ServerStorage.MoonveilCast.CamelliaMantis (CastDump), so the existing poses, animations and
hitbox drive it unchanged: the client hides the old MeshParts and welds each piece to its bone (MoonveilCastDress).

  * Body (Root): segmented thorax rising into a slender neck; a round abdomen under two camellia-petal wing covers
    with pale under-wings peeking out; a petal ruff where the neck meets the chest.
  * Head: a soft triangular mantis head with big glossy anime eyes, mandibles, long curling antennae and a full
    camellia bloom for a crown (three petal layers and a ring of golden stamens).
  * Scythes: folded raptorial forelegs, the femur a flat blade with a petal lobe and a row of pale spines, the tibia
    a hooked sickle.
  * Legs: high-kneed insect legs with orchid-mantis petal lobes on the femurs and beaded feet.

Facing Blender +Y (Roblox -Z). Pieces are modelled with R(x, y, z) in Roblox bone space.

    blender -b -P tools/blender/mob_mantis.py -- <outdir> [ref <dumpdir>] [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix
import nimlib as N
import anime as S
import sculpt as K

args = N.args()
outdir = args[0]
do_render = "render" in args
refdir = args[args.index("ref") + 1] if "ref" in args else None
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()


def R(x, y, z):
    """Roblox (x, y, z) -> Blender."""
    return Vector((x, -z, y))


# palette: camellia pinks, cream and wine, all cel-shaded with a hue-shifted shadow and a cool rim
PEONY = N.rgb(240, 150, 182)
PEONY_SH = N.rgb(176, 84, 132)
ROSE = N.rgb(232, 98, 140)
ROSE_SH = N.rgb(150, 44, 96)
BLUSH = N.rgb(255, 204, 214)
BLUSH_SH = N.rgb(208, 132, 168)
CREAM = N.rgb(255, 238, 206)
CREAM_SH = N.rgb(214, 168, 170)
WINE = N.rgb(128, 52, 92)
WINE_SH = N.rgb(70, 26, 62)
INK = N.rgb(48, 34, 70)
INK_SH = N.rgb(24, 18, 44)
LEAF = N.rgb(126, 196, 150)
LEAF_SH = N.rgb(62, 124, 112)
GOLD = N.rgb(255, 214, 120)
GOLD_SH = N.rgb(206, 132, 70)
RIM = N.rgb(214, 200, 255)


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def ball(c, r, name="ball", u=22, v=14):
    """A smooth ellipsoid: centre c, radii r = (x, y, z) in Blender axes."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    for vt in bm.verts:
        vt.co = Vector((vt.co.x * r[0], vt.co.y * r[1], vt.co.z * r[2])) + Vector(c)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


def mirror(obs):
    """Mirror pieces across the bone's X (left side from right) and keep the faces pointing out."""
    M = Matrix.Scale(-1, 4, (1, 0, 0))
    for ob in obs:
        ob.data.transform(M)
        ob.data.flip_normals()
        ob.data.update()
    return obs


def petal(base, along, normal, length, width, cup=0.25, curl=0.0, notch=0.08, nu=7, nv=9, thick=0.022,
          col=(BLUSH, BLUSH_SH), edge=(CREAM, CREAM_SH), vein=None, twist=0.0, name="petal"):
    """A rounded camellia petal: a grid sheet, widest past the middle, a soft notch at the tip, cupped across its
    width and curled along its length, solidified thin. Painted from col at the base to edge at the rim."""
    along = Vector(along).normalized()
    normal = Vector(normal)
    normal = (normal - along * normal.dot(along)).normalized()
    side = along.cross(normal).normalized()
    base = Vector(base)
    rows = []
    for j in range(nv + 1):
        v = j / nv
        w = width * (math.sin(math.pi * min(1.0, 0.08 + v * 0.92)) ** 0.75) * (0.45 + 0.55 * v ** 0.35)
        row = []
        for i in range(nu + 1):
            u = -1 + 2 * i / nu
            tip = length * (v - notch * (1 - abs(u)) ** 2 * v ** 6)  # the notch: the centre of the tip dips in
            a = twist * v
            s = side * math.cos(a) + normal * math.sin(a)
            nn = normal * math.cos(a) - side * math.sin(a)
            p = base + along * tip + s * (u * w) + nn * (cup * (u * u) * w + curl * v * v * length)
            row.append(p)
        rows.append(row)
    ob = K.sheet(rows, name=name, thick=thick)
    origin = base

    def f(p, n, ao, fi):
        q = p - origin
        v = max(0.0, min(1.0, q.dot(along) / length))
        u = abs(q.dot(side)) / max(1e-3, width)
        t = max(0.0, min(1.0, (max(v, u * 0.9) - 0.5) / 0.45))
        light = N.mix(col[0], edge[0], t * t)
        shadow = N.mix(col[1], edge[1], t * t)
        if vein and u < 0.06 + 0.02 * (1 - v) and v < 0.85:
            light, shadow = N.mix(light, vein, 0.35), N.mix(shadow, vein, 0.35)
        return K.cel(light, shadow, n, max(ao, 0.75), edge=0.2, rim=RIM)
    K.paint(ob, f, occlusion=False)
    return ob


# ===================================================================================================================
# BODY (Root frame)
X0 = 0.09


def body():
    out = []
    # thorax and neck: one smooth skinned chain, chest to the head joint (0.07, 1.87, -0.62)
    pts = [R(X0, -0.42, 0.95), R(X0, -0.3, 0.35), R(X0, -0.12, -0.12), R(X0, 0.35, -0.36), R(X0, 0.9, -0.44),
           R(X0, 1.4, -0.52), R(0.08, 2.02, -0.67)]
    rad = [(0.36, 0.3), (0.46, 0.4), (0.42, 0.38), (0.26, 0.24), (0.19, 0.18), (0.16, 0.15), (0.14, 0.14)]
    th = K.skin(pts, [(i, i + 1) for i in range(len(pts) - 1)], rad, subdiv=2, name="thorax", smooth=2)

    def thorax_col(p, n, ao, fi):
        # pink back, cream belly, with wine rings at the neck segments
        up = n.z
        k = max(0.0, min(1.0, up * 0.9 - n.y * 0.9 + 0.35))
        base = N.mix(CREAM, PEONY, k)
        sh = N.mix(CREAM_SH, PEONY_SH, k)
        h = p.z
        for ring in (0.62,):
            if abs(h - ring) < 0.035:
                base, sh = N.mix(base, WINE, 0.6), N.mix(sh, WINE_SH, 0.6)
        return K.cel(base, sh, n, ao, rim=RIM)
    out.append(K.paint(th, thorax_col, dist=0.3, rays=8))

    # abdomen: a round, slightly lifted pod with banded underside
    spine = K.bez(R(X0, -0.35, 0.6), R(X0, -0.55, 1.6), R(X0, -0.35, 3.0), R(X0, 0.05, 3.95), n=22)

    def ab_r(t):
        return 0.78 * math.sin(math.pi * min(1.0, 0.12 + t * 0.9)) ** 0.8 + 0.05
    ab = K.tube(spine, ab_r, sides=14, flat=0.72, name="abdomen")
    K.subdivide(ab, 1)

    def ab_col(p, n, ao, fi):
        along = max(0.0, min(1.0, (-p.y - 0.6) / 3.35))
        under = max(0.0, -n.z)
        base = N.mix(PEONY, CREAM, under * 0.9)
        sh = N.mix(PEONY_SH, CREAM_SH, under * 0.9)
        band = (math.sin(along * math.pi * 9) + 1) / 2
        if under > 0.25 and band > 0.82:
            base, sh = N.mix(base, ROSE, 0.55), N.mix(sh, ROSE_SH, 0.55)
        return K.cel(base, sh, n, ao, rim=RIM)
    out.append(K.paint(ab, ab_col, dist=0.4, rays=8))

    # wing covers: two long camellia petals over the abdomen, overlapping on the spine, edges cream, a green vein
    for sx in (-1, 1):
        base = R(X0 + sx * 0.06, 0.12, 0.45)
        tip_dir = (R(X0 + sx * 0.32, 0.12, 3.9) - base)
        out.append(petal(base, tip_dir, Vector((sx * 0.55, 0, 1)), tip_dir.length * 1.0, 0.62, cup=-0.32,
                         curl=-0.05, notch=0.05, nu=9, nv=14, thick=0.03, col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH),
                         vein=CREAM, twist=sx * -0.12, name="tegmen"))
        # pale under-wing fanning out beneath, a fringe peeking past the cover
        base2 = R(X0 + sx * 0.15, 0.0, 0.7)
        d2 = R(X0 + sx * 0.95, -0.05, 3.55) - base2
        out.append(petal(base2, d2, Vector((sx * 0.3, 0, 1)), d2.length, 0.55, cup=-0.18, curl=-0.04, nu=7, nv=11,
                         thick=0.02, col=(BLUSH, BLUSH_SH), edge=(CREAM, CREAM_SH), name="underwing"))
    # petal ruff at the neck root: five small petals fanning forward and out
    rc = R(X0, 0.55, -0.42)
    for k in range(6):
        a = math.radians(-75 + k * 30)
        d = Vector((math.sin(a), -0.15, math.cos(a) * 0.35 + 0.2))  # Blender: out to the sides and slightly back
        nrm = Vector((math.sin(a) * 0.3, 1, 0.4))
        out.append(petal(rc + d * 0.08, d, nrm, 0.48, 0.24, cup=0.3, curl=0.04, nu=5, nv=7, thick=0.02,
                         col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH), name="ruff"))
    # coxa sockets: little wine collars where each leg meets the chest
    for (bx, by, bz) in [(0.264, -0.313, -0.057), (-0.053, -0.313, -0.038), (0.35, -0.5, 0.93), (-0.02, -0.5, 0.96),
                         (0.38, -0.65, 1.98), (0.08, -0.65, 2.0)]:
        pass
    return out


# ===================================================================================================================
# LEGS (bone frames, joint at the origin), modelled for the right side
LEGS = {
    "Leg1": (R(1.25, 0.5, -0.75), R(2.35, -2.5, -1.55), R(2.62, -2.97, -1.82)),
    "Leg2": (R(1.55, 0.42, 0.22), R(2.85, -2.35, 0.6), R(3.12, -2.78, 0.76)),
    "Leg3": (R(1.78, 0.22, 0.78), R(3.45, -2.15, 1.35), R(3.78, -2.6, 1.62)),
}


def leg(knee, ankle, foot, seed):
    out = []
    o = Vector((0, 0, 0))
    # femur: up and out to a high knee, arching
    fem = K.bez(o, o + (knee - o) * 0.3 + Vector((0, 0, 0.18)), knee - (knee - o) * 0.25 + Vector((0, 0, 0.12)), knee, n=12)
    flen = (knee - o).length

    def fem_col(p, n, ao, fi):
        t = max(0.0, min(1.0, p.dot(knee) / (flen * flen)))
        k = max(0.0, min(1.0, (t - 0.72) / 0.12))
        return K.cel(N.mix(PEONY, ROSE, k), N.mix(PEONY_SH, ROSE_SH, k), n, ao, rim=RIM)
    out.append(K.paint(K.tube(fem, lambda t: 0.22 * (1 - t) + 0.15 * t, sides=10, flat=0.85, name="femur"),
                       fem_col, dist=0.25, rays=6))
    # orchid-mantis petal lobe on the femur's back edge
    mid = fem[6]
    dfem = (knee - o).normalized()
    back = dfem.cross(Vector((0, 0, 1))).normalized()
    if back.y > 0:
        back = -back
    out.append(petal(fem[3] + Vector((0, 0, 0.05)), dfem, Vector((0, 0, 1)) + back * 0.4, (knee - o).length * 0.75, 0.5,
                     cup=-0.25, curl=0.04, nu=7, nv=9, thick=0.025, col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH),
                     name="lobe"))
    out.append(K.paint(ball(knee,(.17,.17,.17),name="hinge",u=12,v=8),cel(PEONY,PEONY_SH),occlusion=False))
    # knee: a small wine ball joint
    kn = K.skin([knee - dfem * 0.06, knee + dfem * 0.06], [(0, 1)], [0.18, 0.18], subdiv=2, name="knee")
    out.append(K.paint(kn, cel(WINE, WINE_SH), occlusion=False))
    # tibia: long, thin, gently curved down to the ankle, pink fading to rose
    tib = K.bez(knee, knee + (ankle - knee) * 0.3 + Vector((0, 0, 0.12)), ankle - (ankle - knee) * 0.2, ankle, n=12)
    tb = K.tube(tib, lambda t: 0.14 * (1 - t) + 0.075 * t, sides=9, name="tibia")
    tz0, tz1 = knee.z, ankle.z

    def tib_col(p, n, ao, fi):
        t = max(0.0, min(1.0, (tz0 - p.z) / max(1e-3, tz0 - tz1)))
        return K.cel(N.mix(PEONY, WINE, t ** 1.4), N.mix(PEONY_SH, WINE_SH, t ** 1.4), n, ao, rim=RIM)
    out.append(K.paint(tb, tib_col, occlusion=False))
    # tiny paired spurs at the ankle
    for s in (-1, 1):
        d = (ankle - knee).normalized()
        sp = K.bez(ankle - d * 0.08, ankle - d * 0.03 + back * 0.05 * s, ankle + back * 0.1 * s + Vector((0, 0, -0.04)), ankle + back * 0.14 * s + Vector((0, 0, -0.1)), n=5)
        out.append(K.paint(K.tube(sp, lambda t: 0.025 * (1 - t) + 0.003, sides=5, name="spur"), cel(CREAM, CREAM_SH), occlusion=False))
    # tarsus: three beads down to a foot with two small claws
    for k in range(3):
        a = ankle + (foot - ankle) * (k / 3)
        b = ankle + (foot - ankle) * ((k + 0.85) / 3)
        bd = K.skin([a, b], [(0, 1)], [(0.075, 0.075), (0.06, 0.06)], subdiv=1, name="tarsus")
        out.append(K.paint(bd, cel(WINE if k < 2 else INK, WINE_SH if k < 2 else INK_SH), occlusion=False))
    d = (foot - ankle).normalized()
    for s in (-1, 1):
        cl = K.bez(foot, foot + d * 0.05 + back * 0.03 * s, foot + d * 0.1 + back * 0.06 * s, foot + d * 0.12 + back * 0.08 * s + Vector((0, 0, -0.03)), n=5)
        out.append(K.paint(K.tube(cl, lambda t: 0.022 * (1 - t) + 0.003, sides=5, name="claw"), cel(INK, INK_SH), occlusion=False))
    return out


# ===================================================================================================================
# SCYTHES (bone frame; right side)

def scythe():
    out = []
    o = Vector((0, 0, 0))
    C = R(0.5, -0.62, -0.42)      # coxa end
    FK = R(1.5, -0.05, -2.25)     # femur tip (the "elbow")
    TT = R(1.7, -1.95, -1.45)      # tibia tip
    HK = R(1.5, -2.15, -0.8)    # hook tip, curling back toward the chest
    # coxa: thick, pink
    cx = K.skin([o, C], [(0, 1)], [(0.19, 0.17), (0.15, 0.14)], subdiv=2, name="coxa")
    out.append(K.paint(cx, cel(PEONY, PEONY_SH), dist=0.25, rays=6))
    joint=K.bez(-C*.22,C*.3,C*.86,C*1.075,n=10)
    out.append(K.paint(K.tube(joint,lambda t:.134+.029*math.sin(t*math.tau),sides=12,name="scythejoint"),cel(PEONY,PEONY_SH),occlusion=False))
    # femur: a flat blade, deep at the base, sweeping forward
    fem = K.bez(C, C + (FK - C) * 0.3 + Vector((0, 0, 0.22)), FK - (FK - C) * 0.25 + Vector((0, 0, 0.12)), FK, n=16)
    dfe = (FK - C).normalized()
    side = dfe.cross(Vector((0, 0, 1))).normalized()

    def fem_r(t):
        return 0.3 * math.sin(math.pi * min(1.0, 0.25 + t * 0.85)) ** 0.6 + 0.06
    fb = K.tube(fem, lambda t: fem_r(t) * 0.5, sides=12, flat=2.1, name="femurblade", twist=0.0)
    # turn the flat axis to stand the blade up (flattened sideways)
    fz0, fz1 = C, FK

    def fem_col(p, n, ao, fi):
        # pink outer face, cream along the lower cutting edge
        lower = max(0.0, -n.z)
        return K.cel(N.mix(PEONY, CREAM, lower ** 0.7), N.mix(PEONY_SH, CREAM_SH, lower ** 0.7), n, ao, rim=RIM)
    out.append(K.paint(fb, fem_col, dist=0.25, rays=6))
    # petal lobe riding on top of the femur
    out.append(petal(fem[3] + Vector((0, 0, 0.12)), dfe + Vector((0, 0, 0.15)), Vector((0, 0, 1)) + side * 0.3,
                     (FK - C).length * 0.8, 0.42, cup=-0.25, curl=0.03, nu=5, nv=9, thick=0.022,
                     col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH), name="scythelobe"))
    # spines along the underside of the femur: a row of pale thorns, longer toward the tip
    for k in range(7):
        t = 0.25 + 0.65 * k / 6
        i = int(t * (len(fem) - 1))
        base = fem[i] + Vector((0, 0, -fem_r(t) * 0.95))
        L = 0.1 + 0.12 * t
        tip = base + Vector((0, 0, -L)) + dfe * L * 0.5
        out.append(K.paint(K.tube([base, base + (tip - base) * 0.5 + dfe * 0.02, tip], lambda tt: 0.035 * (1 - tt) + 0.003,
                                  sides=5, name="spine"), cel(CREAM, CREAM_SH), occlusion=False))
    out.append(K.paint(ball(FK,(.139,.132,.14),name="hinge",u=12,v=8),cel(PEONY,PEONY_SH),occlusion=False))
    # elbow joint
    out.append(K.paint(K.skin([FK - dfe * 0.06, FK + dfe * 0.04], [(0, 1)], [0.12, 0.11], subdiv=2, name="elbow"),
                       cel(WINE, WINE_SH), occlusion=False))
    # tibia: folds back and down, then the sickle hook
    tib = K.bez(FK, FK + Vector((0, 0.05, -0.45)), TT + Vector((0, 0.18, 0.25)), TT, n=12)
    out.append(K.paint(K.tube(tib, lambda t: 0.1 * (1 - t) + 0.07 * t, sides=9, flat=1.8, name="tibia"),
                       cel(PEONY, PEONY_SH), occlusion=False))
    hook = K.bez(TT, TT + (TT - FK).normalized() * 0.15, HK + Vector((0, -0.12, -0.05)), HK, n=10)
    out.append(K.paint(K.tube(hook, lambda t: 0.07 * (1 - t) ** 0.8 + 0.004, sides=7, flat=1.6, name="hook"),
                       cel(ROSE, ROSE_SH), occlusion=False))
    # small spines on the tibia's inner edge
    for k in range(4):
        i = 3 + k * 2
        b = tib[i]
        d = (tib[min(len(tib) - 1, i + 1)] - tib[i - 1]).normalized()
        inward = Vector((0, -1, 0))
        tip = b + inward * 0.09 + d * 0.05
        out.append(K.paint(K.tube([b, tip], lambda tt: 0.025 * (1 - tt) + 0.003, sides=5, name="tspine"), cel(CREAM, CREAM_SH), occlusion=False))
    return out


# ===================================================================================================================
# HEAD (bone frame, joint at the origin = top of the neck)

def head():
    out, gl = [], []
    # head capsule: a soft inverted triangle, wide at the eyes, narrowing to the jaw
    hs = [R(0, -.19, -.015), R(0, 0.2, -0.24), R(0, 0.46, -0.32), R(0, 0.68, -0.3)]
    hd = K.skin(hs, [(0, 1), (1, 2), (2, 3)], [(0.13, 0.13), (0.24, 0.2), (0.36, 0.26), (0.4, 0.24)], subdiv=2, name="headcap", smooth=1)

    def head_col(p, n, ao, fi):
        front = max(0.0, n.y)
        base = N.mix(PEONY, CREAM, front ** 1.2 * 0.85)
        sh = N.mix(PEONY_SH, CREAM_SH, front ** 1.2 * 0.85)
        return K.cel(base, sh, n, ao, rim=RIM)
    out.append(K.paint(hd, head_col, dist=0.2, rays=8))
    # mouthparts: small cream mandibles and two palps
    for s in (-1, 1):
        md = K.bez(R(s * 0.07, 0.12, -0.32), R(s * 0.1, 0.04, -0.42), R(s * 0.05, -0.02, -0.48), R(s * 0.01, -0.02, -0.5), n=6)
        out.append(K.paint(K.tube(md, lambda t: 0.045 * (1 - t) + 0.006, sides=6, name="mandible"), cel(CREAM, CREAM_SH), occlusion=False))
        pp = K.bez(R(s * 0.14, 0.14, -0.3), R(s * 0.2, 0.0, -0.38), R(s * 0.2, -0.1, -0.36), R(s * 0.17, -0.14, -0.32), n=6)
        out.append(K.paint(K.tube(pp, 0.025, sides=5, name="palp"), cel(ROSE, ROSE_SH), occlusion=False))
    # eyes: big glossy anime eyes at the top corners, a deep iris, a soft lower glow and two catch-lights
    for s in (-1, 1):
        c = R(s * 0.42, 0.66, -0.47)
        eye = ball(c, (0.2, 0.19, 0.23), name="eye", u=36, v=24)
        fwd = Vector((s * 0.45, 1, 0.05)).normalized()

        def eye_col(p, n, ao, fi, c=c, fwd=fwd, s=s):
            d = n.dot(fwd)
            sideax = Vector((0, 0, 1)).cross(fwd).normalized()
            upax = fwd.cross(sideax).normalized()
            a = n - fwd * d
            hx, hy = a.dot(sideax), a.dot(upax)
            lit = 0.82 + 0.18 * max(0.0, n.dot(K.KEY))
            if d > 0.5:
                # anime iris: deep wine at the top to rose-gold at the bottom, a dark pupil, a big catch-light
                t = max(0.0, min(1.0, 0.5 - hy * 1.5))
                col = N.mix(N.mix(WINE_SH, WINE, 0.4), N.mix(ROSE, GOLD, 0.55), t * t)
                if d > 0.9:
                    col = INK_SH
                if (hx + 0.12 * s) ** 2 + (hy - 0.2) ** 2 < 0.014:
                    return (1, 1, 1)
                if (hx - 0.14 * s) ** 2 + (hy + 0.18) ** 2 < 0.004:
                    return N.mix(col, (1, 1, 1), 0.8)
            elif d > 0.4:
                col = INK
            else:
                col = N.mix(CREAM, BLUSH, 0.3)
            return tuple(x * lit for x in col)
        out.append(K.paint(eye, eye_col, occlusion=False))
        # eyelid crest: a little pink brow ridge over each eye
        br = K.bez(R(s * 0.24, 0.86, -0.32), R(s * 0.38, 0.92, -0.33), R(s * 0.52, 0.88, -0.28), R(s * 0.6, 0.78, -0.22), n=8)
        out.append(K.paint(K.tube(br, lambda t: 0.04 * math.sin(math.pi * t) + 0.012, sides=6, name="brow"), cel(ROSE, ROSE_SH), occlusion=False))
    # three ocelli on the brow
    for (x, y) in ((-0.07, 0.78), (0.07, 0.78), (0.0, 0.86)):
        oc = K.skin([R(x, y, -0.42), R(x, y, -0.45)], [(0, 1)], [0.03, 0.03], subdiv=1, name="ocellus")
        gl.append(oc)
    # antennae: long, thin, curling up and back, with tiny tufts at the tips
    for s in (-1, 1):
        an = K.bez(R(s * 0.1, 0.82, -0.44), R(s * 0.25, 1.6, -0.9), R(s * 0.75, 2.2, 0.0), R(s * 0.95, 1.95, 0.7), n=20)
        out.append(K.paint(K.tube(an, lambda t: 0.026 * (1 - t) + 0.008, sides=5, name="antenna"), cel(WINE, WINE_SH), occlusion=False))
        tipd = (an[-1] - an[-3]).normalized()
        out.append(petal(an[-1] - tipd * 0.02, tipd, Vector((0, 0, 1)), 0.16, 0.06, cup=0.2, nu=3, nv=4, thick=0.015,
                         col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH), name="antennatip"))
    # the crown: a full camellia bloom set back on the head, tilted back
    cc = R(0, 0.96, -0.08)
    tilt = Matrix.Rotation(math.radians(38), 3, 'X')  # lean the bloom back (Blender X axis)
    up = tilt @ Vector((0, 0, 1))
    rng = random.Random(7)
    layers = [(7, 0.82, 0.5, 0.22, -0.05, (ROSE, ROSE_SH), (BLUSH, BLUSH_SH), 0.0),
              (6, 0.64, 0.42, 0.42, 0.06, (ROSE, ROSE_SH), (PEONY, PEONY_SH), 0.5),
              (5, 0.44, 0.3, 0.65, 0.14, (PEONY, PEONY_SH), (BLUSH, BLUSH_SH), 0.25)]
    for (n, L, W, lift, zoff, col, edge, phase) in layers:
        for k in range(n):
            a = 2 * math.pi * (k + phase) / n + rng.uniform(-0.08, 0.08)
            radial = tilt @ Vector((math.cos(a), math.sin(a), 0))
            d = (radial + up * lift).normalized()
            nrm = up - d * up.dot(d)
            out.append(petal(cc + up * zoff + radial * 0.05, d, nrm, L, W, cup=0.32, curl=-0.06 + 0.1 * lift, nu=8, nv=10,
                             thick=0.022, col=col, edge=edge, twist=rng.uniform(-0.15, 0.15), name="crownpetal"))
    # stamens: a golden ring of filaments with anther beads, standing up from the centre
    for k in range(16):
        a = 2 * math.pi * k / 16
        r0 = 0.05
        radial = tilt @ Vector((math.cos(a), math.sin(a), 0))
        b = cc + up * 0.12 + radial * r0
        t_ = b + up * 0.22 + radial * 0.07
        out.append(K.paint(K.tube([b, b + (t_ - b) * 0.5 + radial * 0.01, t_], 0.011, sides=4, name="filament"), cel(CREAM, GOLD_SH), occlusion=False))
        out.append(K.paint(K.skin([t_, t_ + up * 0.03], [(0, 1)], [0.028, 0.025], subdiv=1, name="anther"), cel(GOLD, GOLD_SH), occlusion=False))
    # pistil in the middle
    out.append(K.paint(K.tube([cc + up * 0.1, cc + up * 0.3], lambda t: 0.035 * (1 - t) + 0.02, sides=6, name="pistil"), cel(BLUSH, BLUSH_SH), occlusion=False))
    # two little green sepals under the bloom
    for s in (-1, 1):
        d = tilt @ Vector((s * 0.6, -0.8, -0.1))
        out.append(petal(cc + up * -0.02, d, up, 0.3, 0.12, cup=0.2, nu=4, nv=6, thick=0.02, col=(LEAF, LEAF_SH),
                         edge=(N.mix(LEAF, CREAM, 0.4), LEAF_SH), name="sepal"))
    return out, gl


pieces = {}
glows = {}
pieces["Body"] = body()
for nm, (kn, an, ft) in LEGS.items():
    pieces[nm + "R"] = leg(kn, an, ft, 1)
    pieces[nm + "L"] = mirror(leg(kn, an, ft, 2))
pieces["ScytheR"] = scythe()
pieces["ScytheL"] = mirror(scythe())
pieces["Head"], glows["Head"] = head()
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

# joints of the rig (Roblox, rel Root), from the CastDump
JR = {
    "Body": (0, 0, 0), "Head": (0.070, 1.870, -0.622), "ScytheR": (0.609, 1.258, -0.430), "ScytheL": (-0.440, 1.258, -0.366),
    "Leg1R": (0.264, -0.313, -0.057), "Leg1L": (-0.053, -0.313, -0.038), "Leg2R": (0.35, -0.5, 0.93),
    "Leg2L": (-0.021, -0.500, 0.958), "Leg3R": (0.38, -0.65, 1.98), "Leg3L": (0.078, -0.653, 1.998),
}

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000  # tris per module: keeps each generated script under ~180 KB
        for ci in range(0, len(tris), CH):
            nm = "Mantis" + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if glows.get(k):
            gn = "Mantis" + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, gn + ".luau"), gn, S._tris_of(glows[k]))
            print("glow", nm, t, "tris")


def load_ref(path_prefix):
    """The old mantis from the CastDump rows, assembled in the Root frame (Blender axes)."""
    rows = []
    i = 1
    while os.path.exists("%s_%d.txt" % (path_prefix, i)):
        with open("%s_%d.txt" % (path_prefix, i)) as f:
            rows += [ln.strip() for ln in f if ln.strip()]
        i += 1
    J, P, V, T = {"Root": Matrix.Identity(4)}, [], {}, {}

    def cf(c):
        x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = [float(q) for q in c]
        return Matrix(((r00, r01, r02, x), (r10, r11, r12, y), (r20, r21, r22, z), (0, 0, 0, 1)))
    for ln in rows:
        a = ln.split(",")
        if a[0] == "J":
            J[a[1]] = cf(a[2:14])
        elif a[0] == "P":
            P.append((a[1], a[2], a[3], cf(a[4:16]), [float(q) for q in a[16:19]], [float(q) for q in a[19:22]]))
        elif a[0] == "V":
            V[a[1]] = [tuple(float(q) for q in s.split()) for s in ",".join(a[2:]).split(";")]
        elif a[0] == "T":
            T[a[1]] = [tuple(int(q) - 1 for q in s.split()) for s in ",".join(a[2:]).split(";")]
    obs = []
    for (name, bone, key, pcf, sc, col) in P:
        if key not in V:
            continue
        M = J.get(bone, J["Root"]) @ pcf
        vs = []
        for (x, y, z) in V[key]:
            w = M @ Vector((x * sc[0], y * sc[1], z * sc[2]))
            vs.append((w.x, -w.z, w.y))
        me = bpy.data.meshes.new(name)
        me.from_pydata(vs, [], [(a, c, b) for (a, b, c) in T[key]])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for d in me.color_attributes["Col"].data:
            d.color = (*col, 1)
        obs.append(ob)
    return obs


if do_render or refdir:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, 3.3))
    if refdir:
        for ob in load_ref(os.path.join(refdir, "cast_CamelliaMantis")):
            ob.matrix_world = lift @ Matrix.Translation((-7, 0, 0)) @ ob.matrix_world
            allp.append(ob)
    for k, obs in pieces.items():
        x, y, z = JR[k]
        off = Matrix.Translation(R(x, y, z))
        for ob in obs:
            ob.matrix_world = lift @ off @ ob.matrix_world
            allp.append(ob)
        for ob in glows.get(k, []):
            ob.matrix_world = lift @ off @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=40, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    allp.append(g)
    c = Vector((0, -0.8, 3.6))
    cr = Vector((-7, -0.8, 3.6))
    views = [("front", c + Vector((9, 22.0, 5)), c), ("side", c + Vector((25, -1.0, 3.5)), c),
             ("back", c + Vector((-13, -20, 9)), c), ("face", c + Vector((1.8, 7.5, 2.4)), c + Vector((0, 0.6, 2.0)))]
    if refdir:
        views.append(("refront", cr + Vector((9, 22.0, 5)), cr))
    S.render_set(allp, {"glow": (allg, (1.0, 0.85, 0.7))}, outdir, "mantis", views, size=(720, 720),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3),
                         ((0, 6, 2), (1.0, 0.85, 0.85), 400, 2)], world=0.55, lens=50)
