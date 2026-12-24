"""Bridge of Lanterns: the Moonwell Sanctum's Gallery, v2 (DUNGEON.md "Redesign v2").

A long white bridge on pointed-arch piers crosses a sunken water garden of still, moonlit water: lotus pads and
glowing lotus flowers float below, crescent moons hang from a ribbed starry vault, and tall lattice moon windows
look out into the night. Eight side bays carry stone lantern towers with curved pagoda roofs: the eight lanterns
the party lights against the Hollowmasks (anchors Sconce1..8; the client draws their flames). Whoever falls off
lands in waist-deep water and climbs out by the stairs at any bay, so the drop is drama, not a death.
Footprint 48 x 112 (x -24..24, along 0..112), bridge deck at 0, water floor at -4.

    blender -b -P tools/blender/room_bridge.py -- <outdir> [render] [export <meshdir>]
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
HALF, LEN = 24.0, 112.0
WALL_IN = 23.4  # inner face of the side walls
FLOOR = -4.0  # the water garden's floor (walkable)
WATER = -3.3  # the water's surface (art only)
DECK = 6.0  # half width of the bridge deck
END = 8.0  # end terraces: along 0..END and LEN-END..LEN, full width
H_WALL = 20.0
H_VAULT = 31.0
BAYS = (20.0, 44.0, 68.0, 92.0)  # along: side bays (both sides) with lantern towers
BAY_X = 12.5  # bay centre's distance from the bridge's axis
BAY_R = 5.6
PIERS = (24.0 - 8, 32.0, 56.0, 80.0, 96.0)
DOOR_W, DOOR_SPRING, DOOR_RISE = 15.0, 9.0, 5.0  # the doorways at each end (the halls are 16 wide)

stone, cyan, warm, boxes = [], [], [], []
anchors = {}
WATER_C = N.rgb(96, 146, 212)
WATER_D = N.rgb(48, 70, 140)
WATER_S = N.rgb(150, 190, 240)
LOTUS_G = N.rgb(70, 120, 132)
LOTUS_P = N.rgb(236, 214, 240)
rr = random.Random(11)


def box(c, size, yaw=0.0):
    boxes.append((c, Vector(size), yaw))


# --- the water garden: dark tiled floor, the still water above it ----------------------------------------------
stone.append(S.boxo(A(-WALL_IN, LEN - END, FLOOR - 0.6)[:] if False else (-WALL_IN, -(LEN - END), FLOOR - 0.6), (WALL_IN, -END, FLOOR), S.cel(S.INDIGO, scale=8), bev=0.0, name="poolfloor"))
box(A(0, LEN / 2, FLOOR - 0.5), (2 * HALF, LEN, 1.0))
# deep blue water, darker away from the bridge, a faint moon sheen down the middle
def water_col(p, n, fi, mi):
    # deep blue, darker toward the walls; a pale moon sheen in bands that drift along the room
    c = N.mix(WATER_C, WATER_D, min(1, abs(p.x) / WALL_IN) ** 0.8)
    sheen = max(0, math.sin(p.y * 0.55 + math.sin(p.x * 0.4) * 1.2)) ** 6 * (1 - min(1, abs(p.x) / WALL_IN))
    return N.mix(c, WATER_S, sheen * 0.6)


NX, NY = 24, 56
bm = bmesh.new()
grid = [[bm.verts.new(A(-WALL_IN + 2 * WALL_IN * i / NX, END + (LEN - 2 * END) * j / NY, WATER)) for i in range(NX + 1)] for j in range(NY + 1)]
for j in range(NY):
    for i in range(NX):
        bm.faces.new((grid[j][i + 1], grid[j][i], grid[j + 1][i], grid[j + 1][i + 1]))
stone.append(S.obj(bm, "water", water_col))
for (r, z) in ((0.9, 0), (0.6, 0)):
    pass

# ripple rings and lotus flowers glowing on the water
lotus_spots = []
for k in range(26):
    side = -1 if k % 2 == 0 else 1
    x = side * rr.uniform(DECK + 1.5, WALL_IN - 1.5)
    along = rr.uniform(END + 2, LEN - END - 2)
    if any(abs(along - b) < BAY_R + 1.5 and abs(abs(x) - BAY_X) < BAY_R + 1.5 for b in BAYS):
        continue
    lotus_spots.append((x, along))
for (x, along) in lotus_spots:
    c = A(x, along, WATER + 0.02)
    # the pad: a notched disc in deep teal
    r = rr.uniform(0.8, 1.4)
    notch = rr.uniform(0, 2 * math.pi)
    stone.append(S.sector(c.x, c.y, 0.05, r, notch + 0.35, notch + 2 * math.pi - 0.05, WATER + 0.02, WATER + 0.08, S.cel(LOTUS_G, scale=2), bev=0.0, steps=14, name="pad"))
    if rr.random() < 0.6:
        # the flower: two rings of pointed petals round a glowing heart
        fc = c + Vector((rr.uniform(-0.3, 0.3), rr.uniform(-0.3, 0.3), 0.08))
        for ring, (n, ln, lift) in enumerate(((6, 0.55, 0.55), (6, 0.42, 0.85))):
            for i in range(n):
                a = 2 * math.pi * (i + 0.5 * ring) / n
                d = Vector((math.cos(a), math.sin(a), 0))
                t = Vector((-d.y, d.x, 0))
                base = fc + d * 0.08
                tip = fc + d * ln + Vector((0, 0, ln * lift))
                bmp = bmesh.new()
                vs = [bmp.verts.new(base - t * 0.12), bmp.verts.new(base + d * ln * 0.5 + t * 0.2 + Vector((0, 0, ln * lift * 0.4))), bmp.verts.new(tip), bmp.verts.new(base + d * ln * 0.5 - t * 0.2 + Vector((0, 0, ln * lift * 0.4))), bmp.verts.new(base + t * 0.12)]
                bmp.faces.new((vs[0], vs[1], vs[2]))
                bmp.faces.new((vs[0], vs[2], vs[3]))
                # the underside: its own vertices a hair below, so the petal shows from both sides
                ws = [bmp.verts.new(v.co - Vector((0, 0, 0.03))) for v in vs[:4]]
                bmp.faces.new((ws[2], ws[1], ws[0]))
                bmp.faces.new((ws[3], ws[2], ws[0]))
                stone.append(S.obj(bmp, "petal", S.flat(N.mix(LOTUS_P, S.LAV, 0.25 * ring))))
        cyan.append(S.lathe([(0.01, 0.0), (0.16, 0.06), (0.12, 0.22), (0.01, 0.26)], 8, S.flat((1, 1, 1)), at=fc, name="lotusheart", closed=False))
    # a faint ring of light on the water round some pads
    if rr.random() < 0.45:
        cyan.append(S.glow_obj(S.strip_arc(c.x, c.y, r + rr.uniform(0.5, 1.2), 0.06, 0, 2 * math.pi, WATER + 0.03, steps=24)))

# --- end terraces: full-width stone platforms at each door, edged with balustrades ------------------------------
for (a0, a1) in ((0.0, END), (LEN - END, LEN)):
    stone.append(S.boxo((-WALL_IN, -a1, FLOOR - 0.2), (WALL_IN, -a0, 0.0), S.cel(S.PALE, scale=6), bev=0.06, name="terrace"))
    # paving: a lighter course of slabs on top
    for i in range(12):
        x0 = -WALL_IN + 2 * WALL_IN * i / 12
        stone.append(S.boxo((x0 + 0.04, -a1 + 0.04, -0.02), (x0 + 2 * WALL_IN / 12 - 0.04, -a0 - 0.04, 0.04), S.cel(S.WHITE if i % 2 else N.mix(S.WHITE, S.LAV, 0.15), scale=4), bev=0.03, name="pave"))
    box(A(0, (a0 + a1) / 2 + (0.175 if a0 == 0 else -0.175), (FLOOR + 0.0) / 2), (2 * WALL_IN, a1 - a0 + 0.35, -FLOOR))
    # the water edge: a gold-capped coping and a balustrade either side of the bridge
    edge = a1 if a0 == 0 else a0
    stone.append(S.boxo((-WALL_IN, -edge - 0.35, -0.2), (WALL_IN, -edge + 0.35, 0.18), S.cel(S.WHITE, scale=3), bev=0.05, name="coping"))
    cyan.append(S.glow_obj((lambda bmq: (S.quad(bmq, A(-WALL_IN, edge, FLOOR + 0.6) + Vector((0, 0.38 if a0 == 0 else -0.38, 0)), A(WALL_IN, edge, FLOOR + 0.6) + Vector((0, 0.38 if a0 == 0 else -0.38, 0)), A(WALL_IN, edge, FLOOR + 0.75) + Vector((0, 0.38 if a0 == 0 else -0.38, 0)), A(-WALL_IN, edge, FLOOR + 0.75) + Vector((0, 0.38 if a0 == 0 else -0.38, 0))), bmq)[1])(bmesh.new())))


def baluster(at, h=1.0):
    return S.lathe([(0.13, 0.0), (0.13, 0.12), (0.08, 0.2), (0.15, 0.45), (0.07, 0.78), (0.11, 0.86), (0.11, h)], 6, S.cel(S.WHITE, scale=2), at=at, name="baluster", closed=False)


def post(at, h=1.5):
    parts = [S.boxo((at.x - 0.28, at.y - 0.28, at.z), (at.x + 0.28, at.y + 0.28, at.z + h - 0.25), S.cel(S.WHITE, scale=2), bev=0.05, name="post")]
    # a lotus-bud finial with a gold band
    parts.append(S.lathe([(0.3, h - 0.25), (0.3, h - 0.17), (0.2, h - 0.1)], 8, S.flat(S.GOLD), at=Vector((at.x, at.y, at.z)), name="postband"))
    parts.append(S.lathe([(0.2, h - 0.1), (0.24, h + 0.05), (0.16, h + 0.3), (0.01, h + 0.48)], 8, S.cel(S.PALE, scale=2), at=Vector((at.x, at.y, at.z)), name="bud", closed=False))
    return parts


def balustrade_line(p0, p1, z=0.0, rail_h=1.05, posts_every=4.0):
    """Balusters and posts from p0 to p1 (Blender XY points) on a base at height z, a rail on top, with collision."""
    d = p1 - p0
    L = d.length
    if L < 0.5:
        return
    u = d / L
    n = max(1, int(round(L / posts_every)))
    for i in range(n + 1):
        stone.extend(post(Vector((p0.x + u.x * L * i / n, p0.y + u.y * L * i / n, z))))
    k = int(L / 0.9)
    for i in range(1, k):
        t = i / k
        if abs((t * n) - round(t * n)) * (L / n) < 0.45:
            continue
        stone.append(baluster(Vector((p0.x + u.x * L * t, p0.y + u.y * L * t, z + 0.12)), rail_h - 0.12))
    yaw = math.atan2(u.y, u.x)
    mid = (p0 + p1) / 2
    for (h0, h1, w, col) in ((z, z + 0.14, 0.42, S.PALE), (z + rail_h, z + rail_h + 0.16, 0.36, S.WHITE)):
        b = S.boxo((-L / 2, -w / 2, h0), (L / 2, w / 2, h1), S.cel(col, scale=3), bev=0.04, name="rail")
        S.place(b, Vector((mid.x, mid.y, 0)), yaw)
        stone.append(b)
    box(Vector((mid.x, mid.y, z + 0.65)), (L, 0.45, 1.3), yaw)


for (a0, a1) in ((0.0, END), (LEN - END, LEN)):
    edge = a1 if a0 == 0 else a0
    off = -0.25 if a0 == 0 else 0.25
    for sgn in (-1, 1):
        balustrade_line(A(sgn * (DECK + 0.25), edge + off, 0), A(sgn * (WALL_IN - 0.3), edge + off, 0))

# --- the bridge: deck, moulded edges, pointed arches between piers down to the water ----------------------------
D0, D1 = END, LEN - END
stone.append(S.boxo((-DECK, -D1, -1.2), (DECK, -D0, -0.05), S.cel(S.PALE, scale=5), bev=0.06, name="deck"))
# paving: a centre runner of white slabs with a gold seam either side, lavender margins
for j in range(int((D1 - D0) / 2)):
    a = D0 + j * 2
    stone.append(S.boxo((-2.4, -(a + 2) + 0.04, -0.06), (2.4, -a - 0.04, 0.0), S.cel(S.WHITE, scale=3), bev=0.03, name="runner"))
    for sgn in (-1, 1):
        stone.append(S.boxo((sgn * 2.55 - 0.0 if sgn > 0 else -DECK + 0.05, -(a + 2) + 0.04, -0.06), (DECK - 0.05 if sgn > 0 else -2.55, -a - 0.04, -0.01), S.cel(N.mix(S.PALE, S.LAV, 0.3), scale=3), bev=0.03, name="margin"))
for sgn in (-1, 1):
    stone.append(S.boxo((sgn * 2.4 - 0.08, -D1, -0.04), (sgn * 2.4 + 0.08, -D0, 0.0), S.flat(S.GOLD), bev=0.0, name="seam"))
    # a moulded fascia with a gold line and a row of moon dots under the deck's edge
    stone.append(S.boxo((sgn * DECK - 0.25, -D1, -1.5), (sgn * DECK + 0.25, -D0, -0.9), S.cel(S.WHITE, scale=3), bev=0.06, name="fascia"))
    stone.append(S.boxo((sgn * (DECK + 0.26) - 0.03, -D1, -1.28), (sgn * (DECK + 0.26) + 0.03, -D0, -1.16), S.flat(S.GOLD), bev=0.0, name="fasciagold"))
    for k in range(int((D1 - D0) / 2)):
        p = A(sgn * (DECK + 0.3), D0 + 1 + 2 * k, -1.0)
        bmd = bmesh.new()
        S.quad(bmd, p + Vector((0, -0.12, -0.12)), p + Vector((0, 0.12, -0.12)), p + Vector((0, 0.12, 0.12)), p + Vector((0, -0.12, 0.12)))
        cyan.append(S.glow_obj(bmd))
box(A(0, (D0 + D1) / 2, -0.6), (2 * DECK, D1 - D0, 1.2))

# piers at the span joints, with pointed cutwaters, and arch spandrels between them
spans = [D0] + list(PIERS) + [D1]
for p in PIERS:
    stone.append(S.boxo((-DECK + 0.4, -(p + 1.3), FLOOR - 0.1), (DECK - 0.4, -(p - 1.3), -1.2), S.cel(S.PALE, scale=4), bev=0.08, name="pier"))
    for sgn in (-1, 1):
        # a cutwater: a pointed prism standing in the water off each end of the pier
        bmc = bmesh.new()
        lo = [A(sgn * (DECK - 0.4), p - 1.3, FLOOR), A(sgn * (DECK + 1.1), p, FLOOR), A(sgn * (DECK - 0.4), p + 1.3, FLOOR)]
        hi = [Vector((q.x, q.y, -1.5)) for q in lo]
        S.prism(bmc, [tuple(q) for q in (lo if sgn > 0 else list(reversed(lo)))], [tuple(q) for q in (hi if sgn > 0 else list(reversed(hi)))])
        stone.append(S.obj(bmc, "cutwater", S.cel(S.WHITE, scale=3), bev=0.05))
        box(A(sgn * DECK * 0.5 + sgn * 0.35, p, (FLOOR - 1.2) / 2), (DECK + 1.5, 2.6, -FLOOR - 1.2))
for k in range(len(spans) - 1):
    a0, a1 = spans[k] + (1.3 if k > 0 else 0), spans[k + 1] - (1.3 if k + 1 < len(spans) - 1 else 0)
    span = a1 - a0
    if span < 3:
        continue
    curve = S.pointed_arch(span, FLOOR + 0.2, min(2.6, span / 2), segs=8)
    mid = (a0 + a1) / 2
    for sgn in (-1, 1):
        x = sgn * (DECK - 0.1)
        bms = bmesh.new()
        pts = [A(x, mid + cx_, z) for (cx_, z) in curve]
        for j in range(len(pts) - 1):
            q0, q1 = pts[j], pts[j + 1]
            t0, t1 = Vector((q0.x, q0.y, -1.2)), Vector((q1.x, q1.y, -1.2))
            S.quad(bms, q0, q1, t1, t0) if sgn > 0 else S.quad(bms, q1, q0, t0, t1)
        stone.append(S.obj(bms, "spandrel", S.cel(S.PALE, scale=4)))
        # the arch ring: a white moulding with a gold keystone
        ring = [A(x + sgn * 0.12, mid + cx_, z) for (cx_, z) in curve]
        stone.append(S.sweep(ring, [(-0.3, -0.25), (0.3, -0.25), (0.3, 0.25), (-0.3, 0.25)], S.cel(S.WHITE, scale=2), name="archring", up=Vector((sgn, 0, 0))))
        top = ring[len(ring) // 2]
        stone.append(S.boxo((top.x - 0.2, top.y - 0.22, top.z - 0.3), (top.x + 0.2, top.y + 0.22, top.z + 0.35), S.flat(S.GOLD), bev=0.03, name="keystone"))

# the arcade under each side of the deck is too low to wade through: one slab of collision per side, flush with
# the spandrels and the fascia
for sgn in (-1, 1):
    box(A(sgn * (DECK - 0.1), (D0 + D1) / 2, (FLOOR - 1.2) / 2), (0.4, D1 - D0, -FLOOR - 1.2))

# the bridge's own balustrades, open where a bay joins
for sgn in (-1, 1):
    cuts = sorted([(b - BAY_R * 0.62, b + BAY_R * 0.62) for b in BAYS])
    a = D0
    for (c0, c1) in cuts:
        balustrade_line(A(sgn * (DECK - 0.2), a, 0), A(sgn * (DECK - 0.2), c0, 0))
        a = c1
    balustrade_line(A(sgn * (DECK - 0.2), a, 0), A(sgn * (DECK - 0.2), D1, 0))

# --- bays: round balconies on a stout column, a lantern tower each, stairs down to the water ---------------------
sconces = []


def lantern_tower(c, sgn):
    """A tall stone toro: plinth, a lotus-ringed shaft, the lamp chamber with four moon windows, a curved pagoda
    roof with upturned corners and a gold finial. The chamber is dark stone; the client lights the flame."""
    parts = []
    parts.append(S.lathe([(1.25, 0), (1.25, 0.35), (1.05, 0.5), (1.05, 0.8), (0.8, 1.0)], 8, S.cel(S.PALE, scale=2), at=c, name="toroplinth", closed=False))
    parts.append(S.lathe([(0.48, 0.95), (0.42, 2.0), (0.4, 3.1), (0.55, 3.3)], 8, S.cel(S.WHITE, scale=2), at=c, name="toroshaft", closed=False))
    parts.append(S.lathe([(0.56, 1.6), (0.62, 1.7), (0.56, 1.8)], 8, S.flat(S.GOLD), at=c, name="torobandlo"))
    # the cup under the chamber: a wide lotus-petal saucer
    parts.append(S.lathe([(0.55, 3.25), (1.15, 3.45), (1.25, 3.62), (0.95, 3.7)], 12, S.cel(S.PALE, scale=2), at=c, name="torocup", closed=False))
    # the lamp chamber: four corner posts round an open box (the flame shows through the windows)
    ch0, ch1 = 3.7, 5.5
    for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        q = c + Vector((dx * 0.7, dy * 0.7, 0))
        parts.append(S.boxo((q.x - 0.14, q.y - 0.14, c.z + ch0), (q.x + 0.14, q.y + 0.14, c.z + ch1), S.cel(S.WHITE, scale=2), bev=0.03, name="toropost"))
    # moon windows: round lattice rings in each face (the rings only; the light inside comes from the client)
    for k in range(4):
        a = k * math.pi / 2
        d = Vector((math.cos(a), math.sin(a), 0))
        wc = c + d * 0.7 + Vector((0, 0, (ch0 + ch1) / 2))
        ringpts = [wc + Vector((-d.y, d.x, 0)) * math.cos(2 * math.pi * i / 16) * 0.48 + Vector((0, 0, math.sin(2 * math.pi * i / 16) * 0.48)) for i in range(16)]
        parts.append(S.sweep(ringpts, [(-0.07, -0.07), (0.07, -0.07), (0.07, 0.07), (-0.07, 0.07)], S.flat(S.GOLD_D), name="torowin", closed=True, up=d))
    parts.append(S.boxo((c.x - 0.82, c.y - 0.82, c.z + ch0 - 0.08), (c.x + 0.82, c.y + 0.82, c.z + ch0 + 0.08), S.cel(S.PALE, scale=2), bev=0.03, name="torosill"))
    # roof: a flared square hipped roof, its eaves curving up at the corners (the kasa)
    bm = bmesh.new()
    rings = []
    for (rad, z, lift) in ((1.75, ch1 + 0.05, 0.38), (1.5, ch1 + 0.3, 0.2), (0.9, ch1 + 0.75, 0.05), (0.32, ch1 + 1.15, 0.0)):
        ring = []
        for i in range(16):
            a = 2 * math.pi * i / 16 + math.pi / 4
            # a square-ish ring (superellipse) whose corners rise
            ca, sa = math.cos(a), math.sin(a)
            sq = 1 / max(abs(ca), abs(sa)) ** 0.85
            corner = (abs(abs(ca) - abs(sa)) < 0.25) * 1.0
            corner = 1 - min(1, abs(abs(ca) - abs(sa)) / 0.5)
            ring.append(bm.verts.new(c + Vector((ca * rad * sq * 0.78, sa * rad * sq * 0.78, z + lift * corner))))
        rings.append(ring)
    under = [bm.verts.new(c + Vector((math.cos(2 * math.pi * i / 16 + math.pi / 4) * 0.9, math.sin(2 * math.pi * i / 16 + math.pi / 4) * 0.9, ch1 + 0.0))) for i in range(16)]
    for j in range(len(rings) - 1):
        for i in range(16):
            k = (i + 1) % 16
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    for i in range(16):
        k = (i + 1) % 16
        bm.faces.new((under[k], under[i], rings[0][i], rings[0][k]))
    top = bm.verts.new(c + Vector((0, 0, ch1 + 1.25)))
    for i in range(16):
        bm.faces.new((rings[-1][i], rings[-1][(i + 1) % 16], top))
    parts.append(S.obj(bm, "kasa", lambda p, n, fi, mi: N.mix(S.INDIGO, S.SHADE, max(0, n.z) * 0.6)))
    # the eave's gold edge and a gold lotus finial
    parts.append(S.lathe([(0.1, ch1 + 1.2), (0.22, ch1 + 1.4), (0.16, ch1 + 1.65), (0.01, ch1 + 2.05)], 8, S.flat(S.GOLD), at=c, name="finial", closed=False))
    return parts, c + Vector((0, 0, (ch0 + ch1) / 2))


def tower_base(c):
    """The foot every lantern tower shares: plinth, shaft, gold band, the lotus cup under the lamp."""
    return [
        S.lathe([(1.25, 0), (1.25, 0.35), (1.05, 0.5), (1.05, 0.8), (0.8, 1.0)], 8, S.cel(S.PALE, scale=2), at=c, name="toroplinth", closed=False),
        S.lathe([(0.48, 0.95), (0.42, 2.0), (0.4, 3.1), (0.55, 3.3)], 8, S.cel(S.WHITE, scale=2), at=c, name="toroshaft", closed=False),
        S.lathe([(0.56, 1.6), (0.62, 1.7), (0.56, 1.8)], 8, S.flat(S.GOLD), at=c, name="torobandlo"),
        S.lathe([(0.55, 3.25), (1.15, 3.45), (1.25, 3.62), (0.95, 3.7)], 12, S.cel(S.PALE, scale=2), at=c, name="torocup", closed=False),
    ]


def crescent_mesh(c, normal, r_out, r_in, shift, steps=14, thick=0.08, col=None):
    """A solid crescent (gold or glow) facing `normal` (horizontal), centred at c."""
    t = Vector((-normal.y, normal.x, 0))
    bm = bmesh.new()
    angs = [math.pi * 0.5 + math.pi * i / steps for i in range(steps + 1)]
    outer = [c + t * math.cos(a) * r_out + Vector((0, 0, math.sin(a) * r_out)) for a in angs]
    inner = [c + t * (math.cos(a) * r_in + shift) + Vector((0, 0, math.sin(a) * r_in * 1.05)) for a in angs]
    for side in (1, -1):
        off = normal * thick * 0.5 * side
        for i in range(steps):
            q = [outer[i] + off, outer[i + 1] + off, inner[i + 1] + off, inner[i] + off]
            S.quad(bm, *(q if side > 0 else list(reversed(q))))
    return bm


def tower_moon(c):
    """A round moon lantern: a gold cage of hoops round the flame, a white dome cap, a gold crescent on top."""
    parts = tower_base(c)
    ch0, ch1 = 3.7, 5.5
    zc = (ch0 + ch1) / 2
    for k in range(6):
        a = k * math.pi / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        hoop = [c + Vector((0, 0, zc)) + d * math.cos(2 * math.pi * i / 20) * 0.95 + Vector((0, 0, math.sin(2 * math.pi * i / 20) * 0.95)) for i in range(20)]
        parts.append(S.sweep(hoop, [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(S.GOLD), name="moonhoop", closed=True, up=Vector((-d.y, d.x, 0))))
    parts.append(S.lathe([(0.05, ch1 + 1.0), (0.55, ch1 + 0.82), (0.9, ch1 + 0.45), (1.02, ch1 + 0.1), (0.85, ch1 + 0.02)], 16, S.cel(S.WHITE, scale=2), at=c, name="moondome", closed=False))
    parts.append(S.lathe([(1.04, ch1 + 0.02), (1.08, ch1 + 0.12), (1.04, ch1 + 0.22), (1.0, ch1 + 0.12)], 16, S.flat(S.GOLD), at=c, name="moonrim"))
    parts.append(S.obj(crescent_mesh(c + Vector((0, 0, ch1 + 1.65)), Vector((0, 1, 0)), 0.55, 0.42, 0.18), "mooncrest", S.flat(S.GOLD)))
    return parts, c + Vector((0, 0, zc))


def tower_lotus(c):
    """An open lotus: eight tall white petals curl up round the flame, gold-tipped; no roof, open to the vault."""
    parts = tower_base(c)
    ch0 = 3.7
    for ring, (n, ln, flare, rot) in enumerate(((8, 2.1, 0.75, 0.0), (8, 1.6, 0.45, math.pi / 8))):
        for i in range(n):
            a = 2 * math.pi * i / n + rot
            d = Vector((math.cos(a), math.sin(a), 0))
            t = Vector((-d.y, d.x, 0))
            pts = []
            for j in range(7):
                u = j / 6
                r = 0.35 + flare * math.sin(u * math.pi * 0.62) + 0.25 * u
                pts.append(c + d * r + Vector((0, 0, ch0 + u * ln)))
            bm = bmesh.new()
            rows = []
            for j, p in enumerate(pts):
                u = j / 6
                w = 0.42 * math.sin(math.pi * min(1, u * 1.1 + 0.08)) ** 0.7 + 0.02
                rows.append((bm.verts.new(p - t * w), bm.verts.new(p + t * w), bm.verts.new(p - t * w - d * 0.06), bm.verts.new(p + t * w - d * 0.06)))
            for j in range(len(rows) - 1):
                a0, b0, c0, d0 = rows[j]
                a1, b1, c1, d1 = rows[j + 1]
                bm.faces.new((a0, b0, b1, a1))
                bm.faces.new((d0, c0, c1, d1))
            col = S.WHITE if ring == 0 else N.mix(S.WHITE, N.rgb(236, 210, 236), 0.5)
            parts.append(S.obj(bm, "lotuspetal", lambda p, n_, fi, mi, col=col: N.mix(col, S.GOLD, max(0, (p.z - c.z - ch0) / ln - 0.8) * 4)))
    return parts, c + Vector((0, 0, 4.6))


def tower_tiered(c):
    """The pagoda toro with a second, smaller roof tier and a ringed spire (sorin)."""
    parts, lamp = lantern_tower(c, 1)
    # drop the single finial (last part) and stack a second tier and a spire of rings
    parts = parts[:-1]
    ch1 = 5.5
    bm = bmesh.new()
    rings = []
    for (rad, z, lift) in ((1.05, ch1 + 1.25, 0.22), (0.85, ch1 + 1.45, 0.1), (0.45, ch1 + 1.75, 0.0), (0.12, ch1 + 1.95, 0.0)):
        ring = []
        for i in range(16):
            a = 2 * math.pi * i / 16 + math.pi / 4
            ca, sa = math.cos(a), math.sin(a)
            sq = 1 / max(abs(ca), abs(sa)) ** 0.85
            corner = 1 - min(1, abs(abs(ca) - abs(sa)) / 0.5)
            ring.append(bm.verts.new(c + Vector((ca * rad * sq * 0.78, sa * rad * sq * 0.78, z + lift * corner))))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(16):
            k = (i + 1) % 16
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    parts.append(S.obj(bm, "kasa2", lambda p, n, fi, mi: N.mix(S.INDIGO, S.SHADE, max(0, n.z) * 0.6)))
    for k in range(4):
        z = ch1 + 2.0 + k * 0.22
        parts.append(S.lathe([(0.16 - k * 0.02, z), (0.2 - k * 0.025, z + 0.08), (0.16 - k * 0.02, z + 0.16)], 8, S.flat(S.GOLD), at=c, name="sorin"))
    parts.append(S.lathe([(0.05, ch1 + 2.9), (0.14, ch1 + 3.05), (0.01, ch1 + 3.35)], 8, S.flat(S.GOLD), at=c, name="hoju", closed=False))
    return parts, lamp


# --- balcony centrepieces: one of a kind on each balcony -----------------------------------------------------------
FOLIAGE = N.rgb(64, 118, 120)
FOLIAGE_L = N.rgb(110, 170, 160)


def prop_bonsai(p):
    out = [S.lathe([(0.75, 0), (0.85, 0.45), (0.95, 0.55), (0.0, 0.55)], 12, S.cel(S.PALE, scale=2), at=p, name="planter", closed=False)]
    trunk = [p + Vector((0, 0, 0.5)), p + Vector((0.25, 0.1, 1.2)), p + Vector((-0.2, 0.05, 1.9)), p + Vector((0.35, -0.1, 2.5))]
    out.append(S.sweep(trunk, [(-0.14, -0.14), (0.14, -0.14), (0.14, 0.14), (-0.14, 0.14)], S.cel(N.rgb(96, 78, 90), scale=1), name="trunk"))
    for (q, r) in ((trunk[1] + Vector((0.5, 0.2, 0.15)), 0.65), (trunk[2] + Vector((-0.55, 0.0, 0.1)), 0.7), (trunk[3] + Vector((0.1, 0, 0.25)), 0.85)):
        out.append(S.lathe([(0.01, 0.32), (r * 0.7, 0.22), (r, 0.0), (r * 0.6, -0.12), (0.01, -0.14)], 10, S.cel(FOLIAGE, shade=FOLIAGE, light=FOLIAGE_L, scale=1.5), at=q, name="pad", closed=False))
    return out, [], (0.95, 0.55)


def prop_koi_basin(p):
    out = [S.lathe([(1.05, 0), (1.1, 0.55), (0.95, 0.6), (0.9, 0.4)], 20, S.cel(S.WHITE, scale=2), at=p, name="basin", closed=False)]
    out.append(S.lathe([(0.92, 0.42), (0.0, 0.42)], 20, S.flat(N.rgb(60, 110, 180)), at=p, name="basinwater", closed=False))
    glow = []
    for (a, col) in ((0.4, N.rgb(255, 140, 90)), (2.6, N.rgb(250, 245, 240))):
        d = Vector((math.cos(a), math.sin(a), 0))
        t = Vector((-d.y, d.x, 0))
        q = p + d * 0.45 + Vector((0, 0, 0.44))
        bm = bmesh.new()
        pts = [q + t * 0.32, q + t * 0.1 + d * 0.1, q - t * 0.12 + d * 0.06, q - t * 0.3, q - t * 0.12 - d * 0.06, q + t * 0.1 - d * 0.1]
        vs = [bm.verts.new(v) for v in pts]
        bm.faces.new(vs)
        out.append(S.obj(bm, "koi", S.flat(col)))
    glow.append(S.glow_obj(S.strip_arc(p.x, p.y, 0.7, 0.05, 0, 2 * math.pi, p.z + 0.43, steps=20)))
    return out, glow, (1.1, 0.6)


def prop_crane(p):
    out = [S.boxo((p.x - 0.45, p.y - 0.45, 0), (p.x + 0.45, p.y + 0.45, 0.5), S.cel(S.PALE, scale=2), bev=0.05, name="cranebase")]
    body = [p + Vector((0, 0.25, 0.5)), p + Vector((0, 0.2, 1.05)), p + Vector((0, 0.0, 1.35)), p + Vector((0, -0.25, 1.25))]
    out.append(S.sweep([p + Vector((0.08, 0, 0.5)), p + Vector((0.08, 0, 1.0))], [(-0.03, -0.03), (0.03, -0.03), (0.03, 0.03), (-0.03, 0.03)], S.flat(N.rgb(40, 40, 60)), name="leg"))
    out.append(S.lathe([(0.01, -0.3), (0.28, -0.1), (0.3, 0.12), (0.12, 0.32), (0.01, 0.36)], 10, S.cel(S.WHITE, scale=1), at=p + Vector((0, 0, 1.2)), name="cranebody", closed=False))
    neck = [p + Vector((0, -0.15, 1.4)), p + Vector((0, -0.25, 1.9)), p + Vector((0, -0.18, 2.35)), p + Vector((0, -0.4, 2.45))]
    out.append(S.sweep(neck, [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], S.cel(S.WHITE, scale=1), name="neck"))
    out.append(S.boxo((p.x - 0.07, p.y - 0.25, 2.38), (p.x + 0.07, p.y - 0.1, 2.5), S.flat(N.rgb(220, 50, 60)), bev=0.0, name="crown"))
    for sgn in (-1, 1):
        bm = bmesh.new()
        root = p + Vector((sgn * 0.2, 0, 1.3))
        S.quad(bm, root, root + Vector((sgn * 0.9, 0.3, 0.7)), root + Vector((sgn * 1.0, 0.6, 0.35)), root + Vector((0, 0.45, 0.0))) if sgn > 0 else S.quad(bm, root + Vector((0, 0.45, 0.0)), root + Vector((sgn * 1.0, 0.6, 0.35)), root + Vector((sgn * 0.9, 0.3, 0.7)), root)
        out.append(S.obj(bm, "wing", lambda q, n, fi, mi: N.mix(S.WHITE, N.rgb(30, 30, 50), 1.0 if abs(q.x - p.x) > 0.85 else 0.0)))
    return out, [], (0.5, 0.5)


def prop_bell_gate(p, sgn):
    out = []
    for dx in (-0.85, 0.85):
        q = p + Vector((0, dx, 0))
        out.append(S.boxo((q.x - 0.12, q.y - 0.12, 0), (q.x + 0.12, q.y + 0.12, 2.6), S.flat(N.rgb(200, 60, 70)), bev=0.03, name="gatepost"))
    out.append(S.boxo((p.x - 0.14, p.y - 1.3, 2.45), (p.x + 0.14, p.y + 1.3, 2.7), S.flat(N.rgb(40, 36, 56)), bev=0.03, name="kasagi"))
    out.append(S.boxo((p.x - 0.1, p.y - 1.0, 2.05), (p.x + 0.1, p.y + 1.0, 2.2), S.flat(N.rgb(200, 60, 70)), bev=0.02, name="nuki"))
    out.append(S.boxo((p.x - 0.015, p.y - 0.015, 1.55), (p.x + 0.015, p.y + 0.015, 2.05), S.flat(S.GOLD_D), bev=0.0, name="bellcord"))
    out.append(S.lathe([(0.02, 0.4), (0.18, 0.36), (0.26, 0.15), (0.32, 0.0), (0.0, 0.0)], 12, S.flat(S.GOLD), at=p + Vector((0, 0, 1.18)), name="bell", closed=False))
    return out, [], (0.3, 2.7)


def prop_urn(p):
    out = [S.lathe([(0.35, 0), (0.55, 0.25), (0.62, 0.65), (0.4, 0.95), (0.45, 1.05), (0.0, 1.0)], 14, S.cel(N.rgb(120, 140, 200), scale=2), at=p, name="urn", closed=False)]
    out.append(S.lathe([(0.62, 0.55), (0.65, 0.62), (0.62, 0.7)], 14, S.flat(S.GOLD), at=p, name="urnband"))
    glow = []
    for i in range(7):
        a = 2 * math.pi * i / 7
        q = p + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, 1.05 + 0.25 * (i % 3)))
        stem = q + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.35))
        out.append(S.sweep([p + Vector((0, 0, 0.95)), stem], [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(FOLIAGE), name="stem"))
        glow.append(S.lathe([(0.01, -0.08), (0.13, 0.0), (0.1, 0.1), (0.01, 0.12)], 6, S.flat((1, 1, 1)), at=stem, name="bloom", closed=False))
    return out, glow, (0.65, 1.05)


def prop_cairn(p):
    out = []
    z = 0
    rr2 = random.Random(int(p.x * 10 + p.y))
    for k, r in enumerate((0.75, 0.62, 0.5, 0.38, 0.26)):
        h = r * 0.55
        q = p + Vector((rr2.uniform(-0.08, 0.08), rr2.uniform(-0.08, 0.08), z))
        out.append(S.lathe([(0.01, 0), (r, h * 0.25), (r * 0.95, h * 0.7), (0.01, h)], 10, S.cel(N.mix(S.LAV, S.PALE, k / 5), scale=1.5), at=q, name="cairnstone", closed=False))
        if k < 2:
            out.append(S.lathe([(0.01, h * 0.55), (r * 1.02, h * 0.6), (r * 0.7, h * 0.95), (0.01, h + 0.02)], 10, S.flat(FOLIAGE), at=q, name="moss", closed=False))
        z += h * 0.92
    return out, [], (0.75, z)


def prop_ruin(p):
    out = [S.lathe([(0.7, 0), (0.7, 0.3), (0.55, 0.42), (0.0, 0.42)], 12, S.cel(S.PALE, scale=2), at=p, name="ruinbase", closed=False)]
    # a fluted drum broken off at a slant
    bm = bmesh.new()
    n = 16
    lo = [bm.verts.new(p + Vector((math.cos(2 * math.pi * i / n) * (0.48 - 0.04 * (i % 2)), math.sin(2 * math.pi * i / n) * (0.48 - 0.04 * (i % 2)), 0.42))) for i in range(n)]
    hi = [bm.verts.new(p + Vector((math.cos(2 * math.pi * i / n) * (0.46 - 0.04 * (i % 2)), math.sin(2 * math.pi * i / n) * (0.46 - 0.04 * (i % 2)), 1.9 + 0.5 * math.cos(2 * math.pi * i / n) + 0.12 * ((i * 7) % 3)))) for i in range(n)]
    for i in range(n):
        k = (i + 1) % n
        bm.faces.new((lo[i], lo[k], hi[k], hi[i]))
    bm.faces.new(hi)
    out.append(S.obj(bm, "ruin", S.cel(S.WHITE, scale=2)))
    # ivy winding up it
    ivy = [p + Vector((math.cos(t) * 0.5, math.sin(t) * 0.5, 0.45 + t * 0.2)) for t in [i * 0.45 for i in range(12)]]
    out.append(S.sweep(ivy, [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(FOLIAGE), name="ivy"))
    for q in ivy[::2]:
        out.append(S.lathe([(0.01, 0), (0.14, 0.03), (0.01, 0.06)], 5, S.flat(FOLIAGE_L), at=q, name="ivyleaf", closed=False))
    return out, [], (0.7, 2.4)


def prop_bench(p, sgn):
    out = []
    for dy in (-0.9, 0.9):
        q = p + Vector((0, dy, 0))
        out.append(S.boxo((q.x - 0.3, q.y - 0.15, 0), (q.x + 0.3, q.y + 0.15, 0.45), S.cel(S.PALE, scale=2), bev=0.04, name="benchleg"))
    out.append(S.boxo((p.x - 0.4, p.y - 1.25, 0.45), (p.x + 0.4, p.y + 1.25, 0.62), S.cel(S.WHITE, scale=2), bev=0.05, name="benchseat"))
    out.append(S.boxo((p.x - 0.36, p.y - 1.15, 0.62), (p.x + 0.36, p.y + 1.15, 0.7), S.flat(N.rgb(90, 96, 170)), bev=0.03, name="cushion"))
    return out, [], (1.25, 0.7)


PROPS = [prop_bonsai, prop_koi_basin, prop_crane, lambda q: prop_bell_gate(q, 1), prop_urn, prop_cairn, prop_ruin, lambda q: prop_bench(q, 1)]
STYLES = ["toro", "moon", "lotus", "tiered", "moon", "toro", "tiered", "lotus"]


glows_extra = []
for bi, along in enumerate(BAYS):
    for sgn in (-1, 1):
        c = A(sgn * BAY_X, along, 0)
        # the balcony: a round slab with a moulded edge, its column standing in the water
        stone.append(S.lathe([(BAY_R, -1.0), (BAY_R + 0.3, -0.7), (BAY_R + 0.3, -0.25), (BAY_R, 0.0), (0.0, 0.0)], 32, S.cel(S.PALE, scale=4), at=c, name="balcony", closed=False))
        stone.append(S.lathe([(BAY_R * 0.62, 0.0), (0.0, 0.0)], 32, S.cel(S.WHITE, scale=3), at=c + Vector((0, 0, 0.03)), name="balconyinlay", closed=False))
        cyan.append(S.glow_obj(S.strip_arc(c.x, c.y, BAY_R * 0.66, 0.12, 0, 2 * math.pi, 0.05, steps=40)))
        # a slender column with a curved corbel flaring out under the balcony, a gold band and a ring of light
        stone.append(S.lathe([(2.1, FLOOR), (1.9, FLOOR + 0.5), (1.55, FLOOR + 0.9), (1.45, -2.9), (1.7, -2.4), (2.6, -1.75), (3.8, -1.35), (BAY_R - 0.2, -1.05)], 16, S.cel(S.PALE, scale=3), at=c, name="balconycol", closed=False))
        stone.append(S.lathe([(1.5, -3.15), (1.62, -3.05), (1.5, -2.95)], 16, S.flat(S.GOLD), at=c, name="colband"))
        cyan.append(S.glow_obj(S.strip_arc(c.x, c.y, 2.25, 0.1, 0, 2 * math.pi, WATER + 0.04, steps=24)))
        boxes.extend(S.disk_boxes(c.x, c.y, BAY_R + 0.3, -1.1, 0.0, n=10))
        # the landing that joins the balcony to the deck: a paved slab with a gold threshold line
        jw = BAY_R * 0.62
        x0, x1 = sorted((sgn * (DECK - 0.3), sgn * (BAY_X - 2.0)))
        stone.append(S.boxo((x0, -(along + jw), -1.1), (x1, -(along - jw), -0.02), S.cel(S.PALE, scale=3), bev=0.04, name="landing"))
        stone.append(S.boxo((x0 + 0.05, -(along + jw) + 0.05, -0.04), (x1 - 0.05, -(along - jw) - 0.05, 0.0), S.cel(S.WHITE, scale=3), bev=0.03, name="landingpave"))
        gx = sgn * (DECK + 0.25)
        stone.append(S.boxo((gx - 0.06, -(along + jw) + 0.1, -0.03), (gx + 0.06, -(along - jw) - 0.1, 0.01), S.flat(S.GOLD), bev=0.0, name="threshold"))
        box(Vector(((x0 + x1) / 2, -along, -0.55)), (x1 - x0, 2 * jw, 1.1))
        boxes.extend(S.disk_boxes(c.x, c.y, BAY_R, FLOOR, -1.1, n=8))  # the corbel and the space under it
        # balustrade round the balcony, open toward the bridge and at the stair head (outer side)
        n = 14
        for i in range(n):
            a0 = (2 * math.pi * i / n)
            a1 = (2 * math.pi * (i + 1) / n)
            amid = (a0 + a1) / 2
            dirx = math.cos(amid) * sgn  # +1: away from the bridge
            if dirx < -0.55 or (dirx > 0.9):
                continue
            p0 = Vector((c.x + math.cos(a0) * (BAY_R - 0.25), c.y + math.sin(a0) * (BAY_R - 0.25), 0))
            p1 = Vector((c.x + math.cos(a1) * (BAY_R - 0.25), c.y + math.sin(a1) * (BAY_R - 0.25), 0))
            balustrade_line(p0, p1, posts_every=10)
        # stairs down to the water on the outer side: five steps of 0.8 (whoever falls in climbs out here)
        out = sgn
        for s in range(5):
            x0 = c.x + out * (BAY_R + 0.3 + s * 0.85)  # from the balcony's rim, so every riser is 0.8
            x1 = x0 + out * 0.85
            ztop = -0.8 * (s + 1)
            lo = (min(x0, x1), c.y - 1.6, FLOOR - 0.1)
            hi = (max(x0, x1), c.y + 1.6, ztop)
            stone.append(S.boxo(lo, hi, S.cel(S.WHITE if s % 2 == 0 else S.PALE, scale=3), bev=0.05, name="step"))
            box(Vector(((x0 + x1) / 2, c.y, (FLOOR - 0.1 + ztop) / 2)), (0.85, 3.2, ztop - FLOOR + 0.1))
        tw = c + Vector((sgn * 1.6, 0, 0))
        idx = bi * 2 + (0 if sgn < 0 else 1)
        style = STYLES[idx]
        parts, lamp = {"toro": lambda q: lantern_tower(q, sgn), "moon": tower_moon, "lotus": tower_lotus, "tiered": tower_tiered}[style](tw)
        stone.extend(parts)
        # the balcony's own centrepiece, off to one side of the path from the bridge to the tower
        pp = c + Vector((-sgn * 0.6, (2.9 if idx % 2 == 0 else -2.9), 0))
        pparts, pglow, (pr, ph) = PROPS[idx](pp)
        stone.extend(pparts)
        cyan.extend(pglow)
        boxes.extend(S.disk_boxes(pp.x, pp.y, pr, 0.0, ph, n=3))
        boxes.extend(S.disk_boxes(tw.x, tw.y, 1.2, 0.0, 0.45, n=4))  # plinth: the wide foot (octagon, radius 1.25)
        boxes.extend(S.disk_boxes(tw.x, tw.y, 0.95, 0.45, 0.9, n=4))  # and its tapering top
        boxes.extend(S.disk_boxes(tw.x, tw.y, 0.5, 1.0, 3.4, n=3))  # shaft
        boxes.extend(S.disk_boxes(tw.x, tw.y, 1.2, 3.4, 3.7, n=4))  # the lotus cup
        box(Vector((tw.x, tw.y, 4.6)), (1.7, 1.7, 1.8))  # the square lamp chamber (posts at the corners)
        box(Vector((tw.x, tw.y, 6.0)), (2.2, 2.2, 1.0))  # the roof's eaves
        sconces.append((along, sgn, lamp))
sconces.sort(key=lambda s: (s[0], s[1]))
for i, (_, _, lamp) in enumerate(sconces):
    anchors["Sconce%d" % (i + 1)] = lamp

# --- side walls: pilasters with lotus capitals between tall lattice moon windows ----------------------------------
BAY_W = 16.0
for sgn in (-1, 1):
    xin = sgn * WALL_IN
    xout = sgn * (WALL_IN + 1.6)
    WALLC = S.cel(N.mix(S.PALE, S.LAV, 0.5), scale=7)
    x_lo, x_hi = min(xin, xout), max(xin, xout)
    # the wall is built bay by bay so each window is a real opening, recessed to a night-sky panel
    for k in range(int(LEN / BAY_W)):
        a0, a1 = k * BAY_W, (k + 1) * BAY_W
        am = (a0 + a1) / 2
        if am < END or am > LEN - END:
            stone.append(S.boxo((x_lo, -a1, FLOOR - 0.6), (x_hi, -a0, H_WALL + 0.4), WALLC, bev=0.0, name="sidewall"))
            continue
        span, spring, rise, sill = 7.0, 10.5, 4.6, 2.6
        stone.append(S.boxo((x_lo, -a1, FLOOR - 0.6), (x_hi, -a0, sill), WALLC, bev=0.0, name="sidewall"))
        stone.append(S.boxo((x_lo, -(am - span / 2), sill), (x_hi, -a0, H_WALL + 0.4), WALLC, bev=0.0, name="sidewall"))
        stone.append(S.boxo((x_lo, -a1, sill), (x_hi, -(am + span / 2), H_WALL + 0.4), WALLC, bev=0.0, name="sidewall"))
        curve = S.pointed_arch(span, spring, rise, segs=8)
        bmh = bmesh.new()
        for j in range(len(curve) - 1):
            (y0, z0), (y1, z1) = curve[j], curve[j + 1]
            q0, q1 = A(xin, am + y0, z0), A(xin, am + y1, z1)
            t0, t1 = Vector((q0.x, q0.y, H_WALL + 0.4)), Vector((q1.x, q1.y, H_WALL + 0.4))
            S.quad(bmh, q0, q1, t1, t0) if sgn > 0 else S.quad(bmh, q1, q0, t0, t1)
            # the soffit: the arch's underside running back into the wall
            r0, r1 = Vector((q0.x + sgn * 1.6, q0.y, q0.z)), Vector((q1.x + sgn * 1.6, q1.y, q1.z))
            S.quad(bmh, q1, q0, r0, r1) if sgn > 0 else S.quad(bmh, q0, q1, r1, r0)
        # the straight jambs below the springing
        for (yy, zz0, zz1) in ((-span / 2, sill, spring), (span / 2, sill, spring)):
            q0, q1 = A(xin, am + yy, zz0), A(xin, am + yy, zz1)
            r0, r1 = Vector((q0.x + sgn * 1.6, q0.y, q0.z)), Vector((q1.x + sgn * 1.6, q1.y, q1.z))
            S.quad(bmh, q0, q1, r1, r0) if (yy < 0) == (sgn > 0) else S.quad(bmh, r0, r1, q1, q0)
        stone.append(S.obj(bmh, "windowhead", WALLC))
    box(A(sgn * (WALL_IN + 0.8), LEN / 2, (FLOOR - 0.6 + H_WALL + 0.4) / 2), (1.6, LEN, H_WALL + 1.0 - FLOOR))
    # a gold line at the waterline and a dado course along the terrace height
    stone.append(S.boxo((xin - 0.08 if sgn > 0 else xin, -LEN, WATER + 0.25), (xin if sgn > 0 else xin + 0.08, 0, WATER + 0.4), S.flat(S.GOLD_D), bev=0.0, name="waterline"))
    for k in range(int(LEN / BAY_W)):
        a0 = k * BAY_W
        am = a0 + BAY_W / 2
        # pilaster at the bay joint
        if k > 0:
            q = A(sgn * (WALL_IN - 0.5), a0, 0)
            stone.append(S.boxo((q.x - 0.6, q.y - 0.9, FLOOR), (q.x + 0.6, q.y + 0.9, H_WALL - 1.6), S.cel(S.WHITE, scale=3), bev=0.06, name="pilaster"))
            stone.append(S.lathe([(0.75, H_WALL - 1.6), (1.1, H_WALL - 1.0), (1.25, H_WALL - 0.6), (1.25, H_WALL - 0.2), (0.6, H_WALL - 0.2)], 8, S.cel(S.PALE, scale=2), at=Vector((q.x, q.y, 0)), name="pilcap", closed=False))
            stone.append(S.boxo((q.x - 0.65, q.y - 0.95, 6.0), (q.x + 0.65, q.y + 0.95, 6.18), S.flat(S.GOLD), bev=0.0, name="pilgold"))
            # a small crescent emblem under the capital
            ec = Vector((q.x - sgn * 0.63, q.y, H_WALL - 3.0))
            bmc = bmesh.new()
            ao = [math.pi * 0.3 + i * math.pi * 1.4 / 10 for i in range(11)]
            po = [ec + Vector((0, math.cos(a) * 0.42, math.sin(a) * 0.42)) for a in ao]
            pi_ = [ec + Vector((0, math.cos(a) * 0.3 + 0.13, math.sin(a) * 0.32 + 0.04)) for a in ao]
            for i in range(10):
                S.quad(bmc, po[i], po[i + 1], pi_[i + 1], pi_[i]) if sgn > 0 else S.quad(bmc, po[i + 1], po[i], pi_[i], pi_[i + 1])
            cyan.append(S.glow_obj(bmc))
        if am < END or am > LEN - END:
            continue
        # the moon window: a tall pointed opening filled with a lattice of rings (kumiko) and a crescent at its head
        span, spring, rise = 7.0, 10.5, 4.6
        curve = S.pointed_arch(span, spring, rise, segs=8)
        sill = 2.6
        xw = sgn * (WALL_IN - 0.02)
        outline = [A(xw, am - span / 2, sill)] + [A(xw, am + cx_, z) for (cx_, z) in curve] + [A(xw, am + span / 2, sill)]
        # the dark night beyond: a deep indigo panel set back in the wall
        bmw = bmesh.new()
        vs = [bmw.verts.new(Vector((p.x + sgn * 1.5, p.y, p.z))) for p in (outline if sgn < 0 else list(reversed(outline)))]
        f = bmw.faces.new(vs)
        bmesh.ops.triangulate(bmw, faces=[f])
        stone.append(S.obj(bmw, "night", lambda p, n, fi, mi: N.mix(N.rgb(70, 92, 160), S.VOID, max(0, min(1, (p.z - sill) / 12)) ** 0.7)))
        # stars in the night panel
        for s in range(10):
            sz = rr.uniform(0.05, 0.12)
            sp = A(sgn * (WALL_IN + 1.45), am + rr.uniform(-2.8, 2.8), rr.uniform(sill + 0.6, spring + 2.5))
            bmst = bmesh.new()
            S.quad(bmst, sp + Vector((0, -sz, 0)), sp + Vector((0, 0, sz)), sp + Vector((0, sz, 0)), sp + Vector((0, 0, -sz)))
            cyan.append(S.glow_obj(bmst))
        # the frame: a white moulding round the opening, a gold inner line
        stone.append(S.sweep([Vector((p.x - sgn * 0.12, p.y, p.z)) for p in outline], [(-0.28, -0.2), (0.28, -0.2), (0.28, 0.2), (-0.28, 0.2)], S.cel(S.WHITE, scale=2), name="winframe", up=Vector((sgn, 0, 0))))
        stone.append(S.sweep([Vector((p.x + sgn * 0.08, p.y, p.z)) for p in outline], [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], S.flat(S.GOLD), name="winline", up=Vector((sgn, 0, 0))))
        # the lattice: interlocking rings (a moon-and-wave kumiko) in gold-brown stone, plus mullions
        for row in range(4):
            for col in (-1, 0, 1):
                rc = A(sgn * (WALL_IN + 0.25), am + col * 2.2, sill + 1.6 + row * 2.2)
                rp = [rc + Vector((0, math.cos(2 * math.pi * i / 14) * 1.1, math.sin(2 * math.pi * i / 14) * 1.1)) for i in range(14)]
                stone.append(S.sweep(rp, [(-0.06, -0.08), (0.06, -0.08), (0.06, 0.08), (-0.06, 0.08)], S.flat(S.GOLD), name="kumiko", closed=True, up=Vector((sgn, 0, 0))))
        # a crescent of moon-glow in the window's head
        hc = A(sgn * (WALL_IN + 1.4), am, spring + 1.9)
        bmcr = bmesh.new()
        pts_o = [hc + Vector((0, math.cos(a) * 1.1, math.sin(a) * 1.1)) for a in [math.pi * 0.25 + i * math.pi * 1.5 / 12 for i in range(13)]]
        pts_i = [hc + Vector((0, math.cos(a) * 0.85 + 0.35, math.sin(a) * 0.85 + 0.15)) for a in [math.pi * 0.25 + i * math.pi * 1.5 / 12 for i in range(13)]]
        for i in range(12):
            S.quad(bmcr, pts_o[i], pts_o[i + 1], pts_i[i + 1], pts_i[i]) if sgn > 0 else S.quad(bmcr, pts_o[i + 1], pts_o[i], pts_i[i], pts_i[i + 1])
        cyan.append(S.glow_obj(bmcr))

# --- end walls with pointed doorways (the halls join here) --------------------------------------------------------
door = S.pointed_arch(DOOR_W, DOOR_SPRING, DOOR_RISE, segs=10)
for (along, face) in ((0.0, 1), (LEN, -1)):
    t0, t1 = (along - 1.6, along) if face > 0 else (along, along + 1.6)
    for sgn in (-1, 1):
        stone.append(S.boxo((min(sgn * DOOR_W / 2, sgn * (HALF + 1.6)), -t1, FLOOR - 0.6), (max(sgn * DOOR_W / 2, sgn * (HALF + 1.6)), -t0, H_WALL + 0.4), S.cel(S.LAV, scale=7), bev=0.0, name="endwall"))
        box(A(sgn * (DOOR_W / 2 + (HALF + 1.6 - DOOR_W / 2) / 2), (t0 + t1) / 2, (FLOOR - 0.6 + H_WALL + 0.4) / 2), (HALF + 1.6 - DOOR_W / 2, 1.6, H_WALL + 1.0 - FLOOR))
    # over the door: the tympanum filling from the arch up to the wall top
    bmt = bmesh.new()
    for yy in (t0, t1):
        for j in range(len(door) - 1):
            (x0_, z0_), (x1_, z1_) = door[j], door[j + 1]
            q = [Vector((x0_, -yy, z0_)), Vector((x1_, -yy, z1_)), Vector((x1_, -yy, H_WALL + 0.4)), Vector((x0_, -yy, H_WALL + 0.4))]
            S.quad(bmt, *(q if (yy == t0) == (face > 0) else list(reversed(q))))
    stone.append(S.obj(bmt, "tympanum", S.cel(S.LAV, scale=7)))
    # lintel and curve collision: slivers following the arch
    NS = 10
    w = DOOR_W / 2 / NS
    for k in range(NS):
        xm = w * (k + 0.5)
        zc = max(z for (x_, z) in door if abs(x_) <= xm + 1e-6) if any(abs(x_) <= xm for (x_, z) in door) else DOOR_SPRING
        # height of the arch at xm (interpolated)
        zs = [z for (x_, z) in door]
        xs = [x_ for (x_, z) in door]
        zz = DOOR_SPRING
        for j in range(len(door) - 1):
            if xs[j] <= xm <= xs[j + 1] or xs[j + 1] <= xm <= xs[j]:
                f = (xm - xs[j]) / ((xs[j + 1] - xs[j]) or 1)
                zz = zs[j] + (zs[j + 1] - zs[j]) * f
        for sgn in (-1, 1):
            box(A(sgn * xm, (t0 + t1) / 2, (zz + H_WALL + 0.4) / 2), (w, 1.6, H_WALL + 0.4 - zz))
    # the door's frame: white moulding, gold keystone, a cyan line inside
    ring = [A(x_, along - face * 0.1, z) for (x_, z) in [(-DOOR_W / 2, 0)] + door + [(DOOR_W / 2, 0)]]
    stone.append(S.sweep(ring, [(-0.45, -0.3), (0.45, -0.3), (0.45, 0.3), (-0.45, 0.3)], S.cel(S.WHITE, scale=2), name="doorframe", up=Vector((0, face, 0))))
    ring_c = [A(x_ * 0.96, along - face * 0.45, z * 0.985) for (x_, z) in [(-DOOR_W / 2, 0.2)] + door + [(DOOR_W / 2, 0.2)]]
    cyan.append(S.sweep(ring_c, [(-0.07, -0.07), (0.07, -0.07), (0.07, 0.07), (-0.07, 0.07)], S.flat((1, 1, 1)), name="doorglow", up=Vector((0, face, 0))))
    kt = A(0, along - face * 0.3, DOOR_SPRING + DOOR_RISE + 0.4)
    stone.append(S.boxo((kt.x - 0.45, kt.y - 0.5, kt.z - 0.6), (kt.x + 0.45, kt.y + 0.5, kt.z + 0.6), S.flat(S.GOLD), bev=0.05, name="doorkey"))

# --- the vault: a pointed barrel of indigo panels, white transverse ribs, a cyan circuit line along the crown -----
VS = 14
def vault_pt(u, along):
    # u -1..1 across; two arcs meeting at the crown
    s = abs(u)
    ang_ = (1 - s) * math.pi / 2
    x = math.copysign(HALF + 0.4, u) * (1 - math.sin(ang_) * 0.0) * math.cos(ang_) if s > 0 else 0.0
    z = H_WALL + 0.4 + (H_VAULT - H_WALL - 0.4) * math.sin(ang_) ** 0.9
    return A(x, along, z)


bm = bmesh.new()
NA = 28
vg = [[bm.verts.new(vault_pt(-1 + 2 * i / VS, LEN * j / NA)) for i in range(VS + 1)] for j in range(NA + 1)]
for j in range(NA):
    for i in range(VS):
        bm.faces.new((vg[j][i], vg[j][i + 1], vg[j + 1][i + 1], vg[j + 1][i]))
stone.append(S.obj(bm, "vault", lambda p, n, fi, mi: N.mix(S.INDIGO, S.VOID, max(0, (p.z - H_WALL) / (H_VAULT - H_WALL)) * 0.65)))
for k in range(0, int(LEN / 8) + 1):
    along = k * 8
    pts = [vault_pt(-1 + 2 * i / 20, along) for i in range(21)]
    pts = [p + Vector((0, 0, -0.05)) - Vector((p.x, 0, 0)).normalized() * 0.05 if abs(p.x) > 0.01 else p + Vector((0, 0, -0.05)) for p in pts]
    stone.append(S.sweep(pts, [(-0.35, 0.0), (-0.25, -0.55), (0.25, -0.55), (0.35, 0.0)], S.cel(S.WHITE if k % 2 == 0 else S.PALE, scale=3), name="vaultrib", up=Vector((0, -1, 0))))
# the crown line and star specks
for sgn in (0,):
    bmcl = bmesh.new()
    S.quad(bmcl, A(-0.1, 0, H_VAULT - 0.12), A(0.1, 0, H_VAULT - 0.12), A(0.1, LEN, H_VAULT - 0.12), A(-0.1, LEN, H_VAULT - 0.12))
    cyan.append(S.glow_obj(bmcl))
for s in range(160):
    u = rr.uniform(-0.92, 0.92)
    along = rr.uniform(1, LEN - 1)
    p = vault_pt(u, along) + Vector((0, 0, -0.08))
    sz = rr.uniform(0.05, 0.15)
    bmst = bmesh.new()
    S.quad(bmst, p + Vector((-sz, 0, 0)), p + Vector((0, sz, 0)), p + Vector((sz, 0, 0)), p + Vector((0, -sz, 0)))
    cyan.append(S.glow_obj(bmst))
# cornice along the wall tops: white with a row of moon dots
for sgn in (-1, 1):
    stone.append(S.boxo((sgn * (WALL_IN - 1.0) if sgn > 0 else -HALF - 0.4, -LEN, H_WALL - 0.4), (HALF + 0.4 if sgn > 0 else -(WALL_IN - 1.0), 0, H_WALL + 0.5), S.cel(S.WHITE, scale=4), bev=0.05, name="cornice"))
    for k in range(int(LEN / 2)):
        p = A(sgn * (WALL_IN - 1.05), 1 + 2 * k, H_WALL + 0.05)
        bmd = bmesh.new()
        if sgn > 0:
            S.quad(bmd, p + Vector((0, 0.13, -0.13)), p + Vector((0, -0.13, -0.13)), p + Vector((0, -0.13, 0.13)), p + Vector((0, 0.13, 0.13)))
        else:
            S.quad(bmd, p + Vector((0, -0.13, -0.13)), p + Vector((0, 0.13, -0.13)), p + Vector((0, 0.13, 0.13)), p + Vector((0, -0.13, 0.13)))
        cyan.append(S.glow_obj(bmd))

# --- hanging crescent moons over the bridge: gold chains, glowing crescents, slowly turned -----------------------
moons = []
for k, along in enumerate((16.0, 32.0, 48.0, 64.0, 80.0, 96.0)):
    zc = 13.5 + (k % 2) * 1.5
    c = A(0, along, zc)
    stone.append(S.boxo((c.x - 0.05, c.y - 0.05, zc + 1.3), (c.x + 0.05, c.y + 0.05, H_VAULT - 0.4), S.flat(S.GOLD_D), bev=0.0, name="moonchain"))
    yaw = 0.3 * (1 if k % 2 else -1)
    d = Vector((math.sin(yaw), -math.cos(yaw), 0))  # the crescent faces down the bridge, toward whoever walks in
    t = Vector((-d.y, d.x, 0))
    bmm = bmesh.new()
    n = 18
    outer = [c + t * math.cos(a) * 1.3 + Vector((0, 0, math.sin(a) * 1.3)) for a in [math.pi * (0.5 + 1.0 * i / n) * 1.0 + math.pi * 0.0 for i in range(n + 1)]]
    outer = [c + t * math.cos(a) * 1.3 + Vector((0, 0, math.sin(a) * 1.3)) for a in [math.pi / 2 + math.pi * i / n for i in range(n + 1)]]
    inner = [c + t * (math.cos(a) * 0.95 + 0.35) + Vector((0, 0, math.sin(a) * 1.05)) for a in [math.pi / 2 + math.pi * i / n for i in range(n + 1)]]
    for i in range(n):
        S.quad(bmm, outer[i], outer[i + 1], inner[i + 1], inner[i])
        # the back face, a hair behind (quad makes its own vertices)
        S.quad(bmm, inner[i] - d * 0.04, inner[i + 1] - d * 0.04, outer[i + 1] - d * 0.04, outer[i] - d * 0.04)
    cyan.append(S.glow_obj(bmm))
    moons.append(c)
    anchors["Moon%d" % (k + 1)] = c

# the cap over the vault so nothing leaves through the top
box(A(0, LEN / 2, H_WALL + 1.0), (2 * HALF, LEN, 0.6))
anchors["Spawn"] = A(0, 4, 0)

print("objects", len(stone), "glow", len(cyan), "boxes", len(boxes))

if meshdir:
    S.export_set(meshdir, "SetBridge", stone, {"Cyan": cyan}, boxes, anchors)

if do_render:
    lights = []
    for (_, _, lamp) in sconces:
        lights.append(((lamp.x, lamp.y, lamp.z), (1.0, 0.78, 0.5), 650, 0.4))
        warm.append(S.lathe([(0.01, -0.7), (0.45, -0.4), (0.5, 0.2), (0.35, 0.7), (0.01, 0.8)], 10, S.flat((1, 1, 1)), at=lamp, name="flame", closed=False))
    for c in moons:
        lights.append(((c.x, c.y, c.z), (0.6, 0.85, 1.0), 350, 1.0))
    for (x, along) in lotus_spots[::3]:
        p = A(x, along, WATER + 0.6)
        lights.append(((p.x, p.y, p.z), (0.45, 0.85, 1.0), 60, 0.5))
    views = [
        ("entry", A(0, 3, 4.8), A(0, 60, 6.5)),
        ("water", A(-19, 31, -2.3), A(4, 64, 1.5)),
        ("bay", A(4, 33, 3.6), A(-12, 44, 3.6)),
        ("high", A(15, 4, 16), A(-6, 60, -2)),
        ("hero", A(-3.5, 6, 1.6), A(2, 46, 9)),
        ("balconyL", A(-3, 13, 3.4), A(-13, 21, 2.0)),
        ("balconyR", A(4, 36, 3.2), A(14, 44, 2.6)),
        ("balcony3", A(-3, 60, 3.4), A(-13, 68, 2.4)),
    ]
    # a cool moon fill from the vault, as the game's sanctum ambient gives
    for along in (12, 40, 72, 100):
        q = A(0, along, H_VAULT - 3)
        lights.append(((q.x, q.y, q.z), (0.62, 0.72, 1.0), 1800, 6.0))
    S.render_set(stone, {"cyan": (cyan, (0.45, 0.85, 1.0)), "warm": (warm, (1.0, 0.72, 0.38))}, outdir, "bridge", views, lights=lights, world=0.75)
