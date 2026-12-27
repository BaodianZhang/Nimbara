"""Moonveil's friendly residents, remade smooth: the Blush Fox and the Gardenback.

Both rigs are one Root part (they only turn to watch players), so each is one Body piece in the Root frame.

  * Blush Fox: a sitting chibi snow fox: a big round head with huge anime eyes and blush cheeks, tall ears with pink
    insides and tufts, a fluffy chest ruff, little paws and a big brush tail curling round with a sakura tip.
  * Gardenback: a sleepy turtle carrying a garden: a domed shell of soft mossy plates, grass and flowers round the
    rim, a little blossom tree on top, a round teal head with big eyes and chubby legs.

    blender -b -P tools/blender/mob_friends.py -- <outdir> [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K
from nimcast import R, ball, mirror, petal

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

SNOW = N.rgb(250, 248, 255)
SNOW_SH = N.rgb(176, 168, 214)
PINK = N.rgb(255, 172, 204)
PINK_SH = N.rgb(214, 110, 156)
ROSE = N.rgb(245, 137, 172)
INK = N.rgb(30, 22, 50)
INK_SH = N.rgb(12, 8, 28)
WINE = N.rgb(159, 80, 122)
TEAL = N.rgb(115, 208, 187)
TEAL_SH = N.rgb(48, 126, 132)
MOSS = N.rgb(133, 181, 125)
MOSS_SH = N.rgb(58, 110, 96)
LEAF = N.rgb(160, 213, 105)
SHELL = N.rgb(70, 147, 121)
SHELL_SH = N.rgb(34, 82, 86)
CREAM = N.rgb(255, 224, 172)
CREAM_SH = N.rgb(206, 160, 140)
BARK = N.rgb(96, 64, 80)
BARK_SH = N.rgb(52, 32, 52)
BLOSSOM = N.rgb(255, 190, 214)
BLOSSOM_SH = N.rgb(212, 120, 164)
GOLD = N.rgb(255, 202, 84)
RIM = N.rgb(214, 210, 255)


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def tuft(base, d, L, w, col, bend=Vector((0, 0, 0)), name="tuft"):
    d = Vector(d).normalized()
    pts = K.bez(base, base + d * L * 0.4, base + d * L * 0.75 + bend * 0.5, base + d * L + bend, n=6)
    ob = K.tube(pts, lambda t: w * math.sin(math.pi * min(1.0, 0.3 + t * 0.75)) ** 0.6 + 0.004, sides=6, flat=0.6, name=name)
    return K.paint(ob, cel(col[0], col[1]), occlusion=False)


def anime_eye(c, r, fwd, s, iris_top, iris_bot):
    eye = ball(c, r, name="eye", u=30, v=20)
    fwd = fwd.normalized()

    def f(p, n, ao, fi):
        d = n.dot(fwd)
        sideax = Vector((0, 0, 1)).cross(fwd).normalized()
        upax = fwd.cross(sideax).normalized()
        a = n - fwd * d
        hx, hy = a.dot(sideax), a.dot(upax)
        if d > 0.38:
            t = max(0.0, min(1.0, 0.5 - hy * 1.4))
            col = N.mix(iris_top, iris_bot, t * t)
            if d > 0.84:
                col = INK_SH
            if (hx + 0.13 * s) ** 2 + (hy - 0.18) ** 2 < 0.018:
                return (1, 1, 1)
            if (hx - 0.12 * s) ** 2 + (hy + 0.17) ** 2 < 0.006:
                return N.mix(col, (1, 1, 1), 0.85)
            return col
        return INK if d > 0.3 else SNOW
    return K.paint(eye, f, occlusion=False)


def fox():
    out = []
    # sitting body: a pear of snow fur
    body = K.skin([R(0, -1.1, 0.25), R(0, -0.55, 0.1), R(0, 0.05, -0.1)], [(0, 1), (1, 2)], [(0.72, 0.68), (0.62, 0.6), (0.42, 0.42)],
                  subdiv=2, name="foxbody", smooth=2)
    out.append(K.paint(body, cel(SNOW, SNOW_SH), dist=0.3, rays=6))
    # chest ruff
    rng = random.Random(2)
    for k in range(9):
        a = math.radians(-70 + k * 17.5)
        b = R(math.sin(a) * 0.4, -0.05 - 0.05 * abs(math.sin(a)), -0.25 - math.cos(a) * 0.25)
        out.append(tuft(b, R(math.sin(a) * 0.4, -0.9, -0.5), 0.42 + rng.uniform(0, 0.08), 0.13, (SNOW, SNOW_SH), name="ruff"))
    # head
    hc = R(0, 0.68, -0.32)
    scruff=K.bez(R(0,-.59,.05),R(0,-.22,-.16),R(0,.14,-.28),hc,n=11)
    out.append(K.paint(K.tube(scruff,lambda t:.42+.064*math.sin(t*math.pi),sides=15,name="scruff"),cel(SNOW,SNOW_SH),occlusion=False))
    head = ball(hc, (0.78, 0.66, 0.7), name="foxhead", u=30, v=20)
    out.append(K.paint(head, cel(SNOW, SNOW_SH), dist=0.3, rays=6))
    # muzzle, nose, smile
    out.append(K.paint(ball(hc + R(0, -0.22, -0.55), (0.28, 0.2, 0.22), name="muzzle", u=16, v=10), cel(SNOW, SNOW_SH), occlusion=False))
    out.append(K.paint(ball(hc + R(0, -0.12, -0.76), (0.08, 0.06, 0.06), name="nose", u=10, v=8), cel(INK, INK_SH), occlusion=False))
    for s in (-1, 1):
        sm = K.bez(hc + R(0, -0.24, -0.74), hc + R(s * 0.04, -0.29, -0.75), hc + R(s * 0.09, -0.29, -0.74), hc + R(s * 0.12, -0.25, -0.72), n=5)
        out.append(K.paint(K.tube(sm, 0.012, sides=4, name="smile"), cel(INK, INK_SH), occlusion=False))
        # cheeks
        out.append(K.paint(ball(hc + R(s * 0.46, -0.18, -0.52), (0.13, 0.07, 0.04), name="blush", u=12, v=8), cel(PINK, PINK_SH), occlusion=False))
        # eyes
        out.append(anime_eye(hc + R(s * 0.3, 0.06, -0.6), (0.16, 0.12, 0.2), R(s * 0.3, 0.05, -1), s, WINE, PINK))
        # ears with pink insides and tufts
        base = hc + R(s * 0.4, 0.45, -0.05)
        tip = hc + R(s * 0.72, 1.35, 0.05)
        ear = K.tube(K.bez(base, base + (tip - base) * 0.35, base + (tip - base) * 0.7, tip, n=8),
                     lambda t: 0.3 * (1 - t) ** 0.85 + 0.01, sides=8, flat=0.42, name="ear")
        out.append(K.paint(ear, cel(SNOW, SNOW_SH), occlusion=False))
        d = (tip - base).normalized()
        out.append(petal(base + R(0, 0.04, -0.1), d, R(s * 0.2, 0, -1), (tip - base).length * 0.82, 0.18, cup=0.4, nu=5, nv=7,
                         thick=0.02, col=(PINK, PINK_SH), edge=(SNOW, SNOW_SH), rim=RIM, name="earin", point=0.5))
        for k in range(3):
            out.append(tuft(base + d * (0.2 + 0.15 * k) + R(s * 0.12, 0, 0), R(s, 0.4, 0.2), 0.22, 0.05, (SNOW, SNOW_SH), name="eartuft"))
        # cheek fluff
        for k in range(3):
            out.append(tuft(hc + R(s * 0.595, -0.1 - 0.12 * k, -0.15), R(s, -0.3 - 0.2 * k, 0.3), 0.28, 0.08, (SNOW, SNOW_SH), name="cheekfluff"))
        # front paws, pink toes
        pw = R(s * 0.28, -1.18, -0.42)
        out.append(K.paint(ball(pw, (0.16, 0.22, 0.12), name="paw", u=14, v=10), cel(SNOW, SNOW_SH), occlusion=False))
        out.append(K.paint(ball(pw + R(0, -0.05, -0.18), (0.11, 0.06, 0.06), name="toes", u=10, v=6), cel(PINK, PINK_SH), occlusion=False))
        leg = K.skin([R(s * 0.25, -0.35, -0.3), pw + R(0, -.05, .045)], [(0, 1)], [(0.14, 0.14), (0.13, 0.13)], subdiv=2, name="foreleg")
        out.append(K.paint(leg, cel(SNOW, SNOW_SH), occlusion=False))
    # a small sakura flower behind one ear
    fc = hc + R(-0.45, 0.6, 0.1)
    for k in range(5):
        a = 2 * math.pi * k / 5
        out.append(petal(fc, Vector((math.cos(a), math.sin(a), 0.3)), Vector((0, -0.4, 1)), 0.18, 0.12, cup=0.35, nu=4, nv=5, thick=0.02,
                         col=(ROSE, PINK_SH), edge=(PINK, PINK_SH), rim=RIM, name="flower"))
    out.append(K.paint(ball(fc + Vector((0, 0, 0.03)), (0.04,) * 3, name="stamen", u=8, v=6), cel(GOLD, CREAM_SH), occlusion=False))
    # the tail: a big brush curling round the right side, sakura tip
    spine = K.bez(R(0.3, -1.05, 0.6), R(1.3, -1.0, 0.8), R(1.8, -0.3, 0.3), R(1.55, 0.55, -0.35), n=14)
    L = len(spine) - 1

    def bulge(t):
        return math.sin(math.pi * min(1.0, 0.15 + t * 0.92)) ** 0.6

    def tcol(p, n, ao, fi):
        best, bt = 1e9, 0.0
        for i, q in enumerate(spine):
            dd = (p - q).length_squared
            if dd < best:
                best, bt = dd, i / L
        if bt > 0.82:
            return K.cel(N.mix(PINK, SNOW, max(0.0, (bt - 0.93) / 0.07)), PINK_SH, n, ao, rim=RIM)
        return K.cel(SNOW, SNOW_SH, n, ao, rim=RIM)
    def tsoft(p, n, ao, fi):
        # shade every lock with the tail's own round normal, so the brush reads as one soft mass of fur
        best, bq = 1e9, spine[0]
        for q in spine:
            dd = (p - q).length_squared
            if dd < best:
                best, bq = dd, q
        nn = (p - bq)
        nn = nn.normalized() if nn.length > 1e-6 else n
        return tcol(p, (nn * 0.8 + n * 0.2).normalized(), max(ao, 0.85), fi)
    out.append(K.paint(K.tube(spine, lambda t: 0.5 * bulge(t) + 0.05, sides=16, flat=0.88, name="tail"), tsoft, occlusion=False))
    # a brush of soft pointed locks leaning out and back (the old clumps sank into the core and read as dents)
    rt = random.Random(9)
    for s_ in range(2, L, 2):
        t = s_ / L
        a, b = spine[s_], spine[min(L, s_ + 1)]
        d = (b - a).normalized()
        side = d.cross(Vector((0, 0, 1))).normalized()
        upv = side.cross(d).normalized()
        R0 = 0.5 * bulge(t) + 0.05
        for q in range(5):
            ang = 2 * math.pi * q / 5 + s_ * 0.9 + rt.uniform(-0.3, 0.3)
            radial = (side * math.cos(ang) + upv * math.sin(ang)).normalized()
            p0 = a + radial * R0 * 0.45
            L_ = (0.3 + 0.5 * bulge(t)) * rt.uniform(0.9, 1.1)
            dir_ = (d + radial * rt.uniform(0.18, 0.32)).normalized()
            pts = K.bez(p0, p0 + dir_ * L_ * 0.35, p0 + dir_ * L_ * 0.7 + d * 0.05, p0 + dir_ * L_ + d * 0.1 - radial * 0.04, n=5)
            out.append(K.paint(K.tube(pts, lambda tt, w=0.26 * bulge(t) + 0.07: w * math.sin(math.pi * min(1.0, 0.3 + tt * 0.72)) ** 0.55 + 0.004,
                                      sides=6, flat=0.55, name="tailfur"), tsoft, occlusion=False))
    return out


def gardenback():
    out = []
    # shell: a dome of soft plates, deep teal-green with lighter moss tops
    sc = R(0, -0.35, 0.35)
    belly=ball(sc+R(0,-.278,0), (1.061,1.34,.437), name="plastron",u=32,v=16)
    out.append(K.paint(belly,cel(CREAM,CREAM_SH),occlusion=False))
    dome = ball(sc, (1.2, 1.5, 0.95), name="dome", u=48, v=28)
    for v in dome.data.vertices:
        if v.co.z < sc.z - 0.15:
            v.co.z = sc.z - 0.15 + (v.co.z - sc.z + 0.15) * 0.3
    # plates painted onto the dome: Voronoi cells round seven plate centres, a cream seam where two cells meet,
    # each plate a lighter moss in the middle
    cells = [sc + Vector((0, 0, 0.95))] + [sc + Vector((math.cos(a) * 0.85, math.sin(a) * 1.05, 0.55)) for a in [k * math.pi / 3 + 0.5 for k in range(6)]] \
        + [sc + Vector((math.cos(a) * 1.15, math.sin(a) * 1.42, 0.0)) for a in [k * math.pi / 4 for k in range(8)]]

    def shell_col(p, n, ao, fi):
        ds = sorted((p - c).length for c in cells)
        if ds[1] - ds[0] < 0.07:
            return K.cel(N.mix(CREAM, SHELL, 0.35), SHELL_SH, n, ao, rim=RIM)
        k = max(0.0, 1 - ds[0] / 0.55)
        return K.cel(N.mix(SHELL, N.mix(MOSS, LEAF, 0.4), k * 0.85), SHELL_SH, n, ao, rim=RIM)
    out.append(K.paint(dome, shell_col, dist=0.4, rays=6))
    # rim band, cream
    rim = [sc + Vector((math.cos(a) * 1.18, math.sin(a) * 1.48, -0.12)) for a in [i * 2 * math.pi / 40 for i in range(41)]]
    out.append(K.paint(K.tube(rim, 0.12, sides=8, name="rim"), cel(CREAM, CREAM_SH), occlusion=False))
    # grass blades and flowers round the top
    rng = random.Random(6)
    for k in range(26):
        a = rng.uniform(0, 2 * math.pi)
        rr = rng.uniform(0.35, 0.9)
        p0 = sc + Vector((math.cos(a) * rr * 1.1, math.sin(a) * rr * 1.35, 0))
        p0.z = sc.z + 0.95 * math.sqrt(max(0.0, 1 - rr * rr * 0.9)) - 0.05
        d = Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 1))
        out.append(petal(p0, d, Vector((-math.sin(a), math.cos(a), 0)), 0.3 + rng.uniform(0, 0.12), 0.05, cup=0.1, curl=0.05, nu=2, nv=4,
                         thick=0.012, col=(LEAF, MOSS_SH), edge=(LEAF, MOSS_SH), rim=RIM, name="grass", point=0.9))
        if k % 3 == 0:
            fc = p0 + d.normalized() * 0.15
            col = [(ROSE, PINK_SH), (GOLD, CREAM_SH), (SNOW, SNOW_SH)][k % 9 // 3]
            for q in range(5):
                b = 2 * math.pi * q / 5
                out.append(petal(fc, Vector((math.cos(b), math.sin(b), 0.3)), Vector((0, 0, 1)), 0.1, 0.07, cup=0.3, nu=3, nv=3, thick=0.012,
                                 col=col, edge=col, rim=RIM, name="flower"))
    # the blossom tree: a short crooked trunk with a cloud crown of pink puffs
    tr = K.bez(sc + Vector((0.05, 0.1, 0.9)), sc + Vector((0.12, 0.05, 1.4)), sc + Vector((-0.05, 0.0, 1.8)), sc + Vector((0.0, 0.05, 2.15)), n=8)
    out.append(K.paint(K.tube(tr, lambda t: 0.16 * (1 - t) + 0.07 * t, sides=8, name="trunk"), cel(BARK, BARK_SH), occlusion=False))
    for (dx, dy, dz) in ((-0.4, 0.1, -0.1), (0.4, -0.05, -0.05), (0.0, 0.35, 0.0), (0.0, -0.35, 0.05)):
        br = K.bez(tr[5], tr[5] + Vector((dx * 0.4, dy * 0.4, 0.15)), tr[5] + Vector((dx * 0.8, dy * 0.8, 0.3)), tr[5] + Vector((dx, dy, 0.35 + dz)), n=5)
        out.append(K.paint(K.tube(br, lambda t: 0.06 * (1 - t) + 0.025, sides=6, name="bough"), cel(BARK, BARK_SH), occlusion=False))
    for (dx, dy, dz, r) in ((0, 0, 0.25, 0.48), (-0.5, 0.1, 0.05, 0.38), (0.5, -0.05, 0.08, 0.38), (0.05, 0.45, 0.02, 0.34),
                            (0.0, -0.45, 0.06, 0.34), (-0.3, -0.3, 0.3, 0.3), (0.3, 0.3, 0.3, 0.3)):
        c = tr[-1] + Vector((dx, dy, dz))
        pf = ball(c, (r, r, r * .72), name="puff", u=22, v=14)
        for v in pf.data.vertices:
            q=v.co-c
            v.co+=q*(.12*math.sin(6*math.atan2(q.y,q.x)+v.co.z*6.4)+.09*math.sin(17*v.co.y+11*v.co.x)*math.cos(13*v.co.z))
        for v in pf.data.vertices:
            v.co += (v.co - c).normalized() * 0.1 * r * noise.noise(v.co * 3.0)
        out.append(K.paint(pf, lambda p, n, ao, fi: K.cel(N.mix(BLOSSOM, (1, 0.97, 0.98), max(0.0, n.z) ** 2 * 0.6), BLOSSOM_SH, n, ao, rim=RIM), dist=0.3, rays=6))
    # head: round teal, big eyes, blush, a little smile
    hc = R(0, -0.55, -1.45)
    out.append(K.paint(ball(hc, (0.55, 0.5, 0.48), name="head", u=26, v=18), cel(TEAL, TEAL_SH), dist=0.3, rays=6))
    neck = K.skin([R(0, -.62, -.53), hc + R(0, -0.05, 0.2)], [(0, 1)], [(0.32, 0.3), (0.3, 0.3)], subdiv=2, name="neck")
    out.append(K.paint(neck, cel(TEAL, TEAL_SH), occlusion=False))
    out.append(K.paint(ball(hc + R(0, -0.2, -0.08), (0.42, 0.24, 0.4), name="chin", u=18, v=10), cel(CREAM, CREAM_SH), occlusion=False))
    for s in (-1, 1):
        out.append(anime_eye(hc + R(s * 0.22, 0.08, -0.38), (0.12, 0.1, 0.15), R(s * 0.3, 0.05, -1), s, INK, TEAL))
        out.append(K.paint(ball(hc + R(s * 0.36, -0.1, -0.33), (0.1, 0.05, 0.03), name="blush", u=10, v=8), cel(PINK, PINK_SH), occlusion=False))
        sm = K.bez(hc + R(0, -0.15, -0.48), hc + R(s * 0.05, -0.2, -0.48), hc + R(s * 0.1, -0.2, -0.46), hc + R(s * 0.13, -0.16, -0.44), n=5)
        out.append(K.paint(K.tube(sm, 0.012, sides=4, name="smile"), cel(INK, INK_SH), occlusion=False))
    # three spots on the head
    for k, x in enumerate((-0.15, 0.0, 0.15)):
        out.append(K.paint(ball(hc + R(x, 0.42, -0.12), (0.05, 0.04, 0.05), name="spot", u=8, v=6), cel(N.mix(TEAL, SNOW, 0.5), TEAL_SH), occlusion=False))
    # chubby legs with cream toes
    for (x, z) in ((-0.72, -0.55), (0.72, -0.55), (-0.72, 1.15), (0.72, 1.15)):
        c = R(x, -1.15, z)
        path=K.bez(R(x*.55,-.48,z*.76),R(x*.86,-.63,z),R(x,-.8,z+.05),c,n=10)
        out.append(K.paint(K.tube(path,lambda t:.24+.072*math.sin(t*math.pi),sides=12,name="shoulder"),cel(TEAL,TEAL_SH),occlusion=False))
        out.append(K.paint(ball(c, (0.32, 0.32, 0.36), name="leg", u=16, v=12), cel(TEAL, TEAL_SH), occlusion=False))
        for t in (-0.12, 0.0, 0.12):
            out.append(K.paint(ball(c + R(t, -0.22, -0.26), (0.06, 0.06, 0.05), name="toe", u=8, v=6), cel(CREAM, CREAM_SH), occlusion=False))
    # a stubby tail
    out.append(K.paint(K.tube(K.bez(R(0, -.74, 1.37), R(0, -0.9, 1.85), R(0.05, -1.0, 2.0), R(0.1, -1.1, 2.1), n=5),
                              lambda t: 0.18 * (1 - t) + 0.02, sides=8, name="tail"), cel(TEAL, TEAL_SH), occlusion=False))
    return out


pieces = {"Fox": fox(), "Garden": gardenback()}
GROUNDS = {"Fox": -1.28, "Garden": -1.45}
print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})

if meshdir:
    for k, obs in pieces.items():
        tris = S._tris_of(obs)
        CH = 8000
        for ci in range(0, len(tris), CH):
            nm = k + "Body" + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")

if do_render:
    allp = []
    for i, (k, obs) in enumerate(pieces.items()):
        M = Matrix.Translation((-2.2 + 4.4 * i, 0, -GROUNDS[k]))
        for ob in obs:
            ob.matrix_world = M @ ob.matrix_world
            allp.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    allp.append(g)
    c = Vector((0, 0, 1.4))
    views = [("front", c + Vector((3, 12, 3)), c), ("side", c + Vector((11, 5, 2.5)), c), ("back", c + Vector((-4, -11, 4)), c)]
    S.render_set(allp, {}, outdir, "friends", views, size=(900, 600),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3),
                         ((0, 6, 2), (1.0, 0.85, 0.85), 400, 2)], world=0.55, lens=50)
