"""Shardbat, remade (Moonveil cast): a round, fluffy moon-bat with amethyst-tipped wings.

The old bat was faceted panels. This one is a soft violet fur ball with a fluffy lilac ruff, tall ears with blush
insides, big anime eyes, a tiny nose leaf and fangs, and scalloped membrane wings stretched over finger bones that
end in small amethyst shards (glowing). Bone frames from ServerStorage.MoonveilCast.Shardbat (CastDump).

    blender -b -P tools/blender/mob_bat.py -- <outdir> [ref <dumpdir>] [render] [export <meshdir>]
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

FUR = N.rgb(98, 76, 160)
FUR_SH = N.rgb(48, 34, 98)
RUFF = N.rgb(196, 170, 232)
RUFF_SH = N.rgb(120, 92, 176)
MEMB = N.rgb(132, 96, 196)
MEMB_SH = N.rgb(66, 44, 120)
MEMB_LT = N.rgb(214, 176, 240)
BONE = N.rgb(70, 52, 128)
BLUSH = N.rgb(250, 170, 200)
BLUSH_SH = N.rgb(190, 104, 150)
IVORY = N.rgb(255, 244, 236)
INK = N.rgb(30, 22, 52)
INK_SH = N.rgb(14, 10, 30)
GOLD = N.rgb(255, 214, 140)
RIM = N.rgb(220, 190, 255)


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def tuft(base, d, L, w, col=(FUR, FUR_SH), bend=Vector((0, 0, 0)), name="tuft"):
    d = Vector(d).normalized()
    # Follow the ridge with a full root, rising crest and wind-swept tip.
    lift = Vector((0,0,1))
    arc = (lift - d*d.z) * L
    sway = math.sin(base.y*5.1+base.x*3.4+base.z*2)
    sweep = Vector((sway*.13,0,0))*L
    pts = K.bez(base-d*w*.56, base+d*L*.33+arc*.32, base+d*L*.83+arc*.24+bend*.4+sweep, base+d*L*1.15+bend-arc*.12+sweep, n=8)
    ob = K.tube(pts, lambda t: w*(1.14+.22*math.sin(t*5.6))*(1-t**1.65)**.84+.003, sides=7,flat=.77,name=name)
    def silk(p,n,ao,fi):
        t=max(0,min(1,(p-base).dot(d)/L))
        tint=N.mix(col[0],N.rgb(235,235,255),.44*t**2)
        return K.cel(N.mix(col[1],tint,.42+.58*t),col[1],n,ao,rim=RIM)
    return K.paint(ob,silk,occlusion=False)


def body():
    out = []
    c = R(0.03, -0.85, 0.3)
    b = ball(c, (0.82, 0.7, 0.95), name="body", u=28, v=18)
    for v in b.data.vertices:
        v.co += (v.co - c).normalized() * 0.05 * noise.noise(v.co * 5)

    def f(p, n, ao, fi):
        front = max(0.0, n.y)**.62
        return K.cel(N.mix(FUR, RUFF, front ** 1.5 * 0.7), N.mix(FUR_SH, RUFF_SH, front ** 1.5 * 0.7), n, ao, rim=RIM)
    out.append(K.paint(b, f, dist=0.3, rays=6))
    rng = random.Random(2)
    # fluffy belly and back tufts
    for k in range(10):
        a = 2 * math.pi * k / 10
        p0 = c + Vector((math.cos(a) * 0.62, math.sin(a) * 0.5, -0.5))
        out.append(tuft(p0, Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, -0.6)), 0.26 + rng.uniform(0, 0.08), 0.15,
                        col=(RUFF, RUFF_SH) if math.sin(a) > 0 else (FUR, FUR_SH), name="belly"))
    # little feet with claws tucked under
    for s in (-1, 1):
        ft = c + Vector((s * 0.35, -0.1, -0.85))
        out.append(K.paint(ball(ft, (0.14, 0.18, 0.12), name="foot", u=12, v=8), cel(FUR, FUR_SH), occlusion=False))
        for k in (-1, 0, 1):
            cl = K.bez(ft + Vector((k * 0.07, 0.12, -0.05)), ft + Vector((k * 0.08, 0.18, -0.1)), ft + Vector((k * 0.08, 0.17, -0.17)), ft + Vector((k * 0.07, 0.12, -0.2)), n=4)
            out.append(K.paint(K.tube(cl, lambda t: 0.025 * (1 - t) + 0.004, sides=5, name="claw"), cel(IVORY, RUFF_SH), occlusion=False))
    return out


def head():
    out, gl = [], []
    c = R(0, 0.55, -0.12)
    hd = ball(c, (0.72, 0.62, 0.62), name="head", u=28, v=18)
    for v in hd.data.vertices:
        x,y,z=v.co-c
        v.co.y+=.106*math.exp(-((z+.137)/.167)**2-(x/.235)**2)*max(0,y/.62)
        v.co.x*=1+.085*math.exp(-((z+.15)/.135)**2)
    def furbrush(p,n,ao,fi):
        x,y,z=p-c
        mask=max(0,min(1, (.02-z-.12*math.cos(8*x))*6))*max(0,n.y)
        return K.cel(N.mix(FUR,RUFF,mask),N.mix(FUR_SH,RUFF_SH,mask),n,ao,rim=RIM)
    out.append(K.paint(hd,furbrush,dist=.25,rays=4))
    # lilac ruff collar
    rng = random.Random(4)
    for k in range(14):
        a = 2 * math.pi * k / 14
        p0 = c + Vector((math.cos(a) * 0.54, math.sin(a) * 0.43, -0.45))
        d = Vector((math.cos(a), math.sin(a) * 0.8, -0.35))
        out.append(tuft(p0, d, 0.34 + rng.uniform(0, .23), 0.14, col=(RUFF, RUFF_SH), bend=Vector((0, 0, -0.08)), name="ruff"))
    # muzzle
    nose=ball(c+R(0,-.115,-.696),(.079,.044,.05),name="nose",u=16,v=10)
    out.append(K.paint(nose,cel(BLUSH,INK),occlusion=False))
    for s in (-1,1):
        lip=K.bez(c+R(0,-.14,-.72),c+R(s*.052,-.24,-.696),c+R(s*.113,-.23,-.672),c+R(s*.159,-.175,-.645),n=9)
        out.append(K.paint(K.tube(lip,.012,sides=6,name="lip"),cel(INK,INK),occlusion=False))
    for s in (-1, 1):
        fg = K.bez(c + R(s * 0.1, -0.192, -0.668), c + R(s * 0.1, -0.3, -0.68), c + R(s * 0.1, -0.36, -0.67), c + R(s * 0.09, -0.315, -0.625), n=4)
        out.append(K.paint(K.tube(fg, lambda t: 0.035 * (1 - t) + 0.004, sides=5, name="fang"), cel(IVORY, RUFF_SH), occlusion=False))
    # ears: tall, pointed, blush inside
    for s in (-1, 1):
        base = c + R(s * 0.38, 0.266, 0.05)
        tip = c + R(s * 0.75, 1.42, 0.15)
        grid=[]
        for j in range(16):
            t=j/15
            centre=base.lerp(tip,t)+R(s*.092*math.sin(t*math.pi),0,-.07)
            width=.303*math.sin(.31+t*2.83)**.76
            grid.append([centre+R(width*i/6,0,-.148*(i/6)**2*min(1,(1-t)*6)-.045*math.cos(t*5)) for i in range(-6,7)])
        ear=K.sheet(grid,name="concha",thick=.063)
        def folded(p,n,ao,fi):
            rim=abs(n.x)>.56 or n.y<0
            return K.cel(FUR if rim else BLUSH,FUR_SH if rim else BLUSH_SH,n,ao,rim=RIM)
        out.append(K.paint(ear,folded,occlusion=False))
        for j in (0,-1):
            out.append(K.paint(K.tube([row[j] for row in grid],lambda t:.042*(1-t)+.019,sides=7,name="rim"),cel(FUR,FUR_SH),occlusion=False))
        for j in range(3):
            out.append(tuft(base+R((j-1)*.085,.101,-.075),R(s*.51,1,-.32),.25+.08*j,.088,col=(RUFF,RUFF_SH),name="eartuft"))
    # big anime eyes: gold-violet iris, dark pupil, catch-lights
    for s in (-1, 1):
        ec = c + R(s * 0.3, 0.091, -0.517)
        eye = ball(ec, (0.181, 0.132, 0.157), name="eye", u=28, v=18)
        fwd = R(s * 0.35, 0.05, -1).normalized()

        def eye_col(p, n, ao, fi, fwd=fwd, s=s):
            d = n.dot(fwd)
            sideax = Vector((0, 0, 1)).cross(fwd).normalized()
            upax = fwd.cross(sideax).normalized()
            a = n - fwd * d
            hx, hy = a.dot(sideax), a.dot(upax)
            if d > 0.42:
                t = max(0.0, min(1.0, 0.5 - hy * 1.4))
                col = N.mix(N.mix(FUR_SH, INK, 0.3), GOLD, t * t)
                if d > 0.849:
                    col = INK_SH
                return col
            if d > 0.34:
                return INK
            return N.mix(IVORY, RUFF, 0.3)
        out.append(K.paint(eye, eye_col, occlusion=False))
        for x,z,radius in ((-.034,.053,.028),(.066,-.036,.012)):
            at=ec+R(x+s*.029,z,-.117)
            out.append(K.paint(ball(at,(radius,.014,radius),name="spark",u=10,v=7),cel(IVORY,IVORY),occlusion=False))
        arc=[ec+R(.191*math.cos(j*math.pi/14),.153*math.sin(j*math.pi/14),-.06) for j in range(15)]
        out.append(K.paint(K.tube(arc,lambda t:.006+.022*math.sin(t*math.pi),sides=6,name="lash"),cel(INK,INK),occlusion=False))
        for j in range(3):
            out.append(tuft(c+R(s*.54,.07-.11*j,-.15),R(s,-.15-.21*j,.18),.34-.048*j,.12,col=(RUFF,RUFF_SH),name="cheek"))
    # a small moon crescent mark on the forehead (glow)
    arc=[c+R(.12*math.cos(a),.466+.111*math.sin(a),-.432+.086*math.sin(a)) for a in [math.radians(192+156*i/18) for i in range(19)]]
    gl.append(K.tube(arc,lambda t:.003+.019*math.sin(t*math.pi),sides=8,name="moonmark"))
    return out, gl


def wing():
    """Right wing in its bone frame: an arm to the wrist, four fingers, a scalloped membrane, amethyst tips."""
    out, gl = [], []
    o = Vector((0, 0, 0))
    wrist = R(1.55, 0.85, 0.25)
    tips = [R(4.0, 1.7, 0.4), R(3.9, 0.25, 0.5), R(3.1, -1.15, 0.5), R(1.7, -1.5, 0.4)]
    root = R(-.48, -1.04, -.12)  # the membrane's back edge meets the body here
    o=R(-.31,-.12,-.08)
    arm = K.bez(o, o + (wrist - o) * 0.4 + R(0, 0.25, 0), wrist - (wrist - o) * 0.2, wrist, n=8)
    out.append(K.paint(K.tube(arm, lambda t: 0.16 * (1 - t) + 0.09 * t, sides=8, name="armbone"), cel(FUR, FUR_SH), occlusion=False))
    fingers = []
    for k, tp in enumerate(tips):
        mid = wrist + (tp - wrist) * 0.5 + R(0, 0.25 - 0.1 * k, 0.05)
        f = K.bez(wrist, wrist + (mid - wrist) * 0.8, mid + (tp - mid) * 0.4, tp, n=10)
        fingers.append(f)
        out.append(K.paint(K.tube(f, lambda t: 0.075 * (1 - t) + 0.025, sides=6, name="finger"), cel(BONE, FUR_SH), occlusion=False))
        # amethyst shard at the tip
        d = (f[-1] - f[-3]).normalized()
        cr = K.crystal(f[-1] - d * 0.05, d, 0.42, 0.09, sides=5, name="shard", seed=k)
        gl.append(cr)
    # thumb claw at the wrist
    th = K.bez(wrist, wrist + R(0.1, 0.25, -0.1), wrist + R(0.0, 0.42, -0.2), wrist + R(-0.1, 0.48, -0.3), n=5)
    out.append(K.paint(K.tube(th, lambda t: 0.06 * (1 - t) + 0.006, sides=5, name="thumb"), cel(IVORY, RUFF_SH), occlusion=False))
    # membrane: panels between the arm/fingers and down to the body, sagging into scallops at the trailing edge
    edges = [arm] + fingers + [K.bez(wrist, wrist + (root - wrist) * 0.3, root + R(0.2, 0.2, 0), root, n=10)]
    edges = [arm] + fingers
    # resample each edge to 9 points from the wrist outwards (the arm is from the shoulder in)
    def resample(pts, n=9):
        out_ = []
        L = [0.0]
        for i in range(1, len(pts)):
            L.append(L[-1] + (pts[i] - pts[i - 1]).length)
        for j in range(n):
            t = L[-1] * j / (n - 1)
            for i in range(1, len(pts)):
                if L[i] >= t:
                    u = (t - L[i - 1]) / max(1e-6, L[i] - L[i - 1])
                    out_.append(pts[i - 1].lerp(pts[i], u))
                    break
            else:
                out_.append(pts[-1].copy())
        return out_
    chain = [resample(f) for f in fingers]
    # back panel: from the last finger to the body root
    back = resample(K.bez(wrist, wrist + (root - wrist) * 0.35, root + R(0.3, 0.1, 0), root, n=10))
    chain.extend([back,resample(list(reversed(arm)))])
    panels = []
    for a, b in zip(chain[:-1], chain[1:]):
        rows = []
        nv = len(a)
        for j in range(nv):
            t = j / (nv - 1)
            row = []
            for i in range(7):
                u = i / 6
                p = a[j].lerp(b[j], u)
                # scallop: the free edge between two tips curves in toward the wrist
                inward = (wrist - p)
                sag = math.sin(math.pi * u) * t ** 2.5 * 0.42
                p = p + inward.normalized() * sag * inward.length * 0.5 + R(0, 0, 0.12 * math.sin(math.pi * u) * t)
                row.append(p)
            rows.append(row)
        panels.append(K.sheet(rows, name="membrane", thick=0.03))

    def memb(p, n, ao, fi):
        dist = (p - wrist).length / 2.6
        base = N.mix(MEMB, MEMB_LT, max(0.0, min(1.0, dist - 0.35)) * 0.8)
        vein = math.cos(13*dist + 2*math.sin(p.z*3))
        base=N.mix(base,N.rgb(236,178,250), .4*max(0,vein)**4)
        return K.cel(base, MEMB_SH, n, max(ao, 0.8), edge=0.2, rim=RIM)
    for pn in panels:
        out.append(K.paint(pn, memb, occlusion=False))
    # a fluffy shoulder tuft
    for k in range(4):
        out.append(tuft(R(0.15, 0.1, 0.05 * k), R(0.4, 0.6, 0.3 + 0.2 * k), 0.35, 0.1, col=(RUFF, RUFF_SH), name="shoulder"))
    return out, gl


J = {"Root": (0, 0, 0), "BoneHead": (0.03, -0.48, 0.17), "BoneWingL": (-0.69, -0.18, 0.38), "BoneWingR": (0.74, -0.18, 0.37)}
pieces, glows = {}, {}
pieces["Body"] = body()
pieces["Head"], glows["Head"] = head()
pieces["WingR"], glows["WingR"] = wing()
wl, gwl = wing()
pieces["WingL"], glows["WingL"] = mirror(wl), mirror(gwl)
BONE = {"Body": "Root", "Head": "BoneHead", "WingR": "BoneWingR", "WingL": "BoneWingL"}
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000
        for ci in range(0, len(tris), CH):
            nm = "Bat" + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if glows.get(k):
            gn = "Bat" + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, gn + ".luau"), gn, S._tris_of(glows[k]))
            print("glow", gn, t, "tris")

if do_render or refdir:
    allp, allg = [], []
    lift = Matrix.Translation((0, 0, 3.0))
    if refdir:
        for ob in C.load_ref(os.path.join(refdir, "cast_Shardbat")):
            ob.matrix_world = lift @ Matrix.Translation((-10, 0, 0)) @ ob.matrix_world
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
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    allp.append(g)
    c = Vector((0, 0, 3.0))
    views = [("front", c + Vector((4, 16, 3)), c), ("top", c + Vector((3, 6, 14)), c),
             ("back", c + Vector((-6, -14, 5)), c), ("face", c + Vector((0.8, 5.0, 0.6)), c + Vector((0, 0, 0.1)))]
    if refdir:
        views.append(("refront", c + Vector((-10, 0, 0)) + Vector((4, 16, 3)), c + Vector((-10, 0, 0))))
    S.render_set(allp, {"amethyst": (allg, (0.85, 0.65, 1.0))}, outdir, "bat", views, size=(720, 720),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3),
                         ((0, 6, 2), (1.0, 0.85, 0.85), 400, 2)], world=0.55, lens=50)
