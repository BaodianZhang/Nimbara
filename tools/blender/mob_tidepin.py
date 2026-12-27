"""Tidepin, remade (Moonveil cast): a pearly shore scorpion from the lotus lake.

The old one was dark faceted segments. This one has a smooth, pearl-blue domed carapace in overlapping plates with
glowing aqua seams, big glossy anime eyes, round pincers with aqua inner edges, slender jointed legs, and a tail of
rounded segments curling over its back to a teardrop crystal stinger. Bone frames from
ServerStorage.MoonveilCast.Tidepin (CastDump); MobDress (CAST) welds the pieces and hides the old MeshParts.

    blender -b -P tools/blender/mob_tidepin.py -- <outdir> [ref <dumpdir>] [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K
import nimcast as C
from nimcast import R, ball, mirror, petal

args = N.args()
outdir = args[0]
do_render = "render" in args
refdir = args[args.index("ref") + 1] if "ref" in args else None
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

SHELL = N.rgb(110, 148, 204)
SHELL_SH = N.rgb(46, 60, 118)
PEARL = N.rgb(206, 230, 250)
BELLY = N.rgb(170, 200, 226)
BELLY_SH = N.rgb(90, 110, 160)
JOINT = N.rgb(56, 74, 130)
INK = N.rgb(24, 26, 52)
INK_SH = N.rgb(10, 12, 30)
AQUA = N.rgb(150, 236, 250)
RIM = N.rgb(190, 236, 255)
GROUND = -2.4


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def shell(p, n, ao, fi):
    """Pearl-blue shell: a pale sheen where it faces the moon, deep blue below."""
    top = max(0.0, n.z)
    base = N.mix(SHELL, PEARL, top ** 3 * 0.65)
    return K.cel(base, SHELL_SH, n, ao, rim=RIM)


def plate(c, r, name="plate", u=22, v=12):
    return K.paint(ball(c, r, name=name, u=u, v=v), shell, dist=0.3, rays=6)


def seam(c, r, z_scale=1.0, name="seam"):
    """A thin glowing ring around a plate's rim (an aqua seam)."""
    pts = [c + Vector((math.cos(a) * r[0], math.sin(a) * r[1], -r[2] * 0.15)) for a in [i * 2 * math.pi / 24 for i in range(25)]]
    return K.tube(pts, 0.025, sides=4, name=name)


def body():
    out, gl = [], []
    # carapace: a domed front shield and overlapping abdomen plates
    out.append(plate(R(0, -1.15, -1.15), (1.05, 0.95, 0.55), name="shield", u=26, v=14))
    gl.append(seam(R(0, -1.22, -1.15), (1.0, 0.92, 0.5)))
    for k in range(5):
        z = -0.3 + k * 0.48
        w = 1.12 - 0.12 * k
        c = R(0, -1.12 - 0.02 * k, z)
        out.append(plate(c, (w, 0.42, 0.5 - 0.02 * k), name="segment"))
        gl.append(seam(c + R(0, -0.06, 0), (w * 0.97, 0.36, 0.45)))
    # pale underside
    out.append(K.paint(ball(R(0, -1.5, 0.0), (0.95, 2.1, 0.3), name="belly", u=22, v=10), cel(BELLY, BELLY_SH), occlusion=False))
    # face: big glossy eyes at the front of the shield, two tiny mandibles
    for s in (-1, 1):
        ec = R(s * 0.38, -0.82, -1.95)
        eye = ball(ec, (0.2, 0.18, 0.2), name="eye", u=26, v=16)
        fwd = R(s * 0.35, 0.25, -1).normalized()

        def eye_col(p, n, ao, fi, fwd=fwd, s=s):
            d = n.dot(fwd)
            sideax = Vector((0, 0, 1)).cross(fwd).normalized()
            upax = fwd.cross(sideax).normalized()
            a = n - fwd * d
            hx, hy = a.dot(sideax), a.dot(upax)
            if d > 0.4:
                t = max(0.0, min(1.0, 0.5 - hy * 1.4))
                col = N.mix(INK, AQUA, t * t)
                if d > 0.86:
                    col = INK_SH
                if (hx + 0.12 * s) ** 2 + (hy - 0.17) ** 2 < 0.016:
                    return (1, 1, 1)
                if (hx - 0.12 * s) ** 2 + (hy + 0.16) ** 2 < 0.005:
                    return N.mix(col, (1, 1, 1), 0.8)
                return col
            return INK if d > 0.3 else PEARL
        out.append(K.paint(eye, eye_col, occlusion=False))
        md = K.bez(R(s * 0.18, -1.35, -2.0), R(s * 0.2, -1.42, -2.2), R(s * 0.12, -1.45, -2.32), R(s * 0.04, -1.45, -2.36), n=5)
        out.append(K.paint(K.tube(md, lambda t: 0.06 * (1 - t) + 0.008, sides=6, name="mandible"), cel(PEARL, BELLY_SH), occlusion=False))
    return out, gl


def tail_seg(a, b, r0, r1, n=2):
    """Rounded tail segments from a to b, each a bead with an aqua seam."""
    out, gl = [], []
    for k in range(n):
        t0, t1 = k / n, (k + 1) / n
        c = a.lerp(b, (t0 + t1) / 2)
        L = (b - a).length / n
        d = (b - a).normalized()
        r = r0 + (r1 - r0) * (t0 + t1) / 2
        # enough rings along each bead that the exporter's 30-degree smoothing keeps it round, not faceted
        seg = K.tube([c + d * L * (-0.62 + 1.24 * i / 12) for i in range(13)],
                     lambda t, r=r: r * (.61+.39*math.sin(math.pi*t)**.68+.067*math.sin(t*math.tau)), sides=20, name="tailseg")
        out.append(K.paint(seg, shell, occlusion=False))
        ring = [c + d * L * 0.5 + (d.cross(Vector((0, 0, 1))).normalized() * math.cos(q) + d.cross(d.cross(Vector((0, 0, 1)))).normalized() * math.sin(q)) * r * 0.62
                for q in [i * 2 * math.pi / 16 for i in range(17)]]
        gl.append(K.tube(ring, 0.022, sides=4, name="tailseam"))
    return out, gl


def tail1():
    return tail_seg(Vector((0, 0, 0)), R(-0.41, 0.8, 1.17), 0.5, 0.44)


def tail2():
    return tail_seg(Vector((0, 0, 0)), R(-0.78, 2.25, 0.16), 0.44, 0.36, n=3)


def tail3():
    out, gl = [], []
    pts = K.bez(R(0, 0, 0), R(0.05, 0.9, -1.0), R(0.15, 1.0, -2.4), R(0.2, 0.35, -3.3), n=4)
    for i in range(len(pts) - 1):
        o_, g_ = tail_seg(pts[i], pts[i + 1], 0.36 - 0.05 * i, 0.32 - 0.05 * i, n=1)
        out += o_
        gl += g_
    # bulb and crystal stinger
    bulb = pts[-1] + R(0.02, -0.25, -0.35)
    out.append(plate(bulb, (0.32, 0.38, 0.34), name="bulb", u=18, v=12))
    d = R(0.05, -0.9, -0.55).normalized()
    gl.append(K.crystal(bulb + d * 0.25, d, 0.85, 0.16, sides=6, name="stinger", seed=3))
    return out, gl


def leg(knee, foot):
    out = []
    o = Vector((0, 0, 0))
    up = K.bez(o, o + (knee - o) * 0.5 + R(0, 0.15, 0), knee - (knee - o) * 0.1, knee, n=8)
    out.append(K.paint(K.tube(up, lambda t: 0.16 * (1 - t) + 0.11 * t, sides=8, name="femur"), shell, occlusion=False))
    out.append(K.paint(ball(knee, (0.1, 0.1, 0.1), name="knee", u=10, v=8), cel(JOINT, INK_SH), occlusion=False))
    lo = K.bez(knee, knee + (foot - knee) * 0.35 + R(0, 0.1, 0), foot - (foot - knee) * 0.2, foot, n=8)
    out.append(K.paint(K.tube(lo, lambda t: 0.11 * (1 - t) ** 0.7 + 0.015, sides=7, name="tibia"), shell, occlusion=False))
    # jointed bands: short collars where the shell segments overlap, so the leg reads as armour, not a stick
    for path, ts, r0 in ((up, (0.33, 0.66), 0.16), (lo, (0.3, 0.55), 0.11)):
        for t in ts:
            i = int(t * (len(path) - 1))
            a_, b_ = path[i], path[min(len(path) - 1, i + 1)]
            d = (b_ - a_).normalized()
            rr = r0 * (1 - 0.35 * t) + 0.025
            out.append(K.paint(K.tube([a_ - d * 0.05, a_ + d * 0.05], rr, sides=10, name="band"), cel(PEARL, SHELL_SH), occlusion=False))
    # a pearly spur on the knee and a pearl claw tip on the foot
    kd = (knee - o).normalized()
    out.append(K.paint(K.tube(K.bez(knee, knee + R(0, 0.12, 0) + kd * 0.05, knee + R(0, 0.22, 0) + kd * 0.12, knee + R(0, 0.3, 0) + kd * 0.22, n=4),
                              lambda t: 0.06 * (1 - t) + 0.006, sides=6, name="spur"), cel(PEARL, SHELL_SH), occlusion=False))
    return out


g = GROUND - (-1.02)
LEGS = {
    "Leg1": (R(0.7, 0.45, -0.3), R(1.25, g, -0.5)),
    "Leg2": (R(0.85, 0.5, 0.0), R(1.55, g, 0.05)),
    "Leg3": (R(0.95, 0.48, 0.2), R(1.8, g, 0.35)),
    "Leg4": (R(1.05, 0.44, 0.45), R(2.0, g, 0.8)),
}


def claw():
    out, gl = [], []
    o = Vector((0, 0, 0))
    elbow = R(0.95, 0.3, -1.05)
    wrist = R(0.72, 0.1, -1.95)
    arm = K.skin([o, elbow, wrist], [(0, 1), (1, 2)], [(0.2, 0.2), (0.17, 0.17), (0.22, 0.22)], subdiv=2, name="clawarm")
    out.append(K.paint(arm, shell, dist=0.2, rays=6))
    palm_c = R(0.72, 0.05, -2.45)
    out.append(plate(palm_c, (0.66, 0.85, 0.5), name="palm", u=24, v=14))
    for k in range(3):
        b=palm_c+R(-.35+.31*k,.245,-.16)
        line=K.bez(b+R(0,0,.63),b+R(0,.28,.19),b+R(.09,.25,-.22),b+R(0,-.065,-.65),n=13)
        out.append(K.paint(K.tube(line,lambda t:.012+.066*math.sin(t*math.pi),sides=9,name="keel"),shell,occlusion=False))
    # fixed outer finger and movable inner finger, curving to meet at the front
    for s, col in ((1, shell), (-1, shell)):
        base = palm_c + R(s * 0.3, 0.0, -0.62)
        tip = R(0.72 + s * 0.035, .056*s, -3.75)
        pts = K.bez(base, base + R(s * 0.32, .095, -.43), tip + R(s * 0.25, 0.0, 0.25), tip, n=10)
        f = K.tube(pts, lambda t: 0.27 * (1 - t) ** 0.8 + 0.02, sides=10, flat=0.75, name="finger")
        out.append(K.paint(f, col, occlusion=False))
        # aqua inner cutting edge (glow)
        edge = [p + R(-s * 0.11, 0, 0) * (1 - i / len(pts)) for i, p in enumerate(pts[2:])]
        gl.append(K.tube(edge, lambda t: 0.03 * (1 - t) + 0.008, sides=4, name="clawedge"))
    gl.append(seam(palm_c + R(0, 0, 0.45), (0.58, 0.06, 0.42)))
    return out, gl


J = {"Root": (0, 0, 0), "BoneClawL": (-1.04, -1.35, -0.85), "BoneClawR": (1.1, -1.35, -0.85),
     "BoneLeg1L": (-0.81, -1.02, -0.85), "BoneLeg1R": (0.86, -1.02, -0.85), "BoneLeg2L": (-0.82, -1.02, -0.06),
     "BoneLeg2R": (0.87, -1.02, -0.06), "BoneLeg3L": (-0.82, -1.02, 0.69), "BoneLeg3R": (0.88, -1.02, 0.69),
     "BoneLeg4L": (-0.81, -1.02, 1.44), "BoneLeg4R": (0.87, -1.02, 1.44), "BoneTail1": (0.03, -1.15, 1.46),
     "BoneTail2": (-0.38, -0.35, 2.63), "BoneTail3": (-1.16, 1.9, 2.79)}
pieces, glows = {}, {}
pieces["Body"], glows["Body"] = body()
pieces["ClawR"], glows["ClawR"] = claw()
cl, gcl = claw()
pieces["ClawL"], glows["ClawL"] = mirror(cl), mirror(gcl)
for nm, (kn, ft) in LEGS.items():
    pieces[nm + "R"] = leg(kn, ft)
    pieces[nm + "L"] = mirror(leg(kn, ft))
pieces["Tail1"], glows["Tail1"] = tail1()
pieces["Tail2"], glows["Tail2"] = tail2()
pieces["Tail3"], glows["Tail3"] = tail3()
BONE = {k: ("Root" if k == "Body" else "Bone" + k) for k in pieces}
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000
        for ci in range(0, len(tris), CH):
            nm = "Tidepin" + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if glows.get(k):
            gn = "Tidepin" + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, gn + ".luau"), gn, S._tris_of(glows[k]))
            print("glow", gn, t, "tris")

if do_render or refdir:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, -GROUND))
    if refdir:
        for ob in C.load_ref(os.path.join(refdir, "cast_Tidepin")):
            ob.matrix_world = lift @ Matrix.Translation((-9, 0, 0)) @ ob.matrix_world
            allp.append(ob)
    for k, obs in pieces.items():
        off = Matrix.Translation(R(*J[BONE[k]]))
        for ob in obs:
            ob.matrix_world = lift @ off @ ob.matrix_world
            allp.append(ob)
        for ob in glows.get(k, []):
            ob.matrix_world = lift @ off @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    gp = bpy.context.object
    N.paint(gp, S.flat(N.rgb(150, 176, 160)))
    allp.append(gp)
    c = Vector((0, 0, 1.8))
    views = [("front", c + Vector((7, 15, 6)), c), ("side", c + Vector((16, -1, 4)), c),
             ("back", c + Vector((-9, -13, 7)), c), ("face", c + Vector((1.5, 6.0, 1.0)), c + Vector((0, 1.5, -0.3)))]
    if refdir:
        views.append(("refront", c + Vector((-9, 0, 0)) + Vector((7, 15, 6)), c + Vector((-9, 0, 0))))
    S.render_set(allp, {"aqua": (allg, (0.55, 0.95, 1.0))}, outdir, "tidepin", views, size=(720, 720),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3),
                         ((0, 6, 2), (1.0, 0.85, 0.85), 400, 2)], world=0.55, lens=50)
