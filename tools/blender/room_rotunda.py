"""Moonwell Rotunda: the sanctum's first room, v2 (DUNGEON.md "Redesign v2").

A round hall of twelve slender pillars and pointed moon arches under a ribbed dome, a column of moonlight falling
through the oculus onto a glowing basin where the Moonlantern floats, rune rings in the floor, and a round moon
gate in a flat facade to the north. Footprint 48 x 48 (x -24..24, along 0..48), centre (0, 24).

    blender -b -P tools/blender/room_rotunda.py -- <outdir> [render] [export <meshdir>]
"""
import sys, os, math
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

C = S.A(0, 24, 0)  # centre of the rotunda (Blender)
cx, cy = C.x, C.y
NORTH = math.atan2(-1, 0)  # Blender direction of +along (Roblox +Z) is -Y
R_FLOOR = 22.0
R_PILLAR = 19.6
R_WALL = 22.6
H_SPRING = 10.0  # arches spring here
H_RING = 18.0  # entablature
H_DOME = 34.0
OCULUS = 3.4
BAYS = 12

stone, cyan, gold_glow, boxes = [], [], [], []
anchors = {}


def ang(i):
    # bay centres: one bay faces north (the moon gate), pillars sit between bays
    return NORTH + (i) * 2 * math.pi / BAYS


def pol(r, a, z):
    return Vector((cx + math.cos(a) * r, cy + math.sin(a) * r, z))


# --- floor: concentric rings of cut stone ------------------------------------------------------------------------
rings = [(4.4, 8.0, 12, S.PALE), (8.0, 13.0, 24, S.WHITE), (13.0, 17.6, 24, S.PALE), (17.6, R_FLOOR + 0.6, 36, S.WHITE)]
for (r0, r1, n, base) in rings:
    for i in range(n):
        a0 = NORTH + 2 * math.pi * i / n + 0.004
        a1 = NORTH + 2 * math.pi * (i + 1) / n - 0.004
        tone = base if i % 2 == 0 else N.mix(base, S.LAV, 0.18)
        stone.append(S.sector(cx, cy, r0 + 0.04, r1 - 0.04, a0, a1, -1.0, 0.0, S.cel(tone, scale=9), bev=0.07))
# grout bed under the tiles (shows in the joints)
stone.append(S.lathe([(R_FLOOR + 0.8, -1.2), (R_FLOOR + 0.8, -0.12), (0, -0.12)], 48, S.flat(S.INDIGO), at=Vector((cx, cy, 0))))
# outer floor beyond the circle up to the walls (corners of the square footprint are under the facade/walls)
# rune rings and spokes (cyan glow, a hair above the floor)
for r in (8.0, 13.0):
    cyan.append(S.glow_obj(S.strip_arc(cx, cy, r, 0.28, 0, 2 * math.pi, 0.03, steps=96)))
for i in range(BAYS):
    a = ang(i) + math.pi / BAYS
    bm = bmesh.new()
    p0, p1 = pol(13.3, a, 0.03), pol(17.3, a, 0.03)
    side = Vector((-math.sin(a), math.cos(a), 0)) * 0.12
    S.quad(bm, p0 - side, p1 - side, p1 + side, p0 + side)
    # a little crescent glyph at the spoke's end
    cyan.append(S.glow_obj(bm))
    cyan.append(S.glow_obj(S.strip_arc(pol(15.3, ang(i), 0).x, pol(15.3, ang(i), 0).y, 0.9, 0.16, ang(i) + 0.6, ang(i) + 0.6 + math.pi * 1.2, 0.03, steps=10)))
# --- the basin: a raised ring of white stone with a gold lip, luminous water ----------------------------------
stone.append(S.lathe([(4.4, 0), (4.4, 0.7), (4.2, 0.95), (3.5, 0.95), (3.3, 0.5), (0.1, 0.5)], 40, S.cel(S.WHITE, scale=4), at=Vector((cx, cy, 0)), name="basin", closed=False))
stone.append(S.lathe([(4.46, 0.82), (4.46, 0.98), (3.44, 0.98), (3.44, 0.82)], 40, S.flat(S.GOLD), at=Vector((cx, cy, 0)), name="basinlip"))
water = S.lathe([(3.3, 0.55), (0.01, 0.55)], 40, S.flat((1, 1, 1)), at=Vector((cx, cy, 0)), name="water")
cyan.append(water)
for i in range(16):  # basin collision: a ring of short turned boxes following the lathe
    a = 2 * math.pi * i / 16
    boxes.append((pol(3.92, a, 0.475), Vector((0.96, 1.72, 0.95)), a))
anchors["Lantern"] = Vector((cx, cy, 4.6))
anchors["Spawn"] = S.A(0, 9, 0)

# --- pillars: octagonal plinth, slender shaft with entasis, flared capital, gold collar -----------------------
def pillar(at):
    parts = []
    parts.append(S.lathe([(1.35, 0), (1.35, 0.7), (1.15, 0.9), (1.05, 1.2)], 8, S.cel(S.PALE, scale=3), at=at, name="plinth", closed=False))
    prof = [(0.82, 1.2), (0.86, 3.0), (0.84, 6.0), (0.76, 9.2), (0.72, 9.6)]
    parts.append(S.lathe(prof, 16, S.cel(S.WHITE, scale=2.5), at=at, name="shaft", closed=False))
    parts.append(S.lathe([(0.78, 9.55), (0.80, 9.75), (0.80, 9.95), (0.78, 10.05)], 16, S.flat(S.GOLD), at=at, name="collar"))
    parts.append(S.lathe([(0.76, 10.0), (1.0, 10.5), (1.35, 11.0), (1.45, 11.4), (1.45, 11.8), (0.9, 11.8)], 16, S.cel(S.PALE, scale=2), at=at, name="capital", closed=False))
    # tall shaft up to the ring behind the arch (keeps the arcade's rhythm reading all the way up)
    parts.append(S.boxo((at.x - 0.75, at.y - 0.75, 11.8), (at.x + 0.75, at.y + 0.75, H_RING), S.cel(S.WHITE, scale=3), bev=0.1))
    return parts


for i in range(BAYS):
    a = ang(i) + math.pi / BAYS
    at = pol(R_PILLAR, a, 0)
    stone.extend(pillar(at))
    # plinth and shaft: discs of strips (two squares turned 45 degrees would make a star poking out past them)
    boxes.extend(S.disk_boxes(at.x, at.y, 1.3, 0.0, 0.75, n=5, yaw=a))
    boxes.extend(S.disk_boxes(at.x, at.y, 1.08, 0.75, 1.2, n=4, yaw=a))
    boxes.extend(S.disk_boxes(at.x, at.y, 0.84, 1.2, H_RING, n=4, yaw=a))
    # a cyan ring of light at each pillar's foot
    cyan.append(S.glow_obj(S.strip_arc(at.x, at.y, 1.55, 0.14, 0, 2 * math.pi, 0.03, steps=24)))

# --- arches: pointed moon arches between pillars, each a moulded rib with a gold keystone glow ----------------
span_chord = 2 * R_PILLAR * math.sin(math.pi / BAYS)
for i in range(BAYS):
    a = ang(i)
    if True:
        curve = S.pointed_arch(span_chord - 1.5, 11.8, 5.0, segs=9)
        # the arch plane: tangent to the circle at the bay centre
        mid = pol(R_PILLAR, a, 0)
        tangent = Vector((-math.sin(a), math.cos(a), 0))
        radial = Vector((math.cos(a), math.sin(a), 0))
        pts = [mid + tangent * x + Vector((0, 0, z)) for (x, z) in curve]
        shape = [(-0.45, -0.55), (0.45, -0.55), (0.45, 0.45), (0.25, 0.7), (-0.25, 0.7), (-0.45, 0.45)]
        # sweep() uses the path tangent and world up; for a vertical curve pass `up` = radial so the moulding faces in
        stone.append(S.sweep(pts, shape, S.cel(S.WHITE, scale=2.5), name="arch", up=radial))
        top = pts[len(pts) // 2]
        k = S.boxo((-0.35, -0.3, -0.5), (0.35, 0.3, 0.5), S.flat(S.GOLD), bev=0.05, name="key")
        S.place(k, top + Vector((0, 0, 0.55)) - radial * 0.1, a + math.pi / 2)
        stone.append(k)
        # spandrel infill above the arch up to the ring (a flat panel, recessed)
        bm = bmesh.new()
        left = mid + tangent * (-span_chord / 2) + radial * 0.3
        right = mid + tangent * (span_chord / 2) + radial * 0.3
        # the spandrel: everything between the arch curve and the ring above, as a fan of quads
        for k in range(len(pts) - 1):
            p0, p1 = pts[k] + radial * 0.3, pts[k + 1] + radial * 0.3
            t0 = Vector((p0.x, p0.y, H_RING)); t1 = Vector((p1.x, p1.y, H_RING))
            S.quad(bm, p0, t0, t1, p1)
        for (edge_pt, x) in ((pts[0], -span_chord / 2), (pts[-1], span_chord / 2)):
            e = mid + tangent * x + radial * 0.3
            q0 = edge_pt + radial * 0.3
            S.quad(bm, Vector((e.x, e.y, 11.8)), Vector((e.x, e.y, H_RING)), Vector((q0.x, q0.y, H_RING)), Vector((q0.x, q0.y, 11.8))) if x < 0 else S.quad(bm, Vector((q0.x, q0.y, 11.8)), Vector((q0.x, q0.y, H_RING)), Vector((e.x, e.y, H_RING)), Vector((e.x, e.y, 11.8)))
        poly = []
        stone.append(S.obj(bm, "spandrel", S.cel(S.PALE, scale=4)))

# --- outer wall behind the arcade: twelve bays, each with a tall glowing lancet window; the north bay is the gate
def bay_wall(i):
    a0 = ang(i) - math.pi / BAYS
    a1 = ang(i) + math.pi / BAYS
    if i == 0:
        return  # north: the moon gate facade
    stone.append(S.sector(cx, cy, R_WALL, R_WALL + 1.6, a0, a1, 0, H_RING + 0.4, S.cel(S.PALE, scale=6), bev=0.06, name="wall"))
    # wainscot band and a gold line at hand height
    stone.append(S.sector(cx, cy, R_WALL - 0.35, R_WALL, a0, a1, 0, 2.2, S.cel(S.LAV, scale=4), bev=0.04, name="dado"))
    stone.append(S.sector(cx, cy, R_WALL - 0.42, R_WALL - 0.3, a0, a1, 2.2, 2.38, S.flat(S.GOLD), bev=0.0, name="dadoline"))
    # lancet window: a pointed glowing slit set into the wall
    a = ang(i)
    mid = pol(R_WALL - 0.02, a, 0)
    tangent = Vector((-math.sin(a), math.cos(a), 0))
    curve = S.pointed_arch(1.6, 11.0, 1.6, segs=6)
    bm = bmesh.new()
    poly = [mid + tangent * -0.7 + Vector((0, 0, 3.4))] + [mid + tangent * x + Vector((0, 0, z)) for (x, z) in curve] + [mid + tangent * 0.7 + Vector((0, 0, 3.4))]
    vs = [bm.verts.new(p) for p in poly]
    f = bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=[f])
    cyan.append(S.glow_obj(bm))
    # window frame
    frame_pts = [mid + tangent * x * 1.25 + Vector((0, 0, 3.4 + (z - 3.4) * 1.06)) for (x, z) in [(-0.7, 3.4)] + curve + [(0.7, 3.4)]]
    stone.append(S.sweep(frame_pts, [(-0.14, -0.1), (0.14, -0.1), (0.14, 0.25), (-0.14, 0.25)], S.flat(S.GOLD_D), name="frame", up=Vector((math.cos(a), math.sin(a), 0))))
    # collision: a turned slab along the bay
    # its inner face sits on the wainscot (0.35 proud of the wall), so nothing at hand height pokes out of it
    # three boxes per bay keep the flat faces within 0.1 stud of the curve
    for k in (-1, 0, 1):
        ak = a + k * (2 * math.pi / BAYS) / 3
        c = pol(R_WALL + 0.625, ak, (H_RING + 0.4) / 2)
        boxes.append((c, Vector((1.95, 2 * (R_WALL + 0.8) * math.sin(math.pi / BAYS / 3) + 0.3, H_RING + 0.4)), ak))


for i in range(BAYS):
    bay_wall(i)

# --- entablature ring: architrave, a gold band, a cornice ------------------------------------------------------
stone.append(S.lathe([(R_PILLAR - 1.0, H_RING), (R_WALL + 1.6, H_RING), (R_WALL + 1.6, H_RING + 1.4), (R_PILLAR - 1.0, H_RING + 1.4)], 72, S.cel(S.WHITE, scale=5), at=Vector((cx, cy, 0)), name="architrave"))
stone.append(S.lathe([(R_PILLAR - 1.05, H_RING + 0.55), (R_PILLAR - 1.05, H_RING + 0.8), (R_PILLAR - 0.95, H_RING + 0.8), (R_PILLAR - 0.95, H_RING + 0.55)], 72, S.flat(S.GOLD), at=Vector((cx, cy, 0)), name="band"))
stone.append(S.lathe([(R_PILLAR - 1.8, H_RING + 1.4), (R_WALL + 1.6, H_RING + 1.4), (R_WALL + 1.6, H_RING + 2.2), (R_PILLAR - 1.4, H_RING + 2.2)], 72, S.cel(S.PALE, scale=5), at=Vector((cx, cy, 0)), name="cornice"))
# a ring of small cyan lights along the cornice (moon dots)
for i in range(48):
    a = 2 * math.pi * i / 48
    p = pol(R_PILLAR - 1.75, a, H_RING + 1.05)
    bm = bmesh.new()
    t = Vector((-math.sin(a), math.cos(a), 0)) * 0.16
    S.quad(bm, p - t + Vector((0, 0, -0.16)), p + t + Vector((0, 0, -0.16)), p + t + Vector((0, 0, 0.16)), p - t + Vector((0, 0, 0.16)))
    cyan.append(S.glow_obj(bm))

# --- dome: twelve raised ribs over deep indigo panels, star specks, an oculus ring -----------------------------
D0 = H_RING + 2.2
def dome_pt(r_frac, a):
    # a slightly pointed dome: radius shrinks with a sine, height rises with a quarter ellipse
    t = r_frac
    r = OCULUS + (R_WALL + 1.0 - OCULUS) * math.cos(t * math.pi / 2)
    z = D0 + (H_DOME - D0) * math.sin(t * math.pi / 2) ** 0.85
    return pol(r, a, z)


steps, segs = 10, 72
bm = bmesh.new()
grid = [[bm.verts.new(dome_pt(j / steps, 2 * math.pi * i / segs)) for i in range(segs)] for j in range(steps + 1)]
for j in range(steps):
    for i in range(segs):
        k = (i + 1) % segs
        bm.faces.new((grid[j][k], grid[j][i], grid[j + 1][i], grid[j + 1][k]))  # faces point inward (seen from below)
dome = S.obj(bm, "dome", lambda p, n, fi, mi: N.mix(S.INDIGO, S.VOID, max(0, (p.z - D0) / (H_DOME - D0)) * 0.6))
stone.append(dome)
for i in range(BAYS):
    a = ang(i) + math.pi / BAYS
    pts = [dome_pt(j / 20, a) for j in range(21)]
    radial_in = Vector((-math.cos(a), -math.sin(a), 0))
    # ribs stand proud of the dome on its inside: offset each point toward the dome's axis and down
    rib_pts = [p + (Vector((cx, cy, p.z)) - p).normalized() * 0.05 for p in pts]
    stone.append(S.sweep(rib_pts, [(-0.4, 0.0), (-0.3, -0.6), (0.3, -0.6), (0.4, 0.0)], S.cel(S.WHITE, scale=3), name="rib", up=Vector((0, 0, 1))))
    # a fine cyan line down the middle of each panel (the anime "magic circuit")
    a2 = ang(i)
    pts2 = [dome_pt(j / 20, a2) for j in range(3, 19)]
    pts2 = [p + (Vector((cx, cy, p.z)) - p).normalized() * 0.12 + Vector((0, 0, -0.06)) for p in pts2]
    for j in range(len(pts2) - 1):
        bmg = bmesh.new()
        t = Vector((-math.sin(a2), math.cos(a2), 0)) * 0.07
        S.quad(bmg, pts2[j] - t, pts2[j + 1] - t, pts2[j + 1] + t, pts2[j] + t)
        cyan.append(S.glow_obj(bmg))
# star specks on the dome panels
import random
rr = random.Random(5)
for s in range(140):
    a = rr.random() * 2 * math.pi
    t = rr.uniform(0.15, 0.92)
    p = dome_pt(t, a)
    inward = (Vector((cx, cy, p.z)) - p).normalized() * 0.05 + Vector((0, 0, -0.05))
    sz = rr.uniform(0.06, 0.16)
    bm = bmesh.new()
    tt = Vector((-math.sin(a), math.cos(a), 0)) * sz
    up = Vector((0, 0, sz))
    S.quad(bm, p + inward - tt, p + inward + up, p + inward + tt, p + inward - up)
    cyan.append(S.glow_obj(bm))
# oculus ring: white stone with a gold inner lip
stone.append(S.lathe([(OCULUS + 1.4, H_DOME - 0.6), (OCULUS + 1.4, H_DOME + 0.8), (OCULUS, H_DOME + 0.8), (OCULUS, H_DOME - 0.6)], 36, S.cel(S.WHITE, scale=2), at=Vector((cx, cy, 0)), name="oculus"))
stone.append(S.lathe([(OCULUS + 0.05, H_DOME - 0.62), (OCULUS + 0.05, H_DOME - 0.4), (OCULUS - 0.1, H_DOME - 0.4), (OCULUS - 0.1, H_DOME - 0.62)], 36, S.flat(S.GOLD), at=Vector((cx, cy, 0)), name="ocululip"))
anchors["Oculus"] = Vector((cx, cy, H_DOME + 0.8))

# --- floating rings round the moonbeam: broken arcs of white stone with gold edges and cyan runes ---------------
gold_lamps = []
for (rad, z, n, gap, tilt) in ((6.0, 13.5, 5, 0.22, 0.06), (8.2, 19.5, 7, 0.18, -0.05), (5.0, 25.5, 4, 0.3, 0.04)):
    for k in range(n):
        a0 = 2 * math.pi * k / n + gap
        a1 = 2 * math.pi * (k + 1) / n - gap
        seg = S.sector(cx, cy, rad - 0.35, rad + 0.35, a0, a1, z - 0.22, z + 0.22, S.cel(S.WHITE, scale=2), bev=0.08, steps=14, name="floatring")
        stone.append(seg)
        stone.append(S.sector(cx, cy, rad + 0.34, rad + 0.46, a0 + 0.02, a1 - 0.02, z - 0.13, z + 0.13, S.flat(S.GOLD), bev=0.0, steps=14, name="floatgold"))
        cyan.append(S.glow_obj(S.strip_arc(cx, cy, rad, 0.14, a0 + 0.06, a1 - 0.06, z + 0.24, steps=14)))
anchors["Rings"] = Vector((cx, cy, 19.5))

# --- warm lanterns hanging from the ring between the arches: gold cages round a warm glow -----------------------
warm = []
for i in range(BAYS):
    a = ang(i) + math.pi / BAYS
    top = pol(R_PILLAR - 1.4, a, H_RING)
    hang = top + Vector((0, 0, -3.2))
    # chain: a thin gold rod
    stone.append(S.boxo((top.x - 0.05, top.y - 0.05, hang.z + 0.9), (top.x + 0.05, top.y + 0.05, top.z), S.flat(S.GOLD_D), bev=0.0, name="chain"))
    # cage: a lathed lantern body (cap, ribs, base)
    stone.append(S.lathe([(0.05, 1.25), (0.45, 1.0), (0.62, 0.85), (0.55, 0.72)], 8, S.flat(S.GOLD), at=hang, name="lampcap", closed=False))
    stone.append(S.lathe([(0.5, -0.62), (0.42, -0.8), (0.12, -1.0), (0.02, -1.2)], 8, S.flat(S.GOLD), at=hang, name="lampbase", closed=False))
    for k in range(4):
        b = a + k * math.pi / 2 + math.pi / 4
        x, y = math.cos(b) * 0.52, math.sin(b) * 0.52
        stone.append(S.boxo((hang.x + x - 0.05, hang.y + y - 0.05, hang.z - 0.65), (hang.x + x + 0.05, hang.y + y + 0.05, hang.z + 0.75), S.flat(S.GOLD_D), bev=0.0, name="lamprib"))
    warm.append(S.lathe([(0.01, -0.62), (0.42, -0.4), (0.46, 0.2), (0.36, 0.7), (0.01, 0.75)], 10, S.flat((1, 1, 1)), at=hang, name="lampglow", closed=False))
    gold_lamps.append(hang)
anchors["LampCount"] = Vector((len(gold_lamps), 0, 0))

# --- north facade with the round moon gate ---------------------------------------------------------------------
GATE_R, GATE_Z = 6.2, 7.0
F0, F1 = 45.6, 48.0  # along
def facade():
    # the facade wall from x -13..13 with a circular hole: built as a ring of quads between the hole and the frame
    n = 48
    hole = [S.A(math.cos(2 * math.pi * i / n) * GATE_R, 0, GATE_Z + math.sin(2 * math.pi * i / n) * GATE_R) for i in range(n)]
    W, H = 13.0, H_RING + 0.4
    def edge(p):
        # project from the gate centre to the facade rectangle
        d = Vector((p.x, 0, p.z - GATE_Z))
        sx = W / abs(d.x) if abs(d.x) > 1e-6 else 1e9
        sz_up = (H - GATE_Z) / d.z if d.z > 1e-6 else 1e9
        sz_dn = (0 - GATE_Z) / d.z if d.z < -1e-6 else 1e9
        k = min(sx, sz_up, sz_dn)
        return S.A(d.x * k, 0, GATE_Z + d.z * k)
    for side, along in ((0, F0), (1, F1)):
        bm = bmesh.new()
        for i in range(n):
            j = (i + 1) % n
            h0, h1 = hole[i], hole[j]
            e0, e1 = edge(h0), edge(h1)
            pts = [h0, h1, e1, e0] if side == 0 else [h1, h0, e0, e1]
            vs = [bm.verts.new(Vector((p.x, -along, p.z))) for p in pts]
            bm.faces.new(vs)
        stone.append(S.obj(bm, "facade", S.cel(S.PALE, scale=6)))
    # the gate's thick ring frame (white), a gold inner moulding, and a cyan ring of light round the opening
    ring_pts = [S.A(math.cos(2 * math.pi * i / 48) * (GATE_R + 0.6), (F0 + F1) / 2, GATE_Z + math.sin(2 * math.pi * i / 48) * (GATE_R + 0.6)) for i in range(48)]
    stone.append(S.sweep(ring_pts, [(-0.6, -1.22), (0.6, -1.22), (0.6, 1.22), (-0.6, 1.22)], S.cel(S.WHITE, scale=3), name="gatering", closed=True, up=Vector((0, -1, 0))))
    gp = [S.A(math.cos(2 * math.pi * i / 48) * (GATE_R + 0.05), F0 - 0.2, GATE_Z + math.sin(2 * math.pi * i / 48) * (GATE_R + 0.05)) for i in range(48)]
    stone.append(S.sweep(gp, [(-0.12, -0.12), (0.12, -0.12), (0.12, 0.12), (-0.12, 0.12)], S.flat(S.GOLD), name="gategold", closed=True, up=Vector((0, -1, 0))))
    cp = [S.A(math.cos(2 * math.pi * i / 48) * (GATE_R + 1.35), F0 - 0.35, GATE_Z + math.sin(2 * math.pi * i / 48) * (GATE_R + 1.35)) for i in range(48)]
    cyan.extend([S.sweep(cp, [(-0.09, -0.09), (0.09, -0.09), (0.09, 0.09), (-0.09, 0.09)], S.flat((1, 1, 1)), name="gateglow", closed=True, up=Vector((0, -1, 0)))])
    # collision: posts either side of the opening, the lintel above, the sill is open (floor level opening)
    mid_along = (F0 + F1) / 2
    for sgn in (-1, 1):
        x0, x1 = GATE_R * 0.98, 13.0
        boxes.append((S.A(sgn * (x0 + x1) / 2, mid_along, (H_RING + 0.4) / 2), Vector((x1 - x0, F1 - F0, H_RING + 0.4)), 0.0))
    boxes.append((S.A(0, mid_along, (GATE_Z + GATE_R * 0.92 + H_RING + 0.4) / 2), Vector((2 * GATE_R, F1 - F0, H_RING + 0.4 - GATE_Z - GATE_R * 0.92)), 0.0))
    # the lower curve of the circle stands above the floor: small step boxes fill the corners under the circle
    NS = 16
    w = GATE_R / NS
    for k in range(NS):
        xm = w * (k + 0.5)  # the middle of this sliver; its height follows the circle there
        z_low = GATE_Z - math.sqrt(max(0, GATE_R * GATE_R - xm * xm))
        z_hi = GATE_Z + math.sqrt(max(0, GATE_R * GATE_R - xm * xm))
        top = GATE_Z + GATE_R * 0.92
        for sgn in (-1, 1):
            if z_low > 0.05:
                boxes.append((S.A(sgn * xm, mid_along, z_low / 2), Vector((w, F1 - F0, z_low)), 0.0))
            if z_hi < top - 0.05:
                boxes.append((S.A(sgn * xm, mid_along, (z_hi + top) / 2), Vector((w, F1 - F0, top - z_hi)), 0.0))


facade()

# floor collision: one slab for the whole footprint, under the tiles' top
boxes.insert(0, (S.A(0, 24, -0.5), Vector((48.0, 48.0, 1.0)), 0.0))
# a cap over the dome so nothing leaves through the top (the oculus is above reach anyway)
boxes.append((S.A(0, 24, H_RING + 2.6), Vector((48.0, 48.0, 0.6)), 0.0))

print("objects", len(stone), "glow", len(cyan), "boxes", len(boxes))

if meshdir:
    for i, h in enumerate(gold_lamps):
        anchors["Lamp%d" % (i + 1)] = h
    S.export_set(meshdir, "SetRotunda", stone, {"Cyan": cyan, "Gold": warm}, boxes, anchors)

if do_render:
    lights = [
        ((cx, cy, 4.6), (0.75, 0.88, 1.0), 2200, 0.6),  # the Moonlantern
        ((cx, cy, 1.2), (0.55, 0.9, 1.0), 900, 2.5),  # the basin water
        ((cx, cy, H_DOME - 3), (0.7, 0.8, 1.0), 2500, 3.0),  # moonlight through the oculus
    ]
    for i in range(BAYS):
        a = ang(i)
        p = pol(R_WALL - 1.5, a, 6.0)
        if i != 0:
            lights.append(((p.x, p.y, p.z), (0.5, 0.85, 1.0), 260, 1.0))
    views = [
        ("entry", S.A(0, 7, 5.2), S.A(0, 34, 7.5)),
        ("wide", S.A(-9, 12, 8.5), S.A(6, 36, 10)),
        ("up", S.A(2, 10, 3.5), S.A(0, 26, 30)),
        ("gate", S.A(4, 30, 5), S.A(0, 47, 7)),
        ("hero", S.A(-7, 7, 2.0), S.A(2, 30, 15)),
    ]
    for h in gold_lamps:
        lights.append(((h.x, h.y, h.z), (1.0, 0.75, 0.45), 120, 0.3))
    S.render_set(stone, {"cyan": (cyan, (0.45, 0.85, 1.0)), "gold": (warm, (1.0, 0.72, 0.38))}, outdir, "rotunda", views, lights=lights, world=0.6)
