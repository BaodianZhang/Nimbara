"""Rootwarden, remade (Moonveil cast): an old forest guardian, a hunched living tree.

The old warden was stacked bark blocks. This one is grown as one twisting trunk: a hunched barrel body of grooved
violet bark, shoulders blanketed in moss with ferns, blossom twigs and a sapling growing out of its back, long
gorilla arms whose hands split into roots that grip the ground, stump legs flaring into root feet, and a pale
wooden mask with glowing moon-aqua eyes, a hanging moss beard and two branch antlers in leaf. Bone frames come from
ServerStorage.MoonveilCast.Rootwarden (CastDump); MobDress (CAST) hides the old MeshParts and welds the pieces.

    blender -b -P tools/blender/mob_warden.py -- <outdir> [ref <dumpdir>] [render] [export <meshdir>]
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

BARK = N.rgb(104, 88, 120)
BARK_SH = N.rgb(52, 40, 74)
GROOVE = N.rgb(34, 24, 48)
EDGE = N.rgb(170, 146, 172)
WOOD = N.rgb(222, 204, 196)
WOOD_SH = N.rgb(150, 124, 150)
MOSS = N.rgb(126, 190, 140)
MOSS_SH = N.rgb(58, 118, 112)
FERN = N.rgb(90, 168, 140)
FERN_SH = N.rgb(40, 100, 104)
LEAF = N.rgb(146, 206, 150)
LEAF_SH = N.rgb(66, 130, 118)
PINK = N.rgb(255, 204, 220)
PINK_SH = N.rgb(214, 132, 170)
ROSE = N.rgb(240, 140, 172)
STAMEN = N.rgb(255, 220, 150)
AQUA = N.rgb(170, 240, 255)
RIM = N.rgb(170, 200, 255)

XC = -0.07
GROUND = -3.89


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def groove(p):
    """Bark grooves: long wavering vertical furrows (Blender z is up), -1 .. 1, high in a furrow."""
    return math.sin((p.x * 0.8 + p.y) * 6.5 + noise.noise(Vector((p.x * 0.9, p.y * 0.9, p.z * 0.25))) * 5.0)


def gnarl(ob, amp=0.08, lump=0.12, freq=1.3):
    """Carve the grooves into the surface and add slow knobbly lumps, so the bark has real relief."""
    me = ob.data
    nrm = [v.normal.copy() for v in me.vertices]
    for v, n in zip(me.vertices, nrm):
        g = groove(v.co)
        cut = max(0.0, (g - 0.35) / 0.65) ** 1.5
        v.co += n * (-amp * cut + lump * noise.noise(v.co * freq))
    me.update()
    return ob


def bark(p, n, ao, fi):
    """Violet bark: dark furrows, lighter ridges, a moonlit top."""
    g = groove(p)
    base = BARK
    if g > 0.35:
        base = N.mix(BARK, GROOVE, min(1.0, (g - 0.35) / 0.3))
    elif g < -0.4:
        base = N.mix(BARK, EDGE, min(1.0, (-0.4 - g) / 0.3) * 0.55)
    if n.z > 0.75:
        base = N.mix(base, EDGE, 0.3)
    ridge=math.sin(19*p.x + 8*p.y + 1.3*math.sin(p.z*4))
    base=N.mix(base, GROOVE, .29*max(0,ridge)**3)
    lichen=n.z*.76+noise.noise(p*2.3)*.6
    if lichen>.39:
        base=N.mix(base,N.rgb(107,174,127),min(.91,(lichen-.39)*1.75))
    return K.cel(base, N.mix(base, BARK_SH, 0.75), n, ao, rim=RIM)


def moss_col(p, n, ao, fi):
    k = noise.noise(p * 2.5) * 0.5 + 0.5
    return K.cel(N.mix(MOSS, LEAF, k * 0.6), MOSS_SH, n, ao, rim=RIM)


def branch(pts, r0, r1, name="branch", sides=9):
    ob = K.tube(pts, lambda t: r0 * (1 - t) + r1 * t, sides=sides, name=name)
    return K.paint(ob, bark, dist=0.3, rays=6)


def leaf_spray(c, up, r, seed, n=5):
    """A little spray of pointed leaves (instead of a ball) at a twig tip."""
    out = []
    rng = random.Random(seed)
    up = Vector(up).normalized()
    for k in range(n):
        a = 2 * math.pi * k / n + rng.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), 0)) * 0.8 + up * (0.6 + rng.uniform(0, 0.4))
        out.append(petal(c, d, up, r * rng.uniform(0.85, 1.15), r * 0.36, cup=0.3, curl=-0.05, nu=4, nv=6, thick=0.02,
                         col=(LEAF, LEAF_SH), edge=((0.85, 0.95, 0.78), LEAF_SH), rim=RIM, name="leaf", point=0.7))
    return out


def moss_mound(c, r, seed):
    """A soft cushion of moss: a squashed ball with a lumpy top."""
    ob = ball(c, (r, r * 0.9, r * 0.62), name="moss", u=20, v=12)
    rng = random.Random(seed)
    for v in ob.data.vertices:
        d = v.co - Vector(c)
        if d.z > 0:
            v.co += Vector((0, 0, 0.2 * r * noise.noise(v.co * 3.0 + Vector((seed, 0, 0)))))
    return K.paint(ob, moss_col, occlusion=False)


def blossom(c, up, r, seed, cols=((PINK, PINK_SH), (ROSE, PINK_SH))):
    """A small five-petal flower with a stamen dot."""
    out = []
    rng = random.Random(seed)
    up = Vector(up).normalized()
    side = up.cross(Vector((0.3, 0.2, 1)) if abs(up.z) < 0.9 else Vector((1, 0, 0))).normalized()
    fwd = up.cross(side)
    col = cols[seed % len(cols)]
    for k in range(5):
        a = 2 * math.pi * k / 5 + rng.uniform(0, 0.4)
        d = side * math.cos(a) + fwd * math.sin(a) + up * 0.35
        out.append(petal(c, d, up, r, r * 0.62, cup=0.35, nu=4, nv=5, thick=0.02, col=col, edge=((1, 0.96, 0.94), PINK_SH), rim=RIM, name="bloom"))
    out.append(K.paint(ball(c + up * r * 0.12, (r * 0.22,) * 3, name="stamen", u=8, v=6), cel(STAMEN, PINK_SH), occlusion=False))
    return out


def leaf_puff(c, r, seed):
    """A round anime leaf clump: a lumpy ball, lighter on top."""
    ob = ball(c, (r, r, r * 0.85), name="leafpuff", u=18, v=12)
    for v in ob.data.vertices:
        v.co += (v.co - Vector(c)).normalized() * 0.12 * r * noise.noise(v.co * 2.6 + Vector((0, seed, 0)))

    def f(p, n, ao, fi):
        k = max(0.0, n.z)
        return K.cel(N.mix(LEAF, (0.86, 0.95, 0.78), k * k * 0.5), LEAF_SH, n, ao, rim=RIM)
    return K.paint(ob, f, dist=0.4, rays=6)


def fern(base, d, L, seed):
    """A fern frond: a curved stem with paired leaflets."""
    out = []
    d = Vector(d).normalized()
    side = d.cross(Vector((0, 0, 1))).normalized()
    if side.length < 0.1:
        side = Vector((1, 0, 0))
    stem = K.bez(base, base + d * L * 0.4 + Vector((0, 0, 0.2 * L)), base + d * L * 0.8 + Vector((0, 0, 0.1 * L)), base + d * L - Vector((0, 0, 0.1 * L)), n=8)
    out.append(K.paint(K.tube(stem, 0.03, sides=4, name="fernstem"), cel(FERN, FERN_SH), occlusion=False))
    for i in range(1, 8):
        t = i / 8
        p = stem[i]
        for s in (-1, 1):
            ld = (side * s + d * 0.5 + Vector((0, 0, 0.15))).normalized()
            out.append(petal(p, ld, Vector((0, 0, 1)), L * 0.28 * (1 - t * 0.7), L * 0.07, cup=0.2, nu=3, nv=4, thick=0.015,
                             col=(FERN, FERN_SH), edge=(LEAF, LEAF_SH), rim=RIM, name="leaflet", point=0.6))
    return out


# ===================================================================================================================
# BODY (Root frame)

def body():
    out, gl = [], []
    pts = [R(XC, -0.9, 0.2), R(XC, 0.4, 0.15), R(XC, 1.7, -0.1), R(XC, 2.85, -0.4), R(XC, 3.5, -0.45)]
    rad = [(1.45, 1.3), (1.85, 1.6), (2.05, 1.7), (1.95, 1.55), (1.3, 1.1)]
    tr = K.skin(pts, [(i, i + 1) for i in range(len(pts) - 1)], rad, subdiv=2, name="trunk", smooth=2)
    gnarl(tr, amp=0.14, lump=0.18, freq=0.9)
    out.append(K.paint(tr, bark, dist=0.5, rays=8))
    # shoulder beam: a thick bough running across to the arm sockets
    sh = K.skin([R(-2.45, 3.05, -0.45), R(XC, 3.25, -0.42), R(2.2, 3.05, -0.37)], [(0, 1), (1, 2)], [(1.05, 1.0), (1.2, 1.1), (1.05, 1.0)],
                subdiv=2, name="shoulders", smooth=2)
    gnarl(sh, amp=0.1, lump=0.14, freq=1.1)
    out.append(K.paint(sh, bark, dist=0.5, rays=6))
    # a knot hollow in the chest with a faint glow inside
    out.append(K.paint(ball(R(XC + 0.5, 1.6, -1.72), (0.34, 0.12, 0.46), name="knot", u=14, v=10), cel(GROOVE, BARK_SH), occlusion=False))
    gl.append(ball(R(XC + 0.5, 1.6, -1.76), (0.14, 0.06, 0.22), name="knotglow", u=10, v=8))
    for j in range(9):
        t=j/8
        a=R(XC+1.95*math.cos(math.pi*t),3.18,.07)
        b=R(XC+2.21*math.cos(math.pi*t),2.03,1.36+.28*math.sin(math.pi*t))
        c=R(XC+1.63*math.cos(math.pi*t+.36),.07,1.91-.68*abs(t*2-1))
        d=R(XC+.79*math.cos(math.pi*t+.52),-.81,.46)
        back=K.bez(a,b,c,d,n=17)
        out.append(K.paint(K.tube(back,lambda t:.048+.156*math.sin(t*math.pi),sides=8,name="backroot"),bark,occlusion=False))
    # root ribs: a few raised roots twisting around the trunk
    # Buttress roots follow the load path from shoulder to opposite hip.
    for side in (-1,1):
        for j in range(4):
            a=R(XC+side*(2.0-.17*j),3.16,-.99)
            b=R(XC+side*(2.31-.33*j),2.01,-1.5-.12*j)
            c=R(XC+side*(1.75-.37*j),.12,-1.45-.04*j)
            d=R(XC+side*(.68-.14*j),-.77,-.53)
            path=K.bez(a,b,c,d,n=16)
            rib=K.tube(path,lambda t:.036+.169*math.sin(t*math.pi)**.7,sides=10,name="rib")
            out.append(K.paint(rib,bark,occlusion=False))
    # moss blanket over the shoulders and back, with ferns, blossoms and a sapling
    rng = random.Random(9)
    tops = [(-2.3, 3.9, -0.4), (-1.3, 4.25, -0.2), (-0.2, 4.4, 0.0), (0.9, 4.25, -0.2), (1.9, 3.9, -0.35),
            (-0.8, 3.8, 0.8), (0.6, 3.8, 0.8), (-0.1, 3.0, 1.35), (-1.7, 3.3, 0.6), (1.5, 3.3, 0.6)]
    for i, (x, y, z) in enumerate(tops):
        out.append(moss_mound(R(x, y, z), 0.75 + rng.uniform(-0.1, 0.2), i))
    for i in range(9):
        x, y, z = tops[rng.randrange(len(tops))]
        d = R(rng.uniform(-1, 1), 0.4, rng.uniform(-0.6, 1))
        out += fern(R(x, y + 0.2, z), d, 1.0 + rng.uniform(0, 0.4), i)
    for i in range(12):
        x, y, z = tops[i % len(tops)]
        c = R(x + rng.uniform(-0.4, 0.4), y + 0.32, z + rng.uniform(-0.4, 0.4))
        out += blossom(c, (rng.uniform(-0.3, 0.3), rng.uniform(-0.3, 0.3), 1), 0.2, i)
    # a sapling: a crooked young trunk with three blossom-pink leaf puffs
    sp = K.bez(R(0.7, 4.2, 0.7), R(0.9, 5.2, 0.9), R(1.3, 5.9, 1.0), R(1.2, 6.6, 1.2), n=10)
    out.append(branch(sp, 0.2, 0.08, name="sapling", sides=7))
    f1 = K.bez(sp[6], sp[6] + R(-0.3, 0.2, 0.1), sp[6] + R(-0.6, 0.45, 0.1), sp[6] + R(-0.8, 0.7, 0.2), n=6)
    out.append(branch(f1, 0.09, 0.04, name="saplingfork", sides=6))
    for (dx, dy, dz, r) in ((0.0, 0.1, 0.0, 0.8), (-0.6, -0.25, 0.25, 0.6), (0.55, -0.2, -0.3, 0.55), (-1.15, -0.5, 0.0, 0.5),
                            (0.1, -0.45, 0.6, 0.5), (-0.4, 0.35, -0.4, 0.45)):
        c = sp[-1] + R(dx, dy, dz)
        ob = ball(c, (r*1.12, r, r * 0.75), name="blossompuff", u=22, v=15)
        for vert in ob.data.vertices:
            q=vert.co-c
            vert.co+=q*(.21*noise.noise(vert.co*5)+.092*math.cos(math.atan2(q.y,q.x)*7))
        for v in ob.data.vertices:
            v.co += (v.co - c).normalized() * 0.12 * r * noise.noise(v.co * 2.6)
        out.append(K.paint(ob, lambda p, n, ao, fi: K.cel(N.mix(PINK, (1, 0.97, 0.97), max(0.0, n.z) ** 2 * 0.6), PINK_SH, n, ao, rim=RIM), dist=0.4, rays=6))
    return out, gl


# ===================================================================================================================
# HEAD (bone frame: joint inside the upper chest)

def head():
    out, gl = [], []
    # the mask: a pale wooden face, broad brow, long chin, set forward of the chest
    mask = ball(R(0, 1.55, -1.75), (1.0, 0.55, 1.2), name="mask", u=48, v=35)
    for v in mask.data.vertices:
        q = v.co - R(0, 1.55, -1.75)
        if q.z < 0:
            v.co.z += q.z * 0.25  # long chin
            v.co.x *= 1 - 0.25 * min(1.0, -q.z / 1.2)

    def mask_col(p, n, ao, fi):
        g = noise.noise(Vector((p.x * 3, p.y * 1.0, p.z * 5)))
        base = N.mix(WOOD, EDGE, 0.25) if g > 0.45 else WOOD
        return K.cel(base, WOOD_SH, n, ao, rim=RIM)
    out.append(K.paint(mask, mask_col, dist=0.4, rays=8))
    # hood of bark behind the mask
    hood = ball(R(0, 1.75, -1.15), (1.25, 0.85, 1.35), name="hood", u=24, v=16)
    out.append(K.paint(hood, bark, dist=0.4, rays=6))
    # Seat every inlay on the deformed wooden surface.
    def face(x,h,d=.015):
        p=R(x,h,-2.95)
        ok,q,n,idx=mask.ray_cast(p,Vector((0,-1,0)))
        assert ok, (x,h)
        return q+Vector((0,d,0))
    for s in (-1,1):
        def arc(u,off=0,d=.02):
            return face(s*(.45+.34*u),1.74+.155*u+.092*u*u+off,d)
        for height,depth,glowing in ((.155,.022,False),(.053,.048,True)):
            grid=[]
            for j in range(19):
                t=j/9-1
                grid.append([arc(t,max(.004,height*(1-t*t)**.75)*k,depth) for k in (-1,0,1)])
            if s<0: grid.reverse()
            inset=K.sheet(grid,name="lacquer",thick=.012)
            if glowing: gl.append(inset)
            else: out.append(K.paint(inset,cel(GROOVE,BARK_SH),occlusion=False))
        for stroke in range(3):
            path=[face(s*(.25+.145*stroke+.095*math.sin(t*.35)),1.55-.048*t+.065*stroke,.016) for t in range(14)]
            out.append(K.paint(K.tube(path,lambda t:.006+.032*math.sin(t*math.pi),sides=7,name="incision"),cel(EDGE,GROOVE),occlusion=False))
        path=[arc(t/9-1,.18,.02) for t in range(19)]
        out.append(K.paint(K.tube(path,lambda t:.009+.071*math.sin(t*math.pi),sides=8,name="brow"),bark,occlusion=False))
        path=[face(s*.21*math.sin(i*math.pi/18),2.04+.031*i,.03) for i in range(19)]
        gl.append(K.tube(path,lambda t:.011+.016*math.sin(t*math.pi),sides=7,name="rune"))
    # beard of hanging moss and roots
    rng = random.Random(4)
    for k in range(13):
        x = -0.74 + 1.48 * k / 12
        top = face(x*.92,1.04+.16*abs(x),-.09)
        L = .83 + .73 * (1 - abs(x)) + rng.uniform(-0.15, 0.15)
        pts = K.bez(top, top + R(0, -L * 0.35, -0.1), top + R(rng.uniform(-0.1, 0.1), -L * 0.7, 0.05), top + R(rng.uniform(-0.15, 0.15), -L, 0.15), n=8)
        if k % 3 == 1:
            out.append(K.paint(K.tube(pts, lambda t: 0.09 * (1 - t) + 0.02, sides=6, name="beardroot"), bark, occlusion=False))
        else:
            out.append(K.paint(K.tube(pts, lambda t: 0.13 * math.sin(math.pi * min(1, 0.2 + t)) + 0.02, sides=6, flat=0.6, name="beardmoss"), moss_col, occlusion=False))
    # antlers: two branches curving up and out, forked, with leaf puffs and a blossom at the tips
    for s in (-1, 1):
        a = K.bez(R(s * 0.75, 2.3, -1.3), R(s * 1.2, 3.0, -1.2), R(s * 1.5, 3.7, -0.9), R(s * 1.3, 4.5, -0.6), n=12)
        out.append(branch(a, 0.2, 0.06, name="antler", sides=8))
        f1 = K.bez(a[5], a[5] + R(s * 0.4, 0.2, 0), a[5] + R(s * 0.75, 0.5, 0.1), a[5] + R(s * 0.9, 0.95, 0.2), n=7)
        out.append(branch(f1, 0.11, 0.04, name="antlerfork", sides=6))
        f2 = K.bez(a[8], a[8] + R(-s * 0.2, 0.25, -0.1), a[8] + R(-s * 0.35, 0.5, -0.15), a[8] + R(-s * 0.3, 0.8, -0.1), n=6)
        out.append(branch(f2, 0.08, 0.03, name="antlerfork", sides=6))
        for i, tip in enumerate((a[-1], f1[-1], f2[-1])):
            out += leaf_spray(tip, (0, 0, 1), 0.42 - 0.07 * i, i + (5 if s > 0 else 0))
            out += blossom(tip + R(0, 0.42 - 0.05 * i, -0.05), (0, -0.3, 1), 0.14, i + 3)
    return out, gl


# ===================================================================================================================
# ARMS (bone frame, right side): long, hanging to the ground, hands splitting into roots

def braid(path, rad, n=5, twist=1.1, sr=0.2, seed=0):
    """Twisted root strands wound round a limb: path points, rad(t) the core radius. Turns a smooth sausage
    limb into a gnarled bundle of roots."""
    rng = random.Random(seed)
    out = []
    P = [Vector(q) for q in path]
    L = len(P)
    for k in range(n):
        a0 = 2 * math.pi * k / n + rng.uniform(-0.3, 0.3)
        pts = []
        for i, q in enumerate(P):
            t = i / (L - 1)
            tg = (P[min(L - 1, i + 1)] - P[max(0, i - 1)]).normalized()
            ref = Vector((1, 0, 0)) if abs(tg.x) < 0.9 else Vector((0, 1, 0))
            s1 = tg.cross(ref).normalized()
            s2 = tg.cross(s1).normalized()
            a = a0 + t * twist * 2 * math.pi
            pts.append(q + (s1 * math.cos(a) + s2 * math.sin(a)) * rad(t) * .91 * (.38+.62*min(1, t*6,(1-t)*7)))
        w = sr * rng.uniform(0.8, 1.15)
        ob = K.tube(pts, lambda t, w=w: w * (1 - 0.35 * t) * (0.85 + 0.15 * math.sin(t * 9 + k)), sides=7, name="strand")
        out.append(K.paint(ob, bark, dist=0.3, rays=5))
    return out


def arm(g):
    out = []
    o = Vector((0, 0, 0))
    elbow = R(0.65, -2.7, -0.2)
    wrist = R(0.75, g + 1.15, -0.55)
    mid1 = o + (elbow - o) * 0.5 + R(0.12, 0, 0)
    mid2 = elbow + (wrist - elbow) * 0.55 + R(0.1, 0, 0.1)
    radii = [0.9, 0.58, 0.66, 0.7, 0.56]
    up = K.skin([o, mid1, elbow, mid2, wrist], [(0, 1), (1, 2), (2, 3), (3, 4)],
                [(r_, r_) for r_ in radii], subdiv=2, name="arm", smooth=2)
    gnarl(up, amp=0.08, lump=0.1, freq=1.4)
    out.append(K.paint(up, bark, dist=0.45, rays=6))
    path = K.bez(o, mid1 + (mid1 - o) * 0.2, elbow, elbow, n=10)[:-1] + K.bez(elbow, mid2, mid2, wrist, n=10)
    out += braid(path, lambda t: 0.85 - 0.3 * t if t < 0.45 else 0.62 + 0.04 * math.sin((t - 0.45) * 5) - 0.1 * (t - 0.45), n=6, twist=0.69, sr=0.21, seed=7)
    # a knot at the elbow
    out.append(K.paint(gnarl(ball(elbow + R(0.3, 0, 0.25), (0.42, 0.38, 0.4), name="knot", u=14, v=10), amp=0.04, lump=0.06), bark, occlusion=False))
    out.append(moss_mound(R(0.1, 0.32, 0.0), 0.92, 21))
    out += fern(R(0.4, 0.95, 0.2), R(1, 0.3, 0.5), 0.9, 22)
    out += blossom(R(0.05, 1.08, -0.2), (0, 0, 1), 0.2, 23)
    # twig spurs on the forearm
    for k, (t, a) in enumerate(((0.35, 0.4), (0.6, -0.5))):
        b = elbow + (wrist - elbow) * t
        out.append(branch(K.bez(b, b + R(0.5, 0.1, a * 0.4), b + R(0.85, 0.35, a * 0.6), b + R(1.0, 0.7, a * 0.6), n=6), 0.12, 0.03, name="spur", sides=6))
        out += leaf_spray(b + R(1.0, 0.7, a * 0.6), (0, 0, 1), 0.32, 30 + k, n=4)
    palm=ball(wrist+R(0,-.235,-.136),(.64,.64,.57),name="palm",u=20,v=12)
    out.append(K.paint(gnarl(palm,amp=.036,lump=.06),bark,occlusion=False))
    # root fingers: five thick roots splaying out onto the ground
    for k in range(5):
        a = math.radians(-80 + 40 * k)
        d = Vector((math.sin(a), math.cos(a) * 0.9 + 0.35, 0)).normalized()
        tip = wrist + Vector((d.x * 1.3, d.y * 1.3, 0))
        tip.z = g + 0.05
        pts = K.bez(wrist + Vector((d.x * 0.26, d.y * 0.26, -0.24)), wrist + Vector((d.x * 0.8, d.y * 0.8, -0.65)),
                    tip + Vector((-d.x * 0.25, -d.y * 0.25, 0.2)), tip, n=8)
        out.append(branch(pts, 0.32, 0.06, name="rootfinger", sides=8))
    return out


# ===================================================================================================================
# LEGS (bone frame): stout stumps flaring into root feet

def leg(g):
    out = []
    o = Vector((0, 0, 0))
    st = K.skin([o + R(0, 0.2, 0), R(0, -1.6, 0.05), R(0, g + 0.6, 0.0)], [(0, 1), (1, 2)], [(0.95, 0.95), (0.74, 0.74), (0.98, 0.98)],
                subdiv=2, name="stump", smooth=2)
    gnarl(st, amp=0.08, lump=0.1, freq=1.4)
    out.append(K.paint(st, bark, dist=0.45, rays=6))
    out += braid(K.bez(o + R(0, 0.2, 0), R(0, -1.0, 0.05), R(0, -2.0, 0.05), R(0, g + 0.55, 0.0), n=14),
                 lambda t: 0.9 - 0.25 * math.sin(math.pi * t) + 0.05 * t, n=6, twist=0.55, sr=0.22, seed=11)
    for k in range(6):
        a = math.radians(-150 + 50 * k)
        d = Vector((math.cos(a), -math.sin(a), 0))
        tip = Vector((d.x * 1.6, d.y * 1.6, g + 0.05))
        pts = K.bez(Vector((d.x * 0.5, d.y * 0.5, g + 1.0)), Vector((d.x * 0.95, d.y * 0.95, g + 0.6)), tip + Vector((-d.x * 0.3, -d.y * 0.3, 0.15)), tip, n=8)
        out.append(branch(pts, 0.34, 0.07, name="rootfoot", sides=8))
    out.append(moss_mound(Vector((0.3, -0.2, g + 0.25)), 0.45, 41))
    return out


J = {"Root": (0, 0, 0), "BoneHead": (-0.03, 1.28, -0.64), "BoneArmL": (-2.38, 2.96, -0.45), "BoneArmR": (2.1, 2.96, -0.37),
     "BoneLegL": (-1.56, -0.13, -0.44), "BoneLegR": (1.42, -0.13, -0.39)}
pieces, glows = {}, {}
pieces["Body"], glows["Body"] = body()
pieces["Head"], glows["Head"] = head()
pieces["ArmR"] = arm(GROUND - J["BoneArmR"][1])
pieces["ArmL"] = mirror(arm(GROUND - J["BoneArmL"][1]))
pieces["LegR"] = leg(GROUND - J["BoneLegR"][1])
pieces["LegL"] = mirror(leg(GROUND - J["BoneLegL"][1]))
BONE = {"Body": "Root", "Head": "BoneHead", "ArmR": "BoneArmR", "ArmL": "BoneArmL", "LegR": "BoneLegR", "LegL": "BoneLegL"}
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000
        for ci in range(0, len(tris), CH):
            nm = "Warden" + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if glows.get(k):
            gn = "Warden" + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, gn + ".luau"), gn, S._tris_of(glows[k]))
            print("glow", gn, t, "tris")

if do_render or refdir:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, -GROUND))
    if refdir:
        for ob in C.load_ref(os.path.join(refdir, "cast_Rootwarden")):
            ob.matrix_world = lift @ Matrix.Translation((-12, 0, 0)) @ ob.matrix_world
            allp.append(ob)
    for k, obs in pieces.items():
        off = Matrix.Translation(R(*J[BONE[k]]))
        for ob in obs:
            ob.matrix_world = lift @ off @ ob.matrix_world
            allp.append(ob)
        for ob in glows.get(k, []):
            ob.matrix_world = lift @ off @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    allp.append(g)
    c = Vector((XC, 0.0, 4.6))
    views = [("front", c + Vector((10, 24, 6)), c), ("side", c + Vector((27, -2, 5)), c),
             ("back", c + Vector((-14, -22, 11)), c), ("face", c + Vector((2.5, 11, 1.5)), c + Vector((0, 2.0, 1.0)))]
    if refdir:
        views.append(("refront", c + Vector((-12, 0, 0)) + Vector((10, 24, 6)), c + Vector((-12, 0, 0))))
    S.render_set(allp, {"aqua": (allg, (0.6, 0.95, 1.0))}, outdir, "warden", views, size=(720, 720),
                 lights=[((6, 9, 11), (1.0, 0.96, 0.92), 3600, 3), ((-7, -5, 8), (0.6, 0.65, 1.0), 1600, 3),
                         ((0, 8, 3), (1.0, 0.85, 0.85), 600, 2)], world=0.55, lens=50)
