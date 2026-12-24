"""The Starglass Orrery: the Moonwell Sanctum's fourth room, the Hall of Mirrors (DUNGEON.md "Redesign v2").

A night observatory, deliberately unlike the rooms before it: where the Cistern is warm rose sandstone in the sun's
colours, this is black-violet obsidian, silver and moonglass. References: Art Nouveau ironwork (Victor Horta's
whiplash stair rails, Hector Guimard's Metro entrances and their bud lamps) for every curve of metal; the armillary
sphere (horizon and meridian rings, equator, tropics, colures, the tilted zodiac band) and the astrolabe's rete
(the openwork star map with its curling star pointers) for the centrepiece and the floor; the Sheesh Mahal's
mirror-lined walls ("a single candle lights the whole hall") for the mirror arcades; Genshin's Guiding Light
mirrors for the puzzle (each statue catches the beam and sends it the way it faces).

An octagon 78.8 across (apothem 39.4 round the room's middle, x 0 / along 40), floor at 0, walls to 14, a ribbed
starglass dome to an oculus at 34. In the middle a stepped dais carries a great orrery whose moon core throws the
beam west through a silver lens (Emitter). Five moon attendants stand on compass stars: two veiled maidens, two moon
rabbits and an owl on a crescent stand (Statue1..5). Turned right, they carry the beam to the Moon Seal before the
north door (Receiver). A sixth target hides in the south-east wall: light its star (Secret) and the mirror door of
an alcove slides open.

    blender -b -P tools/blender/room_mirrors.py -- <outdir> [render] [export <meshdir>] [stats]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix
import nimlib as N
import anime as S

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
N.reset()

A = S.A
CX, CA = 0.0, 40.0  # the room's middle
R = 39.4  # the octagon's apothem (wall faces)
SIDE = 2 * R * math.tan(math.pi / 8)  # 32.64
H_WALL = 14.0
TOP = 34.0
OCULUS = 4.0
DOOR_W = 15.0
DOOR_H = 9.0
BEAM_Z = 3.2  # the beam's height above the floor
# the puzzle (SanctumMirrors reads the same numbers): the emitter throws west; statues on the compass stars
EMIT = (-6.4, 40.0)
STATUES = ((-24.0, 40.0), (-24.0, 64.0), (0.0, 64.0), (24.0, 40.0), (0.0, 16.0))
RECEIVER = (0.0, 75.6)
SECRET = (31.7, 16.0)  # on the south-east wall, at beam height

OBS = N.rgb(40, 36, 74)
OBS_S = N.rgb(18, 18, 42)
OBS_L = N.rgb(92, 86, 150)
SILVER = N.rgb(214, 222, 240)
SILVER_S = N.rgb(116, 122, 172)
PEARL = N.rgb(238, 234, 248)
AMETH = N.rgb(146, 104, 206)
AMETH_L = N.rgb(206, 178, 250)
NIGHT = N.rgb(16, 16, 40)
MOON_W = N.rgb(250, 246, 255)
ROSE_G = N.rgb(236, 176, 206)  # the maidens' sashes
JADE = N.rgb(110, 196, 176)
BRASS = N.rgb(226, 184, 116)
BRASS_S = N.rgb(146, 100, 70)
BRASS_L = N.rgb(255, 234, 186)

stone, violet, pearl, warm, boxes = [], [], [], [], []
anchors = {}
lamps = []
rr = random.Random(41)


def obs(scale=7):
    return S.cel(OBS, OBS_S, OBS_L, scale=scale)


def silver(scale=3):
    return S.cel(SILVER, SILVER_S, (1, 1, 1), scale=scale)


def brass(scale=2):
    return S.cel(BRASS, BRASS_S, BRASS_L, scale=scale)


def pearl_c(scale=4):
    return S.cel(PEARL, N.mix(PEARL, AMETH, 0.45), (1, 1, 1), scale=scale)


def box(c, size, yaw=0.0):
    boxes.append((c, Vector(size), yaw))


# ---------------------------------------------------------------------------------------------------------------
# the octagon's frame: side k faces direction k*45 degrees (0 east, 2 north, 4 west, 6 south)

def theta(k):
    return k * math.pi / 4


def W(k, u, d, z):
    """A point on side k: u along the wall (from its middle, counter-clockwise), d in from the wall face, z up."""
    th = theta(k)
    nx, na = math.cos(th), math.sin(th)
    tx, ta = -math.sin(th), math.cos(th)
    x = CX + nx * (R - d) + tx * u
    a = CA + na * (R - d) + ta * u
    return A(x, a, z)


def inward(k):
    th = theta(k)
    return Vector((-math.cos(th), math.sin(th), 0))


def along_wall(k):
    th = theta(k)
    return Vector((-math.sin(th), -math.cos(th), 0))


def cube8(pts, painter, name="blk", bev=0.0):
    """A hexahedron from 8 corners, indexed (iu*4 + id*2 + iz)."""
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in pts]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([v[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return S.obj(bm, name, painter, bev)


def wblock(k, u0, u1, d0, d1, z0, z1, painter, name="wall", bev=0.0, collide=False):
    pts = [W(k, u, d, z) for u in (u0, u1) for d in (d0, d1) for z in (z0, z1)]
    ob = cube8(pts, painter, name, bev)
    stone.append(ob)
    if collide:
        c = W(k, (u0 + u1) / 2, (d0 + d1) / 2, (z0 + z1) / 2)
        t = along_wall(k)
        box(c, (abs(u1 - u0), abs(d1 - d0), z1 - z0), math.atan2(t.y, t.x))
    return ob


def disk(c, r, n=16, z=0.0):
    bm = bmesh.new()
    rim = [bm.verts.new(c + Vector((math.cos(2 * math.pi * i / n) * r, math.sin(2 * math.pi * i / n) * r, z))) for i in range(n)]
    cen = bm.verts.new(c + Vector((0, 0, z)))
    for i in range(n):
        bm.faces.new((cen, rim[i], rim[(i + 1) % n]))
    return bm


def star_bm(c, r_out, r_in, points=4, rot=0.0, normal="z", bm=None):
    """A flat star (a glowing knot, a compass rose), facing up (normal z) or along a wall (normal = a vector)."""
    bm = bm or bmesh.new()
    if normal == "z":
        e1, e2 = Vector((1, 0, 0)), Vector((0, 1, 0))
    else:
        e1 = Vector((-normal.y, normal.x, 0)).normalized()
        e2 = Vector((0, 0, 1))
    ring = []
    for i in range(points * 2):
        a = rot + math.pi * i / points
        r = r_out if i % 2 == 0 else r_in
        ring.append(bm.verts.new(c + e1 * math.cos(a) * r + e2 * math.sin(a) * r))
    cen = bm.verts.new(c)
    for i in range(points * 2):
        bm.faces.new((cen, ring[i], ring[(i + 1) % (points * 2)]))
    return bm


def crescent_bm(c, r, phase, rot, bm=None, n=14, normal="z"):
    """A moon-phase glyph, flat. phase 0 new (thin rim), 0.5 half, 1 full disc."""
    bm = bm or bmesh.new()
    if normal == "z":
        e1, e2 = Vector((1, 0, 0)), Vector((0, 1, 0))
    else:
        e1 = Vector((-normal.y, normal.x, 0)).normalized()
        e2 = Vector((0, 0, 1))
    k = 1 - 2 * phase  # the terminator's bulge: +1 thin crescent .. -1 full
    pts_o, pts_i = [], []
    for i in range(n + 1):
        a = -math.pi / 2 + math.pi * i / n
        x, y = math.cos(a) * r, math.sin(a) * r
        pts_o.append((x, y))
        pts_i.append((x * k, y))
    def P(x, y):
        rx = x * math.cos(rot) - y * math.sin(rot)
        ry = x * math.sin(rot) + y * math.cos(rot)
        return bm.verts.new(c + e1 * rx + e2 * ry)
    vo = [P(x, y) for x, y in pts_o]
    vi = [P(x, y) for x, y in pts_i]
    for i in range(n):
        if (pts_o[i][0] - pts_i[i][0]) > 0.01 or (pts_o[i + 1][0] - pts_i[i + 1][0]) > 0.01:
            bm.faces.new((vi[i], vo[i], vo[i + 1], vi[i + 1]))
    return bm


def whip(p0, e1, e2, length, curl=2.6, n=16, start=0.0, flip=1):
    """An Art Nouveau whiplash: a line that runs out straight and winds up into a curl at its end (points in the plane
    of e1, e2 from p0)."""
    pts = [p0]
    p = Vector(p0)
    ang = start
    step = length / n
    for i in range(n):
        t = (i + 1) / n
        ang = start + flip * curl * t ** 2.2 * math.pi
        p = p + (e1 * math.cos(ang) + e2 * math.sin(ang)) * step * (1.0 - 0.55 * t)
        pts.append(p.copy())
    return pts


ROD = [(-0.07, -0.07), (0.07, -0.07), (0.07, 0.07), (-0.07, 0.07)]
ROD_T = [(-0.045, -0.045), (0.045, -0.045), (0.045, 0.045), (-0.045, 0.045)]
FLATROD = [(-0.08, 0.0), (0.08, 0.0), (0.08, 0.05), (-0.08, 0.05)]


def rod(points, painter=None, shape=ROD, name="iron", up=Vector((0, 0, 1))):
    ob = S.sweep(points, shape, painter or S.flat(SILVER), name=name, up=up)
    stone.append(ob)
    return ob


# ---------------------------------------------------------------------------------------------------------------
# the floor: an astrolabe in obsidian and silver. Dais r 0..7, silver ring, the rete field with its star pointers,
# the zodiac band of twelve moon phases, a second field, a wide silver rim at 28, then eight wedges to the walls
box(A(0, 40, -0.5), (84, 84, 1.0))
FLOOR = 0.0


def ring_floor(r0, r1, painter, steps=None, name="floor", z0=-0.3, z1=FLOOR):
    stone.append(S.sector(CX, -CA, r0, r1, 0, 2 * math.pi, z0, z1, painter, bev=0.0, steps=steps, name=name))


ring_floor(7.0, 7.6, S.flat(BRASS), steps=48, z1=0.03)
ring_floor(7.6, 17.0, S.cel(N.mix(OBS, AMETH, 0.12), OBS_S, OBS_L, scale=9), steps=48)
ring_floor(17.0, 17.3, S.flat(SILVER), steps=56, z1=0.03)
ring_floor(17.3, 19.7, pearl_c(5), steps=56)
ring_floor(19.7, 20.0, S.flat(SILVER), steps=56, z1=0.03)
ring_floor(20.0, 27.4, S.cel(N.mix(OBS, NIGHT, 0.25), OBS_S, OBS_L, scale=9), steps=64)
ring_floor(27.4, 28.6, silver(4), steps=64, z1=0.05)
ring_floor(26.9, 27.2, S.flat(BRASS), steps=64, z1=0.03)
# the zodiac band: twelve moon phases (glow), waxing round from the north, with a silver tick between each
for i in range(12):
    a = math.pi / 2 - 2 * math.pi * i / 12
    c = Vector((CX + math.cos(a) * 18.5, -CA + math.sin(a) * 18.5, FLOOR + 0.02))
    ph = i / 11.0
    if i in (0, 11):
        violet.append(S.glow_obj(disk(c, 0.75, 14, 0.0)) if i == 11 else S.glow_obj(crescent_bm(c, 0.78, 0.04, a)))
    else:
        (pearl if i % 3 else violet).append(S.glow_obj(crescent_bm(c, 0.78, min(0.98, ph), a + math.pi)))
    t = a + math.pi / 12
    p0 = Vector((CX + math.cos(t) * 17.3, -CA + math.sin(t) * 17.3, FLOOR + 0.03))
    p1 = Vector((CX + math.cos(t) * 19.7, -CA + math.sin(t) * 19.7, FLOOR + 0.03))
    rod([p0, p1], S.flat(SILVER), FLATROD, "tick")
# the rete: star pointers curling out from the inner field into the outer one, each ending on a glowing star
for i in range(10):
    a = 2 * math.pi * (i + 0.3) / 10
    r0 = 8.2 if i % 2 else 20.4
    p0 = Vector((CX + math.cos(a) * r0, -CA + math.sin(a) * r0, FLOOR + 0.02))
    e1 = Vector((math.cos(a + 0.25), math.sin(a + 0.25), 0))
    e2 = Vector((-e1.y, e1.x, 0))
    pts = whip(p0, e1, e2, 6.5 if i % 2 else 5.6, curl=0.9, n=14, flip=1 if i % 3 else -1)
    rod(pts, S.flat(SILVER), FLATROD, "rete")
    end = pts[-1] + Vector((0, 0, 0.03))
    (violet if i % 2 else pearl).append(S.glow_obj(star_bm(end, 0.5, 0.14, 4, rot=a)))
# scattered stars in the inner field: the night sky at your feet
for i in range(46):
    a = rr.uniform(0, 2 * math.pi)
    r = rr.uniform(8.5, 16.4) if i % 2 else rr.uniform(20.6, 26.8)
    c = Vector((CX + math.cos(a) * r, -CA + math.sin(a) * r, FLOOR + 0.015))
    (pearl if i % 4 else violet).append(S.glow_obj(star_bm(c, rr.uniform(0.12, 0.26), 0.05, 4, rot=rr.uniform(0, 1))))

# the wedges between the silver rim and the walls: polished obsidian flagstones, silver seams to each corner
RIM = 28.6


def oct_hit(a):
    """Distance from the middle to the octagon's wall face along direction a (radians, Blender XY)."""
    best = 1e9
    for k in range(8):
        th = theta(k)
        n = Vector((math.cos(th), -math.sin(th)))  # the side's outward normal in Blender XY
        d = math.cos(a) * n.x + math.sin(a) * n.y
        if d > 1e-6:
            best = min(best, R / d)
    return best


for k in range(8):
    a0 = -theta(k) - math.pi / 8
    steps = 6
    for j in range(steps):
        aa = a0 + (math.pi / 4) * j / steps
        ab = a0 + (math.pi / 4) * (j + 1) / steps
        # three courses out to the wall, each a slightly different tone (big painted patches, no grid)
        rs = [RIM, RIM + 4.0, RIM + 8.0, None]
        for c in range(3):
            ra0, ra1 = rs[c], rs[c + 1]
            pa0 = Vector((math.cos(aa), math.sin(aa)))
            pb0 = Vector((math.cos(ab), math.sin(ab)))
            ea = min(ra1 or 1e9, oct_hit(aa) + 0.4)
            eb = min(ra1 or 1e9, oct_hit(ab) + 0.4)
            if ra0 >= min(ea, eb):
                continue
            bm = bmesh.new()
            lo = [Vector((CX, -CA, -0.3)) + Vector((p.x * r, p.y * r, 0)) for (p, r) in ((pa0, ra0), (pb0, ra0), (pb0, eb), (pa0, ea))]
            S.prism(bm, lo, [v + Vector((0, 0, 0.3)) for v in lo])
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            tone = N.mix(OBS, OBS_L if (j + c) % 2 else NIGHT, 0.18 + 0.06 * ((k + j) % 3))
            stone.append(S.obj(bm, "flag", S.cel(tone, OBS_S, OBS_L, scale=11)))
    # the seam to the corner between side k and k+1
    ac = -theta(k) - math.pi / 8
    p0 = Vector((CX + math.cos(ac) * RIM, -CA + math.sin(ac) * RIM, FLOOR + 0.01))
    p1 = Vector((CX + math.cos(ac) * (oct_hit(ac) - 0.3), -CA + math.sin(ac) * (oct_hit(ac) - 0.3), FLOOR + 0.01))
    rod([p0, p1], S.flat(SILVER), FLATROD, "seam")

# the compass stars under the statues: an eight-pointed silver rose, a violet heart (a statue's place to stand)
for (sx, sa) in STATUES:
    c = A(sx, sa, FLOOR + 0.02)
    bm = star_bm(c, 2.6, 0.7, 4, rot=0.0)
    stone.append(S.obj(bm, "rose", S.flat(SILVER_S)))
    bm = star_bm(c + Vector((0, 0, 0.01)), 1.9, 0.55, 4, rot=math.pi / 4)
    stone.append(S.obj(bm, "rose", S.flat(SILVER)))
    stone.append(S.lathe([(1.9, 0.0), (1.9, 0.04)], 24, S.flat(SILVER), at=c, name="rosering", closed=False))
    violet.append(S.glow_obj(disk(c + Vector((0, 0, 0.05)), 0.35, 10)))


# ---------------------------------------------------------------------------------------------------------------
# the dais and the orrery
DAIS = ((7.0, 0.0, 0.45), (6.0, 0.45, 0.9), (5.0, 0.9, 1.35))
for (r, z0, z1) in DAIS:
    stone.append(S.sector(CX, -CA, 0.0001, r, 0, 2 * math.pi, z0 - 0.3, z1, obs(5), bev=0.0, steps=40, name="dais"))
    stone.append(S.lathe([(r + 0.04, z1 - 0.12), (r + 0.04, z1 + 0.02)], 40, S.flat(SILVER), at=A(CX, CA, 0), name="daisrim", closed=False))
    boxes.extend(S.disk_boxes(CX, -CA, r, z0 - 0.3, z1, n=5))
# the orrery is not climbable: a column of collision round its legs
# (wide enough that a tall player on the dais's second step can't put their head through the horizon ring at 8.2)
boxes.extend(S.disk_boxes(CX, -CA, 5.7, 1.35, 12.0, n=6))
OC = A(CX, CA, 8.6)  # the sphere's middle
SR = 4.4
# the pedestal: a fluted column in silver and obsidian with a lotus capital
stone.append(S.lathe([(1.6, 1.35), (1.4, 1.7), (0.85, 2.0), (0.7, 3.4), (0.8, 3.6), (0.62, 4.2)], 16, obs(3), at=A(CX, CA, 0), name="pedestal", closed=False))
for i in range(12):
    a = 2 * math.pi * i / 12
    p0 = A(CX, CA, 0) + Vector((math.cos(a) * 0.76, math.sin(a) * 0.76, 2.05))
    rod([p0, p0 + Vector((0, 0, 1.4))], S.flat(SILVER), ROD_T, "flute")
for i in range(8):
    a = 2 * math.pi * i / 8
    q = A(CX, CA, 4.2)
    pts = [q + Vector((math.cos(a) * r, math.sin(a) * r, z)) for (r, z) in ((0.5, 0.0), (0.9, 0.35), (1.15, 0.8), (1.0, 1.1))]
    rod(pts, S.flat(SILVER), ROD, "capital")
# four whiplash legs from the dais to the horizon ring
HZ = OC.z - 0.4
for i in range(4):
    a = math.pi / 4 + i * math.pi / 2
    out = Vector((math.cos(a), math.sin(a), 0))
    pts = []
    for j in range(13):
        t = j / 12
        r = 4.6 - 0.9 * math.sin(math.pi * t) + 0.3 * t
        z = 1.35 + (HZ - 1.35) * t
        pts.append(Vector((CX, -CA, 0)) + out * r + Vector((0, 0, z)))
    rod(pts, brass(2), [(-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12)], "leg")
    # a curl at the foot and a tendril half way up
    e2 = Vector((0, 0, 1))
    rod(whip(pts[0], -out, e2, 1.8, curl=1.6, n=12, start=math.pi * 0.1), S.flat(BRASS), ROD_T, "curl")
    rod(whip(pts[6], out, e2, 1.4, curl=1.4, n=10, start=math.pi * 0.35, flip=-1), S.flat(BRASS), ROD_T, "curl")
    stone.append(S.lathe([(0.35, 0.0), (0.42, 0.12), (0.2, 0.3), (0.01, 0.42)], 10, S.flat(BRASS), at=pts[0] + Vector((0, 0, -0.05)), name="foot", closed=False))
# the horizon ring (flat and wide, engraved with the twelve houses) and the fixed meridian ring
stone.append(S.lathe([(SR + 1.1, HZ - 0.12), (SR + 1.1, HZ + 0.12), (SR + 0.35, HZ + 0.12), (SR + 0.35, HZ - 0.12)], 48, brass(2), at=A(CX, CA, 0), name="horizon", closed=True))
for i in range(12):
    a = 2 * math.pi * i / 12
    p = Vector((CX + math.cos(a) * (SR + 0.72), -CA + math.sin(a) * (SR + 0.72), HZ + 0.13))
    violet.append(S.glow_obj(star_bm(p, 0.22, 0.07, 4, rot=a)))
mer = []
for i in range(41):
    a = 2 * math.pi * i / 40
    mer.append(OC + Vector((0, math.cos(a) * (SR + 0.2), math.sin(a) * (SR + 0.2))))
stone.append(S.sweep(mer[:-1], [(-0.13, -0.09), (0.13, -0.09), (0.13, 0.09), (-0.13, 0.09)], brass(2), name="meridian", closed=True, up=Vector((1, 0, 0))))
# the moon core: a glowing orb in a cage of fine silver, and the beam of moonlight coming down onto it
pearl.append(S.lathe([(0.01, -1.1), (0.6, -0.95), (1.0, -0.55), (1.1, 0.0), (1.0, 0.55), (0.6, 0.95), (0.01, 1.1)], 14, S.flat((1, 1, 1)), at=OC, name="core", closed=False))
for i in range(6):
    a = math.pi * i / 6
    ring = [OC + Vector((math.cos(a) * math.cos(t) * 1.3, math.sin(a) * math.cos(t) * 1.3, math.sin(t) * 1.3)) for t in [2 * math.pi * j / 16 for j in range(16)]]
    stone.append(S.sweep(ring, ROD_T, S.flat(BRASS_L), name="cage", closed=True, up=Vector((-math.sin(a), math.cos(a), 0))))
# the lens: a silver telescope on the dais's west edge that throws the beam (the emitter)
ex, ea = EMIT
lens_c = A(ex + 0.9, ea, BEAM_Z)
stone.append(S.lathe([(0.01, 0), (0.25, 0.1), (0.3, 1.45), (0.01, 1.55)], 8, obs(2), at=A(ex + 0.9, ea, 1.35), name="lensstand", closed=False))
tube = []
for (r, x) in ((0.42, 1.2), (0.5, 0.9), (0.5, 0.3), (0.62, 0.1), (0.62, -0.25), (0.55, -0.3)):
    tube.append((r, x))
bm = bmesh.new()
rings = []
for (r, x) in tube:
    rings.append([bm.verts.new(lens_c + Vector((-x, math.cos(2 * math.pi * i / 12) * r, math.sin(2 * math.pi * i / 12) * r))) for i in range(12)])
for j in range(len(rings) - 1):
    for i in range(12):
        k = (i + 1) % 12
        bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
bm.faces.new(list(reversed(rings[0])))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
stone.append(S.obj(bm, "lens", brass(2)))
bm = bmesh.new()
rim = [bm.verts.new(lens_c + Vector((0.31, math.cos(2 * math.pi * i / 12) * 0.5, math.sin(2 * math.pi * i / 12) * 0.5))) for i in range(12)]
cen = bm.verts.new(lens_c + Vector((0.31, 0, 0)))
for i in range(12):
    bm.faces.new((cen, rim[(i + 1) % 12], rim[i]))
pearl.append(S.glow_obj(bm))
for sgn in (-1, 1):
    rod(whip(lens_c + Vector((0.1, sgn * 0.6, 0)), Vector((0.4, sgn * 0.6, 0)).normalized(), Vector((0, 0, sgn)), 1.2, curl=1.5, n=10), S.flat(SILVER), ROD_T, "lenscurl")
anchors["Emitter"] = A(ex, ea, BEAM_Z)
anchors["Oculus"] = A(CX, CA, TOP)
anchors["Core"] = OC


def orrery_moving():
    """The turning rings, built round the sphere's middle at the origin: (A) equator, tropics and the two colures,
    turning slowly about the vertical; (B) the zodiac band, tilted 23.4 degrees, turning the other way."""
    a_st, a_gl, b_st, b_gl = [], [], [], []
    O = Vector((0, 0, 0))

    def ring(lst, normal_fn, r, shape, n=40, painter=None, name="ring"):
        pts = [normal_fn(2 * math.pi * i / n) * r for i in range(n)]
        lst.append(S.sweep(pts, shape, painter or silver(2), name=name, closed=True, up=Vector((0, 0, 1)) if name != "colure" else Vector((1, 0, 0))))
    flat_ring = [(-0.1, -0.06), (0.1, -0.06), (0.1, 0.06), (-0.1, 0.06)]
    ring(a_st, lambda t: Vector((math.cos(t), math.sin(t), 0)), SR - 0.15, flat_ring, painter=brass(2), name="equator")
    for zt in (-0.4, 0.4):
        rr_ = (SR - 0.2) * math.cos(math.asin(zt))
        pts = [Vector((math.cos(2 * math.pi * i / 36) * rr_, math.sin(2 * math.pi * i / 36) * rr_, zt * (SR - 0.2))) for i in range(36)]
        a_st.append(S.sweep(pts, ROD_T, S.flat(BRASS), name="tropic", closed=True))
    for yaw in (0.0, math.pi / 2):
        pts = [Vector((math.cos(yaw) * math.cos(t) * (SR - 0.3), math.sin(yaw) * math.cos(t) * (SR - 0.3), math.sin(t) * (SR - 0.3))) for t in [2 * math.pi * i / 36 for i in range(36)]]
        a_st.append(S.sweep(pts, ROD, S.flat(N.mix(BRASS, BRASS_L, 0.4)), name="colure", closed=True, up=Vector((-math.sin(yaw), math.cos(yaw), 0))))
    # little planets on the equator: pearl and amethyst beads
    for i in range(5):
        t = 2 * math.pi * i / 5 + 0.3
        p = Vector((math.cos(t), math.sin(t), 0)) * (SR - 0.15)
        (a_gl if i % 2 == 0 else a_st).append(S.lathe([(0.01, -0.3), (0.26, -0.18), (0.3, 0.0), (0.26, 0.18), (0.01, 0.3)], 8, S.flat((1, 1, 1)) if i % 2 == 0 else S.flat(AMETH), at=p, name="planet", closed=False))
    # B: the zodiac band, wide, its twelve signs as glowing moon phases
    tilt = math.radians(23.4)
    rot = Matrix.Rotation(tilt, 3, "X")
    n = 48
    rb = SR + 0.55
    bm = bmesh.new()
    top, bot = [], []
    for i in range(n):
        t = 2 * math.pi * i / n
        top.append(bm.verts.new(rot @ Vector((math.cos(t) * rb, math.sin(t) * rb, 0.35))))
        bot.append(bm.verts.new(rot @ Vector((math.cos(t) * rb, math.sin(t) * rb, -0.35))))
    ti, bi = [], []
    for i in range(n):
        t = 2 * math.pi * i / n
        ti.append(bm.verts.new(rot @ Vector((math.cos(t) * (rb - 0.12), math.sin(t) * (rb - 0.12), 0.35))))
        bi.append(bm.verts.new(rot @ Vector((math.cos(t) * (rb - 0.12), math.sin(t) * (rb - 0.12), -0.35))))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((bot[i], bot[j], top[j], top[i]))
        bm.faces.new((ti[i], ti[j], bi[j], bi[i]))
        bm.faces.new((top[i], top[j], ti[j], ti[i]))
        bm.faces.new((bi[i], bi[j], bot[j], bot[i]))
    b_st.append(S.obj(bm, "zodiac", brass(3)))
    for i in range(12):
        t = 2 * math.pi * (i + 0.5) / 12
        nrm = rot @ Vector((math.cos(t), math.sin(t), 0))
        c = rot @ Vector((math.cos(t) * (rb + 0.02), math.sin(t) * (rb + 0.02), 0))
        b_gl.append(S.glow_obj(crescent_bm(c, 0.26, (i % 6) / 5.0, 0.0, normal=Vector((nrm.x, nrm.y, 0)).normalized() if abs(nrm.z) < 0.99 else "z")))
    # a silver pointer through the band: the moon's own marker, a crescent on a rod
    for st, gl, lst in ((a_st, a_gl, None),):
        pass
    p = rot @ Vector((rb + 0.4, 0, 0))
    b_st.append(S.sweep([rot @ Vector((rb - 0.1, 0, 0)), p], ROD_T, S.flat(SILVER), name="pointer"))
    b_gl.append(S.glow_obj(crescent_bm(p + Vector((0.25, 0, 0)), 0.35, 0.2, 0.0, normal=Vector((1, 0, 0)))))
    return a_st, a_gl, b_st, b_gl


# the moonbeam's own column is drawn by the client (it shimmers); the oculus ring is part of the dome below


# ---------------------------------------------------------------------------------------------------------------
# the walls: eight sides, each its own: S entrance, N exit with the Moon Seal, E and W mirror arcades,
# the diagonals with moon-phase rose windows (NE crescent, NW full, SW gibbous, SE new moon + the secret alcove)

def arch_curve(span, rise, n=18, kind="basket"):
    """(u, z) points of an arch over the opening from -span/2 to span/2 at z=0: a basket (Art Nouveau's flattened
    three-centred arch) or a horseshoe-ish round."""
    out = []
    for i in range(n + 1):
        t = math.pi * i / n
        if kind == "basket":
            u = -math.cos(t) * span / 2
            z = math.sin(t) ** 0.75 * rise
        else:
            u = -math.cos(t) * span / 2
            z = math.sin(t) * rise
        out.append((u, z))
    return out


def wall_side(k, gaps=()):
    """The plain wall of side k with its plinth, wainscot, cornice and collision; `gaps` are (u0, u1, z_top) door
    openings."""
    h = SIDE / 2 + 0.05
    spans = []
    u = -h
    for (g0, g1, gz) in sorted(gaps):
        spans.append((u, g0))
        u = g1
    spans.append((u, h))
    for (u0, u1) in spans:
        if u1 - u0 > 0.05:
            wblock(k, u0, u1, -2.0, 0.0, -0.3, H_WALL, obs(8), "wall", collide=True)
    for (g0, g1, gz) in gaps:
        wblock(k, g0, g1, -2.0, 0.0, gz, H_WALL, obs(8), "lintel", collide=True)
    # plinth (silver lipped), a moulded band at 1.2, the cornice at 14
    for (u0, u1) in spans:
        if u1 - u0 > 0.2:
            wblock(k, u0, u1, 0.0, 0.35, 0.0, 0.9, S.cel(NIGHT, OBS_S, OBS_L, scale=4), "plinth", bev=0.04)
            wblock(k, u0, u1, 0.35, 0.42, 0.75, 0.9, S.flat(SILVER), "plinthlip")
            wblock(k, u0, u1, 0.0, 0.18, 4.6, 4.85, S.flat(SILVER_S), "band")
    wblock(k, -h, h, 0.0, 0.9, H_WALL - 0.8, H_WALL - 0.3, S.cel(NIGHT, OBS_S, OBS_L, scale=4), "cornice", bev=0.05)
    wblock(k, -h, h, 0.0, 1.05, H_WALL - 0.3, H_WALL, S.flat(SILVER), "cornicelip", bev=0.02)
    # dentils of glow under the cornice: a row of tiny violet stars
    n = 22
    for i in range(n):
        uu = -h + SIDE * (i + 0.5) / n
        violet.append(S.glow_obj(star_bm(W(k, uu, 0.02, H_WALL - 1.1), 0.16, 0.05, 4, normal=inward(k))))


def pilaster(k, u, z0=0.0, z1=H_WALL - 0.8, flower=True):
    """A slim obsidian pilaster with a silver whiplash climbing it and a bud lamp (Guimard) at the top."""
    wblock(k, u - 0.45, u + 0.45, 0.0, 0.5, z0, z1, obs(4), "pilaster", bev=0.05)
    e_up = Vector((0, 0, 1))
    inw = inward(k)
    base = W(k, u, 0.55, 0.9)
    pts = []
    for j in range(20):
        t = j / 19
        pts.append(base + along_wall(k) * 0.32 * math.sin(t * math.pi * 3) + e_up * (t * (z1 - 2.0 - 0.9)))
    rod(pts, S.flat(SILVER), ROD_T, "vine", up=inw)
    if flower:
        top = W(k, u, 0.9, z1 - 1.4)
        stone.append(S.lathe([(0.01, -0.5), (0.22, -0.35), (0.3, 0.0), (0.18, 0.3), (0.01, 0.42)], 8, S.flat(SILVER), at=top + Vector((0, 0, -0.45)), name="budcup", closed=False))
        warm.append(S.lathe([(0.01, -0.1), (0.24, 0.05), (0.28, 0.35), (0.12, 0.6), (0.01, 0.68)], 10, S.flat((1, 1, 1)), at=top, name="bud", closed=False))
        lamps.append(top + Vector((0, 0, 0.3)))


def mirror_panel(k, u, w, h, z0=1.0, tone=0):
    """A tall arched mirror in a silver Art Nouveau frame: a pale lavender glass with the hall's stars caught in it."""
    curve = arch_curve(w, w * 0.42, 14, "basket")
    inw = inward(k)
    face = [W(k, u + cu, 0.06, z0 + h + cz) for (cu, cz) in curve]
    bot = [W(k, u + w / 2, 0.06, z0), W(k, u - w / 2, 0.06, z0)]
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in face + bot]
    bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    base_c = N.mix(N.rgb(168, 160, 222), N.rgb(206, 214, 250), 0.3 * tone)

    def mcol(p, n, fi, mi):
        t = max(0.0, min(1.0, (p.z - z0) / (h + w * 0.42)))
        # a mirror at night: darker below, a soft pale sheen across the upper third (a band, not a gradient)
        c = N.mix(N.rgb(54, 52, 104), base_c, 0.35 + 0.55 * t)
        if 0.55 < t < 0.7:
            c = N.mix(c, (1, 1, 1), 0.35)
        return c
    ob = S.obj(bm, "mirror", mcol)
    # make sure it faces into the room
    stone.append(ob)
    # stars caught in the mirror
    for i in range(int(w * h / 3)):
        uu = u + rr.uniform(-w / 2 + 0.3, w / 2 - 0.3)
        zz = z0 + rr.uniform(0.4, h + w * 0.3)
        (pearl if i % 3 else violet).append(S.glow_obj(star_bm(W(k, uu, 0.09, zz), rr.uniform(0.07, 0.17), 0.03, 4, normal=inw)))
    # the frame: a moulded silver band round the arch and down the sides, curls at the springing, a crest at the top
    frame = [W(k, u + w / 2 + 0.12, 0.12, z0 - 0.1)] + [W(k, u + cu * (1 + 0.24 / w), 0.12, z0 + h + cz * (1 + 0.24 / w)) for (cu, cz) in reversed(curve)] + [W(k, u - w / 2 - 0.12, 0.12, z0 - 0.1)]
    rod(frame, silver(2), [(-0.16, -0.1), (0.16, -0.1), (0.16, 0.1), (-0.16, 0.1)], "mframe", up=inw)
    t = along_wall(k)
    for sgn in (-1, 1):
        p0 = W(k, u + sgn * (w / 2 + 0.12), 0.16, z0 + h)
        rod(whip(p0, t * sgn, Vector((0, 0, -1)), 1.6, curl=1.8, n=12, start=0.0), S.flat(SILVER), ROD_T, "mcurl", up=inw)
        rod(whip(p0 + Vector((0, 0, 0.2)), t * sgn, Vector((0, 0, 1)), 1.2, curl=1.5, n=10, start=0.3), S.flat(SILVER), ROD_T, "mcurl", up=inw)
    crest = W(k, u, 0.18, z0 + h + w * 0.42 + 0.25)
    violet.append(S.glow_obj(crescent_bm(crest, 0.45, 0.25, math.pi / 2, normal=inw)))
    rod(whip(crest + Vector((0, 0, -0.05)), t, Vector((0, 0, 1)), 1.4, curl=1.2, n=10), S.flat(SILVER), ROD_T, "crest", up=inw)
    rod(whip(crest + Vector((0, 0, -0.05)), -t, Vector((0, 0, 1)), 1.4, curl=-1.2, n=10), S.flat(SILVER), ROD_T, "crest", up=inw)
    # a sill: a narrow silver shelf with a little moonflower
    wblock(k, u - w / 2 - 0.2, u + w / 2 + 0.2, 0.0, 0.45, z0 - 0.25, z0, silver(2), "sill", bev=0.03)


def rose_window(k, phase, z_mid=9.0, r=3.4):
    """A round moonglass window high on a diagonal wall, its tracery a moon phase in silver over violet glass."""
    inw = inward(k)
    c = W(k, 0, 0.05, z_mid)
    e1 = along_wall(k)
    e2 = Vector((0, 0, 1))
    # the glass: a dark violet disc with the lit part of the moon in pearl
    bm = bmesh.new()
    n = 28
    rim = [bm.verts.new(c + e1 * math.cos(2 * math.pi * i / n) * r + e2 * math.sin(2 * math.pi * i / n) * r) for i in range(n)]
    cen = bm.verts.new(c)
    for i in range(n):
        bm.faces.new((cen, rim[i], rim[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    stone.append(S.obj(bm, "roseglass", S.flat(N.mix(NIGHT, AMETH, 0.35))))
    if phase > 0.02:
        pearl.append(S.glow_obj(crescent_bm(c + inw * 0.04, r * 0.82, phase, 0.0, normal=inw)))
    else:
        violet.append(S.glow_obj(crescent_bm(c + inw * 0.04, r * 0.82, 0.05, 0.0, normal=inw)))
    # tracery: rings and eight spokes, stars between them
    for rad in (r, r * 0.86):
        pts = [c + inw * 0.12 + e1 * math.cos(2 * math.pi * i / 32) * rad + e2 * math.sin(2 * math.pi * i / 32) * rad for i in range(32)]
        stone.append(S.sweep(pts, [(-0.12, -0.08), (0.12, -0.08), (0.12, 0.08), (-0.12, 0.08)], silver(2), name="tracery", closed=True, up=inw))
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        p0 = c + inw * 0.12 + (e1 * math.cos(a) + e2 * math.sin(a)) * r * 0.86
        p1 = c + inw * 0.12 + (e1 * math.cos(a) + e2 * math.sin(a)) * r * 0.25
        rod([p0, p1], S.flat(SILVER), ROD_T, "spoke", up=inw)
        violet.append(S.glow_obj(star_bm(c + inw * 0.1 + (e1 * math.cos(a + math.pi / 8) + e2 * math.sin(a + math.pi / 8)) * r * 0.93, 0.16, 0.05, 4, normal=inw)))
    # whiplash ironwork flowing out of the window's foot to the sides
    for sgn in (-1, 1):
        p0 = c + inw * 0.14 - e2 * r * 0.95 + e1 * sgn * 0.4
        rod(whip(p0, e1 * sgn, -e2, 3.6, curl=2.0, n=16, start=0.2), S.flat(SILVER), ROD_T, "rosewhip", up=inw)
        rod(whip(p0 + e1 * sgn * 0.3, e1 * sgn, e2, 2.6, curl=1.6, n=14, start=-0.6), S.flat(SILVER), ROD_T, "rosewhip", up=inw)


def planter(k, u, d=1.6):
    """A low silver-rimmed obsidian planter with glowing moonflowers (white lilies that open at night)."""
    c = W(k, u, d, 0)
    stone.append(S.lathe([(1.0, 0.0), (1.2, 0.2), (1.25, 0.9), (1.4, 1.05), (1.1, 1.1)], 14, obs(3), at=c, name="planter"))
    stone.append(S.lathe([(1.36, 1.0), (1.45, 1.1), (1.36, 1.15)], 14, S.flat(SILVER), at=c, name="planterlip"))
    stone.append(S.lathe([(0.01, 1.0), (1.15, 1.0)], 14, S.flat(N.rgb(30, 50, 60)), at=c, name="soil", closed=False))
    for i in range(7):
        a = rr.uniform(0, 2 * math.pi)
        rad = rr.uniform(0.0, 0.8)
        h = rr.uniform(1.4, 2.6)
        p0 = c + Vector((math.cos(a) * rad, math.sin(a) * rad, 1.0))
        tip = p0 + Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, h))
        stone.append(S.sweep([p0, p0 + (tip - p0) * 0.5 + Vector((0.1, 0, 0)), tip], ROD_T, S.flat(N.rgb(70, 140, 120)), name="stem"))
        # the bloom: six pale petals round a glowing heart
        bm = bmesh.new()
        for j in range(6):
            b = 2 * math.pi * j / 6
            d1 = Vector((math.cos(b), math.sin(b), 0))
            d2 = Vector((-d1.y, d1.x, 0))
            S.quad(bm, tip, tip + d1 * 0.3 + d2 * 0.12 + Vector((0, 0, 0.12)), tip + d1 * 0.55 + Vector((0, 0, 0.32)), tip + d1 * 0.3 - d2 * 0.12 + Vector((0, 0, 0.12)))
        stone.append(S.obj(bm, "petal", S.flat(N.mix(PEARL, AMETH_L, 0.25 * (i % 2)))))
        pearl.append(S.lathe([(0.01, 0.0), (0.09, 0.05), (0.01, 0.16)], 6, S.flat((1, 1, 1)), at=tip, name="heart", closed=False))
    boxes.extend(S.disk_boxes(c.x, c.y, 1.25, 0.0, 1.1, n=3))  # the rim only: the moonflowers are soft foliage


def bench(k, u, d=1.2):
    """An Art Nouveau bench: an obsidian seat on silver whiplash legs."""
    t = along_wall(k)
    inw = inward(k)
    wblock(k, u - 2.0, u + 2.0, d, d + 1.1, 1.0, 1.25, obs(3), "seat", bev=0.05)
    boxes.append((W(k, u, d + 0.55, 0.62), Vector((4.0, 1.1, 1.25)), math.atan2(t.y, t.x)))
    for sgn in (-1, 1):
        for dd in (d + 0.15, d + 0.95):
            p0 = W(k, u + sgn * 1.7, dd, 1.0)
            pts = [p0 + t * sgn * 0.25 * math.sin(math.pi * j / 8) + Vector((0, 0, -j / 8.0)) for j in range(9)]
            rod(pts, S.flat(SILVER), ROD_T, "benchleg", up=inw)
    # the back: a whiplash rail
    pts = [W(k, u + uu, d + 0.05, 1.3 + 0.9 * math.sin(math.pi * (uu + 2.0) / 4.0) ** 0.6) for uu in [-2.0 + 4.0 * j / 16 for j in range(17)]]
    rod(pts, S.flat(SILVER), ROD, "benchback", up=inw)


def lamp_post(x, a):
    """A Guimard bud lamp: a slender stem that splits into two curling stalks, each hung with a glowing glass bud."""
    base = A(x, a, 0)
    stone.append(S.lathe([(0.5, 0.0), (0.55, 0.15), (0.3, 0.35), (0.22, 0.6)], 10, obs(2), at=base, name="lampbase", closed=False))
    stem = [base + Vector((0.06 * math.sin(j * 0.9), 0, 0.6 + j * 0.36)) for j in range(16)]
    rod(stem, S.flat(SILVER), [(-0.11, -0.11), (0.11, -0.11), (0.11, 0.11), (-0.11, 0.11)], "lampstem")
    top = stem[-1]
    for sgn in (-1, 1):
        yaw = rr.uniform(0, 0.6) + (0 if sgn > 0 else math.pi)
        e1 = Vector((math.cos(yaw), math.sin(yaw), 0))
        pts = whip(top, Vector((0, 0, 1)), e1, 2.4, curl=-0.55, n=12)
        rod(pts, S.flat(SILVER), ROD_T, "stalk")
        tip = pts[-1]
        bud = tip - Vector((0, 0, 0.35))
        stone.append(S.lathe([(0.01, 0.42), (0.16, 0.3), (0.2, 0.1)], 8, S.flat(SILVER), at=bud, name="budcap", closed=False))
        warm.append(S.lathe([(0.2, 0.1), (0.26, -0.15), (0.2, -0.45), (0.01, -0.55)], 10, S.flat((1, 1, 1)), at=bud, name="bud", closed=False))
        lamps.append(bud - Vector((0, 0, 0.2)))
    box(A(x, a, 2.5), (0.34, 0.34, 5.0))


# S (6): the entrance
wall_side(6, gaps=[(-DOOR_W / 2, DOOR_W / 2, DOOR_H)])
# N (2): the exit, the Moon Seal window over it
wall_side(2, gaps=[(-DOOR_W / 2, DOOR_W / 2, DOOR_H)])
for k in (6, 2):
    inw = inward(k)
    curve = arch_curve(DOOR_W, 2.4, 20, "basket")
    ring = [W(k, cu, 0.1, DOOR_H - 2.4 + cz) for (cu, cz) in curve]
    pts = [W(k, -DOOR_W / 2, 0.1, 0.0)] + ring + [W(k, DOOR_W / 2, 0.1, 0.0)]
    rod(pts, silver(2), [(-0.3, -0.18), (0.3, -0.18), (0.3, 0.18), (-0.3, 0.18)], "doorframe", up=inw)
    rod([W(k, -DOOR_W / 2 - 0.5, 0.15, 0.0)] + [W(k, cu * (1 + 1.0 / DOOR_W), 0.15, DOOR_H - 2.4 + cz * 1.12 + 0.35) for (cu, cz) in curve] + [W(k, DOOR_W / 2 + 0.5, 0.15, 0.0)], S.flat(N.mix(SILVER, AMETH, 0.3)), ROD, "doorframe2", up=inw)
    # whiplash tendrils climbing the door's sides
    for sgn in (-1, 1):
        for (z, ln, cu) in ((1.0, 2.6, 1.7), (3.4, 2.2, -1.5), (5.6, 1.9, 1.4)):
            p0 = W(k, sgn * (DOOR_W / 2 + 0.6), 0.2, z)
            rod(whip(p0, along_wall(k) * sgn, Vector((0, 0, 1)), ln, curl=cu, n=12, start=0.4), S.flat(SILVER), ROD_T, "doorwhip", up=inw)
        pilaster(k, sgn * 12.4)
    if k == 6:
        # over the entrance: a row of seven little moon-phase lights in silver rings
        for i in range(7):
            p = W(k, (i - 3) * 1.6, 0.12, DOOR_H + 1.6)
            (pearl if i % 2 else violet).append(S.glow_obj(crescent_bm(p, 0.45, i / 6.0, 0.0, normal=inw)))
            stone.append(S.sweep([p + inw * 0.02 + along_wall(k) * math.cos(2 * math.pi * j / 16) * 0.58 + Vector((0, 0, math.sin(2 * math.pi * j / 16) * 0.58)) for j in range(16)], ROD_T, S.flat(SILVER), name="phasering", closed=True, up=inw))
    else:
        # the Moon Seal: a great round window over the door that fills with light as the beam charges it
        c = W(k, 0, 0.08, DOOR_H + 2.4)
        e1, e2 = along_wall(k), Vector((0, 0, 1))
        for rad, sh in ((2.2, 0.14), (1.7, 0.09)):
            stone.append(S.sweep([c + inw * 0.1 + e1 * math.cos(2 * math.pi * j / 28) * rad + e2 * math.sin(2 * math.pi * j / 28) * rad for j in range(28)], [(-sh, -sh), (sh, -sh), (sh, sh), (-sh, sh)], silver(2), name="sealring", closed=True, up=inw))
        bm = bmesh.new()
        n = 24
        rim = [bm.verts.new(c + e1 * math.cos(2 * math.pi * i / n) * 1.7 + e2 * math.sin(2 * math.pi * i / n) * 1.7) for i in range(n)]
        cen = bm.verts.new(c)
        for i in range(n):
            bm.faces.new((cen, rim[i], rim[(i + 1) % n]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        stone.append(S.obj(bm, "sealglass", S.flat(N.mix(NIGHT, AMETH, 0.25))))
        # the moon in the glass, dim until the seal charges (anchor SealMoon: the client lays its light over it)
        stone.append(S.obj(crescent_bm(c + inw * 0.05, 1.35, 0.98, 0.0, normal=inw), "sealmoon", S.flat(N.mix(AMETH, PEARL, 0.35))))
        for i in range(12):
            a = 2 * math.pi * i / 12
            rod([c + inw * 0.09 + (e1 * math.cos(a) + e2 * math.sin(a)) * 1.38, c + inw * 0.09 + (e1 * math.cos(a) + e2 * math.sin(a)) * 1.68], S.flat(BRASS), ROD_T, "sealray", up=inw)
        for i in range(8):
            a = 2 * math.pi * i / 8
            violet.append(S.glow_obj(star_bm(c + inw * 0.16 + (e1 * math.cos(a) + e2 * math.sin(a)) * 1.95, 0.2, 0.06, 4, normal=inw)))
        anchors["Seal"] = c + inw * 0.2
        for sgn in (-1, 1):
            rod(whip(c + inw * 0.14 + e1 * sgn * 2.3, e1 * sgn, -e2, 3.0, curl=1.8, n=14), S.flat(SILVER), ROD_T, "sealwhip", up=inw)
            rod(whip(c + inw * 0.14 + e1 * sgn * 2.3 + e2 * 0.4, e1 * sgn, e2, 2.4, curl=1.4, n=12), S.flat(SILVER), ROD_T, "sealwhip", up=inw)

# E (0) and W (4): the mirror arcades, three tall mirrors between pilasters; the east's middle mirror is wider
for k in (0, 4):
    wall_side(k)
    for i, (u, w) in enumerate(((-10.2, 5.4), (0.0, 6.6 if k == 0 else 5.4), (10.2, 5.4))):
        mirror_panel(k, u, w, 6.4 if i == 1 else 5.6, z0=1.4, tone=i % 2)
    for u in (-15.3, -5.1, 5.1, 15.3):
        pilaster(k, u, flower=(abs(u) > 10))
    bench(k, -5.1 if k == 0 else 5.1, d=2.6) if False else None
    planter(k, -10.2 if k == 0 else 10.2, d=1.9)
    bench(k, 10.2 if k == 0 else -10.2, d=1.0)

# the diagonals: rose windows, a niche below each with its own centrepiece
for k, phase in ((1, 0.25), (3, 1.0), (5, 0.75), (7, 0.0)):
    wall_side(k)
    rose_window(k, phase)
    for u in (-9.6, 9.6):
        pilaster(k, u)
    if k == 7:
        continue  # the secret alcove, below
    # a niche: a basket-arched recess with a statue lamp (a sleeping moon cat on a cushion) or a moonflower planter
    inw = inward(k)
    curve = arch_curve(4.2, 1.6, 14, "basket")
    rec = [W(k, cu, -0.8, 3.6 + cz) for (cu, cz) in curve]
    bm = bmesh.new()
    vs = [bm.verts.new(p) for p in [W(k, 2.1, -0.8, 0.9)] + rec[::-1] + [W(k, -2.1, -0.8, 0.9)]]
    bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    stone.append(S.obj(bm, "nicheback", S.flat(N.mix(NIGHT, AMETH, 0.18))))
    ring = [W(k, cu, 0.12, 3.6 + cz) for (cu, cz) in curve]
    rod([W(k, -2.1, 0.12, 0.9)] + ring + [W(k, 2.1, 0.12, 0.9)], silver(2), [(-0.16, -0.1), (0.16, -0.1), (0.16, 0.1), (-0.16, 0.1)], "nicheframe", up=inw)
    wblock(k, -2.1, 2.1, -0.8, 0.5, 0.6, 0.9, silver(2), "nichesill", bev=0.03, collide=True)
    if k in (3, 5):
        # the globe and the moon cat stand out of the niche a little: a block round each
        cc = W(k, 0, 0.4, 2.0)
        t_ = along_wall(k)
        box(cc, (2.4, 2.2, 2.2), math.atan2(t_.y, t_.x))
    if k == 1:
        planter(k, 0.0, d=2.4)
    elif k == 3:
        # a celestial globe on a tripod in the niche, with a lamp behind it
        g = W(k, 0, 0.2, 2.2)
        stone.append(S.lathe([(0.01, -0.9), (0.5, -0.78), (0.82, -0.45), (0.9, 0.0), (0.82, 0.45), (0.5, 0.78), (0.01, 0.9)], 14, S.cel(N.mix(OBS, AMETH, 0.4), OBS_S, AMETH_L, scale=1.5), at=g, name="globe", closed=False))
        for i in range(9):
            a = rr.uniform(0, 6.28)
            el = rr.uniform(-0.8, 0.8)
            p = g + Vector((math.cos(a) * math.cos(el) * 0.92, math.sin(a) * math.cos(el) * 0.92, math.sin(el) * 0.92))
            pearl.append(S.glow_obj(star_bm(p, 0.1, 0.03, 4, normal=Vector((math.cos(a), math.sin(a), 0)))))
        stone.append(S.sweep([g + Vector((math.cos(t) * 1.05, 0, math.sin(t) * 1.05)) for t in [2 * math.pi * j / 24 for j in range(24)]], ROD_T, S.flat(SILVER), name="globering", closed=True, up=Vector((0, 1, 0))))
        for i in range(3):
            a = 2 * math.pi * i / 3
            rod([g + Vector((0, 0, -0.9)), W(k, 0, 0.2, 0.9) + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 0))], S.flat(SILVER), ROD_T, "tripod")
        lamps.append(W(k, 0, 0.6, 3.6))
    else:
        # a sleeping moon cat curled on a cushion: pearl stone, a crescent on its brow
        cpos = W(k, 0, 0.3, 0.9)
        stone.append(S.lathe([(0.01, 0.0), (1.1, 0.05), (1.2, 0.22), (1.0, 0.36), (0.01, 0.4)], 12, S.cel(AMETH, N.mix(AMETH, NIGHT, 0.5), AMETH_L, scale=2), at=cpos, name="cushion", closed=False))
        body = cpos + Vector((0, 0, 0.4))
        stone.append(S.lathe([(0.01, 0.0), (0.7, 0.05), (0.8, 0.3), (0.6, 0.55), (0.01, 0.62)], 12, pearl_c(1.5), at=body, name="catbody", closed=False))
        head = body + along_wall(k) * 0.55 + Vector((0, 0, 0.45)) + inw * 0.15
        stone.append(S.lathe([(0.01, -0.3), (0.3, -0.22), (0.36, 0.0), (0.3, 0.2), (0.01, 0.3)], 10, pearl_c(1.2), at=head, name="cathead", closed=False))
        for sgn in (-1, 1):
            e = head + along_wall(k) * sgn * 0.18 + Vector((0, 0, 0.22))
            bm = bmesh.new()
            S.quad(bm, e - along_wall(k) * 0.1, e + Vector((0, 0, 0.28)), e + along_wall(k) * 0.1, e + Vector((0, 0, 0.02)))
            stone.append(S.obj(bm, "catear", S.flat(PEARL)))
        violet.append(S.glow_obj(crescent_bm(head + inw * 0.36 + Vector((0, 0, 0.08)), 0.1, 0.2, 0.0, normal=inw)))
        tail = [body + (-along_wall(k) * 0.7 * math.cos(t) + inw * 0.55 * math.sin(t)) + Vector((0, 0, 0.08)) for t in [j * 0.25 for j in range(12)]]
        rod(tail, pearl_c(1), [(-0.1, -0.1), (0.1, -0.1), (0.1, 0.1), (-0.1, 0.1)], "cattail")
        lamps.append(W(k, 0, 0.6, 3.4))

# the secret alcove (SE, side 7): a mirror door between the pilasters, a dim star at beam height beside it; light the
# star and the mirror slides aside onto a little shrine with a chest
k = 7
inw = inward(k)
star_u = 0.0
# the alcove behind the wall: a small room 4 wide, 3 deep (its back pushed out through the wall)
for (u0, u1, d0, d1, z0, z1, nm) in ((-2.6, 2.6, -3.6, -3.2, 0.0, 4.2, "alcback"), (-2.6, -2.2, -3.6, 0.0, 0.0, 4.2, "alcside"), (2.2, 2.6, -3.6, 0.0, 0.0, 4.2, "alcside"), (-2.6, 2.6, -3.6, 0.0, 4.2, 4.6, "alctop")):
    wblock(k, u0, u1, d0, d1, z0, z1, obs(3), nm, collide=True)
wblock(k, -2.2, 2.2, -3.2, 0.0, -0.3, 0.02, pearl_c(2), "alcfloor")
violet.append(S.glow_obj(star_bm(W(k, 0, -1.6, 0.04), 1.1, 0.3, 4)))
lamps.append(W(k, 0, -1.6, 3.4))
anchors["SecretChest"] = W(k, 0, -1.8, 0.05)
anchors["SecretDoor"] = W(k, 0, 0.0, 2.1)
# the wall over the alcove's opening (the opening itself is the server's sliding mirror door)
wblock(k, -2.2, 2.2, -2.0, 0.0, 4.2, H_WALL, obs(8), "alclintel", collide=True)
# the opening's silver frame
curve = arch_curve(4.4, 0.9, 10, "basket")
rod([W(k, -2.2, 0.12, 0.0)] + [W(k, cu, 0.12, 3.3 + cz) for (cu, cz) in curve] + [W(k, 2.2, 0.12, 0.0)], silver(2), [(-0.16, -0.1), (0.16, -0.1), (0.16, 0.1), (-0.16, 0.1)], "alcframe", up=inw)
# the star target: where the beam from the south compass star meets this wall (SECRET), a dim engraved star
sx, sa = SECRET
# its u on side 7
th = theta(7)
tvec = (-math.sin(th), math.cos(th))
su = (sx - CX) * tvec[0] + (sa - CA) * tvec[1]
anchors["Secret"] = W(7, su, 0.15, BEAM_Z)
stone.append(S.lathe([(0.6, 0.0), (0.7, 0.08), (0.6, 0.16)], 14, S.flat(SILVER), at=Vector((0, 0, 0)), name="tmp", closed=True))
stone.pop()
bm = star_bm(W(7, su, 0.1, BEAM_Z), 0.7, 0.2, 4, normal=inw)
stone.append(S.obj(bm, "secretstar", S.flat(N.mix(SILVER_S, NIGHT, 0.4))))
violet.append(S.glow_obj(star_bm(W(7, su, 0.13, BEAM_Z), 0.12, 0.04, 4, normal=inw)))
star_ring = [W(7, su + 0.9 * math.cos(2 * math.pi * j / 16), 0.12, BEAM_Z + 0.9 * math.sin(2 * math.pi * j / 16)) for j in range(16)]
stone.append(S.sweep(star_ring, ROD_T, S.flat(SILVER_S), name="secretring", closed=True, up=inw))

# Guimard lamps on the floor: off the beam's lanes and the compass stars
for (x, a) in ((-13.5, 7.5), (13.5, 7.5), (-33.0, 52.0), (33.0, 28.0), (-12.0, 73.5), (12.0, 73.5)):
    lamp_post(x, a)

# lanterns of the run (lit with the Moonlantern): four on silver tripods round the rim
for i, (x, a) in enumerate(((-20.0, 22.0), (20.0, 58.0), (-30.0, 68.0), (30.0, 12.0))):
    anchors["Sconce%d" % (i + 1)] = A(x, a, 3.4)
    base = A(x, a, 0)
    for j in range(3):
        b = 2 * math.pi * j / 3
        rod([base + Vector((math.cos(b) * 0.7, math.sin(b) * 0.7, 0)), base + Vector((math.cos(b) * 0.15, math.sin(b) * 0.15, 2.9))], S.flat(SILVER), ROD_T, "tripod")
    stone.append(S.lathe([(0.2, 2.8), (0.5, 2.95), (0.55, 3.1), (0.42, 3.15)], 10, obs(2), at=base, name="bowl"))
    box(A(x, a, 1.6), (0.9, 0.9, 3.2))

# the receiver: the Moon Seal's crystal lotus before the north door. A round obsidian foot, a slender brass stem with
# three whiplash brackets curling out and up, a cup of silver petals, and the crystal held above them
rx, ra = RECEIVER
rc = A(rx, ra, 0)
stone.append(S.lathe([(1.15, 0.0), (1.2, 0.18), (0.95, 0.32), (0.7, 0.42), (0.5, 0.5)], 20, obs(3), at=rc, name="rfoot", closed=False))
stone.append(S.lathe([(1.24, 0.12), (1.3, 0.2), (1.24, 0.27)], 20, S.flat(BRASS), at=rc, name="rfootrim"))
stone.append(S.lathe([(0.22, 0.5), (0.16, 1.2), (0.14, 2.0), (0.2, 2.3), (0.36, 2.45)], 12, brass(2), at=rc, name="rstem", closed=False))
for i in range(3):
    b = 2 * math.pi * i / 3 + 0.3
    out = Vector((math.cos(b), math.sin(b), 0))
    rod(whip(rc + Vector((0, 0, 0.55)) + out * 0.2, out, Vector((0, 0, 1)), 2.2, curl=-1.25, n=14, start=0.9), S.flat(BRASS), ROD, "rbracket")
    rod(whip(rc + Vector((0, 0, 1.6)) + out * 0.15, out, Vector((0, 0, 1)), 1.4, curl=1.4, n=10, start=-0.2), S.flat(BRASS_L), ROD_T, "rbracket")
for ring_i, (n_p, r0, r1, h, tone) in enumerate(((8, 0.2, 1.05, 0.7, SILVER), (8, 0.15, 0.75, 0.95, AMETH_L))):
    for i in range(n_p):
        b = 2 * math.pi * (i + 0.5 * ring_i) / n_p
        d1 = Vector((math.cos(b), math.sin(b), 0))
        d2 = Vector((-d1.y, d1.x, 0))
        base = rc + Vector((0, 0, 2.45 + 0.05 * ring_i))
        bm = bmesh.new()
        S.quad(bm, base + d1 * r0, base + d1 * (r1 * 0.6) + d2 * 0.26 + Vector((0, 0, h * 0.3)), base + d1 * r1 + Vector((0, 0, h)), base + d1 * (r1 * 0.6) - d2 * 0.26 + Vector((0, 0, h * 0.3)))
        stone.append(S.obj(bm, "sealpetal", S.flat(N.mix(tone, (1, 1, 1), 0.15 * (i % 2)))))
        if ring_i == 0:
            violet.append(S.glow_obj(star_bm(base + d1 * r1 + Vector((0, 0, h + 0.05)), 0.09, 0.03, 4)))
# the crystal: a tall faceted moonstone (the client brightens it as the seal charges)
violet.append(S.lathe([(0.01, 2.7), (0.32, 2.95), (0.4, 3.35), (0.3, 3.8), (0.01, 4.15)], 6, S.flat((1, 1, 1)), at=rc, name="sealcrystal", closed=False))
boxes.extend(S.disk_boxes(rc.x, rc.y, 1.0, 0.0, 3.2, n=3))

# ---------------------------------------------------------------------------------------------------------------
# the dome: eight ribbed starglass segments from the cornice to the oculus, silver ribs with whiplash springers
DZ0 = H_WALL


def dome_pt(k_angle, t):
    """t 0 at the cornice (on the octagon), 1 at the oculus; k_angle is the angle round the middle (Blender XY)."""
    rad0 = oct_hit(k_angle) - 0.6
    r = rad0 + (OCULUS - rad0) * (1 - math.cos(t * math.pi / 2))
    z = DZ0 + (TOP - DZ0) * math.sin(t * math.pi / 2)
    return Vector((CX + math.cos(k_angle) * r, -CA + math.sin(k_angle) * r, z))


NSEG = 16  # across each face
NT = 9  # rings up
for k in range(8):
    ac = -theta(k)
    a0, a1 = ac - math.pi / 8, ac + math.pi / 8
    for j in range(NT):
        t0, t1 = j / NT, (j + 1) / NT
        for i in range(4):
            b0 = a0 + (a1 - a0) * i / 4
            b1 = a0 + (a1 - a0) * (i + 1) / 4
            q = [dome_pt(b0, t0), dome_pt(b1, t0), dome_pt(b1, t1), dome_pt(b0, t1)]
            bm = bmesh.new()
            S.quad(bm, *reversed(q))
            # starglass: deep violet panes, a touch lighter near the cornice (the glow of the hall below), the
            # lowest ring obsidian; the stars are drawn over them below
            tone = N.mix(N.mix(NIGHT, AMETH, 0.32 - 0.22 * (j / NT)), OBS, 0.1 * (i % 2)) if j > 0 else OBS
            stone.append(S.obj(bm, "pane", S.flat(tone)))
    # leading between panes: thin silver rings and the curved verticals
    for j in range(1, NT):
        t = j / NT
        pts = [dome_pt(a0 + (a1 - a0) * i / 8, t) + Vector((0, 0, -0.02)) for i in range(9)]
        rod(pts, S.flat(SILVER_S), ROD_T, "leading", up=Vector((0, 0, 1)))
    for i in range(1, 4):
        b = a0 + (a1 - a0) * i / 4
        pts = [dome_pt(b, j / 12) for j in range(13)]
        rod(pts, S.flat(SILVER_S), ROD_T, "leading")
# constellations on the dome: little glowing stars joined by fine glow threads, eight figures, one a face; and a
# scatter of single stars
DOME_IN = 0.12


def dome_star(b, t, size, col):
    p = dome_pt(b, t)
    n = (Vector((CX, -CA, DZ0 - 6)) - p).normalized()  # roughly toward the hall below
    (pearl if col else violet).append(S.glow_obj(star_bm(p + n * DOME_IN, size, size * 0.3, 4, rot=rr.uniform(0, 1), normal=Vector((n.x, n.y, 0)).normalized() if abs(n.z) < 0.97 else "z")))
    return p + n * DOME_IN


CONST = [
    [(0.1, 0.25), (0.3, 0.35), (0.5, 0.3), (0.62, 0.5), (0.45, 0.62)],
    [(0.2, 0.2), (0.25, 0.45), (0.5, 0.55), (0.75, 0.45), (0.8, 0.2)],
    [(0.15, 0.6), (0.35, 0.5), (0.55, 0.62), (0.72, 0.4), (0.9, 0.48), (0.7, 0.7)],
    [(0.3, 0.2), (0.4, 0.4), (0.3, 0.6), (0.55, 0.7), (0.7, 0.55)],
]
for k in range(8):
    ac = -theta(k)
    a0, a1 = ac - math.pi / 8, ac + math.pi / 8
    fig = CONST[k % 4]
    flip = 1 if k % 2 else -1
    pts = []
    for (fu, ft) in fig:
        fu2 = fu if flip > 0 else 1 - fu
        pts.append(dome_star(a0 + (a1 - a0) * fu2, 0.15 + 0.6 * ft, 0.32 if len(pts) % 2 == 0 else 0.22, len(pts) % 3 != 1))
    for p, q in zip(pts, pts[1:]):
        seg = [p.lerp(q, j / 6) for j in range(7)]
        violet.append(S.sweep(seg, [(-0.035, -0.035), (0.035, -0.035), (0.035, 0.035), (-0.035, 0.035)], S.flat((1, 1, 1)), name="cline"))
    for i in range(14):
        dome_star(rr.uniform(a0 + 0.04, a1 - 0.04), rr.uniform(0.08, 0.95), rr.uniform(0.09, 0.17), rr.random() < 0.7)

# the eight great ribs on the corners, each springing from a whiplash bracket on the cornice
for k in range(8):
    ak = -theta(k) - math.pi / 8
    pts = [dome_pt(ak, j / 16) + Vector((0, 0, -0.15)) for j in range(17)]
    rod(pts, silver(2), [(-0.28, -0.2), (0.28, -0.2), (0.28, 0.2), (-0.28, 0.2)], "rib")
    foot = dome_pt(ak, 0.0) + Vector((0, 0, -0.4))
    inn = Vector((-math.cos(ak), -math.sin(ak), 0))
    rod(whip(foot, Vector((0, 0, -1)), inn, 3.2, curl=-1.6, n=14), S.flat(SILVER), ROD, "springer")
    rod(whip(foot, inn, Vector((0, 0, 1)), 2.2, curl=1.3, n=12, start=-0.2), S.flat(SILVER), ROD_T, "springer")
# the oculus: a silver ring with petals of glow and a crescent crown
stone.append(S.lathe([(OCULUS + 0.9, TOP - 0.2), (OCULUS + 0.9, TOP + 0.4), (OCULUS, TOP + 0.4), (OCULUS, TOP - 0.2)], 32, silver(2), at=A(CX, CA, 0), name="oculus", closed=True))
for i in range(16):
    a = 2 * math.pi * i / 16
    p = Vector((CX + math.cos(a) * (OCULUS + 1.4), -CA + math.sin(a) * (OCULUS + 1.4), TOP - 0.3))
    (pearl if i % 2 else violet).append(S.glow_obj(star_bm(p, 0.4, 0.12, 4, rot=a)))
box(A(CX, CA, TOP + 1.5), (2 * R, 2 * R, 1.0))
anchors["Spawn"] = A(0, 6, 0.5)
anchors["Hint"] = A(0, 10, 3)
anchors["Lantern"] = A(0, 40, 12.6)  # the moonbeam from the oculus ends on the core (SanctumArt draws it to Lantern - 4)
for i, (sx, sa) in enumerate(STATUES):
    anchors["Statue%d" % (i + 1)] = A(sx, sa, 0)
for i, p in enumerate(lamps):
    anchors["Lamp%d" % (i + 1)] = p


# ---------------------------------------------------------------------------------------------------------------
# the five moon attendants, each built round its own origin facing +along (the mirror's face toward the beam's way
# out). The mirror's middle is at (0, 0.75, BEAM_Z) for every one.

def mirror_disc(st, gl, c, fwd, r=0.85, rim_c=SILVER):
    """The round mirror itself: a silver rim, a pearl glass face (glow) toward fwd, an engraved back."""
    e1 = Vector((-fwd.y, fwd.x, 0)).normalized()
    e2 = Vector((0, 0, 1))
    n = 20
    ring = [c + e1 * math.cos(2 * math.pi * i / n) * r + e2 * math.sin(2 * math.pi * i / n) * r for i in range(n)]
    st.append(S.sweep(ring, [(-0.11, -0.09), (0.11, -0.09), (0.11, 0.09), (-0.11, 0.09)], S.flat(rim_c), name="mrim", closed=True, up=fwd))
    bm = bmesh.new()
    rim = [bm.verts.new(c + fwd * 0.03 + e1 * math.cos(2 * math.pi * i / n) * (r - 0.06) + e2 * math.sin(2 * math.pi * i / n) * (r - 0.06)) for i in range(n)]
    cen = bm.verts.new(c + fwd * 0.03)
    for i in range(n):
        bm.faces.new((cen, rim[(i + 1) % n], rim[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

    def glass(p, nn, fi, mi):
        # a polished mirror read in anime bands: dark below, a pale sheen band across, lavender above
        h = (p.z - (c.z - r)) / (2 * r)
        if 0.5 < h < 0.66:
            return N.mix(PEARL, (1, 1, 1), 0.5)
        return N.mix(N.rgb(70, 66, 130), N.rgb(190, 184, 236), h)
    st.append(S.obj(bm, "mglass", glass))
    # the glint: a small crescent of light on the glass (the client brightens the whole face when the beam strikes)
    gl.append(S.glow_obj(crescent_bm(c + fwd * 0.05 + e1 * (-r * 0.35) + e2 * (r * 0.3), r * 0.22, 0.2, 0.6, normal=fwd)))
    bm = bmesh.new()
    rim = [bm.verts.new(c - fwd * 0.05 + e1 * math.cos(2 * math.pi * i / n) * (r - 0.04) + e2 * math.sin(2 * math.pi * i / n) * (r - 0.04)) for i in range(n)]
    cen = bm.verts.new(c - fwd * 0.12)
    for i in range(n):
        bm.faces.new((cen, rim[i], rim[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    st.append(S.obj(bm, "mback", S.cel(N.mix(OBS, AMETH, 0.3), OBS_S, AMETH_L, scale=1)))
    # rays round the rim, a sun-and-moon crest on top
    for i in range(12):
        a = 2 * math.pi * i / 12
        p0 = c + (e1 * math.cos(a) + e2 * math.sin(a)) * (r + 0.08)
        p1 = c + (e1 * math.cos(a) + e2 * math.sin(a)) * (r + (0.3 if i % 2 else 0.18))
        st.append(S.sweep([p0, p1], ROD_T, S.flat(rim_c), name="mray", up=fwd))
    gl.append(S.glow_obj(crescent_bm(c + e2 * (r + 0.45) + fwd * 0.02, 0.2, 0.25, math.pi / 2, normal=fwd)))


def pedestal(st, gl, style):
    """A round turning pedestal, r 1.3: a silver ring with a violet glow track (it turns as one with the statue)."""
    O = Vector((0, 0, 0))
    if style == 0:
        st.append(S.lathe([(1.3, 0.0), (1.3, 0.3), (1.15, 0.38), (1.1, 0.55), (0.9, 0.62)], 20, obs(2), at=O, name="ped"))
    else:
        st.append(S.lathe([(1.3, 0.0), (1.25, 0.2), (1.32, 0.3), (1.0, 0.45), (0.95, 0.7), (0.8, 0.75)], 20, S.cel(N.mix(OBS, AMETH, 0.25), OBS_S, AMETH_L, scale=2), at=O, name="ped"))
    st.append(S.lathe([(1.33, 0.26), (1.4, 0.32), (1.33, 0.38)], 20, S.flat(SILVER), at=O, name="pedrim"))
    gl.append(S.glow_obj(S.strip_arc(0, 0, 1.18, 0.06, 0, 2 * math.pi, 0.39 if style == 0 else 0.46, steps=24)))
    # the front marker: a silver arrow on the pedestal's rim (which way the mirror sends light)
    bm = bmesh.new()
    zt = 0.4 if style == 0 else 0.47
    S.quad(bm, Vector((-0.22, -0.95, zt)), Vector((0.22, -0.95, zt)), Vector((0.08, -1.3, zt)), Vector((-0.08, -1.3, zt)))
    gl.append(S.glow_obj(bm))


def statue(idx):
    st, gl = [], []
    fwd = Vector((0, -1, 0))  # +along in Blender
    side = Vector((1, 0, 0))
    up = Vector((0, 0, 1))
    mc = Vector((0, -0.75, BEAM_Z))
    if idx in (1, 3):
        # a veiled moon maiden: a long robe flaring at the hem, a hagoromo ribbon in a loop over her shoulders,
        # holding the mirror before her in both hands
        robe = pearl_c(1.5) if idx == 1 else S.cel(N.mix(OBS, SILVER_S, 0.5), OBS_S, SILVER, scale=1.5)
        sash = ROSE_G if idx == 1 else JADE
        pedestal(st, gl, 0 if idx == 1 else 1)
        z0 = 0.62 if idx == 1 else 0.75
        st.append(S.lathe([(0.95, z0), (1.0, z0 + 0.15), (0.72, z0 + 0.9), (0.5, z0 + 1.9), (0.42, z0 + 2.4), (0.5, z0 + 2.75), (0.36, z0 + 3.05), (0.16, z0 + 3.2)], 20, robe, at=Vector((0, 0.12, 0)), name="robe", closed=False))
        # the sash at the waist and its trailing ends
        st.append(S.lathe([(0.47, z0 + 2.0), (0.5, z0 + 2.12), (0.47, z0 + 2.24)], 14, S.flat(sash), at=Vector((0, 0.12, 0)), name="sash"))
        for sgn in (-1, 1):
            pts = [Vector((sgn * 0.3, 0.25, z0 + 2.05)) + Vector((sgn * 0.08 * j, 0.06 * j, -0.32 * j + 0.05 * math.sin(j))) for j in range(7)]
            st.append(S.sweep(pts, [(-0.12, -0.02), (0.12, -0.02), (0.12, 0.02), (-0.12, 0.02)], S.flat(sash), name="sashend", up=fwd))
        # head, hair bun and veil
        hc = Vector((0, 0.1, z0 + 3.55))
        hair_c = N.rgb(60, 56, 110) if idx == 1 else N.rgb(220, 226, 246)
        st.append(S.lathe([(0.01, -0.36), (0.25, -0.3), (0.33, -0.05), (0.3, 0.2), (0.16, 0.36), (0.01, 0.4)], 18, S.cel(PEARL, N.mix(PEARL, AMETH, 0.3), (1, 1, 1), scale=1), at=hc, name="head", closed=False))
        hair_c = N.rgb(60, 56, 110) if idx == 1 else N.rgb(220, 226, 246)
        st.append(S.lathe([(0.01, 0.0), (0.2, 0.05), (0.24, 0.2), (0.15, 0.35), (0.01, 0.38)], 10, S.flat(hair_c), at=hc + Vector((0, 0.2, 0.22)), name="bun", closed=False))
        bmv = bmesh.new()
        rows = []
        for j in range(9):
            t = j / 8
            wdt = 0.36 + 0.32 * t
            ctr = hc + Vector((0, 0.16 + 0.34 * t, 0.38 - 1.9 * t))
            rows.append([bmv.verts.new(ctr + Vector((math.sin(a) * wdt, math.cos(a) * 0.18 * (1 - 0.4 * t) - 0.05, 0))) for a in [-1.6 + 3.2 * i / 6 for i in range(7)]])
        for j in range(8):
            for i in range(6):
                bmv.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
        st.append(S.obj(bmv, "veil", S.flat(N.mix(PEARL, AMETH_L, 0.4))))
        # a crescent tiara (glow)
        gl.append(S.glow_obj(crescent_bm(hc + Vector((0, -0.3, 0.3)), 0.14, 0.2, math.pi / 2, normal=fwd)))
        # arms reaching forward to the mirror, the hagoromo ribbon arcing over the shoulders and down behind
        for sgn in (-1, 1):
            # the arm inside a wide sleeve that hangs in a long bell below the forearm (anime hanfu sleeves)
            sh = Vector((sgn * 0.44, 0.1, z0 + 2.95))
            el = Vector((sgn * 0.62, -0.12, z0 + 2.35))
            wr = Vector((sgn * 0.72, -0.62, BEAM_Z - 0.05))
            st.append(S.sweep([sh, el, wr], [(-0.13, -0.13), (0.13, -0.13), (0.13, 0.13), (-0.13, 0.13)], robe, name="arm", up=up))
            bms = bmesh.new()
            ring_prev = None
            for j in range(7):
                t = j / 6
                c = el.lerp(wr, t)
                w = 0.2 + 0.18 * t
                drop = 0.25 + 1.1 * t ** 1.4  # the sleeve's hem hangs lower toward the wrist
                ring_now = [bms.verts.new(c + Vector((math.cos(a) * w, 0, 0)) + Vector((0, 0, -drop * max(0.0, -math.sin(a)) + 0.12 * math.sin(a)))) for a in [2 * math.pi * i / 8 for i in range(8)]]
                if ring_prev:
                    for i in range(8):
                        bms.faces.new((ring_prev[i], ring_prev[(i + 1) % 8], ring_now[(i + 1) % 8], ring_now[i]))
                ring_prev = ring_now
            st.append(S.obj(bms, "sleeve", robe))
            # a sash-coloured trim band at the sleeve's mouth
            st.append(S.sweep([wr + Vector((math.cos(a) * 0.38, 0, -1.35 * max(0.0, -math.sin(a)) + 0.12 * math.sin(a))) for a in [2 * math.pi * i / 12 for i in range(12)]], [(-0.05, -0.03), (0.05, -0.03), (0.05, 0.03), (-0.05, 0.03)], S.flat(sash), name="cuff", closed=True, up=Vector((0, 1, 0))))
        # long hair: a smooth sheet from the crown down the back to the waist, with a moon hairpin
        bmh = bmesh.new()
        rows = []
        for j in range(10):
            t = j / 9
            wdt = 0.3 + 0.12 * math.sin(t * math.pi)
            ctr = hc + Vector((0, 0.3 + 0.1 * math.sin(t * 2.4), 0.2 - 2.1 * t))
            rows.append([bmh.verts.new(ctr + Vector((math.sin(a) * wdt, math.cos(a) * 0.12, 0))) for a in [-1.5 + 3.0 * i / 5 for i in range(6)]])
        for j in range(9):
            for i in range(5):
                bmh.faces.new((rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]))
        st.append(S.obj(bmh, "hair", S.flat(hair_c)))
        st.append(S.sweep([hc + Vector((-0.3, 0.32, 0.32)), hc + Vector((0.32, 0.38, 0.4))], ROD_T, S.flat(BRASS), name="hairpin"))
        gl.append(S.glow_obj(crescent_bm(hc + Vector((0.36, 0.4, 0.42)), 0.11, 0.25, 0.4, normal=Vector((0, 1, 0)))))
        # the hagoromo: a light ribbon in a shallow arch behind the shoulders, its ends falling in S-curves to
        # the hem on either side (the celestial maiden's robe of feathers)
        rib = []
        for j in range(31):
            t = j / 30
            u = -1 + 2 * t  # -1 .. 1 across
            if abs(u) < 0.62:
                x = u * 0.95
                z = z0 + 3.05 + 0.32 * math.cos(u / 0.62 * math.pi / 2)
                y = 0.42
            else:
                f = (abs(u) - 0.62) / 0.38  # 0 at the shoulder .. 1 at the hem
                x = math.copysign(0.59 + 0.36 + 0.28 * math.sin(f * math.pi * 1.5), u)
                z = z0 + 3.05 - 2.6 * f
                y = 0.42 + 0.25 * math.sin(f * math.pi)
            rib.append(Vector((x, y, z)))
        st.append(S.sweep(rib, [(-0.13, -0.015), (0.13, -0.015), (0.13, 0.015), (-0.13, 0.015)], S.flat(N.mix(sash, (1, 1, 1), 0.35)), name="hagoromo", up=fwd))
        mirror_disc(st, gl, mc, fwd)
    elif idx in (2, 4):
        # a moon rabbit sitting on a lotus, holding the mirror up on a little stand: long ears, a round tail
        pedestal(st, gl, 1)
        z0 = 0.75
        for i in range(10):
            b = 2 * math.pi * i / 10
            d1 = Vector((math.cos(b), math.sin(b), 0))
            d2 = Vector((-d1.y, d1.x, 0))
            base = Vector((0, 0.2, z0))
            bm = bmesh.new()
            S.quad(bm, base + d1 * 0.2, base + d1 * 0.7 + d2 * 0.3 + Vector((0, 0, 0.15)), base + d1 * 1.08 + Vector((0, 0, 0.45)), base + d1 * 0.7 - d2 * 0.3 + Vector((0, 0, 0.15)))
            st.append(S.obj(bm, "lotus", S.flat(N.mix(N.rgb(236, 190, 222), (1, 1, 1), 0.3 * (i % 2)) if idx == 2 else N.mix(AMETH_L, PEARL, 0.4 * (i % 2)))))
        fur = pearl_c(1.2) if idx == 2 else S.cel(N.rgb(200, 206, 236), SILVER_S, (1, 1, 1), scale=1.2)
        bc = Vector((0, 0.35, z0 + 0.95))
        st.append(S.lathe([(0.01, -0.75), (0.32, -0.72), (0.55, -0.62), (0.68, -0.42), (0.72, -0.2), (0.7, 0.02), (0.62, 0.25), (0.45, 0.5), (0.24, 0.64), (0.01, 0.7)], 22, fur, at=bc, name="rbody", closed=False))
        hc = bc + Vector((0, -0.15, 1.05))
        st.append(S.lathe([(0.01, -0.42), (0.2, -0.4), (0.34, -0.32), (0.42, -0.16), (0.44, 0.02), (0.4, 0.2), (0.3, 0.33), (0.16, 0.4), (0.01, 0.42)], 20, fur, at=hc, name="rhead", closed=False))
        # ears, one of them folded over (the cute one)
        for sgn in (-1, 1):
            base = hc + Vector((sgn * 0.16, 0.08, 0.3))
            if (sgn < 0) == (idx == 2):
                tip = base + Vector((sgn * 0.2, 0.15, 1.15))
                mid = base + Vector((sgn * 0.08, 0.05, 0.6))
            else:
                mid = base + Vector((sgn * 0.12, 0.02, 0.55))
                tip = mid + Vector((sgn * 0.45, 0.3, -0.15))
            st.append(S.sweep([base, mid, tip], [(-0.13, -0.05), (0.13, -0.05), (0.13, 0.05), (-0.13, 0.05)], fur, name="ear", up=fwd))
            st.append(S.sweep([base + Vector((0, -0.04, 0.05)), mid + Vector((0, -0.05, 0)), tip + Vector((0, -0.05, 0))], [(-0.07, -0.01), (0.07, -0.01), (0.07, 0.01), (-0.07, 0.01)], S.flat(N.rgb(240, 176, 204)), name="earin", up=fwd))
        # eyes (dark violet with a glint), a pink nose, the moon mark on the brow
        for sgn in (-1, 1):
            e = hc + Vector((sgn * 0.17, -0.4, 0.05))
            st.append(S.lathe([(0.01, -0.07), (0.075, -0.04), (0.08, 0.0), (0.075, 0.04), (0.01, 0.07)], 8, S.flat(N.rgb(50, 36, 90)), at=e, name="eye", closed=False))
            gl.append(S.glow_obj(disk(e + Vector((sgn * 0.02, -0.06, 0.025)), 0.025, 6)))
        st.append(S.lathe([(0.01, -0.03), (0.05, 0.0), (0.01, 0.03)], 6, S.flat(N.rgb(238, 150, 182)), at=hc + Vector((0, -0.43, -0.08)), name="nose", closed=False))
        gl.append(S.glow_obj(crescent_bm(hc + Vector((0, -0.42, 0.22)), 0.09, 0.2, math.pi / 2, normal=fwd)))
        st.append(S.lathe([(0.01, -0.22), (0.2, -0.12), (0.22, 0.05), (0.01, 0.2)], 8, S.flat((1, 1, 1)), at=bc + Vector((0, 0.68, -0.45)), name="tail", closed=False))
        bow_c = N.rgb(236, 120, 150) if idx == 2 else N.rgb(120, 110, 220)
        st.append(S.lathe([(0.46, 0.44), (0.5, 0.5), (0.44, 0.58)], 16, S.flat(bow_c), at=bc, name="collar"))
        bc2 = bc + Vector((0.0, -0.46, 0.52))
        for sgn in (-1, 1):
            bmb = bmesh.new()
            S.quad(bmb, bc2, bc2 + Vector((sgn * 0.3, -0.04, 0.16)), bc2 + Vector((sgn * 0.34, -0.04, -0.12)), bc2 + Vector((0, -0.02, -0.02)))
            st.append(S.obj(bmb, "bow", S.flat(bow_c)))
            st.append(S.sweep([bc2, bc2 + Vector((sgn * 0.12, -0.05, -0.28)), bc2 + Vector((sgn * 0.2, -0.04, -0.46))], [(-0.05, -0.01), (0.05, -0.01), (0.05, 0.01), (-0.05, 0.01)], S.flat(bow_c), name="bowtail", up=fwd))
        gl.append(S.glow_obj(disk(bc2 + Vector((0, -0.05, 0)), 0.05, 6)))
        # rosy cheeks (soft pink patches)
        for sgn in (-1, 1):
            st.append(S.obj(disk(hc + Vector((sgn * 0.3, -0.34, -0.08)), 0.07, 8), "cheek", S.flat(N.rgb(246, 170, 196))))
        # the mirror on a slender stand, the paws on its stem
        st.append(S.lathe([(0.3, 0.0), (0.12, 0.1), (0.07, 0.3), (0.07, BEAM_Z - z0 - 1.0), (0.12, BEAM_Z - z0 - 0.9)], 8, S.flat(SILVER), at=Vector((0, -0.75, z0)), name="mstand", closed=False))
        for sgn in (-1, 1):
            st.append(S.sweep([bc + Vector((sgn * 0.4, -0.25, 0.35)), Vector((sgn * 0.12, -0.7, BEAM_Z - 1.2))], [(-0.1, -0.1), (0.1, -0.1), (0.1, 0.1), (-0.1, 0.1)], fur, name="paw", up=up))
        mirror_disc(st, gl, mc, fwd, rim_c=SILVER if idx == 2 else N.mix(SILVER, AMETH_L, 0.4))
    else:
        # an owl on a crescent stand: the mirror cradled in the crescent's horns, the owl perched on the top horn
        pedestal(st, gl, 0)
        z0 = 0.62
        # the stem: a whiplash stalk rising from the pedestal
        stem = [Vector((0.12 * math.sin(j * 0.6), 0.0, z0 + j * 0.16)) for j in range(13)]
        st.append(S.sweep(stem, [(-0.13, -0.13), (0.13, -0.13), (0.13, 0.13), (-0.13, 0.13)], S.flat(SILVER), name="cstem"))
        for sgn in (-1, 1):
            st.append(S.sweep(whip(Vector((0, 0, z0 + 0.3)), Vector((sgn, 0, 0)), Vector((0, 0, 1)), 1.1, curl=1.4, n=10), ROD_T, S.flat(SILVER), name="ccurl", up=fwd))
        # the crescent: a thick silver arc round the mirror's back and left
        arc = []
        for j in range(19):
            a = math.pi * (0.25 + 1.5 * j / 18)
            arc.append(mc + Vector((0, 0.12, 0)) + Vector((math.cos(a), 0, math.sin(a))) * (1.18 - 0.18 * abs(math.sin(math.pi * j / 18 - math.pi / 2))))
        st.append(S.sweep(arc, [(-0.12, -0.08), (0.12, -0.08), (0.12, 0.08), (-0.12, 0.08)], brass(1), name="crescent", up=fwd))
        mirror_disc(st, gl, mc, fwd, r=0.8)
        # the owl, perched on the upper horn: round body, ear tufts, big glowing eyes, wings folded
        oc = arc[-1] + Vector((0.0, 0.1, 0.7))
        ofe = S.cel(N.rgb(160, 150, 210), N.rgb(84, 76, 140), N.rgb(220, 214, 250), scale=0.8)
        st.append(S.lathe([(0.01, -0.6), (0.3, -0.56), (0.48, -0.42), (0.56, -0.16), (0.54, 0.1), (0.46, 0.32), (0.3, 0.48), (0.01, 0.54)], 20, ofe, at=oc, name="owl", closed=False))
        for sgn in (-1, 1):
            st.append(S.sweep([oc + Vector((sgn * 0.18, 0, 0.36)), oc + Vector((sgn * 0.3, 0.05, 0.62))], [(-0.06, -0.04), (0.06, -0.04), (0.0, 0.06)], ofe, name="tuft", up=fwd))
            e = oc + Vector((sgn * 0.17, -0.38, 0.15))
            st.append(S.lathe([(0.01, -0.13), (0.14, -0.08), (0.16, 0.0), (0.14, 0.08), (0.01, 0.13)], 10, S.flat(N.rgb(236, 232, 250)), at=e, name="eyering", closed=False))
            gl.append(S.glow_obj(disk(e + Vector((0, -0.14, 0)), 0.08, 8)))
            wing = [oc + Vector((sgn * 0.38, -0.05, 0.2)), oc + Vector((sgn * 0.46, 0.08, -0.15)), oc + Vector((sgn * 0.32, 0.22, -0.45))]
            st.append(S.sweep(wing, [(-0.05, -0.16), (0.05, -0.16), (0.05, 0.16), (-0.05, 0.16)], S.flat(N.rgb(120, 110, 180)), name="wing", up=Vector((sgn, 0, 0))))
        st.append(S.lathe([(0.01, -0.06), (0.06, 0.0), (0.01, 0.06)], 6, S.flat(S.GOLD), at=oc + Vector((0, -0.52, 0.02)), name="beak", closed=False))
        # a pale chest with rows of chevron feathers
        for row in range(4):
            for col in range(3 - (row % 2)):
                x = (col - (2 - (row % 2)) / 2) * 0.18
                z = -0.1 - row * 0.12
                c = oc + Vector((x, -0.5 + 0.03 * row, z))
                bmf = bmesh.new()
                S.quad(bmf, c + Vector((-0.08, 0, 0.04)), c + Vector((0, -0.02, -0.04)), c + Vector((0.08, 0, 0.04)), c + Vector((0, -0.01, 0.0)))
                st.append(S.obj(bmf, "chevron", S.flat(N.rgb(236, 230, 250))))
        for sgn in (-1, 1):
            for t_ in range(3):
                tp = oc + Vector((sgn * 0.14 + (t_ - 1) * 0.05, -0.2, -0.62))
                st.append(S.sweep([tp, tp + Vector((0, -0.08, -0.08)), tp + Vector((0, -0.04, -0.18))], ROD_T, S.flat(S.GOLD), name="talon"))
    return st, gl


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
    print("TOTAL TRIS", tot, "glow", sum(sum(len(pl.vertices) - 2 for pl in o.data.polygons) for o in violet + pearl + warm))
    for nm, (c, n) in sorted(agg.items(), key=lambda kv: -kv[1][1])[:25]:
        print("STAT %-14s %5d objs %7d tris" % (nm, c, n))

with open(os.path.join(outdir, "mirrors_anchors.txt"), "w") as f:
    for k_, p in anchors.items():
        f.write("%s %.2f %.2f %.2f\n" % (k_, p.x, -p.y, p.z))

if meshdir:
    S.export_set(meshdir, "SetMirrors", stone, {"Violet": violet, "Pearl": pearl, "Warm": warm}, boxes, anchors)
    a_st, a_gl, b_st, b_gl = orrery_moving()
    S.export_set(meshdir, "MirrorOrreryA", a_st, {"Pearl": a_gl}, [], {})
    S.export_set(meshdir, "MirrorOrreryB", b_st, {"Violet": b_gl}, [], {})
    for i in range(1, 6):
        st, gl = statue(i)
        S.export_set(meshdir, "MirrorStatue%d" % i, st, {"Pearl": gl}, [], {})

if do_render:
    a_st, a_gl, b_st, b_gl = orrery_moving()
    for ob in a_st + a_gl:
        ob.matrix_world = Matrix.Translation(OC) @ ob.matrix_world
    for ob in b_st + b_gl:
        ob.matrix_world = Matrix.Translation(OC) @ Matrix.Rotation(0.6, 4, "Z") @ ob.matrix_world
    stone.extend(a_st + b_st)
    pearl.extend(a_gl)
    violet.extend(b_gl)
    # the statues turned to one solution: 1 north, 2 east, 3 north; 4 and 5 idle
    facing = {1: math.pi / 2, 2: 0.0, 3: math.pi / 2, 4: math.pi * 0.75, 5: math.pi * 0.25}
    for i in range(1, 6):
        st, gl = statue(i)
        sx, sa = STATUES[i - 1]
        # local forward is +along; turn it to face the compass angle (0 = east, pi/2 = north) in (x, along)
        yaw = facing[i] - math.pi / 2
        for ob in st + gl:
            ob.matrix_world = Matrix.Translation(A(sx, sa, 0)) @ Matrix.Rotation(-yaw, 4, "Z") @ ob.matrix_world
        stone.extend(st)
        pearl.extend(gl)
    # the solved beam, drawn as thin glow bars for the preview
    path = [EMIT, STATUES[0], STATUES[1], STATUES[2], RECEIVER]
    for (p, q) in zip(path, path[1:]):
        a, b = A(p[0], p[1], BEAM_Z), A(q[0], q[1], BEAM_Z)
        pearl.append(S.sweep([a, b], [(-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12)], S.flat((1, 1, 1)), name="beam"))
    lights = []
    for at in lamps:
        lights.append(((at.x, at.y, at.z), (1.0, 0.78, 0.5), 160, 0.3))
    lights.append(((OC.x, OC.y, OC.z), (0.8, 0.85, 1.0), 1800, 1.5))
    lights.append(((OC.x, OC.y, TOP - 2), (0.7, 0.75, 1.0), 2200, 3.0))
    for (x, a) in ((-24, 52), (24, 28), (0, 70), (0, 10)):
        q = A(x, a, 10)
        lights.append(((q.x, q.y, q.z), (0.62, 0.55, 1.0), 900, 4.0))
    views = [
        ("reveal", A(0, 2.5, 4.0), A(0, 45, 6.5)),
        ("orrery", A(-14, 30, 3.2), A(0, 40, 7.0)),
        ("maiden", A(-21.0, 44.5, 3.8), A(-24, 40, 3.2)),
        ("rabbit", A(-21, 60, 3.0), A(-24, 64, 2.5)),
        ("owl", A(3.5, 19.5, 3.8), A(0, 16, 3.2)),
        ("mirrorwall", A(-20, 40, 3.5), A(-39, 40, 5.0)),
        ("north", A(0, 50, 3.6), A(0, 78, 6.0)),
        ("dome", A(14, 26, 2.2), A(-4, 46, 28)),
        ("high", A(22, 12, 12), A(-6, 48, 1)),
        ("secret", A(18, 24, 3.2), A(31, 14, 3.0)),
    ]
    S.render_set(stone, {"violet": (violet, (0.72, 0.6, 1.0)), "pearl": (pearl, (0.9, 0.94, 1.0)), "warm": (warm, (1.0, 0.76, 0.46))}, outdir, "mirrors", views, lights=lights, world=0.6)
