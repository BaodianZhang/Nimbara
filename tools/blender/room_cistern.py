"""The Tidewheel Cistern: the Moonwell Sanctum's third room, a moonlit stepwell (DUNGEON.md "Redesign v2").

References: Chand Baori (Abhaneri) for the inverted pyramid of landings and the double flights that make its
triangle pattern, its pillared fourth side and Mughal cusped arches; Rani ki Vav's carved niches; Japanese
suisha water wheels; Genshin's Enkanomiya and Fontaine for glowing water at night. The palette is new for the
sanctum: rose sandstone in cel bands and gold over deep teal water, where the Bridge is white stone on indigo.

You walk in at the top and see the whole stepwell below. Three tiers of landings, joined by little pyramid
flights, step down to a lower terrace round a deep glowing basin. Three tide wheels stand half sunk at its
edges (Wheel1..3, cranked at Crank1..3), each one different: vermilion lotus cups, jade koi fins, indigo
crescents. Turning a wheel raises its band of lotus pads in another pattern (the server's Tidewheel puzzle).
The only way north is the moon gate in a carved jali screen, between two waterfalls. Behind it a grand stair
climbs to the exit under a three-tier arcade. A stepped dome with an oculus drops a moonbeam on the water.
Footprint 80 x 80 (x -40..40, along 0..80). Top terrace at 0, lower terrace -6, water surface -7.2, basin
floor -14.

    blender -b -P tools/blender/room_cistern.py -- <outdir> [render] [export <meshdir>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector
import nimlib as N
import anime as S

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

A = S.A
HALF, LEN = 40.0, 80.0
WIN = 39.4  # the walls' inner face
BOTTOM = -14.0  # the basin floor (collision)
WATER = -7.2
LOW = -6.0  # the lower terrace round the basin
H_WALL = 20.0
TOP = 31.0
BASIN = (-23.0, 23.0, 16.0, 60.0)  # x0, x1, along0, along1
LANES = (-15.0, -5.0, 5.0, 15.0)
GATE_LANE = 2
DOOR_W = 15.0
# the tide-wheel puzzle (SanctumRun reads the same tables): for each band, wheel position -> (lane in, lane out)
BANDS = (
    ((0, 1), (1, 2), (2, 3), (3, 2)),
    ((2, 2), (3, 1), (0, 0), (2, 3)),
    ((0, 0), (1, 0), (3, 3), (1, 2)),
)
SOLUTION = (2, 1, 3)
PADS = 5  # pads per band
WHEELS = ((-20.6, 23.3, -1), (20.6, 38.0, 1), (-20.6, 52.7, -1))  # x, along, side of the basin it stands on

ROSE = N.rgb(232, 158, 140)
ROSE_L = N.rgb(246, 212, 190)
ROSE_S = N.rgb(150, 90, 118)
SAND = N.rgb(232, 196, 162)
IVORY = N.rgb(242, 230, 216)
PLUM = N.rgb(70, 44, 78)
NIGHT = N.rgb(30, 30, 64)
TEAL_W = N.rgb(28, 128, 140)
TEAL_D = N.rgb(12, 46, 76)
TEAL_S = N.rgb(120, 236, 214)
KOI_O = N.rgb(232, 120, 64)
LACQ = N.rgb(188, 48, 50)
JADE = N.rgb(54, 140, 120)
INK = N.rgb(36, 34, 70)
BRONZE = N.rgb(180, 124, 72)
SILVER = N.rgb(214, 222, 238)
LOTUS_G = N.rgb(64, 124, 110)
LOTUS_P = N.rgb(246, 208, 226)

stone, teal, gold, boxes = [], [], [], []
anchors = {}
rr = random.Random(23)


def sand(scale=6):
    return S.cel(ROSE, ROSE_S, ROSE_L, scale=scale)


def pale(scale=4):
    return S.cel(SAND, N.mix(SAND, ROSE_S, 0.5), IVORY, scale=scale)


def ivory(scale=3):
    return S.cel(IVORY, N.mix(IVORY, ROSE_S, 0.4), (1, 1, 1), scale=scale)


def box(c, size, yaw=0.0):
    boxes.append((c, Vector(size), yaw))


def solid(x0, x1, a0, a1, z0, z1, painter=None, bev=0.06, name="block", collide=True):
    """An axis-aligned block in room coordinates, its art and (by default) its collision."""
    ob = S.boxo((x0, -a1, z0), (x1, -a0, z1), painter or sand(), bev=bev, name=name)
    stone.append(ob)
    if collide:
        box(A((x0 + x1) / 2, (a0 + a1) / 2, (z0 + z1) / 2), (x1 - x0, a1 - a0, z1 - z0))
    return ob


def glow_quad(lst, a, b, c, d):
    bm = bmesh.new()
    S.quad(bm, a, b, c, d)
    lst.append(S.glow_obj(bm))


def cusped(span, spring, rise, lobes=5, depth=0.22, segs=40):
    """A Mughal cusped arch: a pointed arch whose intrados is scalloped into `lobes` little round foils."""
    base = S.pointed_arch(span, spring, rise, segs=segs // 2)
    out = []
    n = len(base)
    cx = 0.0
    for i, (x, z) in enumerate(base):
        t = i / (n - 1)
        lobe = abs(math.sin(math.pi * lobes * t)) * depth * span / 4
        # pull the point toward the arch's centre (on the springing line, raised a little)
        d = Vector((cx - x, 0, (spring + rise * 0.35) - z))
        if d.length > 1e-4:
            d.normalize()
        out.append((x + d.x * lobe, z + d.z * lobe))
    return out


def arch_panel(lst_stone, centre, normal, span, spring, rise, depth, painter, lobes=5, frame=None, keystone=True):
    """A recessed cusped-arch panel on a wall: a dark filled arch (the recess) with a moulded frame and a gold
    keystone. centre: the panel's bottom middle on the wall face; normal: into the room (horizontal)."""
    t = Vector((-normal.y, normal.x, 0))
    # fewer points on small arches: a frieze arch the size of a hand needs no forty-point curve
    segs = max(12, min(40, int(span * 5) // 2 * 2))
    curve = cusped(span, 0.0, rise, lobes, segs=segs) if lobes else S.pointed_arch(span, 0.0, rise, max(6, segs // 3))
    pts = [(-span / 2, -spring)] + [(x, z) for (x, z) in curve] + [(span / 2, -spring)]
    bm = bmesh.new()
    back = centre - normal * depth + Vector((0, 0, spring))
    vs = [bm.verts.new(back + t * x + Vector((0, 0, z))) for (x, z) in pts]
    c0 = bm.verts.new(back + Vector((0, 0, rise * 0.3)))
    for i in range(len(vs) - 1):
        bm.faces.new((c0, vs[i], vs[i + 1]) if normal.cross(t).z > 0 else (c0, vs[i + 1], vs[i]))
    bm.faces.new((c0, vs[-1], vs[0]) if normal.cross(t).z > 0 else (c0, vs[0], vs[-1]))
    lst_stone.append(S.obj(bm, "recess", painter))
    # the jambs and the soffit: the recess's sides, so it reads as cut into the wall
    bms = bmesh.new()
    front = centre + Vector((0, 0, spring))
    for i in range(len(pts) - 1):
        (x0, z0), (x1, z1) = pts[i], pts[i + 1]
        S.quad(bms, front + t * x0 + Vector((0, 0, z0)), front + t * x1 + Vector((0, 0, z1)),
               back + t * x1 + Vector((0, 0, z1)), back + t * x0 + Vector((0, 0, z0)))
    lst_stone.append(S.obj(bms, "soffit", pale()))
    ring = [front + normal * 0.08 + t * x + Vector((0, 0, z)) for (x, z) in curve]
    lst_stone.append(S.sweep(ring, [(-0.18, -0.12), (0.18, -0.12), (0.18, 0.12), (-0.18, 0.12)], frame or ivory(), name="archframe", up=normal))
    if keystone:
        k = ring[len(ring) // 2]
        lst_stone.append(S.boxo((k.x - 0.16, k.y - 0.16, k.z - 0.25), (k.x + 0.16, k.y + 0.16, k.z + 0.35), S.flat(S.GOLD), bev=0.03, name="key"))
    return curve


# ---------------------------------------------------------------------------------------------------------------
# the basin: deep teal water with caustic bands, koi shadows drifting in it, a glowing rim
bx0, bx1, ba0, ba1 = BASIN
box(A(0, (ba0 + ba1) / 2, BOTTOM - 0.5), (bx1 - bx0 + 2, ba1 - ba0 + 2, 1.0))
KOI = [(rr.uniform(-18, 18), rr.uniform(20, 56), rr.uniform(0, 2 * math.pi), rr.uniform(1.6, 2.6)) for _ in range(9)]


def water_col(p, n, fi, mi):
    x, along = p.x, -p.y
    # deeper toward the middle, a moon pool under the oculus, slow caustic bands
    edge = min(x - bx0, bx1 - x, along - ba0, ba1 - along)
    c = N.mix(TEAL_W, TEAL_D, min(1.0, max(0.0, (edge - 1.5) / 14)) ** 0.7)
    caus = max(0, math.sin(x * 0.7 + math.sin(along * 0.45) * 1.6) * math.sin(along * 0.6 + math.cos(x * 0.35) * 1.3)) ** 3
    c = N.mix(c, TEAL_S, caus * 0.35)
    moon = max(0.0, 1 - math.hypot(x, along - 38) / 9) ** 1.5
    c = N.mix(c, N.rgb(190, 236, 250), moon * 0.55)
    for (kx, ka, ky, kl) in KOI:
        # a koi seen through the water: an elongated teardrop, orange and white patches
        dx, da = x - kx, along - ka
        u = dx * math.cos(ky) + da * math.sin(ky)
        v = -dx * math.sin(ky) + da * math.cos(ky)
        w = kl * 0.28 * max(0.0, 1 - (u / kl) ** 2) ** 0.5 * (1 - 0.35 * max(0, u / kl))
        if abs(u) < kl and abs(v) < w:
            patch = math.sin(u * 3.1 + kx) > 0.1
            c = N.mix(c, KOI_O if patch else N.rgb(236, 230, 226), 0.55)
    return c


NX, NY = 30, 30
bm = bmesh.new()
grid = [[bm.verts.new(A(bx0 + (bx1 - bx0) * i / NX, ba0 + (ba1 - ba0) * j / NY, WATER)) for i in range(NX + 1)] for j in range(NY + 1)]
for j in range(NY):
    for i in range(NX):
        bm.faces.new((grid[j][i + 1], grid[j][i], grid[j + 1][i], grid[j + 1][i + 1]))
stone.append(S.obj(bm, "water", water_col))
# the basin walls below the terraces, seen just above the water: wet dark stone with a teal tide line
for (x0, x1, a0, a1) in ((bx0 - 0.3, bx0, ba0, ba1), (bx1, bx1 + 0.3, ba0, ba1), (bx0, bx1, ba0 - 0.3, ba0)):
    stone.append(S.boxo((x0, -a1, BOTTOM), (x1, -a0, WATER + 0.02), S.flat(TEAL_D), bev=0.0, name="basinwall"))
# the rim: a glowing tide line just above the water round the three terraced sides
for (p0, p1) in ((A(bx0 + 0.02, ba0, WATER + 0.5), A(bx0 + 0.02, ba1, WATER + 0.5)), (A(bx1 - 0.02, ba1, WATER + 0.5), A(bx1 - 0.02, ba0, WATER + 0.5)), (A(bx1, ba0 + 0.02, WATER + 0.5), A(bx0, ba0 + 0.02, WATER + 0.5))):
    d = Vector((0, 0, 0.05))
    glow_quad(teal, p0 - d, p1 - d, p1 + d, p0 + d)

# decorative lotus: small pads and flowers clustered by the walls, never in the lanes the puzzle pads use
def lotus_flower(fc, scale=1.0, petal=LOTUS_P):
    for ring, (n, ln, lift) in enumerate(((7, 0.5, 0.5), (6, 0.38, 0.95))):
        for i in range(n):
            a = 2 * math.pi * (i + 0.5 * ring) / n
            d = Vector((math.cos(a), math.sin(a), 0))
            t = Vector((-d.y, d.x, 0))
            ln2 = ln * scale
            base = fc + d * 0.06 * scale
            tip = fc + d * ln2 + Vector((0, 0, ln2 * lift))
            mid = base + d * ln2 * 0.5 + Vector((0, 0, ln2 * lift * 0.4))
            bmp = bmesh.new()
            vs = [bmp.verts.new(base - t * 0.1 * scale), bmp.verts.new(mid + t * 0.18 * scale), bmp.verts.new(tip), bmp.verts.new(mid - t * 0.18 * scale), bmp.verts.new(base + t * 0.1 * scale)]
            bmp.faces.new((vs[0], vs[1], vs[2]))
            bmp.faces.new((vs[0], vs[2], vs[3]))
            ws = [bmp.verts.new(v.co - Vector((0, 0, 0.03))) for v in vs[:4]]
            bmp.faces.new((ws[2], ws[1], ws[0]))
            bmp.faces.new((ws[3], ws[2], ws[0]))
            stone.append(S.obj(bmp, "petal", S.flat(N.mix(petal, ROSE_S, 0.2 * ring))))
    teal.append(S.lathe([(0.01, 0.0), (0.13 * scale, 0.05), (0.1 * scale, 0.18 * scale), (0.01, 0.22 * scale)], 8, S.flat((1, 1, 1)), at=fc, name="lotusheart", closed=False))


deco_pads = []
for k in range(40):
    x = rr.choice((rr.uniform(bx0 + 0.8, -18.4), rr.uniform(18.4, bx1 - 0.8), rr.uniform(-1.6, 1.6)))
    along = rr.uniform(ba0 + 0.8, ba1 - 0.8)
    if abs(x) < 2 and abs(along - 38) < 10:
        continue  # keep the moon pool clear
    if any(abs(x - wx) < 3 and abs(along - wa) < 6.5 for (wx, wa, _) in WHEELS):
        continue
    if min(abs(x - l) for l in LANES) < 2.4:
        continue
    deco_pads.append((x, along))
for (x, along) in deco_pads:
    r = rr.uniform(0.45, 0.9)
    notch = rr.uniform(0, 2 * math.pi)
    c = A(x, along, WATER + 0.02)
    stone.append(S.sector(c.x, c.y, 0.04, r, notch + 0.4, notch + 2 * math.pi - 0.05, WATER + 0.02, WATER + 0.07, S.cel(LOTUS_G, scale=2), bev=0.0, steps=12, name="pad"))
    if rr.random() < 0.4:
        lotus_flower(c + Vector((0, 0, 0.07)), rr.uniform(0.7, 1.0), rr.choice((LOTUS_P, N.rgb(255, 236, 214), N.rgb(220, 196, 246))))

# ---------------------------------------------------------------------------------------------------------------
# the stepwell: three U-shaped tiers of landings stepping down to the lower terrace, each riser with a moulded lip
# and a carved band; pyramid flights (Chand Baori's double flights) join each landing to the next
TIERS = [
    # (top height, south strip along range, side strip |x| range): tier 0 is the top terrace
    (0.0, (0.0, 6.0), (33.0, WIN)),
    (-2.0, (6.0, 9.0), (30.0, 33.0)),
    (-4.0, (9.0, 12.0), (27.0, 30.0)),
    (LOW, (12.0, ba0), (bx1, 27.0)),
]
SIDE_END = ba1  # the tiers stop at the north landing's wing walls
for k, (h, (s0, s1), (x0, x1)) in enumerate(TIERS):
    inner = TIERS[k][2][0]
    xs = x0 if k > 0 else 33.0
    # south strip spans between the side strips of the same tier
    span = x1
    col = N.mix(ROSE, SAND, 0.15 * k)
    paint = S.cel(col, ROSE_S, ROSE_L, scale=6)
    solid(-span, span, s0, s1, BOTTOM, h, paint, name="tierS%d" % k)
    for sgn in (-1, 1):
        a0 = s1
        lo, hi = (x0, x1) if sgn > 0 else (-x1, -x0)
        solid(lo, hi, a0, SIDE_END, BOTTOM, h, paint, name="tierW%d" % k)
    # paving: a lighter course of slabs on the landing's top, joints every 2 studs, a gold inlay line
    for sgn in (-1, 1):
        lo, hi = (x0, x1) if sgn > 0 else (-x1, -x0)
        for j in range(int((SIDE_END - s1) / 3)):
            a = s1 + 3 * j
            stone.append(S.boxo((lo + 0.05, -(a + 3) + 0.05, h - 0.02), (hi - 0.05, -a - 0.05, h + 0.04), S.cel(N.mix(col, IVORY, 0.25 + 0.1 * (j % 2)), scale=3), bev=0.0, name="pave"))
    for j in range(int(2 * span / 3)):
        x = -span + 3 * j
        stone.append(S.boxo((x + 0.05, -s1 + 0.05, h - 0.02), (min(span, x + 3) - 0.05, -s0 - 0.05, h + 0.04), S.cel(N.mix(col, IVORY, 0.25 + 0.1 * (j % 2)), scale=3), bev=0.0, name="pave"))
    if k == 0:
        continue
    # the riser this tier steps down from: a projecting lip under the upper landing's edge and a carved band of
    # little lotus rosettes half way down
    up_h = TIERS[k - 1][0]
    s_edge = TIERS[k - 1][1][1]  # the south riser (along)
    x_edge = TIERS[k - 1][2][0]  # the side risers (|x|)
    lipc = ivory()
    stone.append(S.boxo((-x_edge - 0.2, -s_edge - 0.25, up_h - 0.28), (x_edge + 0.2, -s_edge + 0.05, up_h + 0.02), lipc, bev=0.05, name="lip"))
    for sgn in (-1, 1):
        xe = sgn * x_edge
        stone.append(S.boxo((min(xe, xe - sgn * 0.25), -SIDE_END, up_h - 0.28), (max(xe, xe - sgn * 0.25), -s_edge, up_h + 0.02), lipc, bev=0.05, name="lip"))
    band_z = (up_h + h) / 2
    for j in range(int(2 * x_edge / 2.0)):
        x = -x_edge + 1.0 + 2.0 * j
        p = A(x, s_edge + 0.03, band_z)
        stone.append(S.lathe([(0.01, 0.0), (0.26, 0.02), (0.2, 0.08), (0.01, 0.1)], 6, S.flat(N.mix(ROSE_L, S.GOLD, 0.3)), at=Vector((0, 0, 0)), name="rosette"))
        ob = stone[-1]
        ob.rotation_euler = (math.pi / 2, 0, 0)
        ob.location = p
    for sgn in (-1, 1):
        for j in range(int((SIDE_END - s_edge) / 2.0)):
            a = s_edge + 1.0 + 2.0 * j
            stone.append(S.lathe([(0.01, 0.0), (0.26, 0.02), (0.2, 0.08), (0.01, 0.1)], 6, S.flat(N.mix(ROSE_L, S.GOLD, 0.3)), name="rosette"))
            ob = stone[-1]
            ob.rotation_euler = (0, -sgn * math.pi / 2, 0)
            ob.location = A(sgn * (x_edge - 0.03), a, band_z)


def pyramid(u_mid, fixed, axis, lower, outward, width=1.4, half=3.1):
    """A stepped pyramid flight against a riser: four 0.5 steps from the lower landing up to the next, from both
    ends toward the middle (the triangles Chand Baori is known for). axis 'x' runs along x at along=fixed (the
    south riser), 'a' runs along `along` at x=fixed (a side riser). outward: the direction away from the riser."""
    for i in range(4):
        top = lower + 0.5 * (i + 1)
        hw = half - 0.7 * i
        if axis == "x":
            a0, a1 = (fixed, fixed + width) if outward > 0 else (fixed - width, fixed)
            solid(u_mid - hw, u_mid + hw, a0, a1, lower - 0.05, top, S.cel(N.mix(SAND, ROSE_L, 0.2 * i), ROSE_S, IVORY, scale=3), bev=0.05, name="step")
        else:
            x0, x1 = (fixed, fixed + width) if outward > 0 else (fixed - width, fixed)
            solid(x0, x1, u_mid - hw, u_mid + hw, lower - 0.05, top, S.cel(N.mix(SAND, ROSE_L, 0.2 * i), ROSE_S, IVORY, scale=3), bev=0.05, name="step")


for k in range(1, len(TIERS)):
    lower = TIERS[k][0]
    s_edge = TIERS[k - 1][1][1]
    x_edge = TIERS[k - 1][2][0]
    # south risers: flights staggered tier by tier so the triangles zig-zag down the face
    off = 0.0 if k % 2 else 4.5
    u = -x_edge + 4.5 + off
    while u < x_edge - 3.5:
        pyramid(u, s_edge, "x", lower, 1)
        u += 9.0
    for sgn in (-1, 1):
        a = s_edge + 4.0 + off
        while a < SIDE_END - 3.5:
            pyramid(a, sgn * x_edge, "a", lower, -sgn)
            a += 9.0

# the top terrace's balustrade over the drop, open over each flight that tops out below it; brass lamps on posts
def baluster(at, h=1.0):
    return S.lathe([(0.12, 0.0), (0.07, 0.16), (0.14, 0.42), (0.07, 0.76), (0.1, h)], 6, ivory(2), at=at, name="baluster", closed=False)


def post(at, h=1.5, lamp=False):
    parts = [S.boxo((at.x - 0.26, at.y - 0.26, at.z), (at.x + 0.26, at.y + 0.26, at.z + h - 0.25), pale(2), bev=0.05, name="post")]
    parts.append(S.lathe([(0.28, h - 0.25), (0.28, h - 0.17), (0.19, h - 0.1)], 8, S.flat(S.GOLD), at=at, name="postband"))
    # a little onion-dome finial, the Mughal kalasha
    parts.append(S.lathe([(0.19, h - 0.1), (0.26, h + 0.08), (0.2, h + 0.28), (0.07, h + 0.42), (0.04, h + 0.55), (0.01, h + 0.6)], 8, S.cel(ROSE_L, scale=2), at=at, name="kalasha", closed=False))
    stone.extend(parts)


def balustrade(p0, p1, z, rail_h=1.0, every=4.0):
    d = p1 - p0
    L = d.length
    if L < 0.6:
        return
    u = d / L
    n = max(1, int(round(L / every)))
    for i in range(n + 1):
        post(Vector((p0.x + u.x * L * i / n, p0.y + u.y * L * i / n, z)))
    k = int(L / 0.8)
    for i in range(1, k):
        t = i / k
        if abs(t * n - round(t * n)) * (L / n) < 0.4:
            continue
        stone.append(baluster(Vector((p0.x + u.x * L * t, p0.y + u.y * L * t, z + 0.12)), rail_h - 0.12))
    yaw = math.atan2(u.y, u.x)
    mid = (p0 + p1) / 2
    for (h0, h1, w, col) in ((z, z + 0.13, 0.4, SAND), (z + rail_h, z + rail_h + 0.15, 0.34, IVORY)):
        b = S.boxo((-L / 2, -w / 2, h0), (L / 2, w / 2, h1), S.cel(col, scale=3), bev=0.04, name="rail")
        S.place(b, Vector((mid.x, mid.y, 0)), yaw)
        stone.append(b)
    box(Vector((mid.x, mid.y, z + 0.6)), (L, 0.42, 1.2), yaw)


# top terrace edge (along 6): open in the middle over the grand descent
for (x0, x1) in ((-33.0, -4.0), (4.0, 33.0)):
    balustrade(A(x0, 5.75, 0), A(x1, 5.75, 0), 0.0)

# ---------------------------------------------------------------------------------------------------------------
# walls: rose stone, an arcade of cusped arches round the stepwell; each bay holds something of its own
for sgn in (-1, 1):
    solid(sgn * WIN if sgn > 0 else -WIN - 1.0, WIN + 1.0 if sgn > 0 else -WIN, 0.0, LEN, BOTTOM, TOP + 1, sand(9), bev=0.0, name="sidewall")
for (a0, a1) in ((-1.0, 0.0), (LEN, LEN + 1.0)):
    for (x0, x1) in ((-HALF, -DOOR_W / 2), (DOOR_W / 2, HALF)):
        solid(x0, x1, a0, a1, BOTTOM if a0 < 0 else 0.0, TOP + 1, sand(9), bev=0.0, name="endwall")
    solid(-DOOR_W / 2, DOOR_W / 2, a0, a1, 10.5, TOP + 1, sand(9), bev=0.0, name="lintel")
# the room's south face below the entry: the top terrace sits on it
solid(-HALF, HALF, -1.0, 0.0, BOTTOM, 0.0, sand(9), bev=0.0, name="southfoot", collide=False)

BAY_A = [6.0 + 9.0 * i for i in range(7)]  # pilaster lines along each side wall (6 bays between them)
FEATURES = {  # what each bay holds, different on the two sides
    -1: ["spout", "niche", "jharokha", "jali", "spout2", "niche2"],
    1: ["jali", "jharokha", "spout", "niche", "jharokha2", "spout2"],
}
spouts = []
lamps = []


def koi_head(at, facing, scale=1.0, col=IVORY):
    """A carved koi head spout (a makara turned koi): a rounded snout, a gaping mouth, barbels, a gold eye ring,
    and fins swept back against the wall."""
    t = Vector((-facing.y, facing.x, 0))
    parts = []
    # head: a lathe turned to face out of the wall
    prof = [(0.01, -0.9), (0.42, -0.75), (0.62, -0.35), (0.6, 0.15), (0.5, 0.45), (0.36, 0.62), (0.32, 0.7)]
    h = S.lathe([(r * scale, z * scale) for (r, z) in prof], 12, S.cel(col, scale=1.5), name="koihead", closed=False)
    ang = math.atan2(facing.y, facing.x)
    h.rotation_euler = (0, math.pi / 2, ang)
    h.location = at
    parts.append(h)
    # the mouth's rim: a gold ring at the snout
    ring = [at + facing * 0.72 * scale + t * math.cos(2 * math.pi * i / 14) * 0.3 * scale + Vector((0, 0, math.sin(2 * math.pi * i / 14) * 0.26 * scale)) for i in range(14)]
    parts.append(S.sweep(ring, [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(S.GOLD), name="mouth", closed=True, up=facing))
    # eyes and barbels
    for s in (-1, 1):
        e = at + facing * 0.25 * scale + t * s * 0.5 * scale + Vector((0, 0, 0.22 * scale))
        parts.append(S.lathe([(0.01, -0.05), (0.12 * scale, 0.0), (0.01, 0.06)], 8, S.flat(S.GOLD), at=e, name="eye"))
        bar = [at + facing * (0.65 + 0.25 * i) * scale + t * s * (0.25 + 0.2 * i) * scale + Vector((0, 0, (-0.25 - 0.3 * i * i) * scale)) for i in range(4)]
        parts.append(S.sweep(bar, [(-0.04, -0.04), (0.04, -0.04), (0.04, 0.04), (-0.04, 0.04)], S.flat(S.GOLD_D), name="barbel"))
        # a swept fin behind the head
        fin = bmesh.new()
        f0 = at - facing * 0.2 * scale + t * s * 0.55 * scale
        S.quad(fin, f0, f0 - facing * 0.4 * scale + t * s * 0.7 * scale + Vector((0, 0, 0.5 * scale)), f0 - facing * 0.65 * scale + t * s * 0.9 * scale, f0 - facing * 0.4 * scale + Vector((0, 0, -0.4 * scale)))
        S.quad(fin, f0 - facing * 0.4 * scale + Vector((0, 0, -0.4 * scale)) + Vector((0, 0, 0.001)), f0 - facing * 0.65 * scale + t * s * 0.9 * scale + Vector((0, 0, 0.001)), f0 - facing * 0.4 * scale + t * s * 0.7 * scale + Vector((0, 0, 0.5 * scale + 0.001)), f0 + Vector((0, 0, 0.001)))
        parts.append(S.obj(fin, "fin", S.flat(N.mix(ROSE_L, KOI_O, 0.35))))
    stone.extend(parts)
    return at + facing * 0.8 * scale


def water_ribbon(points, w=0.7, lst=None, across=None):
    """A falling ribbon of glowing water along a path (a flat strip turned to face sideways), both faces. across:
    the direction the ribbon's width lies in (default: level and square to the path, which fails on a sheer drop)."""
    bm = bmesh.new()
    for i in range(len(points) - 1):
        p0, p1 = points[i], points[i + 1]
        d = (p1 - p0)
        side = across.copy() if across is not None else d.cross(Vector((0, 0, 1)))
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        side = side.normalized() * w / 2
        w0 = side * (0.6 + 0.4 * i / len(points))
        w1 = side * (0.6 + 0.4 * (i + 1) / len(points))
        S.quad(bm, p0 - w0, p1 - w1, p1 + w1, p0 + w0)
        S.quad(bm, p0 + w0, p1 + w1, p1 - w1, p0 - w0)
    (lst if lst is not None else teal).append(S.glow_obj(bm, "ribbon"))


def spout_stream(mouth, inward, x_wall_sgn, along):
    """Water arcs from the koi's mouth, falls onto each landing and runs over the lips to the basin."""
    pts = []
    v = inward * 3.2
    p = mouth.copy()
    for i in range(10):
        pts.append(p.copy())
        p = p + v * 0.12 + Vector((0, 0, -0.5 * 9.8 * (0.12 ** 2) * (2 * i + 1) * 0.8))
        if p.z < 0.05:
            break
    p.z = 0.05
    pts.append(p)
    # then down the tiers: over each lip, a short fall, across the landing
    x = abs(p.x)
    for (h, _, (x0, x1)) in TIERS[1:]:
        pts.append(Vector((x_wall_sgn * (x0 + (x1 - x0) * 0.95 if x > x1 else x), p.y, pts[-1].z)))
        pts.append(Vector((x_wall_sgn * (x1 - 0.1), p.y, h + 0.06)))
        pts.append(Vector((x_wall_sgn * (x0 + 0.2), p.y, h + 0.06)))
    pts.append(Vector((x_wall_sgn * (bx1 + 0.1), p.y, WATER + 0.05)))
    water_ribbon(pts, 0.8, across=Vector((0, 1, 0)))
    # where it meets the water: a ring of foam glow
    teal.append(S.glow_obj(S.strip_arc(x_wall_sgn * (bx1 - 1.0), p.y, 0.9, 0.12, 0, 2 * math.pi, WATER + 0.04, steps=16)))
    teal.append(S.glow_obj(S.strip_arc(x_wall_sgn * (bx1 - 1.0), p.y, 1.6, 0.08, 0, 2 * math.pi, WATER + 0.04, steps=20)))


for sgn in (-1, 1):
    inward = Vector((-sgn, 0, 0))
    xw = sgn * WIN
    # pilasters with cusped capitals and a gold ring, from the top terrace to the cornice
    for a in BAY_A:
        c = A(xw - sgn * 0.35, a, 0)
        stone.append(S.boxo((c.x - 0.45, c.y - 0.55, 0.0), (c.x + 0.45, c.y + 0.55, 0.8), pale(), bev=0.06, name="pilbase"))
        stone.append(S.boxo((c.x - 0.32, c.y - 0.4, 0.8), (c.x + 0.32, c.y + 0.4, 12.4), sand(3), bev=0.05, name="pilaster"))
        for z in (4.2, 8.4):
            stone.append(S.boxo((c.x - 0.38, c.y - 0.46, z - 0.1), (c.x + 0.38, c.y + 0.46, z + 0.1), S.flat(S.GOLD), bev=0.02, name="pilring"))
        stone.append(S.boxo((c.x - 0.5, c.y - 0.62, 12.4), (c.x + 0.5, c.y + 0.62, 13.0), ivory(), bev=0.06, name="capital"))
    # cornice and a frieze of little arches above it, then the dome springs at H_WALL
    stone.append(S.boxo((min(xw, xw - sgn * 0.9), -LEN, 13.0), (max(xw, xw - sgn * 0.9), 0.0, 13.6), ivory(), bev=0.06, name="cornice"))
    stone.append(S.boxo((min(xw, xw - sgn * 0.6), -LEN, 13.6), (max(xw, xw - sgn * 0.6), 0.0, 13.9), S.flat(S.GOLD_D), bev=0.0, name="cornicegold"))
    for j in range(26):
        a = 1.5 + j * 3.0
        arch_panel(stone, A(xw, a, 14.6), inward, 1.8, 0.6, 1.6, 0.3, S.flat(N.mix(PLUM, ROSE_S, 0.3)), lobes=3, keystone=False)
    stone.append(S.boxo((min(xw, xw - sgn * 1.2), -LEN, H_WALL - 0.6), (max(xw, xw - sgn * 1.2), 0.0, H_WALL), ivory(), bev=0.08, name="springline"))
    for bi in range(6):
        a0, a1 = BAY_A[bi], BAY_A[bi + 1]
        am = (a0 + a1) / 2
        feat = FEATURES[sgn][bi]
        centre = A(xw, am, 0.8)
        if feat.startswith("spout"):
            # a tall arch with a koi spout pouring water over the tiers
            arch_panel(stone, centre, inward, 6.4, 6.0, 4.2, 0.9, S.flat(N.mix(NIGHT, TEAL_D, 0.5)), lobes=7)
            big = feat == "spout"
            mouth = koi_head(A(xw - sgn * 0.6, am, 4.2 if big else 3.2), inward, 1.1 if big else 0.85, IVORY if big else ROSE_L)
            spout_stream(mouth, inward, sgn, am)
            spouts.append(mouth)
            # a shell-shaped basin under the spout on the terrace (it catches nothing: the water clears it)
            stone.append(S.lathe([(0.2, 0.0), (0.9, 0.1), (1.3, 0.5), (1.25, 0.62)], 14, ivory(2), at=A(xw - sgn * 1.4, am, 0.8 + 0.0), name="shell", closed=False))
            shc = A(xw - sgn * 1.4, am, 0)
            boxes.extend(S.disk_boxes(shc.x, shc.y, 1.25, 0.0, 1.42, n=3))
        elif feat.startswith("niche"):
            # a shrine niche: a little moon spirit statue on a lotus plinth, oil lamps burning either side
            arch_panel(stone, centre, inward, 3.6, 3.6, 2.4, 1.1, S.flat(PLUM), lobes=5)
            st = A(xw - sgn * 0.75, am, 0.8)
            stone.append(S.lathe([(0.8, 0.0), (0.8, 0.3), (0.55, 0.5), (0.6, 0.7), (0.45, 0.8)], 12, ivory(2), at=st, name="plinth", closed=False))
            boxes.extend(S.disk_boxes(st.x, st.y, 0.8, 0.0, 1.6, n=3))
            box(Vector((st.x, st.y, 2.4)), (0.9, 0.9, 1.7))
            # the spirit: a robed figure (stacked lathes), hands folded on a crescent, a halo of gold behind
            stone.append(S.lathe([(0.45, 0.8), (0.52, 1.4), (0.4, 2.2), (0.26, 2.6), (0.18, 2.75)], 12, S.cel(IVORY, scale=1.5), at=st, name="robe", closed=False))
            stone.append(S.lathe([(0.01, 2.7), (0.24, 2.8), (0.27, 3.05), (0.2, 3.25), (0.01, 3.32)], 12, S.cel(IVORY, scale=1.5), at=st, name="head", closed=False))
            halo = [st + Vector((0, 0, 3.05)) - inward * 0.3 + Vector((0, 1, 0)).cross(Vector((0, 0, 1))) * 0 + Vector((0, math.cos(2 * math.pi * i / 20) * 0.55, math.sin(2 * math.pi * i / 20) * 0.55)) for i in range(20)]
            stone.append(S.sweep(halo, [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(S.GOLD), name="halo", closed=True, up=inward))
            for s2 in (-1, 1):
                lp = A(xw - sgn * 0.9, am + s2 * 1.25, 0.8)
                stone.append(S.lathe([(0.01, 0.0), (0.22, 0.02), (0.26, 0.12), (0.18, 0.16)], 10, S.flat(BRONZE), at=lp, name="diya", closed=False))
                gold.append(S.lathe([(0.01, 0.12), (0.08, 0.2), (0.05, 0.34), (0.01, 0.42)], 8, S.flat((1, 1, 1)), at=lp, name="flame", closed=False))
            lamps.append(st + Vector((0, 0, 1.2)) + inward * 0.6)
            if feat == "niche2":
                # a second, smaller niche above with a crescent emblem
                arch_panel(stone, A(xw, am, 7.4), inward, 2.2, 1.6, 1.6, 0.6, S.flat(PLUM), lobes=3)
                cc = A(xw - sgn * 0.62, am, 8.6)
                bmc = bmesh.new()
                n = 14
                t = Vector((0, 1, 0))
                outer = [cc + t * math.cos(math.pi / 2 + math.pi * i / n) * 0.6 + Vector((0, 0, math.sin(math.pi / 2 + math.pi * i / n) * 0.6)) for i in range(n + 1)]
                inner = [cc + t * (math.cos(math.pi / 2 + math.pi * i / n) * 0.45 + 0.18) + Vector((0, 0, math.sin(math.pi / 2 + math.pi * i / n) * 0.48)) for i in range(n + 1)]
                for i in range(n):
                    S.quad(bmc, *(([outer[i], outer[i + 1], inner[i + 1], inner[i]]) if sgn < 0 else [inner[i], inner[i + 1], outer[i + 1], outer[i]]))
                gold.append(S.glow_obj(bmc))
        elif feat.startswith("jharokha"):
            # an overhanging balcony window high on the wall: brackets, a parapet of little arches, a curved
            # bangla roof with a gold ridge, and a lamp glowing inside
            arch_panel(stone, centre, inward, 3.0, 2.6, 2.0, 0.6, S.flat(N.mix(PLUM, ROSE_S, 0.25)), lobes=5)
            zb = 7.0 if feat == "jharokha" else 8.6
            out = 1.6
            fx0, fx1 = (xw - sgn * out, xw) if sgn > 0 else (xw, xw - sgn * out)
            stone.append(S.boxo((min(fx0, fx1), -(am + 1.9), zb - 0.4), (max(fx0, fx1), -(am - 1.9), zb), pale(), bev=0.06, name="jfloor"))
            for s2 in (-1, 0, 1):
                # corbel brackets: three stepped blocks under the floor
                for i in range(3):
                    w = out * (0.85 - 0.25 * i)
                    bx = (xw - sgn * w, xw)
                    stone.append(S.boxo((min(bx), -(am + s2 * 1.4 + 0.2), zb - 0.4 - 0.4 * (i + 1)), (max(bx), -(am + s2 * 1.4 - 0.2), zb - 0.4 - 0.4 * i), sand(2), bev=0.04, name="corbel"))
            # parapet: little cusped arches between posts
            for i in range(5):
                a = am - 1.6 + 0.8 * i
                stone.append(S.boxo((min(xw - sgn * out, xw - sgn * (out - 0.2)), -(a + 0.12), zb), (max(xw - sgn * out, xw - sgn * (out - 0.2)), -(a - 0.12), zb + 0.9), ivory(2), bev=0.03, name="jpost"))
            stone.append(S.boxo((min(xw - sgn * out, xw - sgn * (out - 0.25)), -(am + 1.9), zb + 0.9), (max(xw - sgn * out, xw - sgn * (out - 0.25)), -(am - 1.9), zb + 1.05), S.flat(S.GOLD), bev=0.02, name="jrail"))
            # the window behind: a glowing lattice
            for i in range(6):
                for j in range(4):
                    p = A(xw - sgn * 0.05, am - 1.2 + 0.48 * i, zb + 0.3 + 0.5 * j)
                    if (i + j) % 2 == 0:
                        glow_quad(gold, p + Vector((0, -0.14, -0.14)), p + Vector((0, 0.14, -0.14)), p + Vector((0, 0.14, 0.14)), p + Vector((0, -0.14, 0.14)))
            # pillars and the curved bangla roof
            for s2 in (-1, 1):
                q = A(xw - sgn * (out - 0.2), am + s2 * 1.75, zb)
                stone.append(S.lathe([(0.14, 0.0), (0.1, 0.4), (0.12, 1.6), (0.16, 1.9)], 8, ivory(2), at=q, name="jpillar", closed=False))
            bmr = bmesh.new()
            rows = []
            for i in range(9):
                tt = i / 8
                z = zb + 1.9 + 0.9 * math.sin(math.pi * tt) - 0.1
                xr = xw - sgn * (out + 0.3) * (1 - tt) + sgn * 0.0 * tt
                xr = xw - sgn * (out + 0.3) + sgn * (out + 0.3) * tt
                rows.append([bmr.verts.new(A(xr, am + s2 * (2.1 - 0.4 * math.sin(math.pi * tt)), z + 0.35 * abs(s2) * (1 - math.sin(math.pi * tt)))) for s2 in (-1, 1)])
            for i in range(8):
                f = (rows[i][0], rows[i][1], rows[i + 1][1], rows[i + 1][0])
                bmr.faces.new(f if sgn < 0 else tuple(reversed(f)))
            stone.append(S.obj(bmr, "bangla", lambda p, n, fi, mi: N.mix(ROSE_S, ROSE_L, max(0, n.z) * 0.7)))
            lamps.append(A(xw - sgn * 0.8, am, zb + 0.9))
        elif feat == "jali":
            # a great star-lattice window: an arch filled with an eight-point star grid, moonlight behind it
            arch_panel(stone, centre, inward, 6.0, 7.0, 3.6, 0.5, S.flat(N.mix(NIGHT, PLUM, 0.3)), lobes=7)
            for i in range(9):
                for j in range(11):
                    u = -2.4 + 0.6 * i
                    z = 1.6 + 0.6 * j
                    if z > 7.4 + 3.2 * math.sqrt(max(0, 1 - (u / 3.0) ** 2)) - 0.6:
                        continue
                    p = A(xw - sgn * 0.42, am + u, 0.8 + z)
                    # a small eight-point star: two squares, one turned
                    for rot in (0.0, math.pi / 4):
                        cs = [p + Vector((0, math.cos(rot + math.pi / 2 * q) * 0.17, math.sin(rot + math.pi / 2 * q) * 0.17)) for q in range(4)]
                        bmj = bmesh.new()
                        S.quad(bmj, *(cs if sgn > 0 else list(reversed(cs))))
                        (teal if (i + j) % 3 else gold).append(S.glow_obj(bmj))
            # the lattice's stone grid in front of the glow
            for i in range(10):
                u = -2.7 + 0.6 * i
                q = A(xw - sgn * 0.3, am + u, 0.8)
                stone.append(S.boxo((min(q.x, q.x - sgn * 0.12), q.y - 0.05, 0.8 + 1.3), (max(q.x, q.x - sgn * 0.12), q.y + 0.05, 0.8 + 7.0 + 3.0 * math.sqrt(max(0, 1 - (u / 3.0) ** 2))), S.flat(N.mix(ROSE_S, SAND, 0.5)), bev=0.0, name="jalibar"))
            # a low carved sill bench in front of it
            solid(*(sorted((xw - sgn * 1.5, xw - sgn * 0.3))), am - 2.6, am + 2.6, 0.0, 0.55, pale(), name="sill")

# ---------------------------------------------------------------------------------------------------------------
# the north: the landing behind the jali screen, its moon gate, two wing walls with waterfalls, the grand stair
# and the three-tier arcade over the exit
NL0, NL1 = ba1, 66.0
solid(bx0, bx1, NL0, NL1, BOTTOM, LOW, S.cel(N.mix(ROSE, SAND, 0.4), ROSE_S, ROSE_L, scale=6), name="northlanding")
for j in range(15):
    x = bx0 + j * (bx1 - bx0) / 15
    stone.append(S.boxo((x + 0.05, -NL1 + 0.05, LOW - 0.02), (x + (bx1 - bx0) / 15 - 0.05, -NL0 - 0.05, LOW + 0.04), S.cel(N.mix(SAND, IVORY, 0.3 + 0.15 * (j % 2)), scale=3), bev=0.0, name="pave"))
# wings: tall blocks either side, |x| bx1..WIN, along NL0..LEN, up to the dome
for sgn in (-1, 1):
    x0, x1 = (bx1, WIN) if sgn > 0 else (-WIN, bx0)
    solid(x0, x1, NL0, LEN, BOTTOM, H_WALL, sand(8), bev=0.08, name="wing")
# the jali screen with its moon gate
GX = LANES[GATE_LANE]
GATE_HW, GATE_TOP = 2.3, 5.6  # half width, height of the opening above the landing
SCREEN_TOP = LOW + 8.2
SA = NL0 + 0.35
for (x0, x1) in ((bx0 - 0.5, GX - GATE_HW), (GX + GATE_HW, bx1 + 0.5)):
    # 1.1 thick: the posts, gold rail and the gate's ring stand up to 0.55 proud of the screen's middle
    box(A((x0 + x1) / 2, SA, (LOW + SCREEN_TOP) / 2), (x1 - x0, 1.1, SCREEN_TOP - LOW))
box(A(GX, SA, (LOW + GATE_TOP + SCREEN_TOP) / 2), (2 * GATE_HW, 1.1, SCREEN_TOP - (LOW + GATE_TOP)))
# the screen's art: a stone frame of posts and rails, star-lattice panels between them, the gate's cusped arch
screen_c = ivory(2)
stone.append(S.boxo((bx0, -(SA + 0.55), SCREEN_TOP - 0.5), (bx1, -(SA - 0.55), SCREEN_TOP), screen_c, bev=0.06, name="screentop"))
stone.append(S.boxo((bx0, -(SA + 0.6), SCREEN_TOP), (bx1, -(SA - 0.6), SCREEN_TOP + 0.2), S.flat(S.GOLD), bev=0.02, name="screengold"))
stone.append(S.boxo((bx0, -(SA + 0.35), LOW), (GX - GATE_HW, -(SA - 0.35), LOW + 0.6), screen_c, bev=0.05, name="screenfoot"))
stone.append(S.boxo((GX + GATE_HW, -(SA + 0.35), LOW), (bx1, -(SA - 0.35), LOW + 0.6), screen_c, bev=0.05, name="screenfoot"))
posts_x = [bx0 + 0.3] + [x for x in [bx0 + 4.0 * i for i in range(1, 12)] if abs(x - GX) > GATE_HW + 1.0] + [bx1 - 0.3, GX - GATE_HW - 0.35, GX + GATE_HW + 0.35]
for x in posts_x:
    stone.append(S.boxo((x - 0.3, -(SA + 0.4), LOW), (x + 0.3, -(SA - 0.4), SCREEN_TOP - 0.5), pale(2), bev=0.05, name="screenpost"))
    stone.append(S.lathe([(0.3, 0.0), (0.22, 0.25), (0.28, 0.55), (0.08, 0.95), (0.01, 1.1)], 8, S.cel(ROSE_L, scale=2), at=A(x, SA, SCREEN_TOP + 0.2), name="screenfinial", closed=False))
posts_x.sort()
for i in range(len(posts_x) - 1):
    x0, x1 = posts_x[i] + 0.3, posts_x[i + 1] - 0.3
    if x1 - x0 < 0.8 or (x0 < GX < x1):
        continue
    # a lattice panel: diagonal stone bars both ways, glowing star knots where they cross
    for face in (-1, 1):
        zz0, zz1 = LOW + 0.6, SCREEN_TOP - 0.5
        n = int((x1 - x0) / 0.9)
        for k in range(-n - 8, n + 8):
            for d in (-1, 1):
                p0x = x0 + k * 0.9
                pts = []
                for (z,) in ((zz0,), (zz1,)):
                    pts.append((p0x + d * (z - zz0), z))
                (ax, az), (bx_, bz) = pts
                # clip the bar to the panel
                tlo, thi = 0.0, 1.0
                for (pa, pb, lo, hi) in ((ax, bx_, x0, x1),):
                    if abs(pb - pa) < 1e-6:
                        continue
                    t0, t1 = (lo - pa) / (pb - pa), (hi - pa) / (pb - pa)
                    tlo, thi = max(tlo, min(t0, t1)), min(thi, max(t0, t1))
                if thi - tlo < 0.02:
                    continue
                qa = A(ax + (bx_ - ax) * tlo, SA + face * 0.18, az + (bz - az) * tlo)
                qb = A(ax + (bx_ - ax) * thi, SA + face * 0.18, az + (bz - az) * thi)
                stone.append(S.sweep([qa, qb], [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], S.flat(N.mix(ROSE_S, SAND, 0.45)), name="latbar", up=Vector((0, 1, 0))))
    # a dark backing between the two faces, and a glowing star knot at every other crossing of the bars
    stone.append(S.boxo((x0, -(SA + 0.05), LOW + 0.6), (x1, -(SA - 0.05), SCREEN_TOP - 0.5), S.flat(N.mix(NIGHT, TEAL_D, 0.5)), bev=0.0, name="screenback"))
    zz0, zz1 = LOW + 0.6, SCREEN_TOP - 0.5
    for i in range(int((x1 - x0) / 0.9) + 1):
        for j in range(int((zz1 - zz0) / 0.9) + 1):
            gx, gz = x0 + 0.9 * i, zz0 + 0.9 * j
            if gx < x0 + 0.2 or gx > x1 - 0.2 or gz < zz0 + 0.2 or gz > zz1 - 0.2:
                continue
            for face in (-1, 1):
                p = A(gx, SA + face * 0.26, gz)
                sz = 0.13 if (i + j) % 2 else 0.09
                q = [p + Vector((-sz, 0, 0)), p + Vector((0, 0, -sz)), p + Vector((sz, 0, 0)), p + Vector((0, 0, sz))]
                bmq = bmesh.new()
                S.quad(bmq, *(q if face < 0 else list(reversed(q))))
                (teal if (i * 3 + j) % 5 else gold).append(S.glow_obj(bmq))
# the moon gate's arch: a cusped arch frame in gold over the opening, a full-moon disc above it
gate_curve = cusped(2 * GATE_HW, 0.0, GATE_TOP * 0.42, lobes=5)
for face in (-1, 1):
    ring = [A(GX + x, SA + face * 0.38, LOW + GATE_TOP * 0.58 + z) for (x, z) in gate_curve]
    ring = [A(GX - GATE_HW, SA + face * 0.38, LOW)] + ring + [A(GX + GATE_HW, SA + face * 0.38, LOW)]
    stone.append(S.sweep(ring, [(-0.16, -0.16), (0.16, -0.16), (0.16, 0.16), (-0.16, 0.16)], S.flat(S.GOLD), name="gatering", up=Vector((0, 1, 0))))
moon_c = A(GX, SA - 0.42, SCREEN_TOP - 1.3)
bmm = bmesh.new()
rim = [bmm.verts.new(moon_c + Vector((math.cos(2 * math.pi * i / 24) * 0.9, 0, math.sin(2 * math.pi * i / 24) * 0.9))) for i in range(24)]
cen = bmm.verts.new(moon_c)
for i in range(24):
    bmm.faces.new((cen, rim[(i + 1) % 24], rim[i]))
teal.append(S.glow_obj(bmm))
anchors["Gate"] = A(GX, SA, LOW + GATE_TOP / 2)

# the waterfalls: from tall arched mouths high in each wing's face, the water falls in a wide sheet into the basin,
# a different source on each side: a twin koi on the west, an overflowing lotus bowl on the east
for sgn in (-1, 1):
    face_a = NL0
    xc = sgn * (bx1 + (WIN - bx1) / 2)
    arch_panel(stone, A(xc, face_a, 2.0), Vector((0, 1, 0)), 9.0, 10.0, 5.6, 1.2, S.flat(N.mix(NIGHT, TEAL_D, 0.6)), lobes=9)
    # the sheet: glowing ribbons side by side, pouring off the lip and falling onto the stepped tiers below,
    # then one broad cascade runs inward over each tier's lip into the basin
    lip_z = 11.5

    def tier_h(ax):
        return 0.0 if ax > 33 else (-2.0 if ax > 30 else (-4.0 if ax > 27 else LOW))
    for i in range(7):
        x = xc + (i - 3) * 0.8
        land = tier_h(abs(x)) + 0.06
        pts = [A(x, face_a + 0.4, lip_z - 0.05), A(x, face_a - 0.5, lip_z - 0.3)]
        for j in range(8):
            f = (j + 1) / 8
            pts.append(A(x + 0.1 * math.sin(i * 1.7 + j), face_a - 0.5 - 1.1 * f ** 0.6, lip_z - 0.3 - (lip_z - 0.3 - land) * f ** 1.4))
        water_ribbon([Vector(p) for p in pts], 0.85, across=Vector((1, 0, 0)))
        teal.append(S.glow_obj(S.strip_arc(A(x, face_a - 1.6, 0).x, A(x, face_a - 1.6, 0).y, 0.35 + 0.1 * (i % 3), 0.06, 0, 2 * math.pi, land + 0.02, steps=12)))
    ca = face_a - 1.8
    casc = [A(sgn * 34.5, ca, 0.06), A(sgn * 33.15, ca, 0.06), A(sgn * 32.9, ca, -1.94), A(sgn * 30.15, ca, -1.94), A(sgn * 29.9, ca, -3.94), A(sgn * 27.15, ca, -3.94), A(sgn * 26.9, ca, LOW + 0.06), A(sgn * (bx1 + 0.15), ca, LOW + 0.06), A(sgn * (bx1 - 0.1), ca, WATER + 0.04)]
    water_ribbon(casc, 2.6, across=Vector((0, 1, 0)))
    stone.append(S.boxo((xc - 3.4, -(face_a + 0.3), lip_z - 0.5), (xc + 3.4, -(face_a - 0.9), lip_z), ivory(), bev=0.06, name="falllip"))
    for r in (1.0, 1.9, 2.8):
        teal.append(S.glow_obj(S.strip_arc(A(sgn * (bx1 - 2.2), ca, 0).x, A(sgn * (bx1 - 2.2), ca, 0).y, r, 0.07, 0, 2 * math.pi, WATER + 0.04, steps=24)))
    if sgn < 0:
        # twin koi leaping head to head above the fall: two arched bodies with fanned tails
        for s2 in (-1, 1):
            body = []
            for i in range(14):
                t = i / 13
                body.append(A(xc + s2 * (3.0 - 3.0 * t), face_a + 0.6, lip_z + 0.8 + 2.4 * math.sin(math.pi * t * 0.85)))
            prof = [(-0.5, -0.35), (0.5, -0.35), (0.5, 0.35), (-0.5, 0.35)]
            stone.append(S.sweep(body, [(x * 0.9, z) for (x, z) in prof], S.cel(IVORY, scale=1.2), name="koibody", up=Vector((0, 1, 0))))
            for i in range(3, 12, 3):
                b = body[i]
                stone.append(S.boxo((b.x - 0.35, b.y - 0.42, b.z - 0.1), (b.x + 0.35, b.y + 0.42, b.z + 0.38), S.flat(KOI_O), bev=0.12, name="koipatch"))
            tail = body[0]
            fin = bmesh.new()
            S.quad(fin, tail, tail + Vector((s2 * 0.8, 0, -1.1)), tail + Vector((s2 * 1.4, 0, 0.2)), tail + Vector((s2 * 0.8, 0, 1.0)))
            S.quad(fin, tail + Vector((s2 * 0.8, 0, 1.0, )) + Vector((0, 0.02, 0)), tail + Vector((s2 * 1.4, 0.02, 0.2)), tail + Vector((s2 * 0.8, 0.02, -1.1)), tail + Vector((0, 0.02, 0)))
            stone.append(S.obj(fin, "koitail", S.flat(N.mix(KOI_O, ROSE_L, 0.3))))
            eye = body[-1]
            gold.append(S.lathe([(0.01, -0.08), (0.12, 0.0), (0.01, 0.08)], 8, S.flat((1, 1, 1)), at=eye + Vector((0, 0.45, 0.15)), name="koieye"))
    else:
        # an overflowing lotus bowl on a bracket above the fall
        bc = A(xc, face_a + 0.4, lip_z + 0.2)
        stone.append(S.lathe([(0.4, -1.4), (0.9, -1.0), (2.0, -0.2), (2.6, 0.5), (2.7, 0.7), (2.4, 0.75)], 18, S.cel(ROSE_L, scale=2), at=bc, name="bowl", closed=False))
        for i in range(12):
            a = 2 * math.pi * i / 12
            d = Vector((math.cos(a), math.sin(a), 0))
            p0 = bc + d * 2.2 + Vector((0, 0, 0.4))
            bmp = bmesh.new()
            t = Vector((-d.y, d.x, 0))
            S.quad(bmp, p0 - t * 0.5, p0 + d * 1.0 + Vector((0, 0, 0.9)) - t * 0.25, p0 + d * 1.0 + Vector((0, 0, 0.9)) + t * 0.25, p0 + t * 0.5)
            S.quad(bmp, p0 + t * 0.5 + Vector((0, 0, -0.04)), p0 + d * 1.0 + Vector((0, 0, 0.86)) + t * 0.25, p0 + d * 1.0 + Vector((0, 0, 0.86)) - t * 0.25, p0 - t * 0.5 + Vector((0, 0, -0.04)))
            stone.append(S.obj(bmp, "bowlpetal", S.flat(N.mix(LOTUS_P, ROSE_L, 0.4 * (i % 2)))))
        teal.append(S.lathe([(0.01, 0.7), (2.3, 0.72)], 18, S.flat((1, 1, 1)), at=bc, name="bowlwater", closed=False))
    lamps.append(A(xc, face_a + 2.0, 4.0))

# the north blocks either side of the grand stair, and their faces: a two-storey arcade looking back over the water
for sgn in (-1, 1):
    x0, x1 = (8.0, bx1) if sgn > 0 else (bx0, -8.0)
    solid(x0, x1, NL1, LEN, BOTTOM, 0.0, sand(7), name="northblock")
    for i in range(3):
        xm = sgn * (10.5 + 4.6 * i)
        arch_panel(stone, A(xm, NL1, LOW + 0.3), Vector((0, 1, 0)), 3.2, 3.0, 2.2, 0.8, S.flat(N.mix(PLUM, NIGHT, 0.4)), lobes=5)
        lp = A(xm, NL1 + 0.5, LOW + 0.3)
        stone.append(S.lathe([(0.01, 0.0), (0.3, 0.05), (0.34, 0.2), (0.24, 0.28)], 10, S.flat(BRONZE), at=lp, name="diya", closed=False))
        gold.append(S.lathe([(0.01, 0.22), (0.12, 0.34), (0.07, 0.56), (0.01, 0.66)], 8, S.flat((1, 1, 1)), at=lp, name="flame", closed=False))
        lamps.append(lp + Vector((0, 0, 1.0)))
    stone.append(S.boxo((min(x0, x1), -(NL1 + 0.6), -0.4), (max(x0, x1), -(NL1 - 0.3), 0.05), ivory(), bev=0.05, name="blockcope"))
    balustrade(A(sgn * 8.6, NL1 + 0.3, 0), A(sgn * (bx1 - 0.4), NL1 + 0.3, 0), 0.0)

# the grand stair: twelve steps from the landing to the exit, cheek walls with lotus newels and lamps
for i in range(12):
    top = LOW + 0.5 * (i + 1)
    a0 = NL1 + i * 1.0
    solid(-8.0, 8.0, a0, LEN - 2.0 if i < 11 else LEN, BOTTOM if i == 0 else LOW, top, S.cel(N.mix(SAND, IVORY, 0.15 + 0.03 * i), ROSE_S, IVORY, scale=3), bev=0.05, name="stair")
    if i % 2 == 0:
        stone.append(S.boxo((-2.0, -(a0 + 1.0) + 0.02, top - 0.03), (2.0, -a0 - 0.02, top + 0.02), S.flat(N.mix(ROSE_S, PLUM, 0.3)), bev=0.0, name="runner"))
solid(-8.0, 8.0, LEN - 2.0, LEN, LOW, 0.0, pale(), name="exitlanding")
for sgn in (-1, 1):
    # the stair's cheek wall, stepped with the flight, gold capped
    for i in range(12):
        a0 = NL1 + i * 1.0
        top = LOW + 0.5 * (i + 1) + 1.0
        solid(sgn * 8.0 - 0.45, sgn * 8.0 + 0.45, a0, a0 + 1.0, LOW, top, pale(2), bev=0.04, name="cheek")
        stone.append(S.boxo((sgn * 8.0 - 0.5, -(a0 + 1.0), top), (sgn * 8.0 + 0.5, -a0, top + 0.08), S.flat(S.GOLD), bev=0.0, name="cheekgold"))
    for (a, z) in ((NL1 + 0.5, LOW + 1.5), (NL1 + 6.5, LOW + 4.5), (LEN - 1.0, 1.0)):
        q = A(sgn * 8.0, a, z)
        stone.append(S.lathe([(0.55, 0.0), (0.55, 0.2), (0.35, 0.35), (0.3, 1.0), (0.5, 1.2)], 10, pale(2), at=q, name="newel", closed=False))
        stone.append(S.lathe([(0.5, 1.2), (0.7, 1.45), (0.55, 1.6)], 12, S.cel(LOTUS_P, scale=2), at=q, name="newellotus"))
        gold.append(S.lathe([(0.01, 1.55), (0.3, 1.7), (0.22, 2.1), (0.01, 2.3)], 10, S.flat((1, 1, 1)), at=q, name="newelflame", closed=False))
        lamps.append(q + Vector((0, 0, 2.2)))

# the three-tier arcade on the north wall over the stair, each tier a different arch (cusped, pointed, round),
# with shallow balconies (solid, out of reach) and the great moon rose window over the door
for tier, (z0, h, kind, n) in enumerate(((0.0, 6.0, "cusped", 3), (6.4, 5.0, "pointed", 5), (11.8, 4.2, "round", 7))):
    for sgn in (-1, 1):
        x_lo, x_hi = 8.6, WIN - 0.6
        if tier == 0:
            x_lo = 9.0
        w = (x_hi - x_lo) / n
        for i in range(n):
            xm = sgn * (x_lo + w * (i + 0.5))
            span = w * 0.72
            if kind == "cusped":
                arch_panel(stone, A(xm, LEN, z0 + 0.4), Vector((0, 1, 0)), span, h * 0.55, span * 0.75, 0.8, S.flat(N.mix(PLUM, NIGHT, 0.3)), lobes=5)
            elif kind == "pointed":
                arch_panel(stone, A(xm, LEN, z0 + 0.4), Vector((0, 1, 0)), span, h * 0.5, span * 0.8, 0.7, S.flat(N.mix(PLUM, ROSE_S, 0.25)), lobes=0)
            else:
                arch_panel(stone, A(xm, LEN, z0 + 0.4), Vector((0, 1, 0)), span, h * 0.45, span * 0.5, 0.6, S.flat(N.mix(NIGHT, PLUM, 0.5)), lobes=0)
            if tier > 0:
                # a hanging lamp in every other arch of the upper tiers
                if (i + tier) % 2 == 0:
                    lp = A(xm, LEN - 0.7, z0 + h * 0.45)
                    gold.append(S.lathe([(0.01, -0.3), (0.22, -0.1), (0.25, 0.15), (0.12, 0.35), (0.01, 0.4)], 10, S.flat((1, 1, 1)), at=lp, name="lamp", closed=False))
                    stone.append(S.lathe([(0.01, 0.38), (0.18, 0.45), (0.05, 0.7)], 8, S.flat(BRONZE), at=lp, name="lampcap", closed=False))
        if tier > 0:
            solid(*(sorted((sgn * 8.6, sgn * (WIN - 0.2)))), LEN - 1.0, LEN, z0 - 0.4, z0, ivory(), name="gallery")
            for i in range(int((WIN - 9.2) / 0.8)):
                x = sgn * (9.0 + 0.8 * i)
                stone.append(baluster(A(x, LEN - 0.85, z0), 0.8))
            stone.append(S.boxo((min(sgn * 8.6, sgn * (WIN - 0.2)), -(LEN - 0.7), z0 + 0.8), (max(sgn * 8.6, sgn * (WIN - 0.2)), -(LEN - 1.0), z0 + 0.92), S.flat(S.GOLD), bev=0.0, name="galrail"))
# the door's frame and the moon rose window above it
door = [A(x, LEN - 0.05, z) for (x, z) in cusped(DOOR_W, 0.0, 4.2, lobes=7)]
door = [Vector((p.x, p.y, p.z + 6.3)) for p in door]
stone.append(S.sweep([A(-DOOR_W / 2, LEN - 0.05, 0)] + door + [A(DOOR_W / 2, LEN - 0.05, 0)], [(-0.4, -0.3), (0.4, -0.3), (0.4, 0.3), (-0.4, 0.3)], ivory(), name="doorframe", up=Vector((0, 1, 0))))
rose_c = A(0, LEN - 0.2, 15.6)
for r, wdt in ((3.4, 0.2), (2.4, 0.12), (1.2, 0.1)):
    ring = [rose_c + Vector((math.cos(2 * math.pi * i / 32) * r, 0, math.sin(2 * math.pi * i / 32) * r)) for i in range(32)]
    stone.append(S.sweep(ring, [(-wdt, -wdt), (wdt, -wdt), (wdt, wdt), (-wdt, wdt)], S.flat(S.GOLD), name="rosering", closed=True, up=Vector((0, 1, 0))))
for i in range(16):
    a = 2 * math.pi * i / 16
    d = Vector((math.cos(a), 0, math.sin(a)))
    bmp = bmesh.new()
    p0 = rose_c + d * 1.3
    p1 = rose_c + d * 3.2
    t = Vector((math.cos(a + math.pi / 2), 0, math.sin(a + math.pi / 2)))
    S.quad(bmp, p0 + Vector((0, 0.05, 0)), p1 - t * 0.55 + Vector((0, 0.05, 0)), p1 + Vector((0, 0.05, 0)) + d * 0.1, p1 + t * 0.55 + Vector((0, 0.05, 0)))
    (teal if i % 2 else gold).append(S.glow_obj(bmp))

# ---------------------------------------------------------------------------------------------------------------
# the dome: stepped octagonal rings corbelled in from the walls (each with a band of little arches and stars),
# closing on an oculus over the moon pool
OC = A(0, 38, 0)
rings = [(40.0, H_WALL), (33.0, 22.6), (26.0, 25.0), (19.0, 27.2), (12.5, 29.0), (7.5, TOP - 0.6)]
for k in range(len(rings) - 1):
    (r0, z0), (r1, z1) = rings[k], rings[k + 1]
    # a horizontal ceiling band between two octagons (or the wall's square for the first ring)
    bmd = bmesh.new()
    def octo(r, z, sq=False):
        pts = []
        for i in range(8):
            a = math.pi / 8 + math.pi / 4 * i
            if sq:
                c, s = math.cos(a), math.sin(a)
                m = 1 / max(abs(c), abs(s))
                pts.append(Vector((OC.x + c * r * m, OC.y + s * r * m, z)))
            else:
                pts.append(Vector((OC.x + math.cos(a) * r, OC.y + math.sin(a) * r, z)))
        return pts
    lo = octo(r0, z0, k == 0)
    hi = octo(r1, z0)  # the flat soffit
    hi2 = octo(r1, z1)  # the riser up to the next ring
    for i in range(8):
        j = (i + 1) % 8
        S.quad(bmd, lo[j], lo[i], hi[i], hi[j])
        S.quad(bmd, hi[j], hi[i], hi2[i], hi2[j])
    col = N.mix(PLUM, NIGHT, 0.2 + 0.15 * k)
    stone.append(S.obj(bmd, "domering", lambda p, n, fi, mi, col=col: N.mix(col, ROSE_S, 0.45) if n.z > 0.5 or n.z < -0.5 else N.mix(col, ROSE, 0.35)))
    # gold edge on each ring and stars painted on the soffits
    edge = octo(r1, z0 - 0.05)
    stone.append(S.sweep(edge + [edge[0]], [(-0.08, -0.08), (0.08, -0.08), (0.08, 0.08), (-0.08, 0.08)], S.flat(S.GOLD), name="domegold"))
    # a row of little cusped niches round the ring's riser, each with a gold point of light (a muqarnas hint)
    for i in range(8):
        pa, pb = hi[i], hi[(i + 1) % 8]
        side_len = (pb - pa).length
        nn = max(1, int(side_len / 3.2))
        nrm = Vector(((pa + pb) / 2 - Vector((OC.x, OC.y, z0)))).normalized() * -1
        nrm.z = 0
        nrm.normalize()
        for j in range(nn):
            c = pa + (pb - pa) * ((j + 0.5) / nn)
            if z1 - z0 < 1.2:
                continue
            arch_panel(stone, Vector((c.x, c.y, z0 + 0.25)), nrm, min(1.5, side_len / nn * 0.7), (z1 - z0) * 0.35, (z1 - z0) * 0.3, 0.2, S.flat(N.mix(NIGHT, PLUM, 0.4)), lobes=3, keystone=False)
            dot = Vector((c.x, c.y, z0 + 0.25 + (z1 - z0) * 0.3)) - nrm * 0.15
            bmq = bmesh.new()
            S.quad(bmq, dot + Vector((0, 0, -0.08)), dot + Vector((0.06, 0.06, 0)), dot + Vector((0, 0, 0.08)), dot + Vector((-0.06, -0.06, 0)))
            S.quad(bmq, dot + Vector((-0.06, -0.06, 0.001)), dot + Vector((0, 0, 0.081)), dot + Vector((0.06, 0.06, 0.001)), dot + Vector((0, 0, -0.079)))
            gold.append(S.glow_obj(bmq))
    # gold ribs down the octagon's corners
    for i in range(8):
        stone.append(S.sweep([lo[i], hi[i], hi2[i]], [(-0.09, -0.09), (0.09, -0.09), (0.09, 0.09), (-0.09, 0.09)], S.flat(S.GOLD), name="rib"))
    for s in range(int(r0 * 1.2)):
        a = rr.uniform(0, 2 * math.pi)
        rad = rr.uniform(r1 + 0.6, r0 - 0.6)
        p = Vector((OC.x + math.cos(a) * rad, OC.y + math.sin(a) * rad, z0 - 0.07))
        sz = rr.uniform(0.06, 0.16)
        bms = bmesh.new()
        S.quad(bms, p + Vector((-sz, 0, 0)), p + Vector((0, sz, 0)), p + Vector((sz, 0, 0)), p + Vector((0, -sz, 0)))
        (teal if rr.random() < 0.4 else gold).append(S.glow_obj(bms))
# the oculus rim: a gold lotus ring and the moon beyond (drawn by the game's sky)
ring = [Vector((OC.x + math.cos(2 * math.pi * i / 32) * 7.5, OC.y + math.sin(2 * math.pi * i / 32) * 7.5, TOP - 0.6)) for i in range(32)]
stone.append(S.sweep(ring, [(-0.3, -0.25), (0.3, -0.25), (0.3, 0.25), (-0.3, 0.25)], S.flat(S.GOLD), name="oculusring", closed=True))
teal.append(S.glow_obj(S.strip_arc(OC.x, OC.y, 7.1, 0.25, 0, 2 * math.pi, TOP - 0.9, steps=32)))
# a ring of sixteen carved lotus petals hanging round the oculus
for i in range(16):
    a = 2 * math.pi * i / 16
    d = Vector((math.cos(a), math.sin(a), 0))
    t = Vector((-d.y, d.x, 0))
    base = Vector((OC.x, OC.y, TOP - 0.85)) + d * 7.7
    bmp = bmesh.new()
    q = [base - t * 0.75, base + d * 1.6 + Vector((0, 0, -0.6)) - t * 0.4, base + d * 2.3 + Vector((0, 0, -0.3)), base + d * 1.6 + Vector((0, 0, -0.6)) + t * 0.4, base + t * 0.75]
    vs = [bmp.verts.new(v) for v in q]
    bmp.faces.new(vs)
    ws = [bmp.verts.new(v + Vector((0, 0, 0.04))) for v in q]
    bmp.faces.new(list(reversed(ws)))
    stone.append(S.obj(bmp, "ocpetal", S.flat(N.mix(ROSE_L, S.GOLD, 0.35 if i % 2 else 0.1))))
box(A(0, LEN / 2, TOP + 1.5), (2 * HALF, LEN, 1.0))
# hanging brass lanterns over the basin, each on a long chain from the dome, at different heights and of
# three shapes (a lotus bud, a pierced globe, a tiered pagoda), warm light falling on the water
HANG = [(-13, 27, 6.5, 0), (12, 25, 8.5, 1), (-4, 33, 10.5, 2), (15, 45, 7.0, 2), (-15, 49, 9.0, 1), (5, 53, 6.0, 0), (-9, 41, 12.5, 0), (8, 37, 11.0, 1)]
for (hx, ha, hz, kind) in HANG:
    c = A(hx, ha, hz)
    stone.append(S.boxo((c.x - 0.04, c.y - 0.04, hz + 1.0), (c.x + 0.04, c.y + 0.04, 25.5), S.flat(S.GOLD_D), bev=0.0, name="chain"))
    if kind == 0:
        stone.append(S.lathe([(0.01, 1.05), (0.25, 0.95), (0.55, 0.6), (0.6, 0.1), (0.4, -0.35), (0.1, -0.6), (0.01, -0.75)], 10, S.flat(BRONZE), at=c, name="hbud", closed=False))
        for k in range(5):
            a = 2 * math.pi * k / 5
            gold.append(S.lathe([(0.01, -0.2), (0.1, 0.0), (0.06, 0.25), (0.01, 0.35)], 6, S.flat((1, 1, 1)), at=c + Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.1)), name="hslit", closed=False))
    elif kind == 1:
        stone.append(S.lathe([(0.01, 1.0), (0.2, 0.9), (0.15, 0.75)], 8, S.flat(BRONZE), at=c, name="hcap", closed=False))
        for k in range(6):
            a = math.pi * k / 6
            d = Vector((math.cos(a), math.sin(a), 0))
            hoop = [c + d * math.cos(2 * math.pi * i / 16) * 0.7 + Vector((0, 0, math.sin(2 * math.pi * i / 16) * 0.7)) for i in range(16)]
            stone.append(S.sweep(hoop, [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)], S.flat(S.GOLD), name="hhoop", closed=True))
        gold.append(S.lathe([(0.01, -0.45), (0.4, -0.25), (0.45, 0.1), (0.3, 0.4), (0.01, 0.5)], 10, S.flat((1, 1, 1)), at=c, name="hglobe", closed=False))
    else:
        for (r, z) in ((0.75, 0.6), (0.55, 0.0), (0.4, -0.5)):
            stone.append(S.lathe([(r, z), (r * 0.4, z + 0.3), (0.05, z + 0.42)], 8, S.flat(N.mix(BRONZE, LACQ, 0.3)), at=c, name="hroof", closed=False))
            gold.append(S.lathe([(0.01, z - 0.38), (r * 0.5, z - 0.35), (r * 0.55, z - 0.05), (0.01, z - 0.02)], 8, S.flat((1, 1, 1)), at=c, name="hpane", closed=False))
    lamps.append(c + Vector((0, 0, -0.5)))
anchors["Oculus"] = A(0, 38, TOP)
anchors["Lantern"] = A(0, WATER + 4.0, 38)  # the bottom of the moonbeam (SanctumArt draws it from Oculus to here - 4)
anchors["Lantern"] = Vector((0, -38, WATER + 4.0))

# ---------------------------------------------------------------------------------------------------------------
# the entry: two guardian koi on plinths at the head of the descent, and a stele with the room's riddle
for sgn in (-1, 1):
    q = A(sgn * 4.6, 4.6, 0)
    stone.append(S.boxo((q.x - 1.0, q.y - 1.0, 0.0), (q.x + 1.0, q.y + 1.0, 1.1), pale(), bev=0.08, name="kplinth"))
    box(A(sgn * 4.6, 4.6, 0.55), (2.0, 2.0, 1.1))
    box(A(sgn * 4.6, 4.6, 2.9), (1.3, 1.6, 3.2))  # the leaping koi above it
    stone.append(S.boxo((q.x - 1.1, q.y - 1.1, 1.1), (q.x + 1.1, q.y + 1.1, 1.3), S.flat(S.GOLD_D), bev=0.04, name="kplinthcap"))
    # a koi leaping out of a wave: body arched up, tail high
    body = []
    for i in range(12):
        t = i / 11
        body.append(q + Vector((sgn * 0.5 * math.sin(t * 2.2), -0.6 + 1.2 * t, 1.5 + 2.6 * math.sin(math.pi * t * 0.9))))
    stone.append(S.sweep(body, [(-0.4, -0.3), (0.4, -0.3), (0.45, 0.3), (-0.45, 0.3)], S.cel(IVORY, scale=1.0), name="gkoi", up=Vector((1, 0, 0))))
    for i in (3, 6, 8):
        b = body[i]
        stone.append(S.boxo((b.x - 0.42, b.y - 0.25, b.z - 0.05), (b.x + 0.42, b.y + 0.25, b.z + 0.32), S.flat(KOI_O), bev=0.1, name="gkoipatch"))
    stone.append(S.lathe([(1.0, 1.3), (0.9, 1.55), (0.5, 1.75), (0.3, 1.6)], 12, S.cel(N.rgb(150, 220, 220), scale=2), at=q, name="wave", closed=False))
    gold.append(S.lathe([(0.01, -0.06), (0.1, 0.0), (0.01, 0.06)], 8, S.flat((1, 1, 1)), at=body[-1] + Vector((sgn * 0.42, 0.1, 0.1)), name="gkoieye"))

anchors["Spawn"] = A(0, 3, 0)
anchors["Hint"] = A(0, 2, 2)
for i, at in enumerate(lamps):
    anchors["Lamp%d" % (i + 1)] = at


# ---------------------------------------------------------------------------------------------------------------
# the moving parts, built in their own frames: the tide wheels (axle along x at the origin) and the lotus pads
def tide_wheel(style):
    """One tide wheel, axle along x through the origin, radius about 5.2: rims, spokes, a hub, paddles or cups,
    each style its own; a glowing marker on the rim shows which way it stands."""
    st, gl = [], []
    R = 5.2
    W = 0.8  # half width (along x)
    if style == 1:
        rim_col, spoke_col, acc = LACQ, N.mix(LACQ, INK, 0.3), S.GOLD
        nsp = 12
    elif style == 2:
        rim_col, spoke_col, acc = JADE, N.mix(JADE, INK, 0.35), BRONZE
        nsp = 10
    else:
        rim_col, spoke_col, acc = INK, N.mix(INK, NIGHT, 0.2), SILVER
        nsp = 8

    def ringx(r, x, n=40):
        return [Vector((x, math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r)) for i in range(n)]

    for x in (-W, W):
        st.append(S.sweep(ringx(R, x), [(-0.16, -0.32), (0.16, -0.32), (0.16, 0.32), (-0.16, 0.32)], S.cel(rim_col, scale=2), name="rim", closed=True, up=Vector((1, 0, 0))))
        st.append(S.sweep(ringx(R - 0.45, x), [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(acc), name="rimline", closed=True, up=Vector((1, 0, 0))))
        st.append(S.sweep(ringx(R * 0.55, x, 28), [(-0.12, -0.18), (0.12, -0.18), (0.12, 0.18), (-0.12, 0.18)], S.cel(rim_col, scale=2), name="midring", closed=True, up=Vector((1, 0, 0))))
        # spokes
        for i in range(nsp):
            a = 2 * math.pi * i / nsp
            if style == 3:
                # crescent wheel: spokes in a star, each from the hub to a point between two rim joints
                a2 = a + math.pi / nsp
                p0 = Vector((x, math.cos(a) * 0.9, math.sin(a) * 0.9))
                p1 = Vector((x, math.cos(a2) * (R - 0.2), math.sin(a2) * (R - 0.2)))
            else:
                p0 = Vector((x, math.cos(a) * 0.9, math.sin(a) * 0.9))
                p1 = Vector((x, math.cos(a) * (R - 0.2), math.sin(a) * (R - 0.2)))
            st.append(S.sweep([p0, p1], [(-0.13, -0.13), (0.13, -0.13), (0.13, 0.13), (-0.13, 0.13)], S.cel(spoke_col, scale=2), name="spoke", up=Vector((1, 0, 0))))
    # the hub: a drum along the axle with a rosette on each face
    hub = S.lathe([(0.01, -1.4), (0.5, -1.4), (0.9, -1.1), (0.95, 1.1), (0.5, 1.4), (0.01, 1.4)], 16, S.cel(acc, scale=1.5), name="hub", closed=False)
    hub.rotation_euler = (0, math.pi / 2, 0)
    st.append(hub)
    for x in (-1.42, 1.42):
        s = 1 if x > 0 else -1
        if style == 1:
            # a lotus rosette: eight petals round a glowing seed head
            for i in range(8):
                a = 2 * math.pi * i / 8
                d = Vector((0, math.cos(a), math.sin(a)))
                t = Vector((0, -d.z, d.y))
                bmp = bmesh.new()
                q = [Vector((x, 0, 0)) + d * 0.15, Vector((x + s * 0.12, 0, 0)) + d * 0.55 + t * 0.2, Vector((x + s * 0.05, 0, 0)) + d * 0.85, Vector((x + s * 0.12, 0, 0)) + d * 0.55 - t * 0.2]
                S.quad(bmp, *(q if s > 0 else list(reversed(q))))
                st.append(S.obj(bmp, "rosepetal", S.flat(LOTUS_P)))
            gl.append(S.glow_obj(S.strip_arc(0, 0, 0.2, 0.2, 0, 2 * math.pi, 0, steps=12)))
            gl[-1].rotation_euler = (0, math.pi / 2, 0)
            gl[-1].location = (x + s * 0.03, 0, 0)
        elif style == 2:
            # two koi chasing round the hub (a yin-yang of fish): two curled glowing comma shapes
            for f in (0, math.pi):
                bmk = bmesh.new()
                pts_o, pts_i = [], []
                for i in range(10):
                    t = i / 9
                    a = f + t * math.pi * 1.1
                    r = 0.25 + 0.55 * t
                    w = 0.18 * math.sin(math.pi * t) + 0.04
                    pts_o.append(Vector((x + s * 0.04, math.cos(a) * (r + w), math.sin(a) * (r + w))))
                    pts_i.append(Vector((x + s * 0.04, math.cos(a) * (r - w), math.sin(a) * (r - w))))
                for i in range(9):
                    q = [pts_i[i], pts_i[i + 1], pts_o[i + 1], pts_o[i]]
                    S.quad(bmk, *(q if s > 0 else list(reversed(q))))
                gl.append(S.glow_obj(bmk))
        else:
            # a full moon disc in silver with a glowing crescent cut into it
            disc = [Vector((x + s * 0.02, math.cos(2 * math.pi * i / 20) * 0.8, math.sin(2 * math.pi * i / 20) * 0.8)) for i in range(20)]
            bmc = bmesh.new()
            cv = bmc.verts.new(Vector((x + s * 0.02, 0, 0)))
            vs = [bmc.verts.new(p) for p in disc]
            for i in range(20):
                f = (cv, vs[i], vs[(i + 1) % 20])
                bmc.faces.new(f if s > 0 else tuple(reversed(f)))
            st.append(S.obj(bmc, "moondisc", S.flat(SILVER)))
            bmg = bmesh.new()
            n = 14
            outer = [Vector((x + s * 0.05, math.cos(math.pi / 2 + math.pi * i / n) * 0.62, math.sin(math.pi / 2 + math.pi * i / n) * 0.62)) for i in range(n + 1)]
            inner = [Vector((x + s * 0.05, math.cos(math.pi / 2 + math.pi * i / n) * 0.46 + 0.2, math.sin(math.pi / 2 + math.pi * i / n) * 0.5)) for i in range(n + 1)]
            for i in range(n):
                q = [outer[i], outer[i + 1], inner[i + 1], inner[i]]
                S.quad(bmg, *(q if s < 0 else list(reversed(q))))
            gl.append(S.glow_obj(bmg))
    # paddles / cups between the rims
    npad = 16 if style == 1 else (14 if style == 2 else 12)
    for i in range(npad):
        a = 2 * math.pi * i / npad
        d = Vector((0, math.cos(a), math.sin(a)))
        t = Vector((0, -d.z, d.y))
        if style == 1:
            # lotus cups: a half bowl (lathe turned to face along the rim) in pink, a gold lip
            c = d * (R + 0.2)
            cup = S.lathe([(0.01, -0.45), (0.3, -0.38), (0.46, -0.08), (0.5, 0.12), (0.44, 0.16)], 10, lambda p, n, fi, mi: N.mix(N.rgb(236, 140, 176), N.rgb(255, 214, 230), max(0.0, n.z) * 0.7), name="cup", closed=False)
            ang = math.atan2(t.z, t.y)
            cup.rotation_euler = (ang - math.pi / 2, 0, 0)
            cup.location = c
            st.append(cup)
        elif style == 2:
            # koi-fin paddles: a curved fan between the rims, bronze ribs on it
            bmf = bmesh.new()
            base = d * (R - 0.3)
            tip = d * (R + 0.9) + t * 0.5
            q = [base + Vector((-W, 0, 0)), base + Vector((W, 0, 0)), tip + Vector((W * 0.7, 0, 0)), tip + Vector((-W * 0.7, 0, 0))]
            S.quad(bmf, *q)
            S.quad(bmf, *[p + t * 0.04 for p in reversed(q)])
            st.append(S.obj(bmf, "fin", S.cel(N.mix(JADE, TEAL_S, 0.3), scale=1)))
            st.append(S.sweep([base, tip], [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(BRONZE), name="finrib", up=Vector((1, 0, 0))))
        else:
            # silver crescent paddles
            bmc = bmesh.new()
            n = 8
            c = d * (R + 0.35)
            outer = [c + Vector((math.cos(math.pi / 2 + math.pi * k / n) * 0.9, 0, 0)) + d * math.sin(math.pi / 2 + math.pi * k / n) * 0.0 + t * math.sin(math.pi * k / n) * 0.55 for k in range(n + 1)]
            inner = [c + Vector((math.cos(math.pi / 2 + math.pi * k / n) * 0.75, 0, 0)) + t * math.sin(math.pi * k / n) * 0.28 for k in range(n + 1)]
            for k in range(n):
                S.quad(bmc, outer[k], outer[k + 1], inner[k + 1], inner[k])
                S.quad(bmc, inner[k] + d * 0.05, inner[k + 1] + d * 0.05, outer[k + 1] + d * 0.05, outer[k] + d * 0.05)
            st.append(S.obj(bmc, "crescentpad", S.flat(SILVER)))
    # rim studs and the position marker: a glowing bead at the top of the outer rim face
    for x in (-W - 0.17, W + 0.17):
        s = 1 if x > 0 else -1
        for i in range(nsp * 2):
            a = 2 * math.pi * (i + 0.5) / (nsp * 2)
            p = Vector((x, math.cos(a) * R, math.sin(a) * R))
            st.append(S.boxo((p.x - 0.05, p.y - 0.09, p.z - 0.09), (p.x + 0.05, p.y + 0.09, p.z + 0.09), S.flat(acc), bev=0.02, name="stud"))
        mk = Vector((x + s * 0.06, 0, R))
        bmk = bmesh.new()
        S.quad(bmk, *([mk + Vector((0, -0.35, -0.35)), mk + Vector((0, 0.35, -0.35)), mk + Vector((0, 0.35, 0.35)), mk + Vector((0, -0.35, 0.35))] if s > 0 else [mk + Vector((0, -0.35, 0.35)), mk + Vector((0, 0.35, 0.35)), mk + Vector((0, 0.35, -0.35)), mk + Vector((0, -0.35, -0.35))]))
        gl.append(S.glow_obj(bmk))
    return st, gl


def wheel_frame(wx, wa, side):
    """The static part of a wheel: a pier in the water on the far side, a gearbox at the terrace edge, the crank
    capstan on the terrace, four moon-phase glyphs round the bearing (new, crescent, half, full), and the axle."""
    inward = -side  # toward the basin's middle
    pier_x = wx + inward * 2.1
    stone.append(S.lathe([(0.75, BOTTOM), (0.7, WATER - 0.5), (0.85, WATER + 0.2), (0.6, WATER + 0.5), (0.5, WATER + 0.9), (0.62, WATER + 1.1)], 10, pale(2), at=A(pier_x, wa, 0), name="pier", closed=False))
    stone.append(S.lathe([(0.62, WATER + 1.1), (0.75, WATER + 1.4), (0.3, WATER + 1.6)], 10, S.flat(BRONZE), at=A(pier_x, wa, 0), name="bearing", closed=False))
    box(A(pier_x, wa, (BOTTOM + WATER + 1.6) / 2), (1.2, 1.2, WATER + 1.6 - BOTTOM))
    # the gearbox: a carved block on the terrace edge with a bronze drum, linked to the crank
    gx = side * (bx1 + 0.9)
    solid(gx - 0.9, gx + 0.9, wa - 1.3, wa + 1.3, LOW, LOW + 1.8, pale(2), name="gearbox")
    stone.append(S.boxo((gx - 1.0, -(wa + 1.4), LOW + 1.8), (gx + 1.0, -(wa - 1.4), LOW + 2.0), S.flat(S.GOLD_D), bev=0.03, name="gearcap"))
    drum = S.lathe([(0.01, -1.0), (0.8, -1.0), (0.9, -0.8), (0.9, 0.8), (0.8, 1.0), (0.01, 1.0)], 14, S.flat(BRONZE), name="drum", closed=False)
    drum.rotation_euler = (0, math.pi / 2, 0)
    drum.location = A(gx, wa, WATER + 0.0)
    stone.append(drum)
    # a toothed bronze gear round the drum, and the gearbox's faces carved with cusped panels and a lotus cornice
    gc = A(gx - side * 0.95, wa, WATER + 0.0)
    for k in range(18):
        a = 2 * math.pi * k / 18
        tp = gc + Vector((0, math.cos(a) * 1.25, math.sin(a) * 1.25))
        if tp.z > LOW + 1.7:
            continue
        stone.append(S.boxo((tp.x - 0.12, tp.y - 0.13, tp.z - 0.13), (tp.x + 0.12, tp.y + 0.13, tp.z + 0.13), S.flat(S.GOLD_D), bev=0.03, name="tooth"))
    ringg = [gc + Vector((0, math.cos(2 * math.pi * k / 24) * 1.05, math.sin(2 * math.pi * k / 24) * 1.05)) for k in range(24)]
    stone.append(S.sweep(ringg, [(-0.1, -0.12), (0.1, -0.12), (0.1, 0.12), (-0.1, 0.12)], S.flat(BRONZE), name="gearring", closed=True, up=Vector((1, 0, 0))))
    for fa in (-1, 1):
        arch_panel(stone, A(gx, wa + fa * 1.3, LOW + 0.2), Vector((0, fa, 0)) * -1 if False else Vector((0, -fa, 0)), 1.1, 0.7, 0.7, 0.12, S.flat(PLUM), lobes=3, keystone=False)
    for k in range(7):
        q = A(gx, wa - 1.2 + 0.4 * k, LOW + 1.95)
        stone.append(S.lathe([(0.17, 0.0), (0.2, 0.08), (0.08, 0.2), (0.01, 0.26)], 6, S.cel(ROSE_L, scale=1), at=q, name="gearlotus", closed=False))
    # the axle from the pier through the hub to the gearbox
    stone.append(S.sweep([A(pier_x, wa, WATER), A(gx, wa, WATER)], [(-0.22, -0.22), (0.22, -0.22), (0.22, 0.22), (-0.22, 0.22)], S.flat(N.mix(BRONZE, INK, 0.3)), name="axle", up=Vector((0, 0, 1))))
    # moon-phase glyphs on the gearbox's face toward the wheel: new, crescent, half, full, one per quarter turn
    fx = gx - side * 0.92
    for k in range(4):
        gc = A(fx, wa - 0.9 + 0.6 * k, LOW + 1.15)
        rim = [gc + Vector((0, math.cos(2 * math.pi * i / 16) * 0.22, math.sin(2 * math.pi * i / 16) * 0.22)) for i in range(16)]
        stone.append(S.sweep(rim, [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)], S.flat(S.GOLD), name="phasering", closed=True, up=Vector((1, 0, 0))))
        if k == 0:
            continue
        bmp = bmesh.new()
        n = 10
        frac = (0.65, 0.0, -1.0)[k - 1]  # how far the dark edge sits across the disc: crescent, half, full
        outer = [gc + Vector((-side * 0.02, -math.cos(math.pi / 2 + math.pi * i / n) * 0.2, math.sin(math.pi / 2 + math.pi * i / n) * 0.2)) for i in range(n + 1)]
        inner = [gc + Vector((-side * 0.02, -math.cos(math.pi / 2 + math.pi * i / n) * 0.2 * frac, math.sin(math.pi / 2 + math.pi * i / n) * 0.2)) for i in range(n + 1)]
        for i in range(n):
            q = [outer[i], outer[i + 1], inner[i + 1], inner[i]]
            S.quad(bmp, *q)
            S.quad(bmp, *reversed(q))
        teal.append(S.glow_obj(bmp))
    # the crank: a capstan on the terrace with four spokes, a lotus-topped post
    cx = side * (bx1 + 2.7)
    q = A(cx, wa, LOW)
    stone.append(S.lathe([(0.95, 0.0), (0.95, 0.25), (0.7, 0.4), (0.45, 0.45)], 12, pale(2), at=q, name="capbase", closed=False))
    stone.append(S.lathe([(0.45, 0.45), (0.4, 1.0), (0.55, 1.1), (0.55, 1.4), (0.35, 1.5)], 12, S.flat(BRONZE), at=q, name="capdrum", closed=False))
    for k in range(4):
        a = math.pi / 4 + math.pi / 2 * k
        d = Vector((math.cos(a), math.sin(a), 0))
        stone.append(S.sweep([q + Vector((0, 0, 1.25)) + d * 0.5, q + Vector((0, 0, 1.25)) + d * 1.35], [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], S.flat(N.mix(BRONZE, INK, 0.2)), name="capspoke"))
        stone.append(S.lathe([(0.01, -0.12), (0.09, -0.06), (0.09, 0.06), (0.01, 0.12)], 8, S.flat(S.GOLD), at=q + Vector((0, 0, 1.25)) + d * 1.4, name="capknob"))
    stone.append(S.lathe([(0.35, 1.5), (0.45, 1.7), (0.3, 1.9), (0.01, 2.1)], 10, S.cel(LOTUS_P, scale=2), at=q, name="caplotus", closed=False))
    boxes.extend(S.disk_boxes(q.x, q.y, 0.9, LOW, LOW + 1.5, n=3))
    teal.append(S.glow_obj(S.strip_arc(q.x, q.y, 1.15, 0.08, 0, 2 * math.pi, LOW + 0.06, steps=20)))
    return A(cx, wa, LOW)


for i, (wx, wa, side) in enumerate(WHEELS):
    anchors["Wheel%d" % (i + 1)] = A(wx, wa, WATER)
    anchors["Crank%d" % (i + 1)] = wheel_frame(wx, wa, side)


def lotus_pad(flower):
    """A walkable lotus pad, centred at the origin with its top at 0: a notched disc, radius 1.7, its edge turned up,
    veins painted in, a glowing rim underneath (the client shows it when the pad has sunk)."""
    st, gl = [], []
    R = 1.7
    notch = 0.42
    bm = bmesh.new()
    n = 28
    a0 = notch / 2
    top_c = bm.verts.new((0, 0, 0.02))
    ring_in, ring_out, ring_lip, ring_bot = [], [], [], []
    for i in range(n + 1):
        a = a0 + (2 * math.pi - notch) * i / n
        ring_in.append(bm.verts.new((math.cos(a) * R * 0.85, math.sin(a) * R * 0.85, 0.0)))
        ring_out.append(bm.verts.new((math.cos(a) * R, math.sin(a) * R, 0.06)))
        ring_lip.append(bm.verts.new((math.cos(a) * R * 1.02, math.sin(a) * R * 1.02, -0.12)))
        ring_bot.append(bm.verts.new((math.cos(a) * R * 0.8, math.sin(a) * R * 0.8, -0.3)))
    bot_c = bm.verts.new((0, 0, -0.3))
    for i in range(n):
        bm.faces.new((top_c, ring_in[i], ring_in[i + 1]))
        bm.faces.new((ring_in[i], ring_out[i], ring_out[i + 1], ring_in[i + 1]))
        bm.faces.new((ring_out[i], ring_lip[i], ring_lip[i + 1], ring_out[i + 1]))
        bm.faces.new((ring_lip[i], ring_bot[i], ring_bot[i + 1], ring_lip[i + 1]))
        bm.faces.new((bot_c, ring_bot[i + 1], ring_bot[i]))
    # the notch's two faces
    for (k, rev) in ((0, False), (n, True)):
        f = (top_c, bot_c, ring_bot[k], ring_lip[k], ring_out[k], ring_in[k])
        bm.faces.new(tuple(reversed(f)) if rev else f)

    def pad_col(p, nn, fi, mi):
        r = math.hypot(p.x, p.y)
        a = math.atan2(p.y, p.x)
        vein = abs(math.sin(a * 9)) < 0.08 and r > 0.15
        c = N.mix(LOTUS_G, N.rgb(110, 176, 140), max(0.0, nn.z) * (0.4 + 0.3 * math.sin(a * 2.0 + r)))
        if vein:
            c = N.mix(c, N.rgb(170, 220, 170), 0.5)
        if r > R * 0.92:
            c = N.mix(c, N.rgb(190, 90, 110), 0.4)  # the pink-flushed edge of a young pad
        if nn.z < -0.3:
            c = N.mix(c, TEAL_D, 0.5)
        return c
    st.append(S.obj(bm, "lotuspad", pad_col))
    gl.append(S.glow_obj(S.strip_arc(0, 0, R * 0.9, 0.1, notch, 2 * math.pi, -0.31, steps=24)))
    if flower:
        fc = Vector((0.75, -0.55, 0.0))
        for ring, (nn, ln, lift) in enumerate(((8, 0.55, 0.55), (6, 0.42, 1.0))):
            for i in range(nn):
                a = 2 * math.pi * (i + 0.5 * ring) / nn
                d = Vector((math.cos(a), math.sin(a), 0))
                t = Vector((-d.y, d.x, 0))
                base = fc + d * 0.06
                tip = fc + d * ln + Vector((0, 0, ln * lift))
                mid = base + d * ln * 0.5 + Vector((0, 0, ln * lift * 0.4))
                bmp = bmesh.new()
                vs = [bmp.verts.new(base - t * 0.1), bmp.verts.new(mid + t * 0.18), bmp.verts.new(tip), bmp.verts.new(mid - t * 0.18), bmp.verts.new(base + t * 0.1)]
                bmp.faces.new((vs[0], vs[1], vs[2]))
                bmp.faces.new((vs[0], vs[2], vs[3]))
                ws = [bmp.verts.new(v.co - Vector((0, 0, 0.03))) for v in vs[:4]]
                bmp.faces.new((ws[2], ws[1], ws[0]))
                bmp.faces.new((ws[3], ws[2], ws[0]))
                st.append(S.obj(bmp, "padpetal", S.flat(N.mix(LOTUS_P, ROSE_S, 0.18 * ring))))
        gl.append(S.lathe([(0.01, 0.0), (0.14, 0.05), (0.11, 0.2), (0.01, 0.24)], 8, S.flat((1, 1, 1)), at=fc, name="padheart", closed=False))
    else:
        # a closed bud on a short stem at the notch
        bc = Vector((1.05, 0.0, 0.0))
        st.append(S.lathe([(0.01, 0.0), (0.14, 0.15), (0.17, 0.4), (0.1, 0.62), (0.01, 0.78)], 8, S.cel(LOTUS_P, scale=1), at=bc, name="bud", closed=False))
    return st, gl


def pad_spots():
    """Every pad position the puzzle can raise: {(band, x, along)} for all four positions of each wheel."""
    spots = {}
    band_len = (ba1 - ba0) / 3
    for b, table in enumerate(BANDS):
        for p, (li, lo) in enumerate(table):
            for j in range(PADS):
                t = j / (PADS - 1)
                x = LANES[li] + (LANES[lo] - LANES[li]) * t
                along = ba0 + band_len * b + band_len * (j + 0.5) / PADS
                key = (b, round(x, 2), round(along, 2))
                spots.setdefault(key, set()).add(p)
    return spots


print("objects", len(stone), "teal", len(teal), "gold", len(gold), "boxes", len(boxes))
if "stats" in args:
    agg = {}
    for ob in stone:
        nm = ob.name.split(".")[0]
        n = sum(len(pl.vertices) - 2 for pl in ob.data.polygons)
        a = agg.setdefault(nm, [0, 0])
        a[0] += 1
        a[1] += n
    tot = sum(v[1] for v in agg.values())
    print("TOTAL TRIS", tot)
    for nm, (c, n) in sorted(agg.items(), key=lambda kv: -kv[1][1])[:25]:
        print("STAT %-14s %5d objs %7d tris" % (nm, c, n))
with open(os.path.join(outdir, "cistern_spots.txt"), "w") as f:
    for (b, x, along), ps in sorted(pad_spots().items()):
        f.write("%d %.2f %.2f %s\n" % (b, x, along, ",".join(str(p) for p in sorted(ps))))

if meshdir:
    S.export_set(meshdir, "SetCistern", stone, {"Teal": teal, "Gold": gold}, boxes, anchors)
    for style in (1, 2, 3):
        st, gl = tide_wheel(style)
        S.export_set(meshdir, "CisternWheel%d" % style, st, {"Teal": gl}, [], {})
    for (nm, fl) in (("CisternPadA", True), ("CisternPadB", False)):
        st, gl = lotus_pad(fl)
        S.export_set(meshdir, nm, st, {"Teal": gl}, [], {})

if do_render:
    # the wheels in place (turned to the solution), and the solved path of pads risen
    wheel_obs = []
    for i, (wx, wa, side) in enumerate(WHEELS):
        st, gl = tide_wheel(i + 1)
        c = A(wx, wa, WATER)
        for ob in st + gl:
            ob.rotation_euler.x += SOLUTION[i] * math.pi / 2
            ob.location = Vector(ob.location)
            mw = ob.matrix_world.copy()
        from mathutils import Matrix
        for ob in st + gl:
            ob.matrix_world = Matrix.Translation(c) @ Matrix.Rotation(SOLUTION[i] * math.pi / 2, 4, "X") @ ob.matrix_world
        stone.extend(st)
        teal.extend(gl)
    from mathutils import Matrix
    band_len = (ba1 - ba0) / 3
    k = 0
    for b, table in enumerate(BANDS):
        li, lo = table[SOLUTION[b]]
        for j in range(PADS):
            t = j / (PADS - 1)
            x = LANES[li] + (LANES[lo] - LANES[li]) * t
            along = ba0 + band_len * b + band_len * (j + 0.5) / PADS
            st, gl = lotus_pad(k % 3 == 0)
            k += 1
            for ob in st + gl:
                ob.matrix_world = Matrix.Translation(A(x, along, WATER + 0.75)) @ Matrix.Rotation(rr.uniform(0, 6.28), 4, "Z") @ ob.matrix_world
            stone.extend(st)
            teal.extend(gl)
    lights = []
    for at in lamps:
        lights.append(((at.x, at.y, at.z), (1.0, 0.75, 0.45), 260, 0.4))
    for m in spouts:
        lights.append(((m.x, m.y, m.z - 1), (0.45, 1.0, 0.9), 140, 0.5))
    oc = anchors["Oculus"]
    lights.append(((oc.x, oc.y, WATER + 6), (0.65, 0.85, 1.0), 2400, 3.0))
    for along in (10, 30, 50, 70):
        q = A(0, along, 24)
        lights.append(((q.x, q.y, q.z), (0.7, 0.72, 1.0), 2600, 8.0))
    for sgn in (-1, 1):
        q = A(sgn * 31, 60.5, 2)
        lights.append(((q.x, q.y, q.z), (0.4, 1.0, 0.9), 700, 1.0))
    views = [
        ("reveal", A(0, 1.5, 5.2), A(0, 40, -6)),
        ("terrace", A(-24.5, 14, -3.5), A(8, 46, -5)),
        ("wheel", A(-26, 15, -2.5), A(-20, 26, -6.5)),
        ("gate", A(-6, 44, -4.0), A(5, 62, -2)),
        ("high", A(30, 2, 14), A(-4, 50, -6)),
        ("north", A(0, 78, 2.5), A(0, 30, -6)),
        ("east", A(36, 30, 1.8), A(10, 44, -4)),
        ("dome", A(0, 30, -5), A(0, 40, 30)),
        ("falls", A(-4, 46, -4.5), A(-24, 60, 3)),
    ]
    S.render_set(stone, {"teal": (teal, (0.4, 1.0, 0.86)), "gold": (gold, (1.0, 0.74, 0.4))}, outdir, "cistern", views, lights=lights, world=0.7)
