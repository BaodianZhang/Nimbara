"""Petalwolf, remade (Moonveil cast): a moonlit anime wolf with a mane of sakura petals.

The old wolf was faceted blocks under a mane of flat shards. This one is grown from smooth skinned forms with soft
fur clumps (cheeks, chest, elbows, tail), big almond eyes, tall ears with blush insides and a full ruff of rounded
petals, in the same bone frames as ServerStorage.MoonveilCast.Petalwolf (CastDump), so its poses, pounce and hitbox
are unchanged; MobDress (CAST) hides the old MeshParts and welds each piece to its bone.

    blender -b -P tools/blender/mob_wolf.py -- <outdir> [ref <dumpdir>] [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix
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

FUR = N.rgb(74, 90, 146)
FUR_SH = N.rgb(38, 40, 92)
TUFT = N.rgb(112, 132, 194)
TUFT_SH = N.rgb(58, 64, 128)
BELLY = N.rgb(170, 186, 226)
BELLY_SH = N.rgb(102, 108, 170)
RIM = N.rgb(176, 210, 255)
ROSE = N.rgb(244, 150, 184)
ROSE_SH = N.rgb(178, 82, 132)
BLUSH = N.rgb(255, 214, 224)
BLUSH_SH = N.rgb(214, 140, 176)
IVORY = N.rgb(255, 244, 222)
IVORY_SH = N.rgb(206, 176, 190)
JADE = N.rgb(92, 178, 170)
JADE_SH = N.rgb(40, 104, 116)
INK = N.rgb(30, 28, 56)
INK_SH = N.rgb(14, 12, 32)
AQUA = N.rgb(150, 236, 255)

XC = -0.3          # the body's centre line (Roblox x, rel Root)
GROUND = -3.2      # Roblox y of the ground under the Root


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def fur(p, n, ao, fi):
    """Navy fur, lighter where it faces up toward the moon, pale on the belly."""
    under = max(0.0, -n.z)
    base = N.mix(FUR, BELLY, min(1.0, under * 1.4) ** 1.5)
    sh = N.mix(FUR_SH, BELLY_SH, min(1.0, under * 1.4) ** 1.5)
    return K.cel(base, sh, n, ao, rim=RIM)


def tuft(base, d, L, w, col=(TUFT, TUFT_SH), bend=Vector((0, 0, 0)), name="tuft", sides=6, flat=0.55):
    """A pointed fur clump: a short tapered tube from base along d, bending at the tip."""
    d = Vector(d).normalized()
    pts = K.bez(base, base + d * L * 0.4, base + d * L * 0.75 + bend * 0.5, base + d * L + bend, n=7)
    ob = K.tube(pts, lambda t: w * math.sin(math.pi * min(1.0, 0.3 + t * 0.75)) ** 0.6 + 0.004, sides=sides, flat=flat, name=name)
    return K.paint(ob, cel(col[0], col[1]), occlusion=False)


# ===================================================================================================================
# BODY (Root frame)

def body():
    out = []
    pts = [R(XC, 0.05, -1.75), R(XC, 0.15, -1.0), R(XC, 0.3, 0.2), R(XC, 0.42, 1.35), R(XC, 0.5, 2.2), R(XC + 0.1, 0.62, 2.6)]
    rad = [(0.95, 1.0), (1.12, 1.12), (0.92, 0.95), (0.95, 0.95), (0.85, 0.85), (0.45, 0.45)]
    tor = K.skin(pts, [(i, i + 1) for i in range(len(pts) - 1)], rad, subdiv=2, name="torso", smooth=3)
    out.append(K.paint(tor, fur, dist=0.5, rays=8))
    # chest ruff: pale fur clumps hanging down the front
    rng = random.Random(3)
    for k in range(9):
        a = math.radians(-60 + k * 15)
        b = R(XC + math.sin(a) * 0.85, -0.25 + rng.uniform(-0.1, 0.1), -1.95 + (1 - math.cos(a)) * 0.6)
        out.append(tuft(b, R(math.sin(a) * 0.3, -1, -0.35), 0.75 + rng.uniform(-0.1, 0.15), 0.2, col=(BELLY, BELLY_SH),
                        bend=R(0, 0, 0.15), name="chestfur"))
    # flank tufts along the belly line
    for sx in (-1, 1):
        for k in range(4):
            b = R(XC + sx * 0.82, -0.35, -0.6 + k * 0.75)
            out.append(tuft(b, R(sx * 0.4, -0.8, 0.5), 0.5, 0.17, col=(FUR, FUR_SH), name="flankfur"))
    # the mane: three rings of rounded petals around the shoulders, sweeping back and up, rose to ivory
    mc = R(XC, 0.20, -1.55)
    # a soft ruff that hugs the neck and lies back over the shoulders (it used to fan up like a peacock)
    rings = [(19, 1.05, 1.55, 0.4, 0.05, (ROSE, ROSE_SH), (BLUSH, BLUSH_SH)),
             (17, 0.9, 1.3, 0.36, 0.15, (BLUSH, BLUSH_SH), (IVORY, IVORY_SH)),
             (14, 0.74, 1.0, 0.3, 0.3, (ROSE, ROSE_SH), (IVORY, IVORY_SH)),
             (11, 0.6, 0.75, 0.26, 0.4, (IVORY, IVORY_SH), (BLUSH, BLUSH_SH))]
    for ri, (n, r0, L, W, lift, col, edge) in enumerate(rings):
        for k in range(n):
            # an arc over the top and down the sides of the neck (not under the chin)
            a = math.radians(-118 + 236 * k / (n - 1)) + (0.08 if ri == 1 else 0)
            radial = Vector((math.sin(a), 0, math.cos(a)))
            base = mc + radial * (r0*.81) + Vector((0, .122 * ri, 0))
            d = (radial * (0.55 - 0.055 * ri) + Vector((0, -1.3, 0)) + Vector((0, 0, 0.3 * lift))).normalized()
            nrm = radial - d * radial.dot(d)
            c_, e_ = col, edge
            if ri == 0 and k % 4 == 1:
                c_, e_ = (JADE, JADE_SH), (N.mix(JADE, IVORY, 0.5), JADE_SH)
            out.append(petal(base, d, nrm, L * (1 - 0.18 * abs(math.sin(a)) ** 3+.12*math.sin(k*3.6+ri)), W, cup=0.38, curl=0.2, notch=0.0, nu=5, nv=8,
                             thick=0.03, point=0.75, col=c_, edge=e_, twist=0.1 * math.sin(a), rim=RIM, name="mane"))
    # a ridge of small petals down the spine to the tail
    for k in range(6):
        t = k / 5
        b = R(XC, 1.01 - 0.13 * t, -0.2 + 2.4 * t)
        out.append(petal(b, R(0, 0.5, 1), R(0, 1, -0.3), 0.62 - 0.2 * t, 0.26 - 0.06 * t, cup=0.35, curl=0.1, nu=4, nv=6,
                         thick=0.025, col=(ROSE, ROSE_SH), edge=(BLUSH, BLUSH_SH), rim=RIM, name="spinepetal"))
    return out


# ===================================================================================================================
# HEAD (bone frame: the joint at the base of the neck, inside the chest)

def head():
    out, gl = [], []
    # neck up into the skull, muzzle forward
    neck = K.skin([R(0, 0.0, 0.1), R(0, 0.55, -0.6), R(0, 0.95, -1.2)], [(0, 1), (1, 2)], [(0.8, 0.8), (0.72, 0.7), (0.62, 0.6)],
                  subdiv=2, name="neck", smooth=2)
    out.append(K.paint(neck, fur, dist=0.4, rays=6))
    skull = ball(R(0, 1.12, -1.45), (0.72, 0.62, 0.6), name="skull", u=28, v=18)
    out.append(K.paint(skull, fur, dist=0.3, rays=6))
    muz = K.skin([R(0, 1.0, -1.7), R(0, 0.92, -2.25), R(0, 0.86, -2.72)], [(0, 1), (1, 2)], [(0.42, 0.36), (0.32, 0.27), (0.22, 0.19)],
                 subdiv=2, name="muzzle", smooth=1)

    def muz_col(p, n, ao, fi):
        under = max(0.0, -n.z * 1.2 + 0.25)
        return K.cel(N.mix(FUR, BELLY, min(1.0, under)), N.mix(FUR_SH, BELLY_SH, min(1.0, under)), n, ao, rim=RIM)
    out.append(K.paint(muz, muz_col, dist=0.2, rays=6))
    # jaw line and a little fang
    jaw = K.skin([R(0, 0.72, -1.6), R(0, 0.68, -2.2), R(0, 0.7, -2.55)], [(0, 1), (1, 2)], [(0.34, 0.2), (0.24, 0.15), (0.15, 0.1)],
                 subdiv=2, name="jaw")
    out.append(K.paint(jaw, cel(BELLY, BELLY_SH), occlusion=False))
    for s in (-1, 1):
        fg = K.bez(R(s * 0.16, 0.74, -2.38), R(s * 0.17, 0.66, -2.4), R(s * 0.16, 0.58, -2.4), R(s * 0.15, 0.52, -2.38), n=5)
        out.append(K.paint(K.tube(fg, lambda t: 0.04 * (1 - t) + 0.004, sides=6, name="fang"), cel(IVORY, IVORY_SH), occlusion=False))
    nose = ball(R(0, 0.939, -2.633), (0.14, 0.11, 0.1), name="nose", u=16, v=10)

    def nose_col(p, n, ao, fi):
        return (0.85, 0.85, 1.0) if n.z > 0.55 and n.y > 0.2 else K.cel(INK, INK_SH, n, 1.0)
    out.append(K.paint(nose, nose_col, occlusion=False))
    # ears: tall, pointed, navy outside with a blush petal inside, tipped with a tuft
    for s in (-1, 1):
        base = R(s * 0.42, 1.55, -1.25)
        tip = R(s * 0.62, 2.45, -1.0)
        ear = K.tube(K.bez(base, base + (tip - base) * 0.35, base + (tip - base) * 0.7, tip, n=8),
                     lambda t: 0.3 * (1 - t) ** 0.9 + 0.01, sides=8, flat=0.45, name="ear")
        out.append(K.paint(ear, cel(FUR, FUR_SH), occlusion=False))
        d = (tip - base).normalized()
        out.append(petal(base + R(0, 0.05, -0.12), d, R(s * 0.25, 0, -1), (tip - base).length * 0.82, 0.18, cup=0.4, nu=5, nv=7,
                         thick=0.02, col=(BLUSH, BLUSH_SH), edge=(ROSE, ROSE_SH), rim=RIM, name="earin"))
        out.append(tuft(tip - d * 0.1, d + R(s * 0.2, 0, 0.3), 0.3, 0.06, name="eartuft"))
    # cheek fur: clumps sweeping back from the cheeks
    for s in (-1, 1):
        for k in range(3):
            b = R(s * (0.58 - 0.04 * k), 0.95 - 0.15 * k, -1.45 + 0.12 * k)
            out.append(tuft(b, R(s * 0.8, -0.25 - 0.2 * k, 0.55), 0.55 - 0.08 * k, 0.15, col=(TUFT, TUFT_SH) if k else (BELLY, BELLY_SH),
                            bend=R(0, 0.06, 0.1), name="cheek"))
    # forelock: a few tufts falling forward between the ears
    for k, x in enumerate((-0.14, 0.0, 0.14)):
        out.append(tuft(R(x, 1.68, -1.25), R(x * 1.5, 0.3, -1), 0.45 - 0.05 * abs(k - 1), 0.11, bend=R(0, -0.12, 0), name="forelock"))
    # eyes: almond anime eyes, aqua iris with a dark pupil and two catch-lights, a dark upper lid line
    for s in (-1, 1):
        c = R(s * 0.36, 1.2, -1.92)
        eye = ball(c, (0.15, 0.1, 0.13), name="eye", u=32, v=20)
        fwd = (R(s * 0.55, 0.1, -1)).normalized()

        def eye_col(p, n, ao, fi, fwd=fwd, s=s):
            d = n.dot(fwd)
            sideax = Vector((0, 0, 1)).cross(fwd).normalized()
            upax = fwd.cross(sideax).normalized()
            a = n - fwd * d
            hx, hy = a.dot(sideax), a.dot(upax)
            if hy > 0.42:
                return INK  # upper lid line
            if d > 0.45:
                t = max(0.0, min(1.0, 0.5 - hy * 1.4))
                col = N.mix(JADE_SH, AQUA, t)
                if d > 0.86:
                    col = INK_SH
                if (hx + 0.12 * s) ** 2 + (hy - 0.16) ** 2 < 0.012:
                    return (1, 1, 1)
                if (hx - 0.12 * s) ** 2 + (hy + 0.16) ** 2 < 0.004:
                    return N.mix(col, (1, 1, 1), 0.8)
                return col
            return N.mix(IVORY, BELLY, 0.3)
        out.append(K.paint(eye, eye_col, occlusion=False))
        # brow tuft over each eye
        out.append(tuft(R(s * 0.22, 1.42, -1.95), R(s * 1, 0.25, 0.4), 0.32, 0.07, col=(TUFT, TUFT_SH), name="brow"))
    # a little sakura crown between the ears
    for k in range(3):
        a = math.radians(-35 + 35 * k)
        b = R(0, 1.66, -1.05)
        d = R(math.sin(a), 0.75, 0.3 * math.cos(a))
        out.append(petal(b, d, R(0, 0.2, -1), 0.34, 0.15, cup=0.3, nu=5, nv=6, thick=0.02, col=(ROSE, ROSE_SH),
                         edge=(BLUSH, BLUSH_SH), rim=RIM, name="crown"))
    return out, gl


# ===================================================================================================================
# LEGS (bone frames, joint at the origin). g: the ground's y in this bone's frame.

def front_leg(g):
    out = []
    o = Vector((0, 0, 0))
    elbow = R(0.0, -1.25 - (g + 3.0) * 0.4, 0.22)
    wrist = R(0.0, g + 0.55, -0.02)
    paw = R(0.0, g + 0.2, -0.28)
    up = K.skin([o + R(0, 0.3, 0), elbow, wrist, paw + R(0, 0.18, 0.12)], [(0, 1), (1, 2), (2, 3)],
                [(0.5, 0.56), (0.38, 0.4), (0.27, 0.28), (0.25, 0.25)], subdiv=2,
                name="foreleg", smooth=2)
    out.append(K.paint(up, fur, dist=0.3, rays=6))
    cuff=K.bez(wrist+R(0,.37,0),wrist,wrist+R(0,-.29,0),paw,n=9)
    out.append(K.paint(K.tube(cuff,lambda t:.218+.042*math.cos(t*math.tau),sides=12,name="pastern"),fur,occlusion=False))
    out.append(tuft(elbow + R(0, 0, 0.18), R(0, -0.5, 1), 0.42, 0.13, col=(TUFT, TUFT_SH), name="elbowfur"))
    for k, yy in enumerate((0.15, -0.3)):
        for sx in (-1, 1):
            out.append(tuft(R(sx * 0.36, yy, 0.05), R(sx * 0.3, -0.8, 0.5), 0.45 - 0.08 * k, 0.14, col=(FUR, FUR_SH), name="shoulderfur"))
    out += paw_of(paw, wrist)
    return out


def back_leg(g):
    out = []
    o = Vector((0, 0, 0))
    knee = R(0.0, -1.05, -0.55)
    hock = R(0.0, g + 1.25, 0.42)
    paw = R(0.0, g + 0.2, 0.1)
    th = K.skin([o + R(0, 0.3, 0.1), knee, hock, paw + R(0, 0.25, 0.1)], [(0, 1), (1, 2), (2, 3)],
                [(0.66, 0.74), (0.52, 0.56), (0.3, 0.31), (0.26, 0.26)], subdiv=2, name="hindleg", smooth=2)
    out.append(K.paint(th, fur, dist=0.35, rays=6))
    cuff=K.bez(hock,hock+R(0,-.25,-.04),paw+R(0,.36,.08),paw,n=11)
    out.append(K.paint(K.tube(cuff,lambda t:.225+.045*math.cos(t*math.tau),sides=12,name="hock"),fur,occlusion=False))
    out.append(tuft(hock, R(0, 0.1, 1), 0.38, 0.11, col=(TUFT, TUFT_SH), name="hockfur"))
    # fur on the thigh: a few locks sweeping back and down, so the leg grows out of the body under fur
    for k, (yy, zz) in enumerate(((0.1, 0.15), (-0.25, 0.3), (-0.6, 0.35))):
        for sx in (-1, 1):
            out.append(tuft(R(sx * 0.42, yy, zz), R(sx * 0.35, -0.7, 0.9), 0.55 - 0.08 * k, 0.17, col=(FUR, FUR_SH), name="thighfur"))
    out += paw_of(paw, hock)
    return out


def paw_of(paw, above):
    out = []
    pw = ball(paw, (0.36, 0.44, 0.22), name="paw", u=20, v=12)
    out.append(K.paint(pw, fur, occlusion=False))
    for k, x in enumerate((-0.15, 0.0, 0.15)):
        toe = ball(paw + Vector((x, 0.3, -0.06)), (0.09, 0.1, 0.09), name="toe", u=12, v=8)
        out.append(K.paint(toe, cel(FUR, FUR_SH), occlusion=False))
        cl = K.bez(paw + Vector((x, 0.38, -0.04)), paw + Vector((x, 0.44, -0.07)), paw + Vector((x, 0.47, -0.12)), paw + Vector((x, 0.48, -0.17)), n=4)
        out.append(K.paint(K.tube(cl, lambda t: 0.03 * (1 - t) + 0.004, sides=5, name="claw"), cel(AQUA, JADE_SH), occlusion=False))
    # ankle fur cuff
    for k in range(4):
        a = math.radians(-70 + 47 * k)
        b = paw + Vector((math.sin(a) * 0.2, math.cos(a) * 0.1, 0.22))
        out.append(tuft(b, Vector((math.sin(a) * 0.6, 0.3, -0.7)), 0.24, 0.08, col=(TUFT, TUFT_SH), name="cuff"))
    return out


# ===================================================================================================================
# TAIL (bone frame): a big brush curling up and to the side, navy to a blush petal tip

def tail():
    out = []
    spine = K.bez(R(0, 0, 0), R(0.2, 0.9, 1.0), R(1.2, 1.5, 2.2), R(2.4, 0.9, 2.9), n=16)
    L = len(spine) - 1

    def bulge(t):
        return math.sin(math.pi * min(1.0, 0.12 + t * 0.95)) ** 0.7

    def tcol(p, n, ao, fi):
        # nearest spine point gives t
        best, bt = 1e9, 0.0
        for i, q in enumerate(spine):
            dd = (p - q).length_squared
            if dd < best:
                best, bt = dd, i / L
        if bt > 0.78:
            return K.cel(N.mix(BLUSH, IVORY, (bt - 0.78) / 0.22), BLUSH_SH, n, ao, rim=RIM)
        if bt > 0.66:
            return K.cel(ROSE, ROSE_SH, n, ao, rim=RIM)
        return fur(p, n, ao, fi)
    core = K.tube(spine, lambda t: 0.5 * bulge(t) + 0.08, sides=14, flat=0.85, name="tailcore")
    out.append(K.paint(core, tcol, dist=0.4, rays=6))
    # a brush of pointed fur locks: rings of 5 leaning out and back from the core's surface, so the silhouette
    # is soft and spiky like an anime fox-wolf tail instead of a smooth sausage
    rt = random.Random(5)
    for s_ in range(1, L):
        t = s_ / L
        a, b = spine[s_], spine[min(L, s_ + 1)]
        d = (b - a).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        upv = side.cross(d).normalized()
        R0 = 0.5 * bulge(t) + 0.08
        for q in range(5):
            ang = 2 * math.pi * q / 5 + s_ * 0.9 + rt.uniform(-0.2, 0.2)
            radial = (side * math.cos(ang) + upv * math.sin(ang) * 0.85).normalized()
            p0 = a + radial * R0 * 0.7
            L_ = 0.5 + 0.45 * bulge(t)
            dir_ = (d * 1.0 + radial * 0.55).normalized()
            pts = K.bez(p0, p0 + dir_ * L_ * 0.35, p0 + dir_ * L_ * 0.7 + d * 0.08, p0 + dir_ * L_ + d * 0.16 - radial * 0.06, n=6)
            cl = K.tube(pts, lambda tt, w=0.22 * bulge(t) + 0.07: w * math.sin(math.pi * min(1.0, 0.3 + tt * 0.72)) ** 0.55 + 0.004,
                        sides=6, flat=0.55, name="tailfur")
            out.append(K.paint(cl, tcol, occlusion=False))
    # the petal tip
    d = (spine[-1] - spine[-3]).normalized()
    for k in range(5):
        a = 2 * math.pi * k / 5
        side = d.cross(Vector((0, 0, 1))).normalized()
        upv = side.cross(d).normalized()
        nr = side * math.cos(a) + upv * math.sin(a)
        out.append(petal(spine[-2], d + nr * 0.5, nr, 0.55, 0.22, cup=-0.25, curl=0.05, nu=5, nv=7, thick=0.022,
                         col=(BLUSH, BLUSH_SH), edge=(IVORY, IVORY_SH), rim=RIM, name="tailpetal"))
    return out


J = {"Root": (0, 0, 0), "BoneHead": (-0.132, -0.608, -1.535), "BoneLegFL": (-1.463, -0.128, -1.428),
     "BoneLegFR": (0.928, -0.346, -1.543), "BoneLegBL": (-1.312, 0.300, 2.112), "BoneLegBR": (0.529, 0.300, 2.241),
     "BoneTail": (0.231, 0.692, 1.983)}
pieces = {}
pieces["Body"] = body()
pieces["Head"], glows = head()
# Broaden the skull and raise the muzzle as one unit around the neck insertion.
pivot = Vector(R(0, .75, -1.15))
face_scale = Matrix.Translation(pivot + Vector((0,0,.13))) @ Matrix.Diagonal((1.27,1.12,1.25,1)) @ Matrix.Translation(-pivot)
for part in pieces["Head"][1:] + glows:
    part.matrix_world = face_scale @ part.matrix_world
pieces["LegFR"] = front_leg(GROUND - J["BoneLegFR"][1])
pieces["LegFL"] = mirror(front_leg(GROUND - J["BoneLegFL"][1]))
pieces["LegBR"] = back_leg(GROUND - J["BoneLegBR"][1])
pieces["LegBL"] = mirror(back_leg(GROUND - J["BoneLegBL"][1]))
pieces["Tail"] = tail()
BONE = {"Body": "Root", "Head": "BoneHead", "LegFR": "BoneLegFR", "LegFL": "BoneLegFL", "LegBR": "BoneLegBR",
        "LegBL": "BoneLegBL", "Tail": "BoneTail"}
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000
        for ci in range(0, len(tris), CH):
            nm = "Wolf" + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")

if do_render or refdir:
    allp = []
    lift = Matrix.Translation((0, 0, -GROUND))
    if refdir:
        for ob in C.load_ref(os.path.join(refdir, "cast_Petalwolf")):
            ob.matrix_world = lift @ Matrix.Translation((-9, 0, 0)) @ ob.matrix_world
            allp.append(ob)
    for k, obs in pieces.items():
        off = Matrix.Translation(R(*J[BONE[k]]))
        for ob in obs:
            ob.matrix_world = lift @ off @ ob.matrix_world
            allp.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    allp.append(g)
    c = Vector((XC, 0.0, 3.4))
    views = [("front", c + Vector((9, 20, 6)), c), ("side", c + Vector((22, -1.5, 4)), c),
             ("back", c + Vector((-12, -18, 9)), c), ("face", c + Vector((2.2, 9.0, 1.5)), c + Vector((0, 3.0, 0.6)))]
    if refdir:
        views.append(("refront", c + Vector((-9, 0, 0)) + Vector((9, 20, 6)), c + Vector((-9, 0, 0))))
    S.render_set(allp, {}, outdir, "wolf", views, size=(720, 720),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3),
                         ((0, 6, 2), (1.0, 0.85, 0.85), 400, 2)], world=0.55, lens=50)
