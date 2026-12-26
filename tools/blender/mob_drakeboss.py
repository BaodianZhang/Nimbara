"""Midnight Drake, awake (Moonveil world boss): the moon dragon standing up to fight, built in pieces so it can move.

Same palette and style as the sleeping drake (mob_drake.py): navy scales with star freckles, a pearl belly, a lilac
mane with small glowing moon crystals, pearl horns, a crescent on the brow. Awake: open anime eyes with glowing
moon-blue irises, a hinged jaw with pearl fangs, wings half-raised (the rig spreads and beats them), a long tail in
two segments with a fluffy tip, and four legs on big clawed paws.

Pieces, each in its bone's frame (MobDress welds <Kind><Bone> to Bone<Bone>; Body rides the Root):
    Body, Neck, Head, Jaw, WingL, WingR, Tail, Tail2, LegFL, LegFR, LegBL, LegBR   (+ BodyGlow, HeadGlow)
Modelled at unit scale; the Studio rig (tools/moonveil2/DrakeBossRig.luau, written here) is scaled up in Studio.

    blender -b -P tools/blender/mob_drakeboss.py -- <outdir> [render] [export <meshdir> <rigfile>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K
from nimcast import ball, petal

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
rigfile = args[args.index("export") + 2] if "export" in args else None
N.reset()

KIND = "DrakeB"
NAVY = N.rgb(70, 80, 156)
NAVY_SH = N.rgb(30, 30, 84)
BELLY = N.rgb(206, 214, 244)
BELLY_SH = N.rgb(120, 124, 186)
MANE = N.rgb(200, 176, 240)
MANE_SH = N.rgb(118, 92, 180)
PEARL = N.rgb(250, 244, 230)
PEARL_SH = N.rgb(186, 170, 196)
GOLD = N.rgb(255, 214, 140)
MEMB = N.rgb(150, 116, 214)
MEMB_SH = N.rgb(76, 54, 150)
MEMB_LT = N.rgb(226, 190, 250)
INK = N.rgb(24, 20, 50)
RIM = N.rgb(190, 214, 255)
MOUTH = N.rgb(200, 90, 140)
MOUTH_SH = N.rgb(110, 40, 90)
WHITE = N.rgb(250, 250, 255)

UP = Vector((0, 0, 1))


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def hide(p, n, ao, fi):
    """Navy scales on top and sides, pearl belly where the surface faces down, star freckles on the back."""
    under = min(1.0, max(0.0, -n.z * 1.4 - 0.1))
    base = N.mix(NAVY, BELLY, under ** 1.3)
    sh = N.mix(NAVY_SH, BELLY_SH, under ** 1.3)
    if n.z > 0.2:
        base = N.mix(base, N.rgb(110, 124, 210), (n.z - 0.2) * 0.5)
    if n.z > -0.1 and noise.noise(p * 3.2) > 0.28:
        base = N.mix(base, NAVY_SH, 0.25)
    c = K.cel(base, sh, n, ao, rim=RIM)
    if n.z > 0.35 and noise.noise(p * 9.0 + Vector((7, 3, 1))) > 0.55:
        c = N.mix(c, N.rgb(236, 240, 255), 0.85)
    return c


def tuft(base, d, L, w, col=(MANE, MANE_SH), bend=Vector((0, 0, 0)), name="tuft"):
    """A soft lock of mane: thick at the root, swelling, then curling to a fine tip (an anime hair clump)."""
    d = Vector(d).normalized()
    droop = bend - UP * L * 0.18
    pts = K.bez(base, base + d * L * 0.35, base + d * L * 0.75 + droop * 0.6, base + d * L + droop, n=8)
    ob = K.tube(pts, lambda t: w * 1.25 * math.sin(math.pi * min(1.0, 0.22 + t * 0.78)) ** 0.75 + 0.004, sides=7, flat=0.5, name=name)
    return K.paint(ob, cel(col[0], col[1]), occlusion=False)


def claw(base, d, L, r):
    d = Vector(d).normalized()
    pts = K.bez(base, base + d * L * 0.4, base + d * L * 0.8 - UP * L * 0.15, base + d * L - UP * L * 0.45, n=5)
    return K.paint(K.tube(pts, lambda t: r * (1 - t) + 0.01, sides=6, name="claw"), cel(PEARL, PEARL_SH), occlusion=False)


# ---------------------------------------------------------------------------------------------------- the joints
# Blender coordinates, unit scale, ground at z = 0, the drake faces +y
P = {
    "Root": Vector((0, 0, 2.3)),
    "Neck": Vector((0, 1.9, 3.1)),
    "Head": Vector((0, 3.05, 5.0)),
    "Jaw": Vector((0, 3.55, 4.82)),
    "WingL": Vector((-0.8, 0.9, 3.45)),
    "WingR": Vector((0.8, 0.9, 3.45)),
    "Tail": Vector((0, -1.85, 2.35)),
    "Tail2": Vector((0, -4.6, 1.45)),
    "LegFL": Vector((-0.95, 1.15, 2.05)),
    "LegFR": Vector((0.95, 1.15, 2.05)),
    "LegBL": Vector((-1.0, -1.15, 2.0)),
    "LegBR": Vector((1.0, -1.15, 2.0)),
}
PARENT = {"Neck": "Root", "Head": "Neck", "Jaw": "Head", "WingL": "Root", "WingR": "Root", "Tail": "Root", "Tail2": "Tail",
          "LegFL": "Root", "LegFR": "Root", "LegBL": "Root", "LegBR": "Root"}
pieces = {k: [] for k in ["Body", "Neck", "Head", "Jaw", "WingL", "WingR", "Tail", "Tail2", "LegFL", "LegFR", "LegBL", "LegBR"]}
glows = {"Body": [], "Head": []}
rng = random.Random(7)

# ---------------------------------------------------------------------------------------------------- body
spine_pts = [Vector((0, 1.75, 2.7)), Vector((0, 0.7, 2.55)), Vector((0, -0.5, 2.45)), Vector((0, -1.75, 2.3))]
body = K.skin(spine_pts, [(0, 1), (1, 2), (2, 3)], [(1.3, 1.2), (1.45, 1.3), (1.4, 1.25), (1.15, 1.05)], subdiv=2, name="body", smooth=3)
pieces["Body"].append(K.paint(body, hide, dist=0.8, rays=8))
# dorsal mane and moon crystals along the back
for i in range(9):
    t = i / 8
    y = 1.6 - 3.3 * t
    top = Vector((0, y, 2.55 + 1.25 - 0.15 * t))
    pieces["Body"].append(tuft(top - UP * 0.12, Vector((rng.uniform(-0.25, 0.25), -0.9, 0.85)), 1.05 - 0.35 * t, 0.28, bend=-UP * 0.15, name="mane"))
    if i % 2 == 1:
        glows["Body"].append(K.crystal(top - UP * 0.08, UP + Vector((0, -0.35, 0)), 0.55, 0.11, sides=5, name="moonspine", seed=i))
# chest ruff: a fringe of mane at the base of the neck
for k in range(9):
    a = math.pi * (0.15 + 0.7 * k / 8)
    b = Vector((math.cos(a) * 1.1, 1.85, 2.7 + math.sin(a) * 0.2 - 0.6))
    pieces["Body"].append(tuft(b, Vector((math.cos(a) * 0.5, 0.6, -0.7)), 0.7, 0.2, name="ruff"))

# ---------------------------------------------------------------------------------------------------- neck
npts = [P["Neck"] + Vector((0, -0.2, -0.1)), Vector((0, 2.45, 3.9)), Vector((0, 2.85, 4.55)), P["Head"] + Vector((0, 0.15, 0.05))]
neck = K.skin(npts, [(0, 1), (1, 2), (2, 3)], [(1.05, 1.0), (0.9, 0.85), (0.78, 0.74), (0.7, 0.66)], subdiv=2, name="neck", smooth=2)
pieces["Neck"].append(K.paint(neck, hide, dist=0.5, rays=6))
for i in range(6):
    t = i / 5
    q = npts[0].lerp(npts[3], t) + Vector((0, -0.55 + 0.1 * t, 0.85 - 0.1 * t))
    pieces["Neck"].append(tuft(q, Vector((rng.uniform(-0.2, 0.2), -1.0, 0.55)), 0.9 - 0.2 * t, 0.24, bend=-UP * 0.12, name="neckmane"))

# ---------------------------------------------------------------------------------------------------- head
hc = Vector((0, 3.45, 5.3))
fwd = Vector((0, 1, -0.12)).normalized()
side = Vector((1, 0, 0))
skull = ball(hc, (1.08, 1.15, 0.86), name="skull", u=30, v=20)
pieces["Head"].append(K.paint(skull, hide, dist=0.4, rays=6))
snout = K.skin([hc + fwd * 0.55 + UP * 0.05, hc + fwd * 1.3 - UP * 0.05, hc + fwd * 1.85 - UP * 0.12], [(0, 1), (1, 2)],
               [(0.7, 0.54), (0.56, 0.43), (0.45, 0.34)], subdiv=2, name="snout", smooth=1)
pieces["Head"].append(K.paint(snout, hide, dist=0.3, rays=6))
for s in (-1, 1):
    pieces["Head"].append(K.paint(ball(hc + fwd * 2.05 + side * s * 0.16 + UP * 0.02, (0.06, 0.05, 0.04), name="nostril", u=8, v=6), cel(INK, INK), occlusion=False))
    # upper fangs peeking down from the lip line
    f0 = hc + fwd * 1.55 + side * s * 0.3 - UP * 0.36
    pieces["Head"].append(K.paint(K.tube([f0, f0 - UP * 0.2 + fwd * 0.02], lambda t: 0.05 * (1 - t) + 0.006, sides=5, name="fang"), cel(PEARL, PEARL_SH), occlusion=False))
# open anime eyes: a white almond, a big glowing iris, a dark slit and a bright catch-light, under a bold lid line
for s in (-1, 1):
    ec = hc + fwd * 0.6 + side * s * 0.58 + UP * 0.28
    out_ = (side * s * 0.9 + fwd * 0.45).normalized()
    eye = ball(ec, (0.2, 0.26, 0.17), name="eyewhite", u=16, v=12)
    eye.data.transform(Matrix.Translation(ec) @ Matrix.Rotation(s * 0.5, 4, 'Z') @ Matrix.Translation(-ec))
    pieces["Head"].append(K.paint(eye, cel(WHITE, N.rgb(190, 200, 230)), occlusion=False))
    iris = ball(ec + out_ * 0.14, (0.1, 0.13, 0.1), name="iris", u=14, v=10)
    glows["Head"].append(iris)
    pieces["Head"].append(K.paint(ball(ec + out_ * 0.215, (0.05, 0.13, 0.1), name="pupil", u=10, v=8), cel(INK, INK), occlusion=False))
    pieces["Head"].append(K.paint(ball(ec + out_ * 0.24 + UP * 0.07 + fwd * 0.03, (0.035, 0.035, 0.035), name="catch", u=8, v=6), cel(WHITE, WHITE), occlusion=False))
    lid = [ec + side * s * 0.24 * math.cos(a) + UP * 0.17 * math.sin(a) + out_ * 0.1 for a in [math.pi * (0.05 + 0.9 * i / 10) for i in range(11)]]
    pieces["Head"].append(K.paint(K.tube(lid, 0.045, sides=5, name="lid"), cel(INK, INK), occlusion=False))
    # a soft brow overhang that gives the eye a determined look
    brow = ball(ec + UP * 0.2 - out_ * 0.02, (0.26, 0.3, 0.09), name="brow", u=14, v=8)
    brow.data.transform(Matrix.Translation(ec) @ Matrix.Rotation(-s * 0.35, 4, 'Y') @ Matrix.Translation(-ec))
    pieces["Head"].append(K.paint(brow, hide, occlusion=False))
# horns: pearl, swept back, plus fin frills
for s in (-1, 1):
    b = hc + side * s * 0.48 + UP * 0.55 - fwd * 0.1
    hp = K.bez(b, b - fwd * 0.55 + UP * 0.4 + side * s * 0.12, b - fwd * 1.35 + UP * 0.48 + side * s * 0.28, b - fwd * 2.0 + UP * 0.2 + side * s * 0.4, n=14)
    pieces["Head"].append(K.paint(K.tube(hp, lambda t: 0.22 * (1 - t) ** 0.9 + 0.015, sides=8, name="horn"),
                                  lambda p, n, ao, fi: K.cel(N.mix(PEARL, GOLD, 0.25), PEARL_SH, n, ao, rim=RIM), occlusion=False))
    pieces["Head"].append(petal(hc + side * s * 0.85 + UP * 0.15, side * s - fwd * 0.6 + UP * 0.25, UP, 0.85, 0.32,
                                cup=-0.2, curl=0.05, nu=5, nv=7, thick=0.03, col=(MANE, MANE_SH), edge=(PEARL, PEARL_SH), rim=RIM, name="frill", point=0.6))
    for k in range(4):
        q = hc + side * s * 0.78 - fwd * (0.15 + 0.2 * k) - UP * (0.15 + 0.08 * k)
        pieces["Head"].append(tuft(q, side * s - fwd * 0.8 - UP * 0.2, 0.62, 0.15, name="cheekmane"))
cc = hc + fwd * 0.9 + UP * 0.66
glows["Head"].append(K.tube([cc + side * 0.15 * math.cos(a) + fwd * 0.15 * math.sin(a) for a in [math.radians(40 + 280 * i / 14) for i in range(15)]],
                            lambda t: 0.035 * math.sin(math.pi * t) + 0.008, sides=5, name="crescent"))

# ---------------------------------------------------------------------------------------------------- jaw (hinged)
j0 = P["Jaw"]
jaw = K.skin([j0 + fwd * 0.05, j0 + fwd * 0.8 - UP * 0.08, j0 + fwd * 1.45 - UP * 0.1], [(0, 1), (1, 2)],
             [(0.55, 0.28), (0.42, 0.22), (0.3, 0.17)], subdiv=2, name="jaw", smooth=1)
pieces["Jaw"].append(K.paint(jaw, hide, dist=0.3, rays=6))
# the mouth's pink inside along the top of the jaw, and small lower fangs
pieces["Jaw"].append(K.paint(ball(j0 + fwd * 0.75 + UP * 0.16, (0.32, 0.65, 0.06), name="mouth", u=14, v=8), cel(MOUTH, MOUTH_SH), occlusion=False))
for s in (-1, 1):
    f0 = j0 + fwd * 1.25 + side * s * 0.22 + UP * 0.1
    pieces["Jaw"].append(K.paint(K.tube([f0, f0 + UP * 0.16], lambda t: 0.04 * (1 - t) + 0.005, sides=5, name="lfang"), cel(PEARL, PEARL_SH), occlusion=False))
for k in range(5):
    q = j0 + fwd * (0.2 + 0.2 * k) - UP * 0.2
    pieces["Jaw"].append(tuft(q, Vector((rng.uniform(-0.3, 0.3), -0.3, -1.0)), 0.45, 0.12, name="beard"))

# ---------------------------------------------------------------------------------------------------- wings
def wing(s):
    """A half-raised bat wing on the side s (+1 right): the arm climbs out and back to a pearl-clawed wrist, three
    finger bones fan down and back, and the lilac membrane hangs between them with a scalloped trailing edge."""
    out = []
    sh_ = P["WingR"] * Vector((s, 1, 1))
    elbow = sh_ + Vector((s * 1.3, -0.35, 1.35))
    wrist = elbow + Vector((s * 0.9, -1.25, 0.55))
    tips = [wrist + Vector((s * 1.55, -1.0, -1.7)), wrist + Vector((s * 0.85, -2.05, -2.0)), wrist + Vector((s * 0.05, -2.45, -2.05))]
    root_back = sh_ + Vector((0, -2.2, -0.35))  # where the membrane meets the flank
    arm = K.bez(sh_, sh_ + (elbow - sh_) * 0.6, elbow + (wrist - elbow) * 0.2, wrist, n=12)
    out.append(K.paint(K.tube(arm, lambda t: 0.2 * (1 - t) + 0.08, sides=10, name="wingarm"), hide, occlusion=False))
    out.append(claw(wrist, Vector((s * 0.3, 0.5, 0.6)), 0.35, 0.08))
    # membrane: one billowing fan from a point inside it to its outline: shoulder, elbow, wrist, the three finger
    # tips with the edge bowing in between them, and back along the flank to the shoulder
    outline = [sh_.lerp(elbow, t) for t in (0.0, 0.5)] + [elbow.lerp(wrist, t) for t in (0.0, 0.5)] + [wrist]
    chain = tips + [root_back]
    for f in range(len(chain) - 1):
        a_, b_ = chain[f], chain[f + 1]
        for k in range(5):
            t = k / 5
            mid = a_.lerp(b_, t)
            outline.append(mid + (wrist - mid).normalized() * math.sin(math.pi * t) * (0.5 if f < len(chain) - 2 else 0.25))
    outline += [root_back, root_back.lerp(sh_, 0.5)]
    outline.append(outline[0])
    C0 = sum(outline, Vector()) / len(outline)
    wn = (elbow - sh_).cross(tips[1] - sh_).normalized() * s
    NU = 7
    rows = [[C0.lerp(b_, u / (NU - 1)) + wn * 0.25 * math.sin(math.pi * u / (NU - 1)) for u in range(NU)] for b_ in outline]
    mem = K.sheet(rows, name="membrane", thick=0.05)

    def wcol(p, n, ao, fi):
        lt = N.mix(MEMB, MEMB_LT, max(0.0, n.z) * 0.6)
        return K.cel(lt, MEMB_SH, n, max(ao, 0.75), edge=0.2, rim=RIM)
    out.append(K.paint(mem, wcol, occlusion=False))
    for tp in tips:
        fp = K.bez(wrist, wrist + (tp - wrist) * 0.35 + UP * 0.1, wrist + (tp - wrist) * 0.7, tp, n=10)
        out.append(K.paint(K.tube(fp, lambda t: 0.075 * (1 - t) + 0.025, sides=6, name="finger"), cel(NAVY, NAVY_SH), occlusion=False))
    return out


pieces["WingR"] = wing(1)
pieces["WingL"] = wing(-1)

# ---------------------------------------------------------------------------------------------------- tail
t1 = K.bez(P["Tail"] + Vector((0, 0.3, 0.1)), P["Tail"] + Vector((0, -1.0, -0.1)), P["Tail2"] + Vector((0, 1.0, 0.25)), P["Tail2"] + Vector((0, -0.15, 0)), n=12)
pieces["Tail"].append(K.paint(K.tube(t1, lambda t: 1.0 - 0.45 * t, sides=14, flat=0.85, name="tail1"), hide, dist=0.5, rays=6))
t2 = K.bez(P["Tail2"] + Vector((0, 0.2, 0)), P["Tail2"] + Vector((0, -1.2, -0.25)), P["Tail2"] + Vector((0, -2.2, -0.2)), P["Tail2"] + Vector((0, -2.9, 0.05)), n=12)
pieces["Tail2"].append(K.paint(K.tube(t2, lambda t: 0.56 - 0.4 * t, sides=12, flat=0.85, name="tail2"), hide, dist=0.4, rays=6))
for i in range(5):
    q = t1[2 + i * 2] + UP * (0.85 - 0.08 * i)
    pieces["Tail"].append(tuft(q, Vector((0, -1, 0.5)), 0.75 - 0.08 * i, 0.22, bend=-UP * 0.1, name="tailmane"))
tip = t2[-1]
dtip = (t2[-1] - t2[-3]).normalized()
for k in range(10):
    a = 2 * math.pi * k / 10
    sd = dtip.cross(UP).normalized()
    up = sd.cross(dtip)
    off = sd * math.cos(a) + up * math.sin(a) * 0.8
    pieces["Tail2"].append(tuft(tip - dtip * 0.25 + off * 0.1, dtip + off * 0.6, 1.05, 0.25, name="tailtip"))

# ---------------------------------------------------------------------------------------------------- legs
def leg(s, front):
    key = ("LegF" if front else "LegB") + ("R" if s > 0 else "L")
    p0 = P[key]
    out = []
    if front:
        elbow = p0 + Vector((s * 0.12, 0.25, -1.0))
        paw = Vector((p0.x + s * 0.12, p0.y + 0.45, 0.28))
        sk = K.skin([p0 + UP * 0.1, elbow, paw + UP * 0.15], [(0, 1), (1, 2)], [(0.7, 0.62), (0.48, 0.44), (0.38, 0.34)], subdiv=2, name="foreleg", smooth=1)
    else:
        haunch = p0 + Vector((s * 0.1, -0.1, -0.2))
        hock = p0 + Vector((s * 0.12, -0.55, -1.25))
        paw = Vector((p0.x + s * 0.12, p0.y - 0.15, 0.28))
        sk = K.skin([haunch + UP * 0.2, hock, paw + UP * 0.15], [(0, 1), (1, 2)], [(0.95, 0.85), (0.45, 0.42), (0.38, 0.34)], subdiv=2, name="hindleg", smooth=1)
    out.append(K.paint(sk, hide, dist=0.4, rays=6))
    # a muscled shoulder / haunch where the leg meets the body
    mus = ball(p0 + Vector((s * 0.12, 0.05 if front else -0.15, -0.15)), (0.72, 0.85, 0.85) if front else (0.85, 1.0, 0.95), name="muscle", u=18, v=12)
    out.append(K.paint(mus, hide, dist=0.4, rays=6))
    pw = ball(paw + Vector((0, 0.18, 0)), (0.46, 0.56, 0.28), name="paw", u=16, v=10)
    out.append(K.paint(pw, hide, occlusion=False))
    for k in (-1, 0, 1):
        c0 = paw + Vector((k * 0.2, 0.62, -0.02))
        out.append(claw(c0, Vector((k * 0.2, 1, 0)), 0.3, 0.07))
    # a soft fringe of mane at the back of the elbow / hock
    for k in range(3):
        out.append(tuft(p0 + Vector((s * (0.2 + 0.08 * k), -0.35 if front else -0.7, -0.75 - 0.12 * k)), Vector((s * 0.3, -1, -0.5)), 0.42, 0.12, name="legtuft"))
    return key, out


for s in (-1, 1):
    for front in (True, False):
        k, obs = leg(s, front)
        pieces[k] = obs

print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})


def to_rbx(v):
    return (v.x, v.z, -v.y)


if meshdir:
    for k, obs in pieces.items():
        bone = "Root" if k == "Body" else k
        shift = Matrix.Translation(-P[bone])
        gl = glows.get(k, [])
        for ob in obs + gl:
            ob.matrix_world = shift @ ob.matrix_world
        tris = S._tris_of(obs)
        CH = 7000
        for ci in range(0, len(tris), CH):
            nm = KIND + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if gl:
            nm = KIND + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(gl))
            print("glow", nm, t, "tris")
        for ob in obs + gl:
            ob.matrix_world = shift.inverted() @ ob.matrix_world
    with open(rigfile, "w") as f:
        f.write("-- generated by tools/blender/mob_drakeboss.py: the awake Midnight Drake's joints at unit scale (Roblox axes).\n")
        f.write("-- root = the Root's height above the ground; bones: offset of each Bone<Name> from its parent bone.\n")
        f.write("return {\n\troot = %.3f,\n\tbones = {\n" % P["Root"].z)
        order = ["Neck", "Head", "Jaw", "WingL", "WingR", "Tail", "Tail2", "LegFL", "LegFR", "LegBL", "LegBR"]
        for b in order:
            par = PARENT[b]
            d = P[b] - P[par]
            r = to_rbx(d)
            f.write('\t\t{ "%s", "%s", %.3f, %.3f, %.3f },\n' % (b, par, r[0], r[1], r[2]))
        f.write("\t},\n}\n")
    print("rig written", rigfile)

if do_render:
    allp = []
    for k, obs in pieces.items():
        allp += obs
    gall = glows["Body"] + glows["Head"]
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(120, 170, 120)))
    allp.append(g)
    c = Vector((0, 0.5, 2.8))
    views = [("front", c + Vector((-9, 15, 5)), c), ("side", c + Vector((18, 1, 4)), c), ("back", c + Vector((8, -16, 9)), c),
             ("face", hc + Vector((-3.0, 5.5, 0.6)), hc + Vector((0, 0.6, -0.1)))]
    S.render_set(allp, {"moon": (gall, (0.75, 0.88, 1.0))}, outdir, "drakeboss", views, size=(800, 600),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 3000, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1400, 3),
                         ((0, 8, 4), (1.0, 0.85, 0.85), 500, 2)], world=0.55, lens=50)
