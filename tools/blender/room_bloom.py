"""The Bloom Court: the Moonwell Sanctum's fifth room, where the Lotus Knight waits (DUNGEON.md "Redesign v2").

A Suzhou scholar's garden at midnight, sunk in a cavern under a round moon oculus, deliberately unlike the rooms
before it: the Bridge is lanterns over black water, the Cistern rose sandstone, the Orrery obsidian and silver;
this is whitewashed plaster, charcoal roof tiles, dark wood and one blossoming tree. References: the Humble
Administrator's Garden (the fan pavilion "With Whom Shall I Sit", the zigzag galleries over water), the Lingering
Garden's leak windows (no two lattices alike), the Master of the Nets' moon-gate framing, Yuyuan's nine-turn
bridge and its dragon ("cloud") walls whose coping rolls like waves, cracked-ice paving and pebble mosaics,
Taihu scholar's rocks; Genshin's Liyue/Chenyu Vale for the night-garden colour (cool moonlight, warm lanterns).

The room frame: x -40..40, along 0..80, floor at 0. A moon gate in the south wall opens on the zigzag bridge
over the lotus pond; the bridge lands on the Moon Terrace (the arena, centre (0, 40), r 15) under the oculus.
Four bells, each in its own pavilion, break the Knight's Bloom Ward: Bell1 the hexagonal pavilion on the west
rocks, Bell2 the water pavilion on stilts, Bell3 the fan pavilion, Bell4 hung from the Moonbloom tree's bough.
The rockery in the north-west hides a grotto (the spirit butterfly). A vase door leads north to the Heart.

    blender -b -P tools/blender/room_bloom.py -- <outdir> [render] [export <meshdir>] [stats]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

A = S.A
ARENA = (0.0, 40.0)
ARENA_R = 15.0
ARENA_Z = 0.5
POND = (2.0, 15.0, 24.0, 9.0)  # centre x, along, radius across, radius along
POND_Z = -1.4  # the pond bed (wading depth: nobody drowns in a garden)
WATER_Z = -0.35
WALL_H = 7.5
GH = 15.6  # the gatehouse walls round the moon gate and the vase door
TOP = 30.0
OCULUS = 16.0
BELLS = {1: (-25.0, 18.0), 2: (25.0, 13.0), 3: (27.0, 63.0), 4: (-18.0, 60.0)}
TREE = (-28.0, 64.0)

# palette: whitewash and charcoal tile under blue moonlight, dark wood, a little lacquer red, blossom pink
PLASTER = N.rgb(226, 228, 240)
PLASTER_S = N.rgb(128, 134, 178)
TILE = N.rgb(58, 62, 86)
TILE_S = N.rgb(26, 28, 46)
TILE_L = N.rgb(110, 118, 156)
WOOD = N.rgb(84, 54, 58)
WOOD_S = N.rgb(40, 26, 38)
LACQ = N.rgb(170, 48, 58)
LACQ_S = N.rgb(92, 26, 46)
GRANITE = N.rgb(150, 154, 176)
GRANITE_S = N.rgb(78, 80, 112)
GRANITE_L = N.rgb(198, 202, 222)
TAIHU = N.rgb(170, 172, 190)
TAIHU_S = N.rgb(70, 72, 104)
MOSS = N.rgb(58, 108, 98)
MOSS_S = N.rgb(24, 52, 62)
MOSS_L = N.rgb(104, 160, 136)
GRASS = N.rgb(66, 122, 108)
WATER_D = N.rgb(14, 34, 58)
PINK = N.rgb(255, 178, 214)
PINK_S = N.rgb(196, 98, 156)
BARK = N.rgb(72, 56, 70)
BARK_S = N.rgb(32, 24, 40)
BRONZE = N.rgb(170, 132, 84)
BRONZE_S = N.rgb(74, 58, 52)
BRONZE_L = N.rgb(236, 206, 150)
VERDI = N.rgb(96, 170, 150)  # verdigris on the bells
BAMBOO = N.rgb(92, 150, 108)
BAMBOO_S = N.rgb(34, 72, 68)
CAVE = N.rgb(48, 46, 74)
CAVE_S = N.rgb(18, 18, 34)
CAVE_L = N.rgb(86, 84, 120)
LOTUS_G = N.rgb(52, 112, 96)

stone, pearl, rose, warm, teal, soft = [], [], [], [], [], []
boxes = []
anchors = {}
lamps = []
rr = random.Random(55)


def cel(base, shade, light=None, scale=6):
    return S.cel(base, shade, light, scale=scale)


def box(c, size, yaw=0.0):
    boxes.append((c, Vector(size), yaw))


def boxat(x, a, z0, sx, sa, z1, yaw=0.0):
    """A collision box by its middle in room coordinates (x, along), from z0 to z1, sa deep along."""
    box(A(x, a, (z0 + z1) / 2), (sx, sa, z1 - z0), yaw)


def paint(ob, painter):
    N.paint(ob, painter)
    return ob


def disk(c, r, n=16):
    bm = bmesh.new()
    vs = [bm.verts.new((c.x + math.cos(2 * math.pi * i / n) * r, c.y + math.sin(2 * math.pi * i / n) * r, c.z)) for i in range(n)]
    bm.faces.new(vs)
    return bm


def poly_prism(pts, z0, z1, painter, name="slab", bev=0.0):
    """A prism over a polygon in room coordinates [(x, along)], counter-clockwise seen from above."""
    bm = bmesh.new()
    ring = [A(x, a, 0) for (x, a) in pts]
    if _area(ring) < 0:
        ring.reverse()
    S.prism(bm, [(p.x, p.y, z0) for p in ring], [(p.x, p.y, z1) for p in ring])
    return S.obj(bm, name, painter, bev)


def _area(ring):
    return sum(ring[i].x * ring[(i + 1) % len(ring)].y - ring[(i + 1) % len(ring)].x * ring[i].y for i in range(len(ring))) / 2


def ellipse(cx, ca, rx, ra, n=48, wob=0.0, seed=0):
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        w = 1 + wob * noise.noise(Vector((math.cos(t) * 1.7 + seed, math.sin(t) * 1.7, seed * 0.3)))
        out.append((cx + math.cos(t) * rx * w, ca + math.sin(t) * ra * w))
    return out


# ---------------------------------------------------------------------------------------------------------------
# the ground: lawn, the pond bed, paths. The ground is one slab with the pond cut out (an outline ring) and the
# pond bed under it.

POND_RING = ellipse(POND[0], POND[1], POND[2], POND[3], 56, 0.12, 3)


def inside_pond(x, a, pad=0.0):
    px, pa, rx, ra = POND
    return ((x - px) / (rx + pad)) ** 2 + ((a - pa) / (ra + pad)) ** 2 < 1


def ground():
    lawn = cel(GRASS, MOSS_S, MOSS_L, scale=5)
    # the lawn: a grid of cells, skipping the pond, so the moss paint has vertices to work with
    bm = bmesh.new()
    step = 2.5
    xs = [-40 + step * i for i in range(int(80 / step) + 1)]
    for i in range(len(xs) - 1):
        for j in range(len(xs) - 1):
            x0, x1 = xs[i], xs[i + 1]
            a0, a1 = 40 + xs[j], 40 + xs[j + 1]
            mx, ma = (x0 + x1) / 2, (a0 + a1) / 2
            if inside_pond(mx, ma, -0.6):
                continue
            if (mx - ARENA[0]) ** 2 + (ma - ARENA[1]) ** 2 < (ARENA_R - 1.5) ** 2:
                continue
            S.quad(bm, A(x0, a0, 0), A(x1, a0, 0), A(x1, a1, 0), A(x0, a1, 0))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    ob = S.obj(bm, "lawn", None)
    # a soft rolling in the lawn, away from the walls and paths
    for v in ob.data.vertices:
        x, a = v.co.x, -v.co.y
        if abs(x) < 36 and 5 < a < 76:
            v.co.z += 0.18 * (noise.noise(Vector((x / 9, a / 9, 1.3))) + 0.4)
    paint(ob, lawn)
    stone.append(ob)
    # the pond bed, dark, and the water: a faint teal sheet over it
    stone.append(poly_prism(POND_RING, POND_Z - 0.4, POND_Z, S.flat(WATER_D), "pondbed"))
    bm = bmesh.new()
    ring = [A(x, a, WATER_Z) for (x, a) in POND_RING]
    if _area(ring) < 0:
        ring.reverse()
    # the water: a fan of triangles from the middle so the paint has vertices across it
    cen = bm.verts.new(A(POND[0], POND[1], WATER_Z))
    for k_ in range(4):
        pass
    vs = [bm.verts.new(p) for p in ring]
    mids = [bm.verts.new(cen.co + (p.co - cen.co) * 0.5) for p in vs]
    for i in range(len(vs)):
        j = (i + 1) % len(vs)
        bm.faces.new((cen, mids[i], mids[j]))
        bm.faces.new((mids[i], vs[i], vs[j], mids[j]))
    oc = A(ARENA[0], ARENA[1], 0)

    def water_paint(p, nrm, fi, mi):
        # deep teal, brighter where the moon (the oculus) would reflect: a broken streak toward the terrace
        d = Vector((p.x - oc.x, p.y - oc.y))
        across = abs(d.x) / max(1.0, abs(d.y))
        streak = max(0.0, 1 - across * 2.2) * (0.5 + 0.5 * math.sin(p.y * 2.3))
        col = N.mix(WATER_D, N.rgb(40, 92, 118), 0.35 + 0.25 * noise.noise(Vector((p.x / 5, p.y / 5, 0.5))))
        return N.mix(col, N.rgb(150, 190, 225), 0.45 * streak)
    stone.append(S.obj(bm, "water", water_paint))
    # ripples: thin glowing rings round the bridge piers and a few lotus spots
    for (x, a) in BRIDGE[1:-1]:
        for rr0 in (2.3, 3.1):
            soft.append(S.glow_obj(S.strip_arc(A(x, a, 0).x, A(x, a, 0).y, rr0, 0.06, 0, 2 * math.pi, WATER_Z + 0.03), "ripple"))
    # the bank: Taihu edging stones round the pond, each its own lumpy shape
    n = 46
    for i in range(n):
        t = 2 * math.pi * (i + rr.random() * 0.4) / n
        x = POND[0] + math.cos(t) * (POND[2] + 0.4)
        a = POND[1] + math.sin(t) * (POND[3] + 0.4)
        if abs(x) < 5 and a < POND[1]:
            continue  # the bridge's south landing
        if abs(x) < 4 and a > POND[1]:
            continue  # the bridge's north landing
        stone.append(rock(Vector((x, a)), 1.0 + rr.random() * 0.9, 0.9 + rr.random() * 1.1, seed=i, z0=POND_Z))
    # collision: the lawn slabs round the pond and the pond bed (wading, 1.4 down)
    boxat(0, 40, -1, 80, 80, 0) if False else None
    for (x0, x1, a0, a1) in ((-40, 40, 0, POND[1] - POND[3] - 0.4), (-40, 40, POND[1] + POND[3] + 0.4, 80)):
        boxat((x0 + x1) / 2, (a0 + a1) / 2, -1.0, x1 - x0, a1 - a0, 0.0)
    for k in range(9):
        a0 = POND[1] - POND[3] + 2 * POND[3] * k / 9
        a1 = a0 + 2 * POND[3] / 9
        am = (a0 + a1) / 2
        edge = max(abs(a0 - POND[1]), abs(a1 - POND[1]))
        half = POND[2] * math.sqrt(max(0.0, 1 - (edge / POND[3]) ** 2))
        wide = POND[2] * math.sqrt(max(0.0, 1 - ((am - POND[1]) / POND[3]) ** 2))
        lo, hi = POND[0] - half, POND[0] + half
        boxat((-40 + lo) / 2, am, -1.0, lo + 40, a1 - a0 + 0.02, 0.0)
        boxat((hi + 40) / 2, am, -1.0, 40 - hi, a1 - a0 + 0.02, 0.0)
        boxat(POND[0], am, POND_Z - 1, 2 * wide, a1 - a0 + 0.02, POND_Z)


def rock(c, r, h, seed=0, z0=0.0, col=None, tall=False):
    """A Taihu scholar's rock: a lumpy, pitted, faceted stone (a noisy icosphere, flattened or stretched)."""
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=1.0)
    for v in bm.verts:
        p = v.co
        k = noise.noise(p * 1.6 + Vector((seed * 3.1, seed * 1.7, 0)))
        holes = noise.noise(p * 3.4 + Vector((seed, 0, seed)))
        s = 1 + 0.35 * k - (0.25 if holes > 0.35 else 0)
        v.co = Vector((p.x * r * s, p.y * r * s, (p.z * 0.5 + 0.5) * h * s))
    ob = S.obj(bm, "taihu", None)
    ob.location = A(c.x, c.y, z0)
    paint(ob, col or cel(TAIHU, TAIHU_S, (0.9, 0.92, 1.0), scale=1.2))
    return ob


# ---------------------------------------------------------------------------------------------------------------
# cracked-ice paving: a convex region cut by random lines into shards, each a stone set a hair apart (the classic
# Suzhou "ice-ray" pattern)

def cut(poly, p, d):
    """Split a convex polygon [(x, y)] by the line through p along d: (left, right)."""
    nrm = (-d[1], d[0])
    side = [(q[0] - p[0]) * nrm[0] + (q[1] - p[1]) * nrm[1] for q in poly]
    L, R = [], []
    for i in range(len(poly)):
        j = (i + 1) % len(poly)
        a, b = poly[i], poly[j]
        sa, sb = side[i], side[j]
        (L if sa >= 0 else R).append(a)
        if (sa >= 0) != (sb >= 0):
            t = sa / (sa - sb)
            m = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
            L.append(m)
            R.append(m)
    return L, R


def poly_area(poly):
    return abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))) / 2


def ice(poly, min_area, rnd):
    out, todo = [], [poly]
    while todo:
        p = todo.pop()
        ar = poly_area(p)
        if ar < min_area or len(p) < 3:
            out.append(p)
            continue
        cx = sum(q[0] for q in p) / len(p)
        cy = sum(q[1] for q in p) / len(p)
        ang = rnd.random() * math.pi
        l, r = cut(p, (cx + rnd.uniform(-0.3, 0.3), cy + rnd.uniform(-0.3, 0.3)), (math.cos(ang), math.sin(ang)))
        if len(l) < 3 or len(r) < 3 or poly_area(l) < min_area * 0.25 or poly_area(r) < min_area * 0.25:
            out.append(p)
            continue
        todo += [l, r]
    return out


def shrink(poly, d):
    cx = sum(q[0] for q in poly) / len(poly)
    cy = sum(q[1] for q in poly) / len(poly)
    out = []
    for (x, y) in poly:
        v = Vector((x - cx, y - cy))
        L = v.length
        k = max(0.0, (L - d)) / L if L > 1e-6 else 0
        out.append((cx + v.x * k, cy + v.y * k))
    return out


def terrace():
    """The Moon Terrace: a round stage of cracked-ice granite, a carved kerb, three steps down to the lawn, a
    glowing lotus inlaid in its heart."""
    cx, ca = ARENA
    # the stepped kerb rings (each a sector ring)
    for (r0, r1, z) in ((ARENA_R, ARENA_R + 0.9, ARENA_Z - 0.17), (ARENA_R + 0.9, ARENA_R + 1.8, ARENA_Z - 0.34)):
        stone.append(S.sector(cx, -ca, r0, r1, 0, 2 * math.pi, -0.2, z, cel(GRANITE, GRANITE_S, GRANITE_L, 4), 0.05, steps=72, name="kerb"))
    stone.append(S.sector(cx, -ca, ARENA_R - 0.6, ARENA_R, 0, 2 * math.pi, -0.2, ARENA_Z + 0.05, cel(GRANITE_L, GRANITE, None, 4), 0.06, steps=72, name="kerb"))
    # the shards: an octagon cut into ice pieces, kept inside the kerb
    rnd = random.Random(7)
    oct_ = [(cx + math.cos(i * math.pi / 8) * (ARENA_R - 0.5), ca + math.sin(i * math.pi / 8) * (ARENA_R - 0.5)) for i in range(16)]
    grout = []
    for sh in ice(oct_, 3.2, rnd):
        mx_ = sum(q[0] for q in sh) / len(sh)
        my_ = sum(q[1] for q in sh) / len(sh)
        if math.hypot(mx_ - cx, my_ - ca) < 3.6:
            continue  # the lotus inlay
        s2 = shrink(sh, 0.09)
        if len(s2) >= 3 and poly_area(s2) > 0.1:
            tone = rnd.random()
            col = N.mix(GRANITE, GRANITE_L, 0.15 + 0.35 * tone)
            stone.append(poly_prism(s2, ARENA_Z - 0.3, ARENA_Z, cel(col, GRANITE_S, GRANITE_L, 3), "ice"))
    stone.append(poly_prism(ellipse(cx, ca, ARENA_R - 0.4, ARENA_R - 0.4, 48), ARENA_Z - 0.6, ARENA_Z - 0.12, S.flat(N.rgb(40, 40, 64)), "grout"))
    stone.append(S.sector(cx, -ca, 2.9, 4.4, 0, 2 * math.pi, ARENA_Z - 0.3, ARENA_Z + 0.04, cel(GRANITE_L, GRANITE, None, 3), 0.05, steps=48, name="inlayring"))
    for i in range(16):
        t = 2 * math.pi * i / 16
        stone.append(S.boxo((-0.03, -0.75, 0), (0.03, 0.75, 0.02), S.flat(GRANITE_S), 0.0, "inlayjoint"))
        S.place(stone[-1], A(cx + math.cos(t) * 3.65, ca + math.sin(t) * 3.65, ARENA_Z + 0.035), -t + math.pi / 2)
    # the lotus inlay: a disc of pale marble, eight petals and a seed pod drawn in glow
    stone.append(S.sector(cx, -ca, 0, 3.0, 0, 2 * math.pi, ARENA_Z - 0.3, ARENA_Z + 0.02, cel(PLASTER, PLASTER_S, None, 3), 0.04, steps=40, name="inlay"))
    for i in range(8):
        t = i * math.pi / 4 + math.pi / 8
        pts = []
        for k in range(13):
            u = k / 12
            w = math.sin(u * math.pi) * 0.55 * (1 - 0.4 * u)
            r = 0.9 + u * 1.9
            pts.append((t, r, w))
        bm = bmesh.new()
        prev = None
        for (tt, r, w) in pts:
            dx, dy = math.cos(tt), -math.sin(tt)
            px, py = -dy, dx
            o = (cx + dx * r, -ca + dy * r)
            a_ = bm.verts.new((o[0] + px * (w + 0.06), o[1] + py * (w + 0.06), ARENA_Z + 0.05))
            b_ = bm.verts.new((o[0] + px * w, o[1] + py * w, ARENA_Z + 0.05))
            c_ = bm.verts.new((o[0] - px * w, o[1] - py * w, ARENA_Z + 0.05))
            d_ = bm.verts.new((o[0] - px * (w + 0.06), o[1] - py * (w + 0.06), ARENA_Z + 0.05))
            if prev:
                bm.faces.new((prev[0], prev[1], b_, a_))
                bm.faces.new((prev[2], prev[3], d_, c_))
            prev = (a_, b_, c_, d_)
        rose.append(S.glow_obj(bm, "petal"))
    rose.append(S.glow_obj(S.strip_arc(cx, -ca, 0.75, 0.1, 0, 2 * math.pi, ARENA_Z + 0.05), "pod"))
    pearl.append(S.glow_obj(S.strip_arc(cx, -ca, 2.95, 0.1, 0, 2 * math.pi, ARENA_Z + 0.06), "ring"))
    pearl.append(S.glow_obj(S.strip_arc(cx, -ca, ARENA_R - 0.3, 0.12, 0, 2 * math.pi, ARENA_Z + 0.07, steps=96), "ring"))
    for i in range(7):
        t = 2 * math.pi * i / 7
        pearl.append(S.glow_obj(disk(A(cx + math.cos(t) * 0.42, ca + math.sin(t) * 0.42, ARENA_Z + 0.06), 0.11, 6), "seed"))
    # twelve moon phases round the rim, each a small inlaid disc (dark to full and back)
    for i in range(12):
        t = 2 * math.pi * i / 12 + math.pi / 12
        c = A(cx + math.cos(t) * (ARENA_R - 1.6), ca + math.sin(t) * (ARENA_R - 1.6), ARENA_Z + 0.04)
        stone.append(S.lathe([(0.01, -0.3), (0.62, -0.3), (0.62, 0.0), (0.01, 0.0)], 20, S.flat(N.rgb(54, 56, 92)), at=c, name="phase"))
        ph = abs(6 - i) / 6.0  # 1 = full
        bm = bmesh.new()
        n = 16
        vs = []
        for k in range(n + 1):
            ang = -math.pi / 2 + math.pi * k / n
            vs.append(bm.verts.new((c.x + math.cos(ang) * 0.5, c.y + math.sin(ang) * 0.5, c.z + 0.03)))
        for k in range(n + 1):
            ang = math.pi / 2 - math.pi * k / n
            vs.append(bm.verts.new((c.x + math.cos(ang) * 0.5 * (2 * ph - 1) * (-1 if i > 6 else 1), c.y + math.sin(ang) * 0.5, c.z + 0.03)))
        if ph > 0.05:
            try:
                bm.faces.new(vs[:-1])
            except ValueError:
                pass
            pearl.append(S.glow_obj(bm, "phase"))
    # four stair flights down to the lawn (south to the bridge, east, west, north)
    for ang in (math.pi * 1.5, 0.0, math.pi, math.pi * 0.5):
        for k in range(3):
            r0 = ARENA_R + 0.2 + k * 0.9
            z = ARENA_Z - 0.17 * (k + 1)
            w = 4.2 - 0.3 * k
            c = A(cx + math.cos(ang) * (r0 + 0.45), ca + math.sin(ang) * (r0 + 0.45), z / 2 - 0.1)
            ob = S.boxo((-w / 2, -0.5, -z / 2 - 0.2), (w / 2, 0.5, z / 2), cel(GRANITE_L, GRANITE_S, None, 3), 0.05, "step")
            S.place(ob, c, -ang + math.pi / 2 + math.pi)
            stone.append(ob)
    # eight stone lanterns on the kerb (Chinese garden lanterns: a lotus base, a pillar, a pierced firebox, a
    # curled roof), each slightly different, their firelight the room's warm light (anchors Lamp1..8)
    for i in range(8):
        t = 2 * math.pi * i / 8 + math.pi / 8
        c = A(cx + math.cos(t) * (ARENA_R + 0.45), ca + math.sin(t) * (ARENA_R + 0.45), ARENA_Z - 0.1)
        stone_lantern(c, i)
    # collision: the terrace as strips, the kerb rings as thinner strips
    for b in S.disk_boxes(cx, -ca, ARENA_R + 0.9, -1.0, ARENA_Z - 0.17, n=12):
        boxes.append(b)
    for b in S.disk_boxes(cx, -ca, ARENA_R, -1.0, ARENA_Z, n=14):
        boxes.append(b)


def stone_lantern(c, i):
    g = cel(GRANITE, GRANITE_S, GRANITE_L, 2)
    h = 2.6 + 0.25 * (i % 3)
    prof_base = [(0.01, 0.0), (0.62, 0.0), (0.66, 0.14), (0.5, 0.22), (0.24, 0.3)]
    stone.append(S.lathe(prof_base, 8, g, at=c, name="lantern"))
    # lotus petals round the base
    for k in range(8):
        t = 2 * math.pi * k / 8
        p = c + Vector((math.cos(t) * 0.5, math.sin(t) * 0.5, 0.2))
        stone.append(S.sweep([p, p + Vector((math.cos(t) * 0.14, math.sin(t) * 0.14, 0.18))], [(-0.12, -0.03), (0.12, -0.03), (0.0, 0.05)], g, name="lotus", up=Vector((math.cos(t), math.sin(t), 0)).cross(Vector((0, 0, 1)))))
    stone.append(S.lathe([(0.2, 0.3), (0.17, h * 0.5), (0.24, h * 0.5 + 0.1)], 8, g, at=c, name="lantern"))
    fz = h * 0.5 + 0.1
    stone.append(S.lathe([(0.01, fz), (0.42, fz), (0.42, fz + 0.12), (0.01, fz + 0.12)], 6, g, at=c, name="lantern"))
    # the firebox: four posts and the glowing core seen between them (a moon window on two sides, a square on two)
    for k in range(4):
        t = math.pi / 4 + k * math.pi / 2
        p = c + Vector((math.cos(t) * 0.33, math.sin(t) * 0.33, fz + 0.12))
        stone.append(S.boxo((p.x - 0.07, p.y - 0.07, p.z), (p.x + 0.07, p.y + 0.07, p.z + 0.62), g, 0.02, "lantern"))
    warm.append(S.lathe([(0.01, fz + 0.16), (0.2, fz + 0.2), (0.24, fz + 0.4), (0.2, fz + 0.62), (0.01, fz + 0.68)], 8, S.flat((1, 1, 1)), at=c, name="flame"))
    lamps.append(c + Vector((0, 0, fz + 0.45)))
    anchors["Lamp%d" % (i + 1)] = c + Vector((0, 0, fz + 0.45))
    # the curled roof: a hexagonal cap whose corners lift
    rz = fz + 0.74
    bm = bmesh.new()
    n = 6
    lo, mid, hi = [], [], []
    for k in range(n):
        t = 2 * math.pi * k / n + (i % 2) * math.pi / 6
        lo.append(bm.verts.new((c.x + math.cos(t) * 0.62, c.y + math.sin(t) * 0.62, c.z + rz + 0.14)))
        mid.append(bm.verts.new((c.x + math.cos(t) * 0.5, c.y + math.sin(t) * 0.5, c.z + rz + 0.06)))
        hi.append(bm.verts.new((c.x + math.cos(t) * 0.18, c.y + math.sin(t) * 0.18, c.z + rz + 0.34)))
    top = bm.verts.new((c.x, c.y, c.z + rz + 0.44))
    for k in range(n):
        j = (k + 1) % n
        bm.faces.new((mid[k], mid[j], lo[j], lo[k]))
        bm.faces.new((lo[k], lo[j], hi[j], hi[k]))
        bm.faces.new((hi[k], hi[j], top))
    bm.faces.new(list(reversed(mid)))
    stone.append(S.obj(bm, "lantern", cel(GRANITE, GRANITE_S, GRANITE_L, 2)))
    stone.append(S.lathe([(0.01, rz + 0.44), (0.1, rz + 0.5), (0.07, rz + 0.66), (0.01, rz + 0.78)], 8, g, at=c, name="finial"))
    box(c + Vector((0, 0, h / 2 + 0.6)), (0.7, 0.7, h + 1.2))


# ---------------------------------------------------------------------------------------------------------------
# the zigzag bridge: a granite deck on stone piers, a low rail of carved panels, turning at each pier (spirits walk
# only in straight lines, the old saying goes)

BRIDGE = [(0.0, 1.0), (0.0, 5.0), (-4.5, 8.0), (2.5, 12.5), (-3.0, 17.0), (2.0, 21.0), (0.0, 23.8)]
DECK_Z = 0.35
DECK_W = 3.6


def bridge():
    g = cel(GRANITE, GRANITE_S, GRANITE_L, 3)
    gl = cel(GRANITE_L, GRANITE, None, 3)
    for i in range(len(BRIDGE) - 1):
        p, q = Vector(BRIDGE[i]), Vector(BRIDGE[i + 1])
        d = q - p
        L = d.length
        yaw = math.atan2(d.y, d.x)
        mid = (p + q) / 2
        # the deck slab, overlapping into the next by half its width so the turns are solid
        ob = S.boxo((-L / 2 - DECK_W / 2, -DECK_W / 2, DECK_Z - 0.35), (L / 2 + DECK_W / 2, DECK_W / 2, DECK_Z), gl, 0.05, "deck")
        S.place(ob, A(mid.x, mid.y, 0), -yaw)
        stone.append(ob)
        # slab joints across the deck
        for k in range(1, int(L / 1.6)):
            u = -L / 2 + k * L / int(L / 1.6)
            j = S.boxo((u - 0.03, -DECK_W / 2 + 0.05, DECK_Z - 0.02), (u + 0.03, DECK_W / 2 - 0.05, DECK_Z + 0.005), S.flat(GRANITE_S), 0.0, "joint")
            S.place(j, A(mid.x, mid.y, 0), -yaw)
            stone.append(j)
        # rails both sides: a rounded top rail on posts, with carved panels (a cloud scroll) between
        for side in (-1, 1):
            off = side * (DECK_W / 2 - 0.18)
            rail = S.boxo((-L / 2 + 0.2, off - 0.13, DECK_Z + 0.95), (L / 2 - 0.2, off + 0.13, DECK_Z + 1.12), gl, 0.06, "rail")
            S.place(rail, A(mid.x, mid.y, 0), -yaw)
            stone.append(rail)
            panel = S.boxo((-L / 2 + 0.3, off - 0.06, DECK_Z + 0.12), (L / 2 - 0.3, off + 0.06, DECK_Z + 0.8), g, 0.03, "panel")
            S.place(panel, A(mid.x, mid.y, 0), -yaw)
            stone.append(panel)
            for k in range(int(L / 2.2) + 1):
                u = -L / 2 + 0.3 + k * (L - 0.6) / max(1, int(L / 2.2))
                post = S.boxo((u - 0.16, off - 0.16, DECK_Z), (u + 0.16, off + 0.16, DECK_Z + 1.3), g, 0.05, "post")
                S.place(post, A(mid.x, mid.y, 0), -yaw)
                stone.append(post)
                cap = S.lathe([(0.01, 0), (0.15, 0.02), (0.18, 0.12), (0.1, 0.26), (0.01, 0.32)], 8, gl, name="postcap")
                S.place(cap, A(mid.x, mid.y, DECK_Z + 1.3) + Vector((math.cos(-yaw) * u - math.sin(-yaw) * off, math.sin(-yaw) * u + math.cos(-yaw) * off, 0)))
                stone.append(cap)
            # the cloud scroll on the panel's face: a raised spiral pair
            for k in range(max(1, int(L / 2.6))):
                u = -L / 2 + (k + 0.5) * L / max(1, int(L / 2.6))
                pts = []
                for s in range(14):
                    a_ = s / 13 * 3.4 * math.pi
                    rad = 0.06 + 0.024 * a_
                    pts.append(Vector((u + math.cos(a_) * rad * (1 if s < 7 else 1), off + side * 0.07, DECK_Z + 0.46 + math.sin(a_) * rad)))
                sc = S.sweep(pts, [(-0.025, -0.02), (0.025, -0.02), (0.025, 0.02), (-0.025, 0.02)], S.flat(GRANITE_L), name="scroll", up=Vector((0, 1, 0)))
                S.place(sc, A(mid.x, mid.y, 0), -yaw)
                stone.append(sc)
        # collision: the deck, and each rail as a thin wall the player cannot step over
        c = A(mid.x, mid.y, (DECK_Z - 1.5) / 2 + 0.0)
        box(A(mid.x, mid.y, (DECK_Z + POND_Z - 0.5) / 2), (L + DECK_W * 0.6, DECK_W, DECK_Z - POND_Z + 0.5), -yaw)
        for side in (-1, 1):
            off = side * (DECK_W / 2 - 0.18)
            o = A(mid.x, mid.y, DECK_Z + 0.65) + Vector((-math.sin(-yaw) * off, math.cos(-yaw) * off, 0))
            box(o, (max(0.5, L - 0.9), 0.32, 1.3), -yaw)
    # the piers under each turn: a stack of rough-hewn blocks into the water
    for (x, a) in BRIDGE[1:-1]:
        c = A(x, a, POND_Z)
        stone.append(S.boxo((c.x - 1.5, c.y - 1.5, POND_Z - 0.2), (c.x + 1.5, c.y + 1.5, DECK_Z - 0.36), cel(GRANITE_S, N.rgb(40, 44, 70), GRANITE, 2), 0.12, "pier"))
        stone.append(S.boxo((c.x - 1.8, c.y - 1.8, POND_Z - 0.2), (c.x + 1.8, c.y + 1.8, POND_Z + 0.5), cel(TAIHU_S, N.rgb(30, 32, 56), None, 2), 0.2, "pier"))


# ---------------------------------------------------------------------------------------------------------------
# lotus: pads lying on the water, buds and open flowers glowing faint pink (the room's name)

def lotus():
    rnd = random.Random(12)
    padc = cel(LOTUS_G, N.rgb(22, 60, 64), N.rgb(110, 170, 140), 2)
    spots = []
    tries = 0
    while len(spots) < 34 and tries < 600:
        tries += 1
        t = rnd.random() * 2 * math.pi
        rad = math.sqrt(rnd.random()) * 0.88
        x = POND[0] + math.cos(t) * POND[2] * rad
        a = POND[1] + math.sin(t) * POND[3] * rad
        # keep clear of the bridge (each segment's line, with room)
        clear = True
        for i in range(len(BRIDGE) - 1):
            p, q = Vector(BRIDGE[i]), Vector(BRIDGE[i + 1])
            d = q - p
            u = max(0.0, min(1.0, (Vector((x, a)) - p).dot(d) / d.length_squared))
            if (p + d * u - Vector((x, a))).length < 3.4:
                clear = False
        if abs(x - 24) < 5 and abs(a - 13) < 5:
            clear = False  # the water pavilion
        for (sx, sa, _) in spots:
            if math.hypot(sx - x, sa - a) < 1.9:
                clear = False
        if clear:
            spots.append((x, a, 0.7 + rnd.random() * 0.8))
    for k, (x, a, r) in enumerate(spots):
        # a pad: a disc with a notch, its rim curling up a little
        bm = bmesh.new()
        n = 14
        notch = rnd.random() * 2 * math.pi
        cen = bm.verts.new(A(x, a, WATER_Z + 0.04))
        ring = []
        for i in range(n + 1):
            t = notch + 0.35 + (2 * math.pi - 0.7) * i / n
            ring.append(bm.verts.new(A(x + math.cos(t) * r, a + math.sin(t) * r, WATER_Z + 0.07 + 0.05 * (i % 2))))
        for i in range(n):
            bm.faces.new((cen, ring[i], ring[i + 1]))
        bm.faces.new((cen, ring[n], ring[0])) if False else None
        stone.append(S.obj(bm, "pad", padc))
        if k % 3 == 0:
            flower(A(x + 0.1, a, WATER_Z + 0.1), 0.38 + 0.12 * rnd.random(), k)
        elif k % 3 == 1 and k % 2 == 0:
            # a bud on its stem
            c = A(x - 0.2, a + 0.1, WATER_Z)
            stone.append(K.tube([c, c + Vector((0.05, 0, 0.45)), c + Vector((0.02, 0, 0.9))], 0.03, 5, "stem"))
            paint(stone[-1], S.flat(LOTUS_G))
            stone.append(S.lathe([(0.01, 0.85), (0.12, 0.95), (0.13, 1.08), (0.06, 1.24), (0.01, 1.3)], 8, cel(PINK, PINK_S, (1, 1, 1), 1), at=c, name="bud"))
            rose.append(S.lathe([(0.01, 1.2), (0.035, 1.26), (0.01, 1.31)], 5, S.flat((1, 1, 1)), at=c, name="budtip"))
    anchors["PondMiddle"] = A(POND[0], POND[1], WATER_Z)


def flower(c, s, k):
    """An open lotus: two rings of cupped petals (pale outer, glowing pink-white inner) round a golden pod."""
    for ring, (n, r0, lift, colr) in enumerate(((8, 0.18, 0.45, PINK), (6, 0.1, 0.75, (1, 0.9, 0.96)))):
        for i in range(n):
            t = 2 * math.pi * (i + 0.5 * ring) / n + k
            d = Vector((math.cos(t), math.sin(t), 0))
            side = Vector((-d.y, d.x, 0))
            base = c + d * r0 * s * 2
            tip = c + d * s * (1.0 - 0.2 * ring) * 2 + Vector((0, 0, s * lift * 2))
            mid = (base + tip) / 2 + d * 0.1 * s - Vector((0, 0, 0.04 * s))
            bm = bmesh.new()
            w = s * (0.42 - 0.08 * ring) * 2
            vs = [bm.verts.new(base), bm.verts.new(mid + side * w * 0.5), bm.verts.new(tip), bm.verts.new(mid - side * w * 0.5), bm.verts.new(mid - Vector((0, 0, 0.03)))]
            bm.faces.new((vs[0], vs[1], vs[4]))
            bm.faces.new((vs[1], vs[2], vs[4]))
            bm.faces.new((vs[2], vs[3], vs[4]))
            bm.faces.new((vs[3], vs[0], vs[4]))
            if ring == 0:
                stone.append(S.obj(bm, "petal", cel(PINK, PINK_S, (1, 1, 1), 1)))
            else:
                rose.append(S.glow_obj(bm, "petal"))
    stone.append(S.lathe([(0.01, 0.0), (0.16 * s * 2, 0.08 * s), (0.14 * s * 2, 0.22 * s), (0.01, 0.24 * s)], 8, S.flat(N.rgb(232, 196, 110)), at=c + Vector((0, 0, 0.05)), name="pod"))


# ---------------------------------------------------------------------------------------------------------------
# roofs: the soul of the garden. A Suzhou roof is concave (it sags between ridge and eave) and its corners sweep
# up like a swallow's tail (feiyan). Built from rings: the eave ring is a polygon whose corners lift.

def roof(c, n, R, eave_z, ridge_z, lift=0.9, rot=0.0, segs=4, rows=9, painter=None, sweep=1.0, fan=None):
    """A pavilion roof over an n-sided plan (radius R to the corners at the eave), rows of rings up to the ridge.
    fan: (a0, a1, r_in, r_out) draws a fan-shaped roof instead (the fan pavilion), lifting at its four corners."""
    painter = painter or tile_paint(n, rot, c)
    bm = bmesh.new()
    grid = []
    if fan:
        a0, a1, r_in, r_out = fan
        cols = 22
        for k in range(rows + 1):
            t = k / rows
            row = []
            for i in range(cols + 1):
                u = i / cols
                ang = a0 + (a1 - a0) * u
                # the roof rises from both eaves (outer and inner) to a ridge midway
                rr_ = r_out + (r_in - r_out) * t
                h = math.sin(t * math.pi)
                corner = max(1 - min(u, 1 - u) * 6, 0) ** 2
                edge = max(1 - min(t, 1 - t) * 5, 0)
                z = eave_z + (ridge_z - eave_z) * (h ** 0.6) + lift * corner * edge
                row.append(bm.verts.new((c.x + math.cos(ang) * rr_, c.y + math.sin(ang) * rr_, z)))
            grid.append(row)
        for k in range(rows):
            for i in range(cols):
                bm.faces.new((grid[k][i], grid[k][i + 1], grid[k + 1][i + 1], grid[k + 1][i]))
    else:
        per = segs
        m = n * per
        for k in range(rows + 1):
            t = k / rows
            row = []
            for i in range(m):
                side, f = divmod(i, per)
                f = f / per
                a0_ = 2 * math.pi * side / n + rot
                a1_ = 2 * math.pi * (side + 1) / n + rot
                p0 = Vector((math.cos(a0_), math.sin(a0_)))
                p1 = Vector((math.cos(a1_), math.sin(a1_)))
                p = p0 + (p1 - p0) * f
                corner = (1 - min(f, 1 - f) * 2) ** 3  # 1 at a corner, 0 mid-side
                # concave: the radius shrinks fast near the eave, slowly near the ridge
                rad = R * (1 - t) ** 1.25 * (1 + 0.08 * corner * (1 - t))
                z = eave_z + (ridge_z - eave_z) * (t ** 0.75) + lift * corner * (1 - t) ** 3 * sweep
                row.append(bm.verts.new((c.x + p.x * rad, c.y + p.y * rad, z)))
            grid.append(row)
        for k in range(rows):
            for i in range(m):
                j = (i + 1) % m
                if k == rows - 1:
                    pass
                bm.faces.new((grid[k][i], grid[k][j], grid[k + 1][j], grid[k + 1][i]))
    grid = [[_Co(v.co.copy()) for v in row] for row in grid]
    ob = S.obj(bm, "roof", None)
    K.solidify(ob, 0.22, -1)
    N.apply_mods(ob)
    paint(ob, painter)
    return ob, grid


class _Co:
    def __init__(self, co):
        self.co = co


def tile_paint(n, rot, c):
    """Charcoal tile in rows: a darker groove every tile's width, a pale moonlit band on the eave's drip line."""
    def f(p, nrm, fi, mi):
        v = Vector((p.x - c.x, p.y - c.y))
        ang = math.atan2(v.y, v.x)
        k = math.sin(ang * 46) * 0.5 + 0.5
        col = N.mix(TILE_S, TILE, 0.55 + 0.45 * k)
        if nrm.z > 0.55:
            col = N.mix(col, TILE_L, 0.35)
        if nrm.z < -0.2:
            col = N.mix(WOOD_S, WOOD, 0.4)  # the underside: the rafters' dark wood
        return col
    return f


def ridges(grid, n, per, painter, tip=True, thick=0.13):
    """Ridge beams up each corner of the roof, ending in an upswept glowing-gold tip (the swallow's tail)."""
    out = []
    rows = len(grid)
    for side in range(n):
        i = side * per
        pts = [grid[k][i].co.copy() + Vector((0, 0, 0.16)) for k in range(rows)]
        # the tail: carry the line out and up past the eave
        d = (pts[0] - pts[1])
        d.z = 0
        d.normalize()
        tail = [pts[0] + d * 0.5 + Vector((0, 0, 0.32)), pts[0] + d * 0.85 + Vector((0, 0, 0.8))]
        line = list(reversed(tail)) + pts
        out.append(K.tube(line, lambda t: thick * (0.7 + 0.5 * t), 6, "ridge"))
        paint(out[-1], painter)
        if tip:
            pearl.append(S.lathe([(0.01, -0.08), (0.1, 0.0), (0.01, 0.1)], 6, S.flat((1, 1, 1)), at=tail[-1] + Vector((0, 0, 0.05)), name="tip"))
    return out


def pillar(c, h, r, painter=None, base=True):
    out = []
    painter = painter or cel(LACQ, LACQ_S, N.rgb(220, 120, 120), 2)
    out.append(S.lathe([(r, 0.2), (r * 0.92, h * 0.5), (r, h - 0.1), (r * 1.15, h)], 10, painter, at=c, name="pillar", closed=False))
    if base:
        out.append(S.lathe([(0.01, 0.0), (r * 1.7, 0.0), (r * 1.8, 0.12), (r * 1.5, 0.3), (r * 1.15, 0.38)], 10, cel(GRANITE, GRANITE_S, GRANITE_L, 2), at=c, name="plinth"))
    return out


def bracket_ring(c, n, R, z, rot, painter):
    """Under the eave: a beam round the top of the pillars and a carved fringe (guaxian, hanging lattice) between."""
    out = []
    for k in range(n):
        a0 = 2 * math.pi * k / n + rot
        a1 = 2 * math.pi * (k + 1) / n + rot
        p = c + Vector((math.cos(a0) * R, math.sin(a0) * R, z))
        q = c + Vector((math.cos(a1) * R, math.sin(a1) * R, z))
        out.append(S.sweep([p, q], [(-0.16, -0.22), (0.16, -0.22), (0.16, 0.22), (-0.16, 0.22)], painter, name="beam"))
        # the fringe: a little lattice of frets hanging under the beam
        steps = 7
        for s in range(1, steps):
            u = s / steps
            m = p + (q - p) * u
            drop = 0.35 + 0.18 * math.sin(u * math.pi)
            out.append(S.sweep([m - Vector((0, 0, 0.2)), m - Vector((0, 0, 0.2 + drop))], [(-0.04, -0.04), (0.04, -0.04), (0.04, 0.04), (-0.04, 0.04)], painter, name="fret"))
        lo = [p + (q - p) * u - Vector((0, 0, 0.2 + 0.35 + 0.18 * math.sin(u * math.pi))) for u in [s / 12 for s in range(1, 12)]]
        out.append(S.sweep(lo, [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], painter, name="fret"))
    return out


def bell(c, scale=1.0):
    """A bronze temple bell (a Chinese zhong): flared lip, bands of raised bosses, a dragon-loop crown, verdigris in
    the hollows. Built round its hanging point c (the bell hangs below it)."""
    out = []
    s = scale
    prof = [(0.01, -1.9), (0.72, -1.9), (0.8, -1.82), (0.74, -1.7), (0.66, -1.2), (0.6, -0.6), (0.56, -0.25), (0.42, -0.08), (0.01, -0.02)]
    prof = [(r * s, z * s) for (r, z) in prof]

    def bronze(p, n, fi, mi):
        col = N.mix(BRONZE_S, BRONZE, 0.5 + 0.5 * max(0.0, n.z * 0.5 + 0.5))
        if noise.noise(p * 3.0) > 0.25:
            col = N.mix(col, VERDI, 0.55)
        if n.z > 0.5:
            col = N.mix(col, BRONZE_L, 0.4)
        return col
    out.append(S.lathe(prof, 20, bronze, at=c, name="bell", closed=False))
    # the inside, dark, and the lip band
    out.append(S.lathe([(0.7 * s, -1.88 * s), (0.6 * s, -1.2 * s), (0.01, -1.1 * s)], 20, S.flat(N.rgb(30, 24, 30)), at=c, name="bellin"))
    for z in (-1.62, -0.95, -0.42):
        rad = 0.75 if z < -1.5 else (0.63 if z < -0.8 else 0.57)
        out.append(S.lathe([(rad * s, (z - 0.04) * s), ((rad + 0.05) * s, z * s), (rad * s, (z + 0.04) * s)], 20, S.flat(BRONZE_L), at=c, name="bellband"))
    # nine bosses in each of four panels
    for q in range(4):
        for r_ in range(3):
            for col in range(3):
                t = q * math.pi / 2 + (col - 1) * 0.2
                z = (-0.6 - r_ * 0.17) * s
                rad = (0.6 + r_ * 0.015) * s
                p = c + Vector((math.cos(t) * rad, math.sin(t) * rad, z))
                out.append(S.lathe([(0.01, 0), (0.045 * s, 0.02 * s), (0.03 * s, 0.07 * s), (0.01, 0.08 * s)], 6, S.flat(BRONZE_L), name="boss"))
                out[-1].matrix_world = Matrix.Translation(p) @ Matrix.Rotation(math.pi / 2, 4, Vector((-math.sin(t), math.cos(t), 0)))
    # the striking lotus on two sides
    for t in (math.pi / 4, math.pi * 1.25):
        p = c + Vector((math.cos(t) * 0.7 * s, math.sin(t) * 0.7 * s, -1.4 * s))
        out.append(S.lathe([(0.01, 0), (0.16 * s, 0.02 * s), (0.12 * s, 0.05 * s), (0.01, 0.06 * s)], 10, S.flat(BRONZE_L), name="lotus"))
        out[-1].matrix_world = Matrix.Translation(p) @ Matrix.Rotation(math.pi / 2, 4, Vector((-math.sin(t), math.cos(t), 0)))
    # the crown: a pulao dragon loop
    pts = [c + Vector((-0.3 * s, 0, -0.05 * s)), c + Vector((-0.26 * s, 0, 0.18 * s)), c + Vector((0, 0, 0.3 * s)), c + Vector((0.26 * s, 0, 0.18 * s)), c + Vector((0.3 * s, 0, -0.05 * s))]
    out.append(K.tube(pts, 0.07 * s, 6, "crown"))
    paint(out[-1], S.flat(BRONZE))
    return out


# ---------------------------------------------------------------------------------------------------------------
# the four bell pavilions, each its own shape

def hex_pavilion(cx, ca, bell_no):
    """The west pavilion: hexagonal, on a rock terrace above the pond's western tip; six red pillars, a two-ring
    roof with a gourd finial, a moon bench round three sides."""
    c = A(cx, ca, 0.6)
    R = 3.4
    rot = math.pi / 6
    # the terrace: a hexagon of granite on rough rocks
    ring = [(cx + math.cos(2 * math.pi * k / 6 + rot) * (R + 1.2), ca + math.sin(2 * math.pi * k / 6 + rot) * (R + 1.2)) for k in range(6)]
    stone.append(poly_prism(ring, -0.6, 0.6, cel(GRANITE, GRANITE_S, GRANITE_L, 3), "terrace", 0.08))
    for k in range(9):
        t = 2 * math.pi * k / 9
        stone.append(rock(Vector((cx + math.cos(t) * (R + 1.6), ca + math.sin(t) * (R + 1.6))), 1.1, 1.0 + 0.5 * (k % 2), seed=40 + k, z0=-0.9))
    for k in range(6):
        t = 2 * math.pi * k / 6 + rot
        p = c + Vector((math.cos(t) * R, math.sin(t) * R, 0))
        stone.extend(pillar(p, 4.4, 0.2))
        box(p + Vector((0, 0, 2.3)), (0.45, 0.45, 4.6))
        # the bench (meirenkao: the beauty's rest) between pillars, except the two facing the arena
        if k not in (0, 5):
            t2 = 2 * math.pi * (k + 1) / 6 + rot
            q = c + Vector((math.cos(t2) * R, math.sin(t2) * R, 0))
            stone.append(S.sweep([p * 0.92 + c * 0.08 + Vector((0, 0, 0.9)), q * 0.92 + c * 0.08 + Vector((0, 0, 0.9))], [(-0.3, -0.08), (0.3, -0.08), (0.3, 0.08), (-0.3, 0.08)], cel(WOOD, WOOD_S, None, 2), name="bench"))
            for u in (0.2, 0.4, 0.6, 0.8):
                m = p + (q - p) * u
                stone.append(S.sweep([m * 0.9 + c * 0.1 + Vector((0, 0, 0.0)), m * 0.9 + c * 0.1 + Vector((0, 0, 0.85))], [(-0.04, -0.04), (0.04, -0.04), (0.04, 0.04), (-0.04, 0.04)], S.flat(WOOD), name="baluster"))
            # the curved backrest leaning out
            stone.append(S.sweep([p * 1.02 - c * 0.02 + Vector((0, 0, 1.6)), q * 1.02 - c * 0.02 + Vector((0, 0, 1.6))], [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], cel(LACQ, LACQ_S, None, 2), name="backrest"))
    stone.extend(bracket_ring(c, 6, R, 4.3, rot, cel(WOOD, WOOD_S, N.rgb(150, 110, 100), 2)))
    ob, grid = roof(c, 6, R + 1.6, 4.6, 7.2, lift=1.0, rot=rot)
    stone.append(ob)
    stone.extend(ridges(grid, 6, 4, cel(TILE, TILE_S, TILE_L, 2)))
    # a gourd finial: the double gourd (hulu), a charm for long life
    top = c + Vector((0, 0, 7.15))
    stone.append(S.lathe([(0.01, 0), (0.3, 0.1), (0.34, 0.35), (0.16, 0.62), (0.24, 0.8), (0.22, 1.0), (0.08, 1.15), (0.01, 1.2)], 10, cel(BRONZE, BRONZE_S, BRONZE_L, 1), at=top, name="gourd"))
    hang(c, bell_no, 4.3)
    boxat(cx, ca, -1.0, 2 * (R + 1.2) * 0.87, 2 * (R + 1.2) * 0.87, 0.6)


def hang(c, bell_no, beam_z, scale=0.9):
    """A bell on a crossbeam under the roof; its anchor is where it hangs (BloomBell swings about it)."""
    hp = c + Vector((0, 0, beam_z - 0.3))
    stone.append(S.sweep([hp + Vector((-1.6, 0, 0.25)), hp + Vector((1.6, 0, 0.25))], [(-0.13, -0.13), (0.13, -0.13), (0.13, 0.13), (-0.13, 0.13)], cel(WOOD, WOOD_S, None, 2), name="crossbeam"))
    anchors["Bell%d" % bell_no] = hp.copy()


def water_pavilion(cx, ca, bell_no):
    """The south-east pavilion stands on stilts half over the pond, square, open on all sides, with a hip-and-gable
    roof (xieshan) and a deck where the koi rise; a short stone causeway joins it to the bank."""
    z = 0.4
    c = A(cx, ca, z)
    half = 3.4
    # the deck on stone stilts
    stone.append(S.boxo((c.x - half - 0.7, c.y - half - 0.7, z - 0.3), (c.x + half + 0.7, c.y + half + 0.7, z), cel(WOOD, WOOD_S, N.rgb(140, 100, 96), 2), 0.05, "deck"))
    for k in range(9):
        u = -half - 0.4 + (2 * half + 0.8) * (k % 3) / 2
        v = -half - 0.4 + (2 * half + 0.8) * (k // 3) / 2
        stone.append(S.lathe([(0.32, POND_Z - 0.2), (0.28, z - 0.3)], 8, cel(GRANITE, GRANITE_S, None, 2), at=Vector((c.x + u, c.y + v, 0)), name="stilt", closed=False))
    # deck planks
    for k in range(10):
        u = -half - 0.6 + (2 * half + 1.2) * (k + 0.5) / 10
        stone.append(S.boxo((c.x + u - 0.02, c.y - half - 0.65, z - 0.01), (c.x + u + 0.02, c.y + half + 0.65, z + 0.005), S.flat(WOOD_S), 0.0, "plank"))
    # the low rail with a "swastika-fret" (wan) lattice on three sides (the bank side open)
    for (dx, dy) in ((1, 0), (0, 1), (0, -1)):
        side = Vector((dx, dy, 0))
        along = Vector((-dy, dx, 0))
        base = c + side * (half + 0.55)
        stone.append(S.sweep([base - along * (half + 0.55) + Vector((0, 0, 0.9)), base + along * (half + 0.55) + Vector((0, 0, 0.9))], [(-0.1, -0.06), (0.1, -0.06), (0.1, 0.06), (-0.1, 0.06)], cel(LACQ, LACQ_S, None, 2), name="rail"))
        for k in range(13):
            u = -half - 0.5 + (2 * half + 1.0) * k / 12
            m = base + along * u
            h_ = 0.84 if k % 2 == 0 else 0.5
            stone.append(S.sweep([m, m + Vector((0, 0, h_))], [(-0.04, -0.04), (0.04, -0.04), (0.04, 0.04), (-0.04, 0.04)], S.flat(WOOD), name="fret"))
        stone.append(S.sweep([base - along * (half + 0.5) + Vector((0, 0, 0.5)), base + along * (half + 0.5) + Vector((0, 0, 0.5))], [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat(WOOD), name="fret"))
        o = base + Vector((0, 0, 0.6))
        box(Vector((o.x, o.y, z + 0.7)), (0.3 if dx else 2 * half + 1.4, 0.3 if dy else 2 * half + 1.4, 1.2))
    for (sx, sy) in ((1, 1), (1, -1), (-1, 1), (-1, -1)):
        p = c + Vector((sx * half, sy * half, 0))
        stone.extend(pillar(p, 4.2, 0.2, base=False))
        box(p + Vector((0, 0, 2.2)), (0.45, 0.45, 4.4))
    stone.extend(bracket_ring(c, 4, half * math.sqrt(2), 4.1, math.pi / 4, cel(WOOD, WOOD_S, N.rgb(150, 110, 100), 2)))
    # xieshan: a hipped lower roof with a gable on top; built as a 4-sided roof stretched east-west, and a ridge
    ob, grid = roof(c, 4, (half + 1.5) * math.sqrt(2), 4.4, 6.9, lift=1.15, rot=math.pi / 4, segs=6)
    for v in ob.data.vertices:
        v.co.x = c.x + (v.co.x - c.x) * 1.12
    stone.append(ob)
    stone.extend(ridges(grid, 4, 6, cel(TILE, TILE_S, TILE_L, 2)))
    ridge = [c + Vector((-1.6, 0, 7.0)), c + Vector((1.6, 0, 7.0))]
    stone.append(K.tube([ridge[0] + Vector((-0.4, 0, 0.5)), ridge[0], ridge[1], ridge[1] + Vector((0.4, 0, 0.5))], 0.16, 6, "mainridge"))
    paint(stone[-1], cel(TILE, TILE_S, TILE_L, 2))
    # the gable's triangular faces (the xieshan's "mountain wall"), plaster with a painted moon
    for sx in (-1, 1):
        bm = bmesh.new()
        p0 = c + Vector((sx * 1.6, -1.6, 5.7))
        p1 = c + Vector((sx * 1.6, 1.6, 5.7))
        p2 = c + Vector((sx * 1.6, 0, 7.0))
        bm.faces.new([bm.verts.new(p0), bm.verts.new(p1), bm.verts.new(p2)])
        stone.append(S.obj(bm, "gable", S.flat(PLASTER)))
        pearl.append(S.glow_obj(disk(c + Vector((sx * 1.63, 0, 6.1)), 0.3, 12), "moon"))
        pearl[-1].rotation_euler = (0, math.pi / 2, 0)
        pearl[-1].location = Vector((0, 0, 0))
        me = pearl[-1].data
        for v in me.vertices:
            dv = v.co - (c + Vector((sx * 1.63, 0, 6.1)))
            v.co = c + Vector((sx * 1.63, dv.y, 6.1 + dv.x))
    hang(c, bell_no, 4.1)
    # the causeway to the bank: three stepping slabs
    for k in range(3):
        stone.append(S.boxo((c.x - half - 2.4 - k * 1.5, c.y - 0.9, z - 0.35 - 0.12 * k), (c.x - half - 1.2 - k * 1.5, c.y + 0.9, z - 0.05 - 0.12 * k), cel(GRANITE_L, GRANITE, None, 2), 0.06, "stepstone"))
    boxat(cx, ca, POND_Z - 0.5, 2 * half + 1.4, 2 * half + 1.4, z)
    boxat(cx - half - 2.6, ca, POND_Z - 0.5, 4.6, 1.8, z - 0.2)


def fan_pavilion(cx, ca, bell_no):
    """The north-east pavilion, fan-shaped like the Humble Administrator's "With Whom Shall I Sit": its plan a
    quarter-ring opening toward the terrace, a fan window in its back wall, the bell hung at its heart."""
    c = A(cx, ca, 0.5)
    # the fan opens south-west (toward the arena); in Blender angles, south-west of (cx, ca) is between 180 and 270
    # degrees in (x, along) - i.e. along decreasing, x decreasing. Blender y = -along, so the angles flip.
    a_mid = math.atan2(-(ARENA[1] - ca) * -1, ARENA[0] - cx)
    a_mid = math.atan2(-(ARENA[1] - ca), ARENA[0] - cx)
    a0, a1 = a_mid - 0.85, a_mid + 0.85
    hub = c - Vector((math.cos(a_mid), math.sin(a_mid), 0)) * 4.0
    r_in, r_out = 2.2, 8.2
    stone.append(S.sector(hub.x, hub.y, r_in - 0.6, r_out + 0.8, a0 - 0.08, a1 + 0.08, -0.4, 0.5, cel(GRANITE, GRANITE_S, GRANITE_L, 3), 0.08, steps=24, name="fanbase"))
    # pillars on the outer arc, and a back wall (plaster) on the inner arc with a fan-shaped window
    for k in range(5):
        t = a0 + (a1 - a0) * k / 4
        p = hub + Vector((math.cos(t) * r_out, math.sin(t) * r_out, 0))
        stone.extend(pillar(p, 4.0, 0.19))
        box(p + Vector((0, 0, 2.1)), (0.42, 0.42, 4.2))
    stone.append(S.sector(hub.x, hub.y, r_in - 0.3, r_in + 0.3, a0, a1, 0.5, 4.3, cel(PLASTER, PLASTER_S, None, 4), 0.04, steps=20, name="fanwall"))
    for k in range(4):
        t0 = a0 + (a1 - a0) * k / 4
        t1 = a0 + (a1 - a0) * (k + 1) / 4
        for (rad, z) in ((r_out, 3.9),):
            p = hub + Vector((math.cos(t0) * rad, math.sin(t0) * rad, z))
            q = hub + Vector((math.cos(t1) * rad, math.sin(t1) * rad, z))
            stone.append(S.sweep([p, (p + q) / 2 + (hub - (p + q) / 2).normalized() * -0.15, q], [(-0.15, -0.2), (0.15, -0.2), (0.15, 0.2), (-0.15, 0.2)], cel(WOOD, WOOD_S, None, 2), name="beam"))
    # the fan window glowing in the back wall (moonlight from the corridor behind)
    for k in range(3):
        rr0 = 0.0
    bm = S.strip_arc(hub.x, hub.y, r_in + 0.32, 0.0, a_mid - 0.45, a_mid + 0.45, 0)
    fw = []
    for k in range(9):
        t = a_mid - 0.45 + 0.9 * k / 8
        for (z0, z1) in ((1.6, 3.4),):
            p = hub + Vector((math.cos(t) * (r_in + 0.32), math.sin(t) * (r_in + 0.32), 0))
            fw.append(p)
    bm = bmesh.new()
    lo_ = [bm.verts.new(p + Vector((0, 0, 1.7 - 0.25 * math.sin(math.pi * k / 8)))) for k, p in enumerate(fw)]
    hi_ = [bm.verts.new(p + Vector((0, 0, 3.4))) for p in fw]
    for k in range(8):
        bm.faces.new((lo_[k], lo_[k + 1], hi_[k + 1], hi_[k]))
    soft.append(S.glow_obj(bm, "fanwindow"))
    for k in range(1, 8):
        p = fw[k]
        stone.append(S.sweep([p + Vector((0, 0, 1.6)), p + Vector((0, 0, 3.45))], [(-0.05, -0.05), (0.05, -0.05), (0.05, 0.05), (-0.05, 0.05)], S.flat(WOOD_S), name="mullion"))
    ob, grid = roof(hub, 4, 1, 4.2, 6.4, lift=1.1, fan=(a0 - 0.12, a1 + 0.12, r_in - 0.8, r_out + 1.6), rows=10)
    stone.append(ob)
    # ridge along the fan's middle radius
    pts = [hub + Vector((math.cos(a0 - 0.12 + (a1 - a0 + 0.24) * i / 16) * ((r_in + r_out) / 2 + 0.4), math.sin(a0 - 0.12 + (a1 - a0 + 0.24) * i / 16) * ((r_in + r_out) / 2 + 0.4), 6.55)) for i in range(17)]
    pts = [pts[0] + (pts[0] - pts[1]) * 2 + Vector((0, 0, 0.6))] + pts + [pts[-1] + (pts[-1] - pts[-2]) * 2 + Vector((0, 0, 0.6))]
    stone.append(K.tube(pts, 0.16, 6, "fanridge"))
    paint(stone[-1], cel(TILE, TILE_S, TILE_L, 2))
    pearl.append(S.lathe([(0.01, -0.08), (0.1, 0.0), (0.01, 0.1)], 6, S.flat((1, 1, 1)), at=pts[0] + Vector((0, 0, 0.1)), name="tip"))
    pearl.append(S.lathe([(0.01, -0.08), (0.1, 0.0), (0.01, 0.1)], 6, S.flat((1, 1, 1)), at=pts[-1] + Vector((0, 0, 0.1)), name="tip"))
    mid = hub + Vector((math.cos(a_mid) * ((r_in + r_out) / 2), math.sin(a_mid) * ((r_in + r_out) / 2), 0.5))
    hang(mid - Vector((0, 0, 0.5)) + Vector((0, 0, 0.5)), bell_no, 3.9)
    stone.append(S.sweep([mid + Vector((math.cos(a_mid + 1.57) * 2.5, math.sin(a_mid + 1.57) * 2.5, 3.6)), mid + Vector((math.cos(a_mid - 1.57) * 2.5, math.sin(a_mid - 1.57) * 2.5, 3.6))], [(-0.14, -0.14), (0.14, -0.14), (0.14, 0.14), (-0.14, 0.14)], cel(WOOD, WOOD_S, None, 2), name="crossbeam"))
    # collision: the base as boxes along the arc
    for k in range(6):
        t = a0 + (a1 - a0) * (k + 0.5) / 6
        rm = (r_in + r_out) / 2
        p = hub + Vector((math.cos(t) * rm, math.sin(t) * rm, 0))
        box(Vector((p.x, p.y, 0.05)), ((r_out - r_in) * 0.95, (r_out * (a1 - a0) / 6) * 0.9, 0.9), t)
    for k in range(5):
        t = a0 + (a1 - a0) * (k + 0.5) / 5
        p = hub + Vector((math.cos(t) * r_in, math.sin(t) * r_in, 0))
        box(Vector((p.x, p.y, 2.4)), (0.6, r_in * (a1 - a0) / 5 + 0.3, 3.8), t)


# ---------------------------------------------------------------------------------------------------------------
# the Moonbloom tree: a gnarled old magnolia-plum on the rockery, its blossom glowing pink-white, one long bough
# reaching out over the lawn with the fourth bell hanging from it

def moonbloom():
    tx, ta = TREE
    base = A(tx, ta, 1.6)
    bark = cel(BARK, BARK_S, N.rgb(130, 110, 130), 1.5)
    rnd = random.Random(3)
    # the rockery mound it grows from (also the grotto's roof) - large Taihu rocks stacked
    for k, (dx, da, r, h) in enumerate(((0, 0, 4.2, 2.2), (-4.5, 3.5, 3.2, 3.6), (3.8, 4.5, 2.6, 2.6), (-6.2, -2.5, 2.4, 2.8),
                                        (4.6, -2.8, 2.2, 1.8), (-2.0, 7.0, 2.6, 4.4), (-8.0, 6.0, 2.0, 5.0), (1.5, 8.6, 2.2, 3.2))):
        stone.append(rock(Vector((tx + dx, ta + da)), r, h, seed=70 + k, z0=-0.3, col=cel(TAIHU, TAIHU_S, (0.9, 0.92, 1.0), 1.4)))
        boxat(tx + dx, ta + da, -0.5, r * 1.3, r * 1.3, h * 0.82 - 0.3)
    # moss on the mound's top
    stone.append(poly_prism(ellipse(tx, ta, 4.6, 4.0, 18, 0.15, 9), 1.5, 1.75, cel(MOSS, MOSS_S, MOSS_L, 2), "moss"))
    # the trunk: two twisting stems that part and rejoin
    trunk_pts = []
    for k in range(10):
        u = k / 9
        trunk_pts.append(base + Vector((math.sin(u * 2.4) * 0.9, math.cos(u * 1.7) * 0.5 - 0.3 * u, u * 7.0)))
    stone.append(K.tube(trunk_pts, lambda t: 1.15 * (1 - 0.55 * t) + 0.25 * (1 - t) ** 4, 10, "trunk", twist=1.2))
    paint(stone[-1], bark)
    box(base + Vector((0, 0, 3.5)), (1.8, 1.8, 7.0))
    # roots gripping the rocks
    for k in range(6):
        t = 2 * math.pi * k / 6 + 0.3
        pts = [base + Vector((0, 0, 0.8)), base + Vector((math.cos(t) * 1.4, math.sin(t) * 1.4, 0.2)), base + Vector((math.cos(t) * 2.6, math.sin(t) * 2.6, -0.4)), base + Vector((math.cos(t) * 3.4, math.sin(t) * 3.4, -1.1))]
        stone.append(K.tube(pts, lambda u: 0.42 * (1 - 0.8 * u), 6, "root"))
        paint(stone[-1], bark)
    # boughs: each a tapering tube with twigs; the blossom clouds sit at their ends
    top = trunk_pts[-1]
    boughs = [((0.6, -0.2, 0.25), 7.0, 0.55), ((-0.7, 0.5, 0.35), 6.0, 0.5), ((0.1, 0.9, 0.5), 5.5, 0.45), ((-0.3, -0.9, 0.3), 5.8, 0.48),
              ((0.8, 0.6, 0.6), 4.6, 0.38), ((-0.9, -0.3, 0.55), 4.4, 0.36)]
    clouds = []
    for (d, L, r0) in boughs:
        d = Vector(d).normalized()
        start = trunk_pts[7] + (top - trunk_pts[7]) * rnd.random()
        pts = [start]
        p = start
        for s in range(6):
            p = p + (d + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.15, 0.2)))).normalized() * (L / 6)
            pts.append(p)
        stone.append(K.tube(pts, lambda t, r0=r0: r0 * (1 - 0.75 * t), 7, "bough"))
        paint(stone[-1], bark)
        clouds.append(pts[-1])
        clouds.append(pts[3] + Vector((0, 0, 0.6)))
    # the long bough out to the bell (toward BELLS[4]), sagging and lifting at the end like a dancer's arm
    bx, ba = BELLS[4]
    hangp = A(bx, ba, 7.2)
    start = trunk_pts[5]
    long_pts = []
    for k in range(9):
        u = k / 8
        p = start + (hangp + Vector((0, 0, 0.7)) - start) * u
        p.z += math.sin(u * math.pi) * 1.0 - 0.4 * u
        long_pts.append(p)
    stone.append(K.tube(long_pts, lambda t: 0.7 * (1 - 0.6 * t), 8, "longbough"))
    paint(stone[-1], bark)
    clouds += [long_pts[4] + Vector((0, 0, 0.8)), long_pts[7] + Vector((0, 0, 0.9)), long_pts[-1] + Vector((0.8, 0, 1.2))]
    # the bell's ropes from the bough
    for sx in (-0.35, 0.35):
        stone.append(K.tube([long_pts[-1] + Vector((sx, 0, 0)), hangp + Vector((sx, 0, -0.6))], 0.04, 4, "rope"))
        paint(stone[-1], S.flat(N.rgb(190, 60, 70)))
    anchors["Bell4"] = hangp + Vector((0, 0, -0.6))
    # under the bell, a round stone the player stands on (the bell is struck from below)
    stone.append(S.lathe([(0.01, 0), (1.6, 0), (1.7, 0.15), (1.5, 0.3), (0.01, 0.3)], 16, cel(GRANITE_L, GRANITE, None, 2), at=A(bx, ba, 0), name="bellstone"))
    # blossom clouds: clusters of faceted puffs, pink with paler tops, glowing cores; petals hanging in strands
    for k, cc in enumerate(clouds):
        n = 9 + (k % 4)
        for j in range(n):
            off = Vector((rnd.uniform(-1.9, 1.9), rnd.uniform(-1.9, 1.9), rnd.uniform(-0.6, 1.1)))
            r = 0.55 + rnd.random() * 0.6
            bm = bmesh.new()
            bmesh.ops.create_icosphere(bm, subdivisions=1, radius=r)
            for v in bm.verts:
                v.co.z *= 0.72
                v.co += v.co.normalized() * 0.25 * noise.noise(v.co * 2 + Vector((k, j, 0)))
            ob = S.obj(bm, "blossom", None)
            ob.location = cc + off
            stone.append(ob)
            paint(ob, cel(PINK, PINK_S, (1, 0.94, 0.98), 0.6))
            if j % 4 == 0:
                g = bmesh.new()
                bmesh.ops.create_icosphere(g, subdivisions=1, radius=r * 0.4)
                gob = S.glow_obj(g, "bloomcore")
                gob.location = cc + off + Vector((0, 0, -r * 0.35))
                rose.append(gob)
        # hanging petal strands under each cloud
        for j in range(3):
            p = cc + Vector((rnd.uniform(-1.2, 1.2), rnd.uniform(-1.2, 1.2), -0.6))
            L = 1.2 + rnd.random() * 1.8
            bm = bmesh.new()
            for s in range(6):
                q = p - Vector((0, 0, L * s / 6))
                bm2 = disk(q, 0.12 - 0.012 * s, 5)
                rose.append(S.glow_obj(bm2, "strand"))
    anchors["TreeCrown"] = top + Vector((0, 0, 2.0))
    # fallen petals on the mound and the lawn under the tree
    for k in range(140):
        t = rnd.random() * 2 * math.pi
        rad = rnd.random() ** 0.7 * 11
        x, a = tx + math.cos(t) * rad, ta + math.sin(t) * rad
        if abs(x) > 38 or a > 78 or a < 2:
            continue
        z = 0.06 + (1.78 if rad < 4.2 else 0.12)
        p = A(x, a, z)
        bm = bmesh.new()
        ang = rnd.random() * math.pi
        dv = Vector((math.cos(ang), math.sin(ang), 0)) * 0.14
        sv = Vector((-math.sin(ang), math.cos(ang), 0)) * 0.08
        bm.faces.new([bm.verts.new(p - dv), bm.verts.new(p + sv), bm.verts.new(p + dv), bm.verts.new(p - sv)])
        stone.append(S.obj(bm, "fallen", S.flat(N.mix(PINK, (1, 1, 1), rnd.random() * 0.4))))


def mushrooms(x, a, n, seed):
    """A cluster of moon mushrooms: pale stems, caps whose gills glow teal."""
    rnd = random.Random(seed)
    for k in range(n):
        c = A(x + rnd.uniform(-0.5, 0.5), a + rnd.uniform(-0.4, 0.4), 0.0)
        h = 0.25 + rnd.random() * 0.4
        r = 0.12 + rnd.random() * 0.14
        stone.append(S.lathe([(0.01, 0), (0.05, 0), (0.035, h * 0.6), (0.045, h)], 6, S.flat(N.rgb(210, 214, 230)), at=c, name="stem"))
        stone.append(S.lathe([(0.04, h), (r, h + 0.02), (r * 0.85, h + r * 0.5), (0.01, h + r * 0.7)], 8, cel(N.rgb(150, 170, 210), N.rgb(70, 80, 130), None, 1), at=c, name="cap"))
        teal.append(S.lathe([(0.03, h - 0.005), (r * 0.95, h + 0.005), (0.03, h + 0.01)], 8, S.flat((1, 1, 1)), at=c, name="gills"))


def grotto():
    """The grotto in the rockery: a low cave between the rocks lit by glow-moss, the spirit butterfly's niche at its
    end (SanctumRun's butterfly at (-37, 76))."""
    # an arch of rock over a passage from (-22, 74) to (-37, 77)
    rnd = random.Random(21)
    path = [(-21.0, 73.0), (-26.0, 75.5), (-31.0, 76.5), (-36.0, 76.5)]
    for i, (x, a) in enumerate(path):
        for side in (-1, 1):
            stone.append(rock(Vector((x, a + side * 2.6)), 1.5, 3.2 + rnd.random(), seed=90 + i * 2 + side, z0=-0.2))
            boxat(x, a + side * 2.9, -0.3, 2.2, 1.6, 3.2)
        # the lintel stone over the passage
        stone.append(rock(Vector((x, a)), 2.2, 1.3, seed=110 + i, z0=3.0))
        boxat(x, a, 3.1, 3.0, 5.0, 4.2)
        # glow moss on the walls
        for side in (-1, 1):
            for j in range(7):
                p = A(x + rnd.uniform(-1.2, 1.2), a + side * 1.3, 0.3 + rnd.random() * 2.2)
                g = bmesh.new()
                bmesh.ops.create_icosphere(g, subdivisions=1, radius=0.05 + rnd.random() * 0.05)
                ob = S.glow_obj(g, "glowmoss")
                ob.location = p
                teal.append(ob)
            mushrooms(x + rnd.uniform(-1, 1), a + side * 0.9, 3 + i % 2, 300 + i * 2 + side)
    anchors["Grotto"] = A(-37, 76, 1.6)


# ---------------------------------------------------------------------------------------------------------------
# the garden walls: whitewashed, a grey plinth, dark tile coping that rolls like a cloud (Yuyuan's dragon walls),
# leak windows in each bay (every lattice different), a moon gate south, a vase door north

def window_shape(kind, w, h, n=28):
    """A convex leak-window outline [(u, v)] about its centre, u across, v up."""
    pts = []
    for i in range(n):
        t = 2 * math.pi * i / n
        cu, cv = math.cos(t), math.sin(t)
        if kind == "round":
            pts.append((cu * w / 2, cv * h / 2))
        elif kind == "hex":
            k = math.floor((t + math.pi / 6) / (math.pi / 3))
            a0 = k * math.pi / 3 - math.pi / 6
            # project onto the hexagon side
            m = math.cos(math.pi / 6) / math.cos(t - a0 - math.pi / 6)
            pts.append((cu * m * w / 2, cv * m * h / 2))
        elif kind == "oct":
            k = math.floor((t + math.pi / 8) / (math.pi / 4))
            a0 = k * math.pi / 4
            m = math.cos(math.pi / 8) / math.cos(t - a0)
            pts.append((cu * m * w / 2, cv * m * h / 2))
        elif kind == "squircle":
            e = 0.45
            pts.append((math.copysign(abs(cu) ** e, cu) * w / 2, math.copysign(abs(cv) ** e, cv) * h / 2))
        elif kind == "diamond":
            s = abs(cu) + abs(cv)
            pts.append((cu / s * w / 2, cv / s * h / 2))
        elif kind == "begonia":  # four soft lobes (crab-apple), still star-shaped from the centre
            m = 0.82 + 0.18 * abs(math.cos(2 * t))
            pts.append((cu * m * w / 2, cv * m * h / 2))
    return pts


def lattice(kind, shape, w, h):
    """Bars inside a window: segments [((u0, v0), (u1, v1))], clipped to the shape (a ray from the centre)."""
    segs = []

    def clip(p, q):
        # keep the part of segment pq inside the polygon (convex or star-shaped: sample it)
        out = []
        cur = None
        for s in range(41):
            u = s / 40
            x = p[0] + (q[0] - p[0]) * u
            y = p[1] + (q[1] - p[1]) * u
            ins = inside2(shape, x, y)
            if ins and cur is None:
                cur = (x, y)
            if (not ins or s == 40) and cur is not None:
                if math.hypot(x - cur[0], y - cur[1]) > 0.1:
                    out.append((cur, (x, y)))
                cur = None
        return out
    if kind == "grid":
        for k in range(-3, 4):
            segs += clip((k * w / 7, -h), (k * w / 7, h))
            segs += clip((-w, k * h / 7), (w, k * h / 7))
    elif kind == "diag":
        for k in range(-6, 7):
            segs += clip((k * w / 6 - h, -h), (k * w / 6 + h, h))
            segs += clip((k * w / 6 + h, -h), (k * w / 6 - h, h))
    elif kind == "ice":
        rnd = random.Random(int(w * 100 + h))
        for k in range(9):
            p = (rnd.uniform(-w / 2, w / 2), rnd.uniform(-h / 2, h / 2))
            ang = rnd.random() * math.pi
            d = (math.cos(ang) * w, math.sin(ang) * w)
            segs += clip((p[0] - d[0], p[1] - d[1]), (p[0] + d[0], p[1] + d[1]))
    elif kind == "coins":  # interlocking circles (copper-coin lattice)
        for i in range(-2, 3):
            for j in range(-2, 3):
                cx, cy = i * w / 4.5, j * h / 4.5
                r = w / 9
                pts = [(cx + math.cos(2 * math.pi * s / 12) * r, cy + math.sin(2 * math.pi * s / 12) * r) for s in range(13)]
                for s in range(12):
                    segs += clip(pts[s], pts[s + 1])
    elif kind == "plum":  # a plum branch across the window, with five-petal blossoms
        pts = [(-w / 2, -h * 0.3), (-w * 0.2, -h * 0.05), (0.0, h * 0.05), (w * 0.25, h * 0.25), (w / 2, h * 0.3)]
        for s in range(4):
            segs += clip(pts[s], pts[s + 1])
        segs += clip(pts[2], (w * 0.05, -h * 0.4))
        segs += clip(pts[1], (-w * 0.15, h * 0.35))
        for (bx, by) in ((-w * 0.15, h * 0.3), (w * 0.25, h * 0.25), (w * 0.05, -h * 0.35), (-w * 0.32, -h * 0.17)):
            for s in range(5):
                a_ = 2 * math.pi * s / 5
                segs += clip((bx, by), (bx + math.cos(a_) * w * 0.07, by + math.sin(a_) * w * 0.07))
    elif kind == "wan":  # the endless-knot fret
        q = w / 6
        for i in range(-2, 3):
            segs += clip((i * q, -h), (i * q, h))
        for j in range(-3, 4):
            off = q / 2 if j % 2 else -q / 2
            segs += clip((-w + off, j * q), (w + off, j * q))
    return segs


def inside2(poly, x, y):
    c = False
    n = len(poly)
    for i in range(n):
        x1, y1 = poly[i]
        x2, y2 = poly[(i + 1) % n]
        if (y1 > y) != (y2 > y) and x < x1 + (y - y1) * (x2 - x1) / (y2 - y1):
            c = not c
    return c


def wall_frame(origin, u_dir, n_dir, w, h, shape, thick, painter, frame_paint, z0=0.0):
    """A wall panel w wide, h tall at origin (bottom middle), facing n_dir, pierced by shape (centred at hc): the
    plaster between the rectangle and the outline as a ring strip, a moulded frame round the outline."""
    out = []
    hc = shape["centre"]
    pts = shape["pts"]
    # rectangle boundary hit by a ray from the window centre through each outline point
    ring_o, ring_i = [], []
    for (u, v) in pts:
        ang = math.atan2(v, u)
        du, dv = math.cos(ang), math.sin(ang)
        ts = []
        if abs(du) > 1e-6:
            ts.append(((w / 2) if du > 0 else (-w / 2)) / du)
        if abs(dv) > 1e-6:
            ts.append(((h - hc) if dv > 0 else (-hc)) / dv)
        t = min(t for t in ts if t > 0)
        ring_o.append((du * t, dv * t))
        ring_i.append((u, v))
    bm = bmesh.new()
    for face_off in (-thick / 2, thick / 2):
        vo = [bm.verts.new(origin + u_dir * a + Vector((0, 0, hc + b)) + n_dir * face_off) for (a, b) in ring_o]
        vi = [bm.verts.new(origin + u_dir * a + Vector((0, 0, hc + b)) + n_dir * face_off) for (a, b) in ring_i]
        m = len(vo)
        for i in range(m):
            j = (i + 1) % m
            f = (vo[i], vo[j], vi[j], vi[i])
            bm.faces.new(f if face_off > 0 else tuple(reversed(f)))
    # the reveal (the window's inner faces)
    vi_a = [bm.verts.new(origin + u_dir * a + Vector((0, 0, hc + b)) - n_dir * thick / 2) for (a, b) in ring_i]
    vi_b = [bm.verts.new(origin + u_dir * a + Vector((0, 0, hc + b)) + n_dir * thick / 2) for (a, b) in ring_i]
    for i in range(len(vi_a)):
        j = (i + 1) % len(vi_a)
        bm.faces.new((vi_a[i], vi_a[j], vi_b[j], vi_b[i]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    out.append(S.obj(bm, "wallpanel", painter))
    # the frame moulding round the outline, both faces
    for face_off in (-thick / 2 - 0.05, thick / 2 + 0.05):
        loop = [origin + u_dir * a + Vector((0, 0, hc + b)) + n_dir * face_off for (a, b) in ring_i]
        loop2 = []
        for (a, b) in ring_i:
            L = math.hypot(a, b)
            k = (L + 0.22) / L
            loop2.append(origin + u_dir * a * k + Vector((0, 0, hc + b * k)) + n_dir * face_off)
        bm = bmesh.new()
        va = [bm.verts.new(p) for p in loop]
        vb = [bm.verts.new(p) for p in loop2]
        for i in range(len(va)):
            j = (i + 1) % len(va)
            bm.faces.new((va[i], va[j], vb[j], vb[i]))
        out.append(S.obj(bm, "frame", frame_paint))
    return out


WINDOWS = [("round", "ice"), ("hex", "grid"), ("begonia", "plum"), ("oct", "coins"), ("squircle", "wan"), ("diamond", "diag"),
           ("round", "plum"), ("hex", "ice"), ("oct", "wan"), ("begonia", "coins"), ("squircle", "diag"), ("diamond", "grid")]


def wall_run(p, q, bays, seed, skip=(), wave=0.9, kinds_from=0):
    """A wall from p to q (room coordinates) in bays; each bay a plaster panel with a leak window, a pier between
    bays, a grey plinth and a cloud coping that rises and falls along the run."""
    P, Q = A(p[0], p[1], 0), A(q[0], q[1], 0)
    d = Q - P
    L = d.length
    u_dir = d.normalized()
    n_dir = Vector((-u_dir.y, u_dir.x, 0))
    bw = L / bays
    plaster = cel(PLASTER, PLASTER_S, None, 6)
    frame_p = cel(TILE, TILE_S, TILE_L, 2)
    thick = 0.8
    for b in range(bays):
        o = P + u_dir * (b + 0.5) * bw
        if b in skip:
            continue
        kind, lat = WINDOWS[(kinds_from + b) % len(WINDOWS)]
        ww = min(bw - 1.6, 3.2)
        hh = 2.6 if kind not in ("round", "begonia", "oct") else ww
        shape = {"centre": 3.6, "pts": window_shape(kind, ww, hh)}
        stone.extend(wall_frame(o, u_dir, n_dir, bw, WALL_H - 0.6, shape, thick, plaster, frame_p))
        for (s0, s1) in lattice(lat, shape["pts"], ww, hh):
            a0 = o + u_dir * s0[0] + Vector((0, 0, 3.6 + s0[1]))
            a1 = o + u_dir * s1[0] + Vector((0, 0, 3.6 + s1[1]))
            stone.append(S.sweep([a0, a1], [(-0.075, -0.11), (0.075, -0.11), (0.075, 0.11), (-0.075, 0.11)], S.flat(N.rgb(30, 30, 50)), name="lattice", up=n_dir))
        # moonlight behind the lattice: a faint sheet just outside the wall
        bm = bmesh.new()
        ring = [o + u_dir * u + Vector((0, 0, 3.6 + v)) + n_dir * (-thick / 2 - 0.3) for (u, v) in shape["pts"]]
        bm.faces.new([bm.verts.new(x) for x in ring])
        soft.append(S.glow_obj(bm, "leak"))
    # piers between bays and at the ends, a grey plinth all along
    for b in range(bays + 1):
        o = P + u_dir * b * bw
        stone.append(S.boxo((-0.6, -0.6, 0), (0.6, 0.6, WALL_H - 0.4), cel(N.mix(PLASTER, PLASTER_S, 0.2), PLASTER_S, None, 4), 0.06, "pier"))
        S.place(stone[-1], o, math.atan2(u_dir.y, u_dir.x))
    for side in (-1, 1):
        pl = S.sweep([P + n_dir * side * 0.5 + Vector((0, 0, 0.4)), Q + n_dir * side * 0.5 + Vector((0, 0, 0.4))], [(-0.12, -0.42), (0.12, -0.42), (0.12, 0.42), (-0.12, 0.42)], cel(GRANITE_S, N.rgb(40, 42, 66), GRANITE, 3), name="plinth", up=Vector((0, 0, 1)))
        stone.append(pl)
    # the cloud coping: a little tiled roof on top of the wall whose height waves along the run
    steps = max(8, int(L / 1.2))
    top_pts = []
    for s in range(steps + 1):
        u = s / steps
        z = WALL_H - 0.6 + wave * (0.5 + 0.5 * math.sin(u * L / 9.0 * math.pi + seed)) ** 2
        top_pts.append(P + d * u + Vector((0, 0, z)))
    stone.append(S.sweep(top_pts, [(-0.85, 0.0), (0.0, 0.55), (0.85, 0.0), (0.7, -0.15), (-0.7, -0.15)], tile_line(), name="coping", up=Vector((0, 0, 1))))
    stone.append(S.sweep([p_ + Vector((0, 0, 0.55)) for p_ in top_pts], [(-0.14, 0), (0.14, 0), (0.14, 0.2), (-0.14, 0.2)], S.flat(TILE_L), name="copingridge", up=Vector((0, 0, 1))))
    # the plaster panel fills the gap under the coping where it rises
    bm = bmesh.new()
    for s in range(steps):
        a0, a1 = top_pts[s], top_pts[s + 1]
        b0, b1 = Vector((a0.x, a0.y, WALL_H - 0.7)), Vector((a1.x, a1.y, WALL_H - 0.7))
        for off in (-thick / 2, thick / 2):
            bm.faces.new([bm.verts.new(b0 + n_dir * off), bm.verts.new(b1 + n_dir * off), bm.verts.new(a1 + n_dir * off), bm.verts.new(a0 + n_dir * off)])
    stone.append(S.obj(bm, "wallcap", plaster))
    # collision: the whole run as one slab (windows are too high and too small to pass)
    mid = (P + Q) / 2
    box(Vector((mid.x, mid.y, WALL_H / 2)), (L, thick + 0.4, WALL_H), math.atan2(u_dir.y, u_dir.x))


def tile_line():
    def f(p, nrm, fi, mi):
        k = math.sin((p.x + p.y) * 9) * 0.5 + 0.5
        col = N.mix(TILE_S, TILE, 0.5 + 0.5 * k)
        if nrm.z > 0.6:
            col = N.mix(col, TILE_L, 0.3)
        return col
    return f


def gate_wall(a, door, seed):
    """The south (door "moon") or north (door "vase") wall: two wall runs and the gate panel in the middle."""
    gw = 18.0
    wall_run((-39.0, a), (-gw / 2, a), 4, seed, kinds_from=seed)
    wall_run((gw / 2, a), (39.0, a), 4, seed + 2, kinds_from=seed + 5)
    o = A(0, a, 0)
    u_dir = Vector((1, 0, 0))
    n_dir = Vector((0, 1, 0))
    if door == "moon":
        R = 7.6
        hc = 6.2
        pts = []
        cut_ang = math.asin(-hc / R)
        n = 40
        for i in range(n + 1):
            t = cut_ang + (math.pi - 2 * cut_ang) * i / n
            t = -t + math.pi  # counter-clockwise from the right foot
        pts = []
        # outline: the circle above the floor, closed by the floor line
        for i in range(n + 1):
            t = -math.pi / 2 + 0.0
        foot = math.sqrt(R * R - hc * hc)
        a0 = math.atan2(-hc, foot)
        a1 = math.atan2(-hc, -foot) + 2 * math.pi
        for i in range(n + 1):
            t = a0 + (a1 - a0) * i / n
            pts.append((math.cos(t) * R, math.sin(t) * R))
        pts.append((0.0, -hc))
        shape = {"centre": hc, "pts": pts}
        door_w = 2 * foot
        open_top = hc + R
    else:
        # the vase: foot, belly, neck, lip (a star-shaped outline from its centre)
        hc = 6.0
        sc = 0.85
        hc = 6.0 * sc
        prof = [(x * sc, y * sc) for (x, y) in ((4.2, -6.0), (5.6, -3.6), (6.0, -1.0), (5.2, 1.6), (3.4, 3.6), (3.0, 5.0), (3.8, 6.2), (3.2, 7.0), (0.0, 7.2))]
        pts = [(x, y) for (x, y) in prof] + [(-x, y) for (x, y) in reversed(prof[:-1])]
        pts = [(x, y) for (x, y) in reversed(pts)]
        # closed by the floor line
        pts = [(0.0, -6.0)] + [(x, y) for (x, y) in pts if not (abs(y + 6.0) < 1e-6 and abs(x) < 1e-6)]
        # order counter-clockwise from the bottom middle: right foot up to the lip, then the left side down
        right = [(x, y) for (x, y) in prof]
        left = [(-x, y) for (x, y) in reversed(prof[:-1])]
        pts = [(0.0, -hc)] + right + left
        shape = {"centre": hc, "pts": pts}
        door_w = 8.4 * sc
        open_top = hc + 7.2 * sc
    stone.extend(wall_frame(o, u_dir, n_dir, gw, GH, shape, 1.0, cel(PLASTER, PLASTER_S, None, 6), cel(GRANITE_L, GRANITE, None, 2)))
    # a tiled gate roof over the gate panel, higher than the walls
    for side in (-1, 1):
        stone.append(S.boxo((side * gw / 2 - 0.8, -0.8, 0), (side * gw / 2 + 0.8, 0.8, GH - 0.2), cel(N.mix(PLASTER, PLASTER_S, 0.2), PLASTER_S, None, 4), 0.06, "pier"))
        S.place(stone[-1], o + Vector((side * gw / 2, 0, 0)) - Vector((side * gw / 2, 0, 0)))
    pts_ = [o + Vector((-gw / 2 - 1.5, 0, GH + 0.2)), o + Vector((-gw / 4, 0, GH - 0.05)), o + Vector((0, 0, GH - 0.1)), o + Vector((gw / 4, 0, GH - 0.05)), o + Vector((gw / 2 + 1.5, 0, GH + 0.2))]
    stone.append(S.sweep(pts_, [(-1.3, 0.0), (0.0, 0.85), (1.3, 0.0), (1.1, -0.2), (-1.1, -0.2)], tile_line(), name="gateroof", up=Vector((0, 0, 1))))
    for sx in (-1, 1):
        tip = o + Vector((sx * (gw / 2 + 1.5), 0, GH + 0.2))
        stone.append(K.tube([tip - Vector((sx * 1.0, 0, 0.1)), tip, tip + Vector((sx * 0.5, 0, 0.6))], 0.2, 6, "gatetip"))
        paint(stone[-1], S.flat(TILE_L))
        pearl.append(S.lathe([(0.01, -0.1), (0.12, 0.0), (0.01, 0.12)], 6, S.flat((1, 1, 1)), at=tip + Vector((sx * 0.55, 0, 0.75)), name="tip"))
    # the gatehouse dress, both faces: a grey stone plinth, a carved-brick frieze of brackets under the roof
    # (the dougong, done in grey brick as Suzhou gatehouses do), and a pair of round "door-gods" medallions
    for face in (-1, 1):
        fy = face * 0.56
        stone.append(S.boxo((-gw / 2, fy - 0.08, 0), (gw / 2, fy + 0.08, 1.1), cel(GRANITE_S, N.rgb(40, 42, 66), GRANITE, 3), 0.04, "gateplinth"))
        S.place(stone[-1], o)
        stone.append(S.boxo((-gw / 2 - 0.6, fy - 0.12, GH - 1.6), (gw / 2 + 0.6, fy + 0.12, GH - 1.3), cel(TILE, TILE_S, TILE_L, 2), 0.03, "frieze"))
        S.place(stone[-1], o)
        for k in range(15):
            u = -gw / 2 + 0.6 + (gw - 1.2) * k / 14
            stone.append(S.boxo((u - 0.22, fy - 0.1 + face * 0.08, GH - 1.3), (u + 0.22, fy + 0.1 + face * 0.16, GH - 0.75), cel(TILE, TILE_S, TILE_L, 2), 0.04, "bracket"))
            S.place(stone[-1], o)
            stone.append(S.boxo((u - 0.34, fy - 0.1 + face * 0.12, GH - 0.75), (u + 0.34, fy + 0.1 + face * 0.24, GH - 0.55), cel(TILE, TILE_S, TILE_L, 2), 0.03, "bracket"))
            S.place(stone[-1], o)
        for sx in (-1, 1):
            m = o + Vector((sx * (gw / 2 - 2.0), fy + face * 0.05, GH - 4.2))
            ring_ = S.lathe([(0.9, -0.08), (1.05, 0.0), (0.9, 0.08), (0.78, 0.0)], 20, cel(GRANITE_L, GRANITE, None, 2), name="medallion")
            ring_.matrix_world = Matrix.Translation(m) @ Matrix.Rotation(math.pi / 2, 4, "X")
            stone.append(ring_)
            g_ = S.glow_obj(disk(Vector((0, 0, 0)), 0.55, 6), "medallion")
            g_.matrix_world = Matrix.Translation(m + Vector((0, face * 0.02, 0))) @ Matrix.Rotation(math.pi / 2, 4, "X")
            pearl.append(g_)
    # the name board over the gate (a dark plaque with a glowing seal)
    plaque = S.boxo((-2.2, -0.15, 0), (2.2, 0.15, 1.1), cel(WOOD, WOOD_S, None, 2), 0.05, "plaque")
    S.place(plaque, o + Vector((0, -0.55 if door == "moon" else 0.55, open_top + 0.5)))
    stone.append(plaque)
    # a ring of glow round the opening (the gate is lit from inside, like the moon)
    loop = [o + Vector((u * 1.03, (-0.62 if door == "moon" else 0.62), hc + v * 1.03)) for (u, v) in shape["pts"][:-1 if door == "moon" else None]]
    pearl.append(S.sweep(loop, [(-0.06, -0.06), (0.06, -0.06), (0.06, 0.06), (-0.06, 0.06)], S.flat((1, 1, 1)), name="gatering", up=Vector((0, 1, 0))))
    # collision: the gate panel each side of the opening and above it
    side_w = (gw - door_w) / 2
    for sx in (-1, 1):
        boxat(sx * (door_w / 2 + side_w / 2), a, 0, side_w + 0.4, 1.4, GH)
    boxat(0, a, open_top - 0.6, door_w, 1.4, GH + 0.4)
    if door == "moon":
        # the circle's shoulders: steps of box down each side
        for k in range(4):
            z0 = 2.0 + k * 2.0
            zz = z0 + 1.0 - hc
            half = math.sqrt(max(0.0, R * R - zz * zz))
            for sx in (-1, 1):
                boxat(sx * (half + (door_w / 2 - half) / 2 + 0.2), a, z0, max(0.3, door_w / 2 - half), 1.4, z0 + 2.0)


# ---------------------------------------------------------------------------------------------------------------
# the galleries (lang): covered walkways along the east and west walls, raised a step, lanterns hanging

def gallery(p, q, side, seed):
    P, Q = A(p[0], p[1], 0), A(q[0], q[1], 0)
    d = Q - P
    L = d.length
    u_dir = d.normalized()
    n_dir = Vector((-u_dir.y, u_dir.x, 0)) * side  # toward the garden
    depth = 3.4
    yaw = math.atan2(u_dir.y, u_dir.x)
    # the floor: a granite step
    mid = (P + Q) / 2 + n_dir * depth / 2
    fl = S.boxo((-L / 2, -depth / 2, 0), (L / 2, depth / 2, 0.45), cel(GRANITE_L, GRANITE, None, 3), 0.06, "langfloor")
    S.place(fl, mid, yaw)
    stone.append(fl)
    box(Vector((mid.x, mid.y, -0.25)), (L, depth, 1.4), yaw)
    # posts along the garden edge, a rail bench between them, hanging lanterns
    n = max(2, int(L / 3.6))
    for k in range(n + 1):
        u = k / n
        p_ = P + d * u + n_dir * (depth - 0.3)
        stone.extend(pillar(p_ + Vector((0, 0, 0.45)), 3.6, 0.16, cel(WOOD, WOOD_S, N.rgb(140, 100, 100), 2), base=False))
        box(p_ + Vector((0, 0, 2.2)), (0.36, 0.36, 3.6))
        if k < n:
            q_ = P + d * ((k + 1) / n) + n_dir * (depth - 0.3)
            stone.append(S.sweep([p_ + Vector((0, 0, 4.0)), q_ + Vector((0, 0, 4.0))], [(-0.13, -0.18), (0.13, -0.18), (0.13, 0.18), (-0.13, 0.18)], cel(WOOD, WOOD_S, None, 2), name="langbeam"))
            # a fretwork fringe and a bench
            for s in range(1, 6):
                m = p_ + (q_ - p_) * (s / 6)
                stone.append(S.sweep([m + Vector((0, 0, 3.8)), m + Vector((0, 0, 3.4))], [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat(WOOD), name="fret"))
            stone.append(S.sweep([p_ + Vector((0, 0, 3.45)), q_ + Vector((0, 0, 3.45))], [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat(WOOD), name="fret"))
            if k % 2 == seed % 2:
                stone.append(S.sweep([p_ + Vector((0, 0, 0.95)) - n_dir * 0.1, q_ + Vector((0, 0, 0.95)) - n_dir * 0.1], [(-0.32, -0.07), (0.32, -0.07), (0.32, 0.07), (-0.32, 0.07)], cel(WOOD, WOOD_S, None, 2), name="bench"))
                box((p_ + q_) / 2 + Vector((0, 0, 0.7)) - n_dir * 0.1, ((q_ - p_).length - 0.4, 0.7, 0.5), yaw)
            if k % 2 == 1:
                silk_lantern((p_ + q_) / 2 + Vector((0, 0, 3.4)) - n_dir * 0.8, seed + k)
    # the roof: a single slope from the wall down toward the garden, with a drip edge
    bm = bmesh.new()
    r0 = P - n_dir * 0.5 + Vector((0, 0, 5.6))
    r1 = Q - n_dir * 0.5 + Vector((0, 0, 5.6))
    e0 = P + n_dir * (depth + 0.9) + Vector((0, 0, 4.1))
    e1 = Q + n_dir * (depth + 0.9) + Vector((0, 0, 4.1))
    rows = 4
    grid = []
    for k in range(rows + 1):
        t = k / rows
        sag = -0.25 * math.sin(t * math.pi)
        a_ = r0 + (e0 - r0) * t + Vector((0, 0, sag))
        b_ = r1 + (e1 - r1) * t + Vector((0, 0, sag))
        cols = max(4, int(L / 1.5))
        grid.append([bm.verts.new(a_ + (b_ - a_) * (i / cols)) for i in range(cols + 1)])
    for k in range(rows):
        for i in range(len(grid[0]) - 1):
            bm.faces.new((grid[k][i], grid[k][i + 1], grid[k + 1][i + 1], grid[k + 1][i]))
    ob = S.obj(bm, "langroof", None)
    K.solidify(ob, 0.2, 0)
    N.apply_mods(ob)
    paint(ob, tile_line())
    stone.append(ob)
    stone.append(S.sweep([e0 + Vector((0, 0, 0.05)), e1 + Vector((0, 0, 0.05))], [(-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12)], S.flat(TILE_L), name="drip"))


def silk_lantern(c, seed):
    """A red silk lantern on a cord: a ribbed oval, gold caps, a tassel; its glow is warm."""
    stone.append(S.sweep([c + Vector((0, 0, 0.6)), c + Vector((0, 0, 0.38))], [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(N.rgb(40, 30, 30)), name="cord"))
    stone.append(S.lathe([(0.01, 0.34), (0.16, 0.36), (0.16, 0.4), (0.01, 0.42)], 8, S.flat(BRONZE_L), at=c, name="cap"))
    stone.append(S.lathe([(0.01, -0.34), (0.16, -0.36), (0.16, -0.4), (0.01, -0.42)], 8, S.flat(BRONZE_L), at=c, name="cap"))
    warm.append(S.lathe([(0.14, -0.34), (0.3, -0.2), (0.36, 0.0), (0.3, 0.2), (0.14, 0.34)], 10, S.flat((1, 1, 1)), at=c, name="silk"))
    for k in range(5):
        t = 2 * math.pi * k / 5
        p = c + Vector((math.cos(t) * 0.38, math.sin(t) * 0.38, 0))
        stone.append(S.sweep([c + Vector((math.cos(t) * 0.15, math.sin(t) * 0.15, 0.34)), p, c + Vector((math.cos(t) * 0.15, math.sin(t) * 0.15, -0.34))], [(-0.015, -0.015), (0.015, -0.015), (0.015, 0.015), (-0.015, 0.015)], S.flat(LACQ_S), name="rib"))
    stone.append(S.sweep([c + Vector((0, 0, -0.42)), c + Vector((0, 0, -0.9))], [(-0.04, -0.04), (0.04, -0.04), (0.04, 0.04), (-0.04, 0.04)], S.flat(LACQ), name="tassel"))
    lamps.append(c.copy())
    k = len([n for n in anchors if n.startswith("Lamp")]) + 1
    anchors["Lamp%d" % k] = c.copy()


# ---------------------------------------------------------------------------------------------------------------
# planting: bamboo groves (each cane its own height and lean, nodes ringed), a twisted pine, ferns and stones

def bamboo(cx, ca, n, r, seed):
    rnd = random.Random(seed)
    cane = cel(BAMBOO, BAMBOO_S, N.rgb(160, 210, 150), 1.5)
    for k in range(n):
        t = rnd.random() * 2 * math.pi
        rad = math.sqrt(rnd.random()) * r
        base = A(cx + math.cos(t) * rad, ca + math.sin(t) * rad, 0)
        h = 7 + rnd.random() * 6
        lean = Vector((rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12), 1)).normalized()
        top = base + lean * h
        pts = [base + (top - base) * (s / 6) + Vector((0, 0, 0)) for s in range(7)]
        ob = K.tube(pts, 0.11 + 0.04 * rnd.random(), 6, "cane", cap=True)
        paint(ob, cane)
        stone.append(ob)
        for s in range(1, 7):
            p = base + (top - base) * (s / 7)
            stone.append(S.lathe([(0.13, -0.03), (0.16, 0.0), (0.13, 0.03)], 6, S.flat(N.mix(BAMBOO, (1, 1, 1), 0.3)), at=p, name="node"))
        # leaves: narrow blades in sprays near the top
        for s in range(5):
            p = base + (top - base) * (0.6 + 0.4 * rnd.random())
            for j in range(4):
                ang = rnd.random() * 2 * math.pi
                d = Vector((math.cos(ang), math.sin(ang), -0.35)).normalized()
                side = Vector((-d.y, d.x, 0)).normalized()
                bm = bmesh.new()
                L = 0.9 + rnd.random() * 0.5
                bm.faces.new([bm.verts.new(p), bm.verts.new(p + d * L * 0.5 + side * 0.09), bm.verts.new(p + d * L), bm.verts.new(p + d * L * 0.5 - side * 0.09)])
                stone.append(S.obj(bm, "leaf", S.flat(N.mix(BAMBOO, BAMBOO_S, rnd.random() * 0.5))))
        box(base + Vector((0, 0, 2.5)), (0.3, 0.3, 5.0))


def pine(cx, ca, seed, h=6.0):
    """A scholar's pine: a leaning, kinked trunk with flat cloud-pads of needles (a living bonsai)."""
    rnd = random.Random(seed)
    base = A(cx, ca, 0)
    pts = [base]
    p = base
    for s in range(6):
        p = p + Vector((rnd.uniform(-0.6, 0.9), rnd.uniform(-0.5, 0.5), h / 6))
        pts.append(p)
    ob = K.tube(pts, lambda t: 0.55 * (1 - 0.6 * t), 7, "pine", twist=0.8)
    paint(ob, cel(N.rgb(96, 70, 72), BARK_S, None, 1.2))
    stone.append(ob)
    box(base + Vector((0, 0, 2)), (1.0, 1.0, 4))
    for s in (3, 4, 5, 6):
        c = pts[s]
        for j in range(2 if s < 6 else 1):
            off = Vector((rnd.uniform(-1.6, 1.6), rnd.uniform(-1.6, 1.6), 0.2))
            stone.append(K.tube([c, c + off], 0.14, 5, "branch"))
            paint(stone[-1], S.flat(N.rgb(86, 62, 66)))
            pad = S.lathe([(0.01, -0.1), (1.3, -0.05), (1.5, 0.15), (1.1, 0.4), (0.01, 0.5)], 12, cel(N.rgb(48, 96, 86), N.rgb(20, 46, 56), N.rgb(110, 160, 130), 1), at=c + off, name="needles")
            for v in pad.data.vertices:
                v.co.z += 0.15 * noise.noise(v.co * 2)
            stone.append(pad)


def ferns(cx, ca, n, seed):
    rnd = random.Random(seed)
    for k in range(n):
        c = A(cx + rnd.uniform(-2.5, 2.5), ca + rnd.uniform(-2.5, 2.5), 0.05)
        for j in range(6):
            ang = 2 * math.pi * j / 6 + rnd.random()
            d = Vector((math.cos(ang), math.sin(ang), 0.55)).normalized()
            pts = [c, c + d * 0.5, c + d * 0.9 + Vector((0, 0, -0.15))]
            ob = K.tube(pts, lambda t: 0.12 * (1 - t) + 0.02, 3, "frond", flat=0.2)
            paint(ob, S.flat(N.mix(MOSS, MOSS_L, rnd.random() * 0.5)))
            stone.append(ob)


def clear_of_things(x, a, pad=1.0):
    if inside_pond(x, a, 1.0 + pad):
        return False
    if math.hypot(x - ARENA[0], a - ARENA[1]) < ARENA_R + 2.4 + pad:
        return False
    if abs(x) > 36.5 - pad or a < 4 + pad or a > 76 - pad:
        return False
    for (bx, ba) in BELLS.values():
        if math.hypot(x - bx, a - ba) < 5.5 + pad:
            return False
    if math.hypot(x - TREE[0], a - TREE[1]) < 6 + pad:
        return False
    return True


PATHS = [
    [(-13.0, 37.0), (-17.0, 31.0), (-20.0, 25.5), (-23.0, 22.5)],  # the terrace to the hex pavilion
    [(13.0, 36.0), (17.0, 29.0), (20.0, 22.0), (19.6, 15.0)],  # to the water pavilion's causeway
    [(11.0, 50.0), (15.0, 55.0), (19.0, 58.5)],  # to the fan pavilion
    [(-10.0, 51.0), (-13.0, 55.0), (-17.0, 58.0)],  # to the bell stone under the tree
    [(0.0, 55.6), (0.5, 64.0), (-0.5, 71.0), (0.0, 77.0)],  # to the vase door
    [(-17.0, 60.0), (-19.5, 67.0), (-21.0, 72.5)],  # to the grotto
]


def lawn_dress():
    """Pebble-mosaic paths edged in river stones, grass tufts in the lawn, moon lilies glowing at the path sides."""
    rnd = random.Random(31)
    pebble = cel(N.rgb(176, 178, 196), N.rgb(96, 98, 130), None, 0.5)
    for path in PATHS:
        pts = [Vector(p) for p in path]
        # resample
        fine = []
        for i in range(len(pts) - 1):
            seg = pts[i + 1] - pts[i]
            n = max(2, int(seg.length / 0.7))
            for k in range(n):
                fine.append(pts[i] + seg * (k / n))
        fine.append(pts[-1])
        # the path bed: a ribbon of grey stones in a coin pattern (rings of darker pebbles)
        bm = bmesh.new()
        rows = []
        for i, p in enumerate(fine):
            q = fine[min(i + 1, len(fine) - 1)] - fine[max(i - 1, 0)]
            q.normalize()
            side = Vector((-q.y, q.x))
            rows.append([bm.verts.new(A(p.x + side.x * w, p.y + side.y * w, 0.06)) for w in (-0.85, -0.3, 0.3, 0.85)])
        for i in range(len(rows) - 1):
            for j in range(3):
                bm.faces.new((rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j]))

        def coin(p, nrm, fi, mi):
            u = (p.x * 2.2) % 1.0
            v = (p.y * 2.2) % 1.0
            ring = abs(math.hypot(u - 0.5, v - 0.5) - 0.32) < 0.08
            return N.rgb(96, 98, 132) if ring else N.rgb(150, 154, 178)
        stone.append(S.obj(bm, "pathbed", coin))
        # the river-stone edging
        for i, p in enumerate(fine):
            q = fine[min(i + 1, len(fine) - 1)] - fine[max(i - 1, 0)]
            q.normalize()
            side = Vector((-q.y, q.x))
            for sgn in (-1, 1):
                c = A(p.x + side.x * sgn * 1.0, p.y + side.y * sgn * 1.0, 0.0)
                r = 0.16 + rnd.random() * 0.08
                stone.append(S.lathe([(0.01, 0.0), (r, 0.02), (r * 0.9, 0.09), (0.01, 0.12)], 6, pebble, at=c, name="pebble"))
            if i % 3 == 0 and rnd.random() < 0.6:
                sgn = 1 if rnd.random() < 0.5 else -1
                lily(A(p.x + side.x * sgn * 1.6, p.y + side.y * sgn * 1.6, 0.0), rnd)
    # grass tufts scattered over the lawn
    tuft = 0
    tries = 0
    while tuft < 420 and tries < 4000:
        tries += 1
        x, a = rnd.uniform(-36, 36), rnd.uniform(4, 76)
        if not clear_of_things(x, a, 0.0):
            continue
        c = A(x, a, 0.05)
        bm = bmesh.new()
        for j in range(3):
            ang = rnd.random() * math.pi
            d = Vector((math.cos(ang), math.sin(ang), 0)) * 0.12
            h = 0.35 + rnd.random() * 0.35
            lean = Vector((rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), 0))
            bm.faces.new([bm.verts.new(c - d), bm.verts.new(c + d), bm.verts.new(c + lean + Vector((0, 0, h)))])
        stone.append(S.obj(bm, "tuft", S.flat(N.mix(GRASS, MOSS_L, 0.2 + 0.5 * rnd.random()))))
        tuft += 1


def lily(c, rnd):
    """A moon lily: a slender stem, two leaves, five pale petals round a glowing heart."""
    h = 0.5 + rnd.random() * 0.3
    stone.append(S.sweep([c, c + Vector((0.03, 0, h))], [(-0.02, -0.02), (0.02, -0.02), (0.02, 0.02), (-0.02, 0.02)], S.flat(MOSS), name="lilystem"))
    top = c + Vector((0.03, 0, h))
    for k in range(5):
        t = 2 * math.pi * k / 5 + rnd.random()
        d = Vector((math.cos(t), math.sin(t), 0.6)).normalized()
        sd = Vector((-d.y, d.x, 0)).normalized()
        bm = bmesh.new()
        bm.faces.new([bm.verts.new(top), bm.verts.new(top + d * 0.12 + sd * 0.06), bm.verts.new(top + d * 0.24), bm.verts.new(top + d * 0.12 - sd * 0.06)])
        stone.append(S.obj(bm, "lilypetal", S.flat(N.rgb(232, 236, 250))))
    g = bmesh.new()
    bmesh.ops.create_icosphere(g, subdivisions=1, radius=0.05)
    ob = S.glow_obj(g, "lilyheart")
    ob.location = top + Vector((0, 0, 0.03))
    pearl.append(ob)


# ---------------------------------------------------------------------------------------------------------------
# the cavern: the garden sits in a rock hall; the rock rises behind the walls to a ceiling with the moon oculus

def cavern():
    rock_c = cel(CAVE, CAVE_S, CAVE_L, 6)
    # four rock faces just outside the walls, rising from the wall tops to the ceiling, bulging and caving
    for (p, q, nrm) in (((-41, 0), (41, 0), (0, -1)), ((41, 80), (-41, 80), (0, 1)), ((-41, 80), (-41, 0), (-1, 0)), ((41, 0), (41, 80), (1, 0))):
        P, Q = A(p[0], p[1], 0), A(q[0], q[1], 0)
        bm = bmesh.new()
        cols, rows = 24, 8
        grid = []
        for k in range(rows + 1):
            z = 6.0 + (TOP - 6.0) * k / rows
            row = []
            for i in range(cols + 1):
                u = i / cols
                b = P + (Q - P) * u
                out = Vector((nrm[0], -nrm[1], 0)) * (0.5 + 1.8 * (noise.noise(Vector((b.x / 7, b.y / 7, z / 5))) + 0.6) + 1.2 * math.sin(k / rows * math.pi))
                row.append(bm.verts.new(b + out + Vector((0, 0, z))))
            grid.append(row)
        for k in range(rows):
            for i in range(cols):
                f = (grid[k][i], grid[k][i + 1], grid[k + 1][i + 1], grid[k + 1][i])
                bm.faces.new(f)
        ob = S.obj(bm, "cavewall", None)
        # make it face inward: flip if the normal points out
        me = ob.data
        me.update()
        if me.polygons[0].normal.dot(Vector((nrm[0], -nrm[1], 0))) > 0:
            for pl in me.polygons:
                pl.flip()
        paint(ob, rock_c)
        stone.append(ob)
    # the ceiling: rings from the oculus out to the square, rough
    oc = A(ARENA[0], ARENA[1], TOP)
    bm = bmesh.new()
    n = 64
    rings = []
    for k in range(7):
        t = k / 6
        row = []
        for i in range(n):
            ang = 2 * math.pi * i / n
            du, dv = math.cos(ang), math.sin(ang)
            reach = min(42 / max(abs(du), 1e-6), 42 / max(abs(dv), 1e-6))
            rad = OCULUS + (reach - OCULUS) * t
            z = TOP + 1.4 * math.sin(t * math.pi * 0.9) + 1.0 * noise.noise(Vector((du * rad / 6, dv * rad / 6, 2))) * (t > 0)
            if k == 0:
                z = TOP - 0.6
            row.append(bm.verts.new(oc + Vector((du * rad, dv * rad, z - TOP))))
        rings.append(row)
    for k in range(6):
        for i in range(n):
            j = (i + 1) % n
            bm.faces.new((rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j]))
    ob = S.obj(bm, "ceiling", None)
    K.solidify(ob, 1.0, 0)
    N.apply_mods(ob)
    paint(ob, rock_c)
    stone.append(ob)
    # the oculus lip: a ring of worked stone, and roots and wisteria spilling over it, glowing faintly
    stone.append(S.sector(oc.x, oc.y, OCULUS - 0.4, OCULUS + 1.2, 0, 2 * math.pi, TOP - 1.2, TOP - 0.2, cel(GRANITE, GRANITE_S, GRANITE_L, 3), 0.1, steps=64, name="oculus"))
    rnd = random.Random(8)
    for k in range(26):
        ang = 2 * math.pi * k / 26 + rnd.random() * 0.2
        p = oc + Vector((math.cos(ang) * (OCULUS + 0.2), math.sin(ang) * (OCULUS + 0.2), -1.1))
        L = 3 + rnd.random() * 7
        pts = [p + Vector((math.cos(ang) * 0.3 * math.sin(s), math.sin(ang) * 0.3 * math.sin(s), -L * s / 7)) for s in range(8)]
        if k % 2 == 0:
            ob = K.tube(pts, lambda t: 0.12 * (1 - 0.7 * t), 4, "root")
            paint(ob, S.flat(BARK))
            stone.append(ob)
        else:
            # a wisteria raceme: a string of glowing flower clusters, smaller toward the tip
            for s in range(1, 8):
                g = bmesh.new()
                bmesh.ops.create_icosphere(g, subdivisions=1, radius=0.28 * (1 - s / 9))
                gob = S.glow_obj(g, "wisteria")
                gob.location = pts[s]
                (rose if k % 4 == 1 else pearl).append(gob)
    anchors["Oculus"] = oc + Vector((0, 0, -1))
    anchors["Lantern"] = A(ARENA[0], ARENA[1], ARENA_Z + 4.0)


# ---------------------------------------------------------------------------------------------------------------
# build

ground()
terrace()
bridge()
lotus()
hex_pavilion(*BELLS[1], 1)
water_pavilion(*BELLS[2], 2)
fan_pavilion(*BELLS[3], 3)
moonbloom()
grotto()
gate_wall(2.0, "moon", 0)
gate_wall(78.0, "vase", 3)
wall_run((-39.0, 2.0), (-39.0, 78.0), 8, 1.3, kinds_from=2)
wall_run((39.0, 78.0), (39.0, 2.0), 8, 2.1, kinds_from=7)
cavern()
lawn_dress()
gallery((37.0, 24.0), (37.0, 50.0), -1, 0)
gallery((-37.0, 28.0), (-37.0, 48.0), 1, 1)
bamboo(33.0, 6.5, 14, 3.4, 1)
bamboo(-34.0, 54.0, 10, 2.6, 2)
bamboo(34.0, 74.0, 12, 3.0, 3)
pine(-12.0, 6.5, 4, 5.5)
pine(14.0, 30.0, 5, 6.5)
pine(-14.0, 33.0, 6, 5.0)
ferns(-20.0, 28.0, 4, 1)
ferns(18.0, 52.0, 5, 2)
ferns(30.0, 30.0, 4, 3)
for (x, a, r, h, s) in ((-31, 9, 1.8, 3.2, 1), (12, 72, 1.6, 4.2, 2), (-8, 74, 1.4, 2.4, 3), (31, 42, 1.0, 1.8, 4), (-30, 40, 1.3, 2.0, 5)):
    stone.append(rock(Vector((x, a)), r, h, seed=200 + s))
    boxat(x, a, 0, r * 1.2, r * 1.2, h * 0.8)
anchors["Spawn"] = A(0, 6, 1)
anchors["KnightHome"] = A(ARENA[0], ARENA[1] + 6, ARENA_Z)
anchors["Arena"] = A(ARENA[0], ARENA[1], ARENA_Z)

# ---------------------------------------------------------------------------------------------------------------
if "stats" in args:
    agg = {}
    for ob in stone:
        nm = ob.name.split(".")[0]
        n = sum(len(pl.vertices) - 2 for pl in ob.data.polygons)
        a = agg.setdefault(nm, [0, 0])
        a[0] += 1
        a[1] += n
    tot = sum(v[1] for v in agg.values())
    print("TOTAL TRIS", tot, "glow", sum(sum(len(pl.vertices) - 2 for pl in o.data.polygons) for o in pearl + rose + warm + teal + soft))
    for nm, (c, n) in sorted(agg.items(), key=lambda kv: -kv[1][1])[:25]:
        print("STAT %-14s %5d objs %7d tris" % (nm, c, n))
    print("BOXES", len(boxes), "LAMPS", len(lamps))

with open(os.path.join(outdir, "bloom_anchors.txt"), "w") as f:
    for k_, p in anchors.items():
        f.write("%s %.2f %.2f %.2f\n" % (k_, p.x, -p.y, p.z))


def bell_set():
    st = bell(Vector((0, 0, 0)), 0.9)
    return st


if meshdir:
    S.export_set(meshdir, "SetBloom", stone, {"Pearl": pearl, "Rose": rose, "Warm": warm, "Teal": teal, "Mist": soft}, boxes, anchors)
    S.export_set(meshdir, "BloomBell", bell_set(), {}, [], {})

if do_render:
    for k in range(1, 5):
        if "Bell%d" % k in anchors:
            for ob in bell(anchors["Bell%d" % k], 0.9):
                stone.append(ob)
    lights = []
    for at in lamps:
        lights.append(((at.x, at.y, at.z), (1.0, 0.72, 0.45), 120, 0.3))
    oc = anchors["Oculus"]
    lights.append(((oc.x, oc.y, oc.z - 6), (0.7, 0.8, 1.0), 2400, 4.0))
    for k in range(1, 5):
        p = anchors["Bell%d" % k]
        lights.append(((p.x, p.y, p.z + 0.5), (0.75, 0.8, 1.0), 160, 1.0))
    tc = anchors["TreeCrown"]
    lights.append(((tc.x, tc.y, tc.z), (1.0, 0.7, 0.85), 900, 3.0))
    views = [
        ("gate", A(0, -6, 3.6), A(0, 30, 3.0)),
        ("bridge", A(5, 6, 3.2), A(-2, 30, 2.0)),
        ("terrace", A(10, 26, 5.0), A(-4, 48, 1.5)),
        ("tree", A(-6, 50, 3.0), A(-26, 66, 6.0)),
        ("hexpav", A(-14, 24, 3.0), A(-25, 18, 3.5)),
        ("waterpav", A(12, 6, 2.5), A(25, 13, 3.5)),
        ("fanpav", A(14, 52, 3.0), A(27, 63, 3.0)),
        ("wall", A(-28, 38, 3.0), A(-39, 44, 3.5)),
        ("high", A(30, 8, 22), A(-6, 48, 0)),
        ("north", A(0, 58, 3.4), A(0, 80, 5.0)),
        ("grotto", A(-18, 72, 2.4), A(-34, 76, 1.6)),
        ("gallery", A(34, 22, 2.6), A(35, 50, 2.0)),
    ]
    sel = [v for v in views if ("only=" + v[0]) in " ".join(args)] or views
    S.render_set(stone, {"pearl": (pearl, (0.86, 0.92, 1.0)), "rose": (rose, (1.0, 0.7, 0.86)), "warm": (warm, (1.0, 0.74, 0.44)), "teal": (teal, (0.5, 1.0, 0.9)), "soft": (soft, (0.22, 0.28, 0.46))}, outdir, "bloom", sel, lights=lights, world=0.5)
