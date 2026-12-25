"""The Moonwell Heart: the Moonwell Sanctum's last room, where Nocturne, the Hollow Moon, waits (DUNGEON.md).

A ruined moon sanctuary of white marble under a star-painted vault, deliberately unlike the rooms before it: the
Bridge is lanterns over black water, the Cistern rose sandstone, the Orrery obsidian and silver, the Bloom Court a
whitewashed garden. Here it is classical: a ring colonnade (a tholos turned inside out), some of its columns
fallen, silk cocoon threads draped between the survivors, lancet windows of lilac glass whose tracery is a moth.
References (online research, 2026-12-24): Genshin Impact's Enkanomiya (ancient-Greek-style white stone, columns
and ordered geometry under a dark sky); Elden Ring's Moonlight Altar and the Cathedral of Manus Celes (a ruined
cathedral and a stone astrolabe sighted on the full moon, "a sense of mystery separate from the Erdtree"); Egyptian
temple ceilings painted as the night sky; the Pantheon's oculus; the luna moth (Actias luna) for the floor mosaic.

The room frame: x -56..56, along 0..112, floor at 0 (7x7 tiles). The arena is the whole floor round the moonwell
dais at (0, 56); Nocturne perches on the crescent cradle over the well (SanctumHeart centre(6)). The braziers
(server parts, client art in NocturneFx) stand at (+-38, 20) and (+-38, 92), outside the colonnade (r 44) on gold
sigil circles. The chests appear at along 70, x -12..12 and the moonbeam home at along 46: both kept clear.

    blender -b -P tools/blender/room_heart.py -- <outdir> [render] [export <meshdir>] [stats] [only=<view>]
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
CX, CA = 0.0, 56.0  # the room's centre (x, along)
HALF = 56.0
WALL_T = 2.0
WALL_H = 22.0
VAULT_Z = 28.0  # the painted ceiling
OCULUS_R = 32.0
COL_R = 44.0  # the colonnade
STYLO = (41.6, 46.6, 0.35)  # the stylobate ring under the columns: r0, r1, height
DAIS = (9.2, 7.6, 0.5)  # lower tier radius, upper tier radius, step height
WELL_R = (4.5, 5.8)
WATER_Z = 1.7
BRAZIERS = [(-38.0, 20.0), (38.0, 20.0), (38.0, 92.0), (-38.0, 92.0)]
DOOR_W, DOOR_SPRING, DOOR_RISE = 12.0, 8.0, 7.0

# palette: moonstone marble under blue moonlight, a midnight vault, old gold, lilac silk and glass
MARBLE = N.rgb(224, 226, 240)
MARBLE_S = N.rgb(118, 120, 172)
MARBLE_L = N.rgb(248, 248, 255)
MARBLE_W = N.rgb(214, 206, 224)  # warmer veined slabs
VAULT = N.rgb(30, 30, 70)
VAULT_S = N.rgb(14, 14, 38)
GOLD = N.rgb(232, 196, 122)
GOLD_S = N.rgb(126, 90, 82)
GOLD_L = N.rgb(255, 232, 176)
SILK = N.rgb(220, 206, 248)
SILK_S = N.rgb(124, 106, 184)
MOSS = N.rgb(70, 116, 104)
MOSS_S = N.rgb(28, 56, 64)
MOSS_L = N.rgb(120, 168, 140)
WATER_D = N.rgb(18, 28, 66)
GROUT = N.rgb(70, 72, 112)
IVY = N.rgb(64, 120, 96)
IVY_S = N.rgb(26, 58, 60)

stone, pearl, violet, warm, gold = [], [], [], [], []
boxes = []
anchors = {}
lamps = []
rr = random.Random(77)


def cel(base, shade, light=None, scale=6):
    return S.cel(base, shade, light, scale=scale)


MARBLE_P = cel(MARBLE, MARBLE_S, MARBLE_L, 7)
GOLD_P = cel(GOLD, GOLD_S, GOLD_L, 3)
VAULT_P = S.cel(VAULT, VAULT_S, N.mix(VAULT, (1, 1, 1), 0.1), scale=9, top=False)


def box(c, size, yaw=0.0):
    boxes.append((c, Vector(size), yaw))


def boxat(x, a, z0, sx, sa, z1, yaw=0.0):
    """A collision box by its middle in room coordinates (x, along), from z0 to z1, sa deep along."""
    box(A(x, a, (z0 + z1) / 2), (sx, sa, z1 - z0), yaw)


def paint(ob, painter):
    N.paint(ob, painter)
    return ob


def polar(r, t, z=0.0):
    """Room point at radius r and angle t (radians, 0 = east, counter-clockwise seen from above) round the centre."""
    return A(CX + math.cos(t) * r, CA + math.sin(t) * r, z)


def fin(bm, name, painter, bev=0.0):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return S.obj(bm, name, painter, bev)


def flat_line(pts, w, z, name="inlay"):
    """A flat strip of width w along a polyline of room points (x, along), at height z: an inlay."""
    bm = bmesh.new()
    prev = None
    for i, (x, a) in enumerate(pts):
        p = Vector((x, a))
        q0 = Vector(pts[max(0, i - 1)])
        q1 = Vector(pts[min(len(pts) - 1, i + 1)])
        d = (q1 - q0)
        d = d.normalized() if d.length > 1e-6 else Vector((1, 0))
        nrm = Vector((-d.y, d.x)) * (w / 2)
        l = bm.verts.new(A(p.x + nrm.x, p.y + nrm.y, z))
        r = bm.verts.new(A(p.x - nrm.x, p.y - nrm.y, z))
        if prev:
            bm.faces.new((prev[0], prev[1], r, l))
        prev = (l, r)
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    bm.normal_update()
    for f in bm.faces:
        if f.calc_center_median().z < z - 1:
            pass
    return bm


def up_faces(bm):
    bm.normal_update()
    for f in bm.faces:
        if f.normal.z < 0:
            f.normal_flip()
    return bm


def down_faces(bm):
    bm.normal_update()
    for f in bm.faces:
        if f.normal.z > 0:
            f.normal_flip()
    return bm


def ring_strip(r, w, z, a0=0.0, a1=2 * math.pi, down=False):
    c = A(CX, CA, 0)
    bm = S.strip_arc(c.x, c.y, r, w, a0, a1, z)
    return down_faces(bm) if down else up_faces(bm)


def vprism(pts_xz, along0, along1, painter, name="vslab", x0=0.0):
    """A slab whose outline is drawn upright in the x-z plane (pts [(x, z)]), extruded along from along0 to
    along1: wall pieces round arches."""
    bm = bmesh.new()
    S.prism(bm, [A(x0 + x, along0, z) for (x, z) in pts_xz], [A(x0 + x, along1, z) for (x, z) in pts_xz])
    return fin(bm, name, painter)


def star4(c, r, z, down=False):
    """A flat four-point star at room point c."""
    bm = bmesh.new()
    pts = []
    for i in range(8):
        t = math.pi / 4 * i
        rad = r if i % 2 == 0 else r * 0.32
        pts.append(bm.verts.new(A(c[0] + math.cos(t) * rad, c[1] + math.sin(t) * rad, z)))
    mid = bm.verts.new(A(c[0], c[1], z))
    for i in range(8):
        bm.faces.new((mid, pts[i], pts[(i + 1) % 8]))
    return down_faces(bm) if down else up_faces(bm)


# ---------------------------------------------------------------------------------------------------------------
# the floor: concentric moonstone courses (a Roman radial plaza) over dark grout; mossier toward the walls

def tile_paint(base, moss_k):
    def f(p, n, fi, mi):
        k = noise.noise(Vector((p.x / 6, p.y / 6, 0.7)))
        c = N.mix(MARBLE_S, base, 0.78 + 0.18 * k)
        if n.z > 0.6:
            c = N.mix(c, MARBLE_L, 0.4)
            m = moss_k * (0.5 + 0.5 * noise.noise(Vector((p.x / 3.1, p.y / 3.1, 2.2))))
            c = N.mix(c, MOSS, max(0.0, min(0.75, m)))
        return c
    return f


def floor():
    # grout: one dark slab under everything
    stone.append(S.boxo(A(-HALF, 112, -0.6), A(HALF, 0, -0.06), S.flat(GROUT), 0.0, "grout"))
    boxat(0, 56, -1.0, 2 * HALF + 2 * WALL_T, 112 + 2 * WALL_T, 0.0)
    c = A(CX, CA, 0)
    r = DAIS[0] - 0.4
    ring = 0
    while r < 80:
        w = 3.2 if r < COL_R else 4.0
        r1 = r + w
        if STYLO[0] - 0.4 < r < STYLO[1]:
            r = STYLO[1] + 0.05  # the stylobate covers its ring
            continue
        n = max(8, int(2 * math.pi * (r + w / 2) / (5.4 + 0.6 * (ring % 3))))
        off = rr.random() * 2 * math.pi / n
        for i in range(n):
            a0 = off + 2 * math.pi * i / n
            a1 = off + 2 * math.pi * (i + 1) / n
            am = (a0 + a1) / 2
            mx, ma = CX + math.cos(am) * (r + w / 2), CA + math.sin(am) * (r + w / 2)
            if abs(mx) > HALF + 0.5 or abs(ma - CA) > HALF + 0.5:
                continue
            g = 0.07  # the joint
            r1a = r1 if r1 < STYLO[0] or r > STYLO[1] else STYLO[0]
            gap = g / max(r, 1)
            h = -0.02 * rr.random()
            wall_d = min(HALF - abs(mx), HALF - abs(ma - CA))
            moss_k = max(0.0, 1 - wall_d / 9.0) * 0.9
            base = MARBLE_W if rr.random() < 0.22 else MARBLE
            ob = S.sector(c.x, c.y, r + g, r1a - g, a0 + gap, a1 - gap, -0.3, h, tile_paint(base, moss_k), 0.0, max(2, int((a1 - a0) * r1 / 2.5)), "floor")
            stone.append(ob)
        r = r1
        ring += 1


# the inlays: gold rings, the ring of moon phases, the great luna moth, the brazier sigils (no collision: 0.03 up)

def moon_phase(cx, ca, rad, k, out_t):
    """A moon phase disc at room point (cx, ca): the dark disc (stone) and the lit part (pearl glow), the lit part's
    terminator an ellipse of half-width rad*cos; k in 0..1 round the cycle; turned so 'up' points out."""
    base = bmesh.new()
    vs = [base.verts.new(A(cx + math.cos(2 * math.pi * i / 20) * rad, ca + math.sin(2 * math.pi * i / 20) * rad, 0.025)) for i in range(20)]
    base.faces.new(vs)
    stone.append(S.obj(up_faces(base), "phasedisc", S.flat(N.rgb(84, 88, 146))))
    stone.append(S.obj(ring_strip_at(cx, ca, rad + 0.12, 0.14, 0.035), "phasering", GOLD_P))
    ph = math.cos(2 * math.pi * k)  # 1 new .. -1 full .. 1 new
    side = 1 if k < 0.5 else -1
    if abs(k - 0.0) < 1e-3:
        return
    lit = bmesh.new()
    rows = 10
    ux = Vector((math.cos(out_t + math.pi / 2), math.sin(out_t + math.pi / 2)))  # across
    uy = Vector((math.cos(out_t), math.sin(out_t)))  # up = outward
    prev = None
    for j in range(rows + 1):
        y = -rad * 0.92 + 2 * rad * 0.92 * j / rows
        hw = math.sqrt(max(0.0, (rad * 0.92) ** 2 - y * y))
        limb = side * hw
        term = side * hw * ph
        pa = Vector((cx, ca)) + ux * limb + uy * y
        pb = Vector((cx, ca)) + ux * term + uy * y
        va = lit.verts.new(A(pa.x, pa.y, 0.04))
        vb = lit.verts.new(A(pb.x, pb.y, 0.04))
        if prev:
            lit.faces.new((prev[0], prev[1], vb, va))
        prev = (va, vb)
    pearl.append(S.glow_obj(up_faces(lit), "phase"))


def ring_strip_at(x, a, r, w, z):
    c = A(x, a, 0)
    return up_faces(S.strip_arc(c.x, c.y, r, w, 0, 2 * math.pi, z))


def inlays():
    for (r, w) in ((DAIS[0] + 0.6, 0.35), (27.4, 0.4), (32.6, 0.4), (STYLO[0] - 0.7, 0.3)):
        stone.append(S.obj(ring_strip(r, w, 0.03), "goldring", GOLD_P))
    # the moon phases: 12 discs round r 30, waxing anticlockwise from the door; a gold star between each
    for i in range(12):
        t = -math.pi / 2 + 2 * math.pi * i / 12
        x, a = CX + math.cos(t) * 30, CA + math.sin(t) * 30
        moon_phase(x, a, 1.7, i / 12, t)
        t2 = t + math.pi / 12
        stone.append(S.obj(star4((CX + math.cos(t2) * 30, CA + math.sin(t2) * 30), 0.7, 0.03), "phasestar", GOLD_P))
    # the great luna moth: gold outlines spread from under the dais, head north; eyespots ringed in gold with a pearl
    # crescent (Nocturne's own markings), long twisting hindwing tails
    fore = [(1.5, 2.0), (5.0, 6.5), (9.5, 10.5), (14.5, 13.0), (19.0, 13.2), (22.5, 11.0), (22.0, 7.5), (17.5, 4.0), (11.0, 1.2), (5.0, 0.0), (1.5, 0.0)]
    hind = [(1.5, -0.5), (6.0, -2.0), (11.0, -4.5), (14.0, -8.5), (13.5, -12.5), (11.0, -15.5), (9.5, -19.0), (8.0, -24.0),
            (6.5, -19.5), (5.5, -15.0), (4.0, -10.0), (2.2, -5.0), (1.2, -1.5)]
    for sd in (-1, 1):
        for outline, eye in ((fore, (13.0, 7.0, 1.6)), (hind, (8.0, -9.0, 1.3))):
            pts = [(CX + sd * s, CA + f) for (s, f) in outline]
            # the wing's field: a lilac stone inlay inside the gold outline, so the moth reads from above (rev 2)
            fillbm = bmesh.new()
            fv = [fillbm.verts.new(A(x, a, 0.012)) for (x, a) in pts]
            fillbm.faces.new(fv)
            bmesh.ops.triangulate(fillbm, faces=fillbm.faces, quad_method="BEAUTY", ngon_method="EAR_CLIP")

            def wingfill(p, n, fi, mi, sd=sd):
                k = noise.noise(Vector((p.x / 4, p.y / 4, 3.3)))
                return N.mix(N.rgb(196, 188, 240), N.rgb(222, 214, 250), 0.5 + 0.4 * k)
            stone.append(S.obj(up_faces(fillbm), "wingfill", wingfill))
            pts.append(pts[0])
            stone.append(S.obj(flat_line(pts, 0.42, 0.03), "mothline", GOLD_P))
            # veins: from the root toward the margin
            for k in range(1, len(outline) - 1, 2):
                s, f = outline[k]
                vein = [(CX + sd * 1.8, CA + (0.8 if f > 0 else -0.8)), (CX + sd * (s * 0.55 + 0.8), CA + f * 0.55), (CX + sd * s * 0.9, CA + f * 0.9)]
                stone.append(S.obj(flat_line(vein, 0.16, 0.028), "mothvein", GOLD_P))
            ex, ef, er = eye
            stone.append(S.obj(ring_strip_at(CX + sd * ex, CA + ef, er, 0.3, 0.032), "mothring", GOLD_P))
            cres = []
            for i in range(9):
                t = math.pi * (0.15 + 0.7 * i / 8)
                cres.append((CX + sd * (ex + math.cos(t) * er * 0.55), CA + ef + math.sin(t) * er * 0.55))
            pearl.append(S.glow_obj(flat_line(cres, 0.32, 0.04), "mothcrescent"))
    # the antennae (the body lies under the dais): feathered gold lines reaching north toward the relief
    for sd in (-1, 1):
        sh = [(CX + sd * (1.0 + 4.0 * t + 2.0 * t * t), CA + DAIS[0] + 0.6 + 9.0 * t) for t in [i / 8 for i in range(9)]]
        stone.append(S.obj(flat_line(sh, 0.26, 0.03), "antenna", GOLD_P))
        for i in range(2, 9):
            x, a = sh[i]
            L = 1.1 * math.sin(math.pi * i / 9)
            stone.append(S.obj(flat_line([(x, a), (x + sd * L, a + L * 0.4)], 0.12, 0.028), "barb", GOLD_P))
            stone.append(S.obj(flat_line([(x, a), (x - sd * L * 0.6, a + L * 0.8)], 0.12, 0.028), "barb", GOLD_P))
    # the brazier sigils: two gold rings, eight ticks, a faint pearl ring between
    for (x, a) in BRAZIERS:
        for (r, w) in ((4.4, 0.32), (3.3, 0.22)):
            stone.append(S.obj(ring_strip_at(x, a, r, w, 0.03), "sigil", GOLD_P))
        pearl.append(S.glow_obj(ring_strip_at(x, a, 3.85, 0.1, 0.035), "sigilglow"))
        for i in range(8):
            t = math.pi / 4 * i + math.pi / 8
            stone.append(S.obj(flat_line([(x + math.cos(t) * 4.6, a + math.sin(t) * 4.6), (x + math.cos(t) * 5.6, a + math.sin(t) * 5.6)], 0.2, 0.03), "tick", GOLD_P))


# ---------------------------------------------------------------------------------------------------------------
# the moonwell: two dais tiers, the basin with glowing water, the crescent cradle Nocturne perches in

def moonwell():
    c = A(CX, CA, 0)
    r0, r1, h = DAIS
    stone.append(S.lathe([(r0, -0.2), (r0, h - 0.08), (r0 - 0.12, h), (r1 + 0.2, h), (r1, h), (r1, 2 * h - 0.08), (r1 - 0.12, 2 * h), (0.0, 2 * h)], 56, MARBLE_P, at=c, name="dais"))
    for (r, z) in ((r0 + 0.02, h - 0.05), (r1 + 0.02, 2 * h - 0.05)):
        stone.append(S.lathe([(r, z - 0.14), (r + 0.1, z - 0.07), (r, z)], 56, GOLD_P, at=c, name="daistrim", closed=True))
    for b in S.disk_boxes(c.x, c.y, r0, 0.0, h, 8):
        boxes.append(b)
    for b in S.disk_boxes(c.x, c.y, r1, h, 2 * h, 8):
        boxes.append(b)
    # the basin rim: a moulded ring, gold lip; the water a dark disc with rings of light
    wr0, wr1 = WELL_R
    stone.append(S.lathe([(wr0, WATER_Z - 0.4), (wr1, 2 * h), (wr1 + 0.15, 2 * h + 0.35), (wr1, 2 * h + 0.75), (wr1 - 0.25, 2.25), (wr0 + 0.2, 2.25), (wr0, 2.05)], 48, MARBLE_P, at=c, name="rim", closed=True))
    stone.append(S.lathe([(wr0 + 0.25, 2.25), (wr1 - 0.25, 2.25), (wr1 - 0.3, 2.32), (wr0 + 0.3, 2.32)], 48, GOLD_P, at=c, name="rimgold", closed=True))
    water = bmesh.new()
    cen = water.verts.new(A(CX, CA, WATER_Z))
    rings_v = []
    for rad in (1.5, 3.0, wr0 + 0.05):
        rings_v.append([water.verts.new(A(CX + math.cos(2 * math.pi * i / 40) * rad, CA + math.sin(2 * math.pi * i / 40) * rad, WATER_Z)) for i in range(40)])
    for i in range(40):
        j = (i + 1) % 40
        water.faces.new((cen, rings_v[0][i], rings_v[0][j]))
        for k in range(2):
            water.faces.new((rings_v[k][i], rings_v[k + 1][i], rings_v[k + 1][j], rings_v[k][j]))

    def water_paint(p, n, fi, mi):
        d = math.hypot(p.x - c.x, p.y - c.y)
        return N.mix(N.rgb(60, 90, 160), WATER_D, min(1.0, d / wr0) ** 0.7)
    stone.append(S.obj(up_faces(water), "water", water_paint))
    for rad in (1.2, 2.4, 3.6):
        pearl.append(S.glow_obj(ring_strip(rad, 0.07, WATER_Z + 0.02), "ripple"))
    for b in S.disk_boxes(c.x, c.y, wr0, 2 * h, WATER_Z, 6):
        boxes.append(b)
    # the rim's collision: chords round the ring, each wholly inside it (no floor past the stone)
    n = 18
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        rm = (wr0 + wr1) / 2 + 0.1
        chord = 2 * wr0 * math.sin(math.pi / n) + 0.3
        p = polar(rm, t)
        box(Vector((p.x, p.y, (2 * h + 2.25) / 2)), (wr1 - wr0 - 0.3, chord, 2.25 - 2 * h), -t)
    # the pillar out of the water, flared at both ends, and the crescent cradle: a stone moon on its back, horns up,
    # its inner face rimmed with pearl light, gold on its outer edge
    stone.append(S.lathe([(1.35, WATER_Z - 0.2), (0.95, WATER_Z + 0.4), (0.72, 2.6), (0.8, 3.0), (1.25, 3.4), (0.0, 3.55)], 24, MARBLE_P, at=c, name="pillar"))
    stone.append(S.lathe([(0.74, 2.5), (0.86, 2.6), (0.74, 2.7)], 24, GOLD_P, at=c, name="pillarband", closed=True))
    boxat(CX, CA, WATER_Z, 1.4, 1.4, 3.45)
    R, cz = 4.2, 7.4
    arc = []
    for i in range(25):
        t = math.radians(196 + 148 * i / 24)
        arc.append(A(CX + math.cos(t) * R, CA, cz + math.sin(t) * R))
    stone.append(paint(K.tube(arc, lambda t: (0.2 + 0.95 * math.sin(math.pi * t) ** 0.85), 14, "cradle"), MARBLE_P))
    gold_arc = [A(CX + math.cos(math.radians(196 + 148 * i / 24)) * (R + 0.95 * math.sin(math.pi * i / 24) ** 0.85 * 0.85), CA, cz + math.sin(math.radians(196 + 148 * i / 24)) * (R + 0.95 * math.sin(math.pi * i / 24) ** 0.85 * 0.85)) for i in range(25)]
    stone.append(paint(K.tube(gold_arc, lambda t: 0.06 + 0.12 * math.sin(math.pi * t), 6, "cradlegold"), GOLD_P))
    in_arc = [A(CX + math.cos(math.radians(200 + 140 * i / 20)) * (R - 0.75 * math.sin(math.pi * i / 20) ** 0.85), CA, cz + math.sin(math.radians(200 + 140 * i / 20)) * (R - 0.75 * math.sin(math.pi * i / 20) ** 0.85)) for i in range(21)]
    pearl.append(paint(K.tube(in_arc, lambda t: 0.03 + 0.07 * math.sin(math.pi * t), 6, "cradleglow"), S.flat((1, 1, 1))))
    # gold bands round the cradle and a moon finial on each horn, a star charm hanging under each (rev 2)
    for i in (5, 9, 15, 19):
        a_ = math.radians(196 + 148 * i / 24)
        rad = 0.2 + 0.95 * math.sin(math.pi * i / 24) ** 0.85
        cen = A(CX + math.cos(a_) * R, CA, cz + math.sin(a_) * R)
        tang = Vector((-math.sin(a_), 0, math.cos(a_)))
        band = []
        u1 = Vector((0, 1, 0))
        u2 = tang.cross(u1).normalized()
        for k in range(17):
            t2 = 2 * math.pi * k / 16
            band.append(cen + (u1 * math.cos(t2) + u2 * math.sin(t2)) * (rad + 0.03))
        stone.append(paint(K.tube(band, 0.08, 5, "cradleband"), GOLD_P))
    for sd in (-1, 1):
        a_ = math.radians(196 if sd < 0 else 344)
        tip = A(CX + math.cos(a_) * R, CA, cz + math.sin(a_) * R) + Vector((0, 0, 0.25))
        orb = bmesh.new()
        bmesh.ops.create_icosphere(orb, subdivisions=2, radius=0.38)
        ob = S.glow_obj(orb, "finial")
        ob.location = tip + Vector((0, 0, 0.3))
        pearl.append(ob)
        stone.append(S.lathe([(0.32, 0.0), (0.42, 0.12), (0.3, 0.24)], 12, GOLD_P, at=tip - Vector((0, 0, 0.05)), name="finialcup", closed=True))
        hang = tip + Vector((sd * -0.6, 0, -0.4))
        stone.append(paint(K.tube([hang, hang + Vector((0, 0, -1.4))], 0.025, 4, "charmthread"), S.flat(GOLD)))
        ch = star4((0, 0), 0.34, 0)
        cob = S.glow_obj(ch, "charm")
        cob.matrix_world = Matrix.Translation(hang + Vector((0, 0, -1.7))) @ Matrix.Rotation(math.pi / 2, 4, "X")
        gold.append(cob)
    for i in (8, 12, 16):
        p = arc[i]
        box(Vector((p.x, p.y, p.z)), (1.6, 1.6, 1.6))
    # moon lilies round the dais foot (tiny pearl cups on stems)
    for i in range(14):
        t = 2 * math.pi * (i + rr.random() * 0.5) / 14
        if abs(math.sin(t) + 1) < 0.25:
            continue  # leave the moonbeam home (along 46, south of the well) clear
        r = DAIS[0] + 0.9 + rr.random() * 0.8
        p = polar(r, t)
        stem = K.tube([p, p + Vector((0.05, 0.05, 0.5))], 0.04, 4, "stem")
        stone.append(paint(stem, S.flat(MOSS)))
        cup = S.lathe([(0.02, 0.0), (0.16, 0.08), (0.24, 0.22), (0.2, 0.26)], 6, None, at=p + Vector((0.05, 0.05, 0.48)), name="lily")
        pearl.append(paint(cup, S.flat((1, 1, 1))))
        for k in range(3):
            lt = t + k * 2.1
            leaf = bmesh.new()
            b0 = p
            tip = p + Vector((math.cos(lt) * 0.55, math.sin(lt) * 0.55, 0.06))
            sideV = Vector((-math.sin(lt), math.cos(lt), 0)) * 0.14
            leaf.faces.new((leaf.verts.new(b0 + Vector((0, 0, 0.03))), leaf.verts.new((b0 + tip) / 2 + sideV + Vector((0, 0, 0.08))), leaf.verts.new(tip), leaf.verts.new((b0 + tip) / 2 - sideV + Vector((0, 0, 0.08)))))
            stone.append(S.obj(up_faces(leaf), "lilyleaf", S.flat(MOSS_L)))
    anchors["Perch"] = A(CX, CA, 6.0)
    anchors["Lantern"] = A(CX, CA, 6.0)
    anchors["Arena"] = A(CX, CA, 0.0)


# ---------------------------------------------------------------------------------------------------------------
# the colonnade: 20 Ionic columns on a stylobate ring, five broken, the architrave only where neighbours stand;
# silk swags between the survivors

def fluted_shaft(at, z0, z1, r_bot, r_top, broken=None, seed=0):
    bm = bmesh.new()
    nseg = 32
    rows = max(3, int((z1 - z0) / 0.9))
    rings = []
    for j in range(rows + 1):
        z = z0 + (z1 - z0) * j / rows
        u = j / rows
        rad = r_bot + (r_top - r_bot) * u + 0.05 * math.sin(math.pi * u)  # entasis
        ring = []
        for i in range(nseg):
            t = 2 * math.pi * i / nseg
            fl = 0.93 if i % 2 else 1.0
            zz = z
            if broken and j == rows:
                zz = z + broken * noise.noise(Vector((math.cos(t) * 1.3, math.sin(t) * 1.3, seed))) - broken * 0.3 * (i % 3 == 0)
            ring.append(bm.verts.new((at.x + math.cos(t) * rad * fl, at.y + math.sin(t) * rad * fl, zz)))
        rings.append(ring)
    for j in range(rows):
        for i in range(nseg):
            k = (i + 1) % nseg
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    bm.faces.new(rings[-1])
    bm.faces.new(list(reversed(rings[0])))
    return fin(bm, "shaft", MARBLE_P)


def column(t, broken_h=None, seed=0):
    p = polar(COL_R, t)
    zb = STYLO[2]
    yaw = -t  # polar() angles are room angles; Blender's y runs the other way
    pl = S.boxo(Vector((-1.5, -1.5, zb)), Vector((1.5, 1.5, zb + 0.55)), MARBLE_P, 0.05, "plinth")
    stone.append(S.place(pl, p, yaw))
    stone.append(S.lathe([(1.42, zb + 0.55), (1.42, zb + 0.75), (1.26, zb + 0.88), (1.34, zb + 1.05), (1.2, zb + 1.18), (0.0, zb + 1.18)], 28, MARBLE_P, at=Vector((p.x, p.y, 0)), name="base"))
    top = zb + 15.0 if broken_h is None else zb + broken_h
    stone.append(fluted_shaft(Vector((p.x, p.y, 0)), zb + 1.18, top, 1.12, 0.96, 0.6 if broken_h else None, seed))
    sq = 1.0 * 2 * 0.707
    box(Vector((p.x, p.y, zb + 0.55 / 2)), (3.0, 3.0, 0.55), yaw)
    box(Vector((p.x, p.y, (zb + 0.55 + top) / 2)), (sq + 0.2, sq + 0.2, top - zb - 0.55), yaw)
    if broken_h is None:
        # necking ring, echinus, volutes, abacus
        stone.append(S.lathe([(0.98, top - 0.3), (1.08, top - 0.2), (0.98, top - 0.1)], 28, GOLD_P, at=Vector((p.x, p.y, 0)), name="neck", closed=True))
        stone.append(S.lathe([(0.98, top), (1.4, top + 0.35), (1.5, top + 0.62), (0.0, top + 0.62)], 28, MARBLE_P, at=Vector((p.x, p.y, 0)), name="echinus"))
        for sd in (-1, 1):
            # the volutes: a scroll each side, facing in and out of the ring
            tang = Vector((-math.sin(yaw), math.cos(yaw), 0))
            radv = Vector((math.cos(yaw), math.sin(yaw), 0))
            cc = Vector((p.x, p.y, top + 0.45)) + tang * sd * 1.35
            spiral = []
            for i in range(22):
                u = i / 21
                ang = 4.2 * math.pi * u
                rad = 0.5 * (1 - 0.8 * u)
                spiral.append(cc + tang * sd * math.cos(ang) * rad + Vector((0, 0, math.sin(ang) * rad)))
            vol = K.tube(spiral, lambda u: 0.16 * (1 - 0.6 * u), 6, "volute")
            # stretch it through the capital (both faces of the ring)
            bm = bmesh.new()
            bm.from_mesh(vol.data)
            bmesh.ops.scale(bm, vec=(1, 1, 1), verts=bm.verts)
            bm.to_mesh(vol.data)
            stone.append(paint(vol, GOLD_P))
            barrel = K.tube([cc - radv * 1.3, cc + radv * 1.3], 0.34, 10, "barrel")
            stone.append(paint(barrel, MARBLE_P))
        ab = S.boxo(Vector((-1.6, -1.6, top + 0.62)), Vector((1.6, 1.6, top + 1.05)), MARBLE_P, 0.05, "abacus")
        stone.append(S.place(ab, p, yaw))
    else:
        # the fallen drums: two or three lying outward of the ring, near the wall
        for k in range(2 + seed % 2):
            out = COL_R + 4.5 + k * 2.6
            tt = t + (rr.random() - 0.5) * 0.08
            q = polar(out, tt)
            L = 2.0 + rr.random() * 0.8
            yawd = tt + math.pi / 2 + (rr.random() - 0.5) * 0.9
            d = Vector((math.cos(yawd), math.sin(yawd), 0))
            drum = K.tube([Vector((q.x, q.y, 1.0)) - d * L / 2, Vector((q.x, q.y, 1.0)) + d * L / 2], 1.0, 16, "drum")
            stone.append(paint(drum, MARBLE_P))
            box(Vector((q.x, q.y, 0.7)), (L, 1.4, 1.4), yawd)
        for k in range(5):
            q = polar(COL_R + 2.2 + rr.random() * 2.5, t + (rr.random() - 0.5) * 0.1)
            stone.append(chunk(Vector((q.x, q.y, 0)), 0.35 + rr.random() * 0.45, seed * 10 + k))
    return top


def chunk(at, r, seed):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=1.0)
    for v in bm.verts:
        p = v.co
        k = noise.noise(p * 1.4 + Vector((seed * 1.3, seed * 0.7, 0)))
        v.co = Vector((p.x * r * (1 + 0.3 * k), p.y * r * (1 + 0.3 * k), (p.z * 0.45 + 0.4) * r * (1 + 0.2 * k)))
    ob = S.obj(bm, "rubble", MARBLE_P)
    ob.location = at
    return ob


def colonnade():
    c = A(CX, CA, 0)
    r0, r1, h = STYLO
    # the stylobate: one low moulded ring, gold line on its outer edge
    stone.append(S.lathe([(r0, -0.2), (r0, h - 0.06), (r0 + 0.08, h), (r1 - 0.08, h), (r1, h - 0.06), (r1, -0.2)], 120, MARBLE_P, at=c, name="stylobate", closed=True))
    stone.append(S.obj(ring_strip(r1 - 0.25, 0.18, h + 0.01), "stylogold", GOLD_P))
    n = 60
    for i in range(n):
        t = 2 * math.pi * (i + 0.5) / n
        chord = 2 * r0 * math.sin(math.pi / n)
        p = polar((r0 + r1) / 2, t)
        box(Vector((p.x, p.y, h / 2)), (r1 - r0 - 0.2, chord, h), -t)
    ncol = 20
    broken = {2: 7.0, 6: 4.2, 9: 10.5, 13: 5.6, 17: 8.4}
    standing = []
    for i in range(ncol):
        t = math.radians(9 + 18 * i)
        top = column(t, broken.get(i), seed=i)
        standing.append(i not in broken)
    # the entablature over each pair of neighbours that both stand: architrave, a gold frieze line, a cornice
    zt = STYLO[2] + 15.0 + 1.05
    for i in range(ncol):
        j = (i + 1) % ncol
        if not (standing[i] and standing[j]):
            continue
        a0, a1 = math.radians(9 + 18 * i), math.radians(9 + 18 * (i + 1))
        stone.append(S.sector(c.x, c.y, COL_R - 1.45, COL_R + 1.45, -a1, -a0, zt, zt + 1.3, MARBLE_P, 0.04, 10, "architrave"))
        stone.append(S.sector(c.x, c.y, COL_R - 1.5, COL_R - 1.42, -a1, -a0, zt + 0.5, zt + 0.7, GOLD_P, 0.0, 10, "frieze"))
        stone.append(S.sector(c.x, c.y, COL_R - 1.8, COL_R + 1.8, -a1 - 0.012, -a0 + 0.012, zt + 1.3, zt + 1.8, MARBLE_P, 0.04, 10, "cornice"))
        # dentils under the cornice, inner face
        for k in range(10):
            am = a0 + (a1 - a0) * (k + 0.5) / 10
            q = polar(COL_R - 1.62, am)
            d = S.boxo(Vector((-0.18, -0.15, zt + 1.12)), Vector((0.18, 0.15, zt + 1.3)), MARBLE_P, 0.0, "dentil")
            stone.append(S.place(d, q, -am))
        silk_swag(a0, a1, zt, i)
    anchors["ColTop"] = A(0, 0, zt + 1.8)


def silk_swag(a0, a1, zt, seed):
    """Cocoon silk hanging in a swag between two column tops, folded, with a violet glowing thread at its hem."""
    if seed % 3 == 1:
        return
    rows, cols = 6, 22
    rnd = random.Random(seed)
    drop = 2.6 + rnd.random() * 2.2
    pin0, pin1 = a0 + 0.035, a1 - 0.035
    grid = []
    for j in range(rows + 1):
        v = j / rows
        row = []
        for i in range(cols + 1):
            u = i / cols
            ang = pin0 + (pin1 - pin0) * u
            sag = drop * math.sin(math.pi * u) ** 0.9
            z = zt - 0.1 - v * (0.4 + sag)
            fold = 0.22 * math.sin(u * 26 + seed) * v
            row.append(polar(COL_R - 1.7 - fold, ang, z))
        grid.append(row)
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in grid]
    vs2 = [[bm.verts.new(p + (A(CX, CA, p.z) - p).normalized() * -0.04) for p in row] for row in grid]
    for j in range(rows):
        for i in range(cols):
            bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
            bm.faces.new((vs2[j][i], vs2[j + 1][i], vs2[j + 1][i + 1], vs2[j][i + 1]))

    def silk_paint(p, n, fi, mi):
        k = 0.5 + 0.5 * math.sin(p.z * 3 + p.x * 0.7)
        return N.mix(SILK_S, SILK, 0.55 + 0.4 * k)
    stone.append(S.obj(bm, "silk", silk_paint))
    # dew on the hem: small glowing beads, not a line (a line read as lightning, rev 2)
    for i in range(2, cols - 1, 3):
        bead = bmesh.new()
        bmesh.ops.create_icosphere(bead, subdivisions=1, radius=0.09 + 0.04 * (i % 2))
        bob = S.glow_obj(bead, "dew")
        bob.location = grid[-1][i] + Vector((0, 0, -0.12))
        pearl.append(bob)


# ---------------------------------------------------------------------------------------------------------------
# the walls: plinth, pilasters, lancet windows of lilac glass with moth tracery, the cornice; the door south and
# the Hollow Moon relief north

def lancet(cx, z0, span, spring, rise):
    """A window outline [(x, z)] from the left sill corner round the pointed head to the right sill corner."""
    arch = S.pointed_arch(span, spring, rise, 10)
    return [(cx - span / 2, z0)] + [(cx + x, z0 + z) for (x, z) in arch] + [(cx + span / 2, z0)]


def wall_face(side):
    """side: 'E', 'W', 'N', 'S'. Builds one wall in local coordinates (u along the wall, 0..112 wide, inner face at
    w=0, w<0 into the wall) and places it."""
    L = 2 * HALF
    parts = []
    windows = []
    door = side == "S"
    # the wall mass
    if door:
        hw = DOOR_W / 2
        parts.append(S.boxo(Vector((-HALF - WALL_T, -WALL_T, 0)), Vector((-hw - 0.8, 0, WALL_H + 6)), MARBLE_P, 0.0, "wall"))
        parts.append(S.boxo(Vector((hw + 0.8, -WALL_T, 0)), Vector((HALF + WALL_T, 0, WALL_H + 6)), MARBLE_P, 0.0, "wall"))
        arch = S.pointed_arch(DOOR_W + 1.6, DOOR_SPRING, DOOR_RISE + 0.6, 10)
        for sd in (-1, 1):
            half = [(x, z) for (x, z) in arch if sd * x >= -1e-6]
            pts = [(sd * (hw + 0.8), 0.0), (sd * (hw + 0.8), WALL_H + 6)] if sd < 0 else [(sd * (hw + 0.8), WALL_H + 6), (sd * (hw + 0.8), 0.0)]
            # the spandrel: from the jamb top up to the wall top and along to the middle, down the arch
            if sd < 0:
                outline = [(-(hw + 0.8), DOOR_SPRING), (-(hw + 0.8), WALL_H + 6), (0.0, WALL_H + 6)] + [(x, z) for (x, z) in reversed(half)]
            else:
                outline = [(0.0, WALL_H + 6), (hw + 0.8, WALL_H + 6), (hw + 0.8, DOOR_SPRING)] + [(x, z) for (x, z) in half]
            bm = bmesh.new()
            S.prism(bm, [Vector((x, -WALL_T, z)) for (x, z) in outline], [Vector((x, 0, z)) for (x, z) in outline])
            parts.append(fin(bm, "spandrel", MARBLE_P))
        # the door frame: a moulding round the arch, a gold keystone with a pearl crescent
        door_arch = [Vector((x, 0.15, z)) for (x, z) in [(-(hw + 0.4), 0.0)] + [(x * (DOOR_W + 0.8) / (DOOR_W + 1.6), z) for (x, z) in arch] + [((hw + 0.4), 0.0)]]
        parts.append(paint(K.tube(door_arch, 0.4, 6, "doorframe"), MARBLE_P))
        kz = DOOR_SPRING + DOOR_RISE + 0.6
        parts.append(S.boxo(Vector((-0.7, 0.0, kz - 0.9)), Vector((0.7, 0.55, kz + 0.9)), GOLD_P, 0.05, "keystone"))
        cr = [Vector((math.cos(math.radians(a)) * 0.45, 0.58, kz + math.sin(math.radians(a)) * 0.45)) for a in range(100, 261, 16)]
        windows.append(("pearl", K.tube(cr, 0.09, 5, "keycres")))
    else:
        parts.append(S.boxo(Vector((-HALF - WALL_T, -WALL_T, 0)), Vector((HALF + WALL_T, 0, WALL_H + 6)), MARBLE_P, 0.0, "wall"))
    # plinth course and the cornice band
    def run(z0, z1, depth, painter, name, bev=0.04):
        if door:
            hw = DOOR_W / 2 + 0.8
            parts.append(S.boxo(Vector((-HALF, 0, z0)), Vector((-hw, depth, z1)), painter, bev, name))
            parts.append(S.boxo(Vector((hw, 0, z0)), Vector((HALF, depth, z1)), painter, bev, name))
        else:
            parts.append(S.boxo(Vector((-HALF, 0, z0)), Vector((HALF, depth, z1)), painter, bev, name))
    run(0.0, 1.1, 0.5, MARBLE_P, "plinthcourse")
    run(1.1, 1.25, 0.35, GOLD_P, "plinthgold", 0.0)
    run(WALL_H - 1.2, WALL_H - 0.4, 0.55, MARBLE_P, "stringcourse")
    run(WALL_H - 0.4, WALL_H, 0.9, MARBLE_P, "cornice")
    run(WALL_H - 0.9, WALL_H - 0.75, 0.6, GOLD_P, "cornicegold", 0.0)
    # above the cornice: the frieze band up to the vault, midnight blue with gold stars
    run(WALL_H, VAULT_Z, 0.05, VAULT_P, "frieze", 0.0)
    # pilasters every 16 studs, and a lancet window in each bay (not over the door, not behind the relief)
    for k in range(8):
        u = -HALF + 16 * k
        if door and abs(u) < DOOR_W / 2 + 2:
            continue
        parts.append(S.boxo(Vector((u - 0.9, 0, 1.1)), Vector((u + 0.9, 0.6, WALL_H - 1.2)), MARBLE_P, 0.05, "pilaster"))
        parts.append(S.boxo(Vector((u - 1.15, 0, WALL_H - 2.2)), Vector((u + 1.15, 0.75, WALL_H - 1.2)), MARBLE_P, 0.05, "pilastercap"))
        parts.append(S.boxo(Vector((u - 1.15, 0, 1.1)), Vector((u + 1.15, 0.75, 1.9)), MARBLE_P, 0.05, "pilasterbase"))
    for k in range(7):
        u = -HALF + 8 + 16 * k
        if door and abs(u) < 12:
            continue
        if side == "N" and abs(u) < 12:
            continue
        span, spring, rise, z0 = 4.6, 8.0, 4.4, 5.0
        out = lancet(u, z0, span, spring, rise)
        # the recess (dark reveal), the glass, the frame moulding, the tracery
        rev = bmesh.new()
        S.prism(rev, [Vector((x, 0.0, z)) for (x, z) in out], [Vector((x, 0.06, z)) for (x, z) in out])
        parts.append(fin(rev, "reveal", S.flat(N.rgb(36, 32, 70))))
        frame = [Vector((x, 0.18, z)) for (x, z) in out] + [Vector((out[0][0], 0.18, out[0][1]))]
        parts.append(paint(K.tube(frame, 0.32, 6, "winframe"), MARBLE_P))
        glass = bmesh.new()
        inset = lancet(u, z0 + 0.1, span - 0.5, spring - 0.1, rise - 0.3)
        gv = [glass.verts.new(Vector((x, 0.1, z))) for (x, z) in inset]
        gf = glass.faces.new(gv)
        glass.normal_update()
        if gf.normal.y < 0:
            gf.normal_flip()
        bmesh.ops.triangulate(glass, faces=glass.faces)
        windows.append(("violet", S.obj(glass, "glass", S.flat((1, 1, 1)))))
        # leading: thin dark cames across the glass every 1.3 studs, so it reads as stained glass, not a light box
        for zz in [z0 + 0.9 + 1.3 * q for q in range(int(spring / 1.3) + 2)]:
            if zz > z0 + spring + rise - 1.6:
                break
            parts.append(S.boxo(Vector((u - span / 2, 0.12, zz - 0.05)), Vector((u + span / 2, 0.16, zz + 0.05)), S.flat(N.rgb(40, 34, 70)), 0.0, "came"))
        for xx in (u - span / 4, u + span / 4):
            parts.append(S.boxo(Vector((xx - 0.05, 0.12, z0)), Vector((xx + 0.05, 0.16, z0 + spring)), S.flat(N.rgb(40, 34, 70)), 0.0, "came"))
        # tracery: a mullion, a transom, and the moth - two wing loops meeting at a body bar, a ring above
        trac = []
        trac.append([Vector((u, 0.2, z0)), Vector((u, 0.2, z0 + spring + 0.6))])
        trac.append([Vector((u - span / 2 + 0.25, 0.2, z0 + 3.0)), Vector((u + span / 2 - 0.25, 0.2, z0 + 3.0))])
        for sd in (-1, 1):
            loop = []
            for i in range(13):
                a = 2 * math.pi * i / 12
                loop.append(Vector((u + sd * (0.95 + 0.85 * math.cos(a)), 0.2, z0 + spring + 0.3 + 1.1 * math.sin(a) + 0.35 * math.cos(a) * sd * 0)))
            trac.append(loop)
        ring = [Vector((u + 0.62 * math.cos(2 * math.pi * i / 12), 0.2, z0 + spring + rise - 1.3 + 0.62 * math.sin(2 * math.pi * i / 12))) for i in range(13)]
        trac.append(ring)
        for pts in trac:
            parts.append(paint(K.tube(pts, 0.12, 5, "tracery"), MARBLE_P))
        # a gold crescent on the sill
        parts.append(S.boxo(Vector((u - span / 2 - 0.4, 0.0, z0 - 0.35)), Vector((u + span / 2 + 0.4, 0.55, z0)), MARBLE_P, 0.04, "sill"))
        lamps.append(("window", u, z0 + 6))
    if side == "N":
        hollow_moon(parts, windows)
    return parts, windows


def hollow_moon(parts, windows):
    """The north wall's emblem: a great moon disc with a crescent bite (the Hollow Moon), rays round it, an altar."""
    cz = 13.0
    R = 7.0
    disc = S.lathe([(R, 0.0), (R, 0.5), (R - 0.3, 0.8), (0.0, 0.8)], 48, MARBLE_P, name="moondisc")
    disc.matrix_world = Matrix.Translation(Vector((0, 0, cz))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    parts.append(disc)
    bite = S.lathe([(R * 0.86, 0.0), (R * 0.86, 0.95), (0.0, 0.95)], 40, S.flat(N.rgb(28, 28, 68)), name="moonbite")
    bite.matrix_world = Matrix.Translation(Vector((2.6, 0, cz + 1.2))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
    parts.append(bite)
    # stars in the dark of the bite (the swallowed sky, rev 2)
    for (sx, sz, sr) in ((2.0, 2.5, 0.42), (4.2, -0.6, 0.3), (1.0, -2.4, 0.36), (3.4, 3.8, 0.22), (5.0, 1.6, 0.26), (-0.6, 0.8, 0.3)):
        st_ = star4((0, 0), sr, 0)
        sob = S.glow_obj(st_, "bitestar")
        sob.matrix_world = Matrix.Translation(Vector((sx + 0.0, 0.98, cz + 1.2 + sz))) @ Matrix.Rotation(-math.pi / 2, 4, "X")
        windows.append(("gold", sob))
    # the lit rim of the crescent: pearl along the disc's edge where the bite leaves it
    rim = []
    for i in range(33):
        a = math.radians(70 + 220 * i / 32)
        rim.append(Vector((math.cos(a) * (R - 0.15), 0.85, cz + math.sin(a) * (R - 0.15))))
    windows.append(("pearl", K.tube(rim, lambda t: 0.06 + 0.18 * math.sin(math.pi * t), 6, "moonrim")))
    for i in range(16):
        a = 2 * math.pi * i / 16
        L = 2.2 if i % 2 == 0 else 1.3
        p0 = Vector((math.cos(a) * (R + 0.6), 0.2, cz + math.sin(a) * (R + 0.6)))
        p1 = Vector((math.cos(a) * (R + 0.6 + L), 0.2, cz + math.sin(a) * (R + 0.6 + L)))
        parts.append(paint(K.tube([p0, p1], lambda t: 0.22 * (1 - t) + 0.03, 4, "ray"), GOLD_P))
    # the altar: a moulded table under the moon with two crescent candlesticks (warm flames)
    parts.append(S.boxo(Vector((-4.2, 0.0, 0.0)), Vector((4.2, 2.6, 0.5)), MARBLE_P, 0.05, "altarbase"))
    parts.append(S.boxo(Vector((-3.6, 0.2, 0.5)), Vector((3.6, 2.2, 2.6)), MARBLE_P, 0.05, "altar"))
    parts.append(S.boxo(Vector((-4.0, 0.0, 2.6)), Vector((4.0, 2.5, 3.0)), MARBLE_P, 0.05, "altartop"))
    parts.append(S.boxo(Vector((-3.7, 2.21, 1.3)), Vector((3.7, 2.26, 1.45)), GOLD_P, 0.0, "altargold"))
    for sd in (-1, 1):
        parts.append(S.lathe([(0.35, 3.0), (0.2, 3.2), (0.12, 4.0), (0.28, 4.2), (0.0, 4.25)], 10, GOLD_P, at=Vector((sd * 3.0, 1.3, 0)), name="candlestick"))
        fl = S.lathe([(0.02, 4.25), (0.14, 4.45), (0.08, 4.75), (0.0, 4.95)], 8, None, at=Vector((sd * 3.0, 1.3, 0)), name="flame")
        windows.append(("warm", fl))
    lamps.append(("altar", 0.0, 4.6))


def walls():
    # E: inner face at x = +56 facing -x; local u runs along +along; place by matrices
    specs = {
        "S": (Matrix.Translation(A(0, 0, 0)) @ Matrix.Rotation(math.pi, 4, "Z"), (0, 0)),
        "N": (Matrix.Translation(A(0, 112, 0)), (0, 112)),
        "E": (Matrix.Translation(A(HALF, 56, 0)) @ Matrix.Rotation(math.pi / 2, 4, "Z"), (HALF, 56)),
        "W": (Matrix.Translation(A(-HALF, 56, 0)) @ Matrix.Rotation(-math.pi / 2, 4, "Z"), (-HALF, 56)),
    }
    for side, (M, _) in specs.items():
        # local frame: x along the wall, y = into the room (+), z up. Blender A(x, along) = (x, -along); at the north
        # wall the room lies toward -along = +y, so the north wall's local +y must map to -Blender y: flip.
        flip = Matrix.Identity(4)
        parts, wins = wall_face(side)
        for ob in parts:
            ob.matrix_world = M @ flip @ ob.matrix_world
            stone.append(ob)
        for kind, ob in wins:
            ob.matrix_world = M @ flip @ ob.matrix_world
            paint(ob, S.flat((1, 1, 1)))
            {"violet": violet, "pearl": pearl, "warm": warm, "gold": gold}[kind].append(ob)
    # collision: the four walls (door gap south), the plinth course as part of the wall's thickness
    hw = DOOR_W / 2 + 0.8
    t = WALL_T + 0.5
    boxat(0, 112 + WALL_T / 2 - 0.5, 0, 2 * HALF + 2 * WALL_T, t, WALL_H + 6)
    boxat(HALF + WALL_T / 2 - 0.5, 56, 0, t, 112 + 2 * WALL_T, WALL_H + 6)
    boxat(-HALF - WALL_T / 2 + 0.5, 56, 0, t, 112 + 2 * WALL_T, WALL_H + 6)
    for sd in (-1, 1):
        x0, x1 = hw, HALF + WALL_T
        boxat(sd * (x0 + x1) / 2, -WALL_T / 2 + 0.5, 0, x1 - x0, t, WALL_H + 6)
    boxat(0, -WALL_T / 2 + 0.5, DOOR_SPRING + DOOR_RISE + 0.8, 2 * hw, t, WALL_H + 6)
    # the altar
    boxat(0, 112 - 1.3, 0, 8.4, 2.6, 3.0)


# ---------------------------------------------------------------------------------------------------------------
# the vault: a flat ceiling painted as the night sky (gold stars, two constellations - the moth and the crescent),
# eight ribs from the walls to the oculus ring, cocoon lanterns hanging on silk round the oculus

def vault():
    c = A(CX, CA, 0)
    bm = bmesh.new()
    step = 4.0
    n = int(2 * HALF / step)
    for i in range(n):
        for j in range(n):
            x0, x1 = -HALF + step * i, -HALF + step * (i + 1)
            a0, a1 = step * j, step * (j + 1)
            dmin = min(math.hypot(x - CX, a - CA) for x in (x0, x1) for a in (a0, a1))
            if dmin < OCULUS_R + 1.5:
                continue
            S.quad(bm, A(x0, a0, VAULT_Z), A(x0, a1, VAULT_Z), A(x1, a1, VAULT_Z), A(x1, a0, VAULT_Z))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.01)
    ceil = S.obj(down_faces(bm), "vault", VAULT_P)
    stone.append(ceil)
    # the oculus ring: a heavy moulded torus, a gold lip, a pearl rune band on its underside
    stone.append(S.lathe([(OCULUS_R - 0.6, VAULT_Z - 1.6), (OCULUS_R + 4.0, VAULT_Z - 1.6), (OCULUS_R + 5.6, VAULT_Z - 0.2), (OCULUS_R + 5.6, VAULT_Z + 1.2),
                          (OCULUS_R - 0.6, VAULT_Z + 1.2), (OCULUS_R - 1.0, VAULT_Z - 0.4)], 96, MARBLE_P, at=c, name="oculus", closed=True))
    stone.append(S.lathe([(OCULUS_R - 1.02, VAULT_Z - 0.6), (OCULUS_R - 1.2, VAULT_Z - 0.4), (OCULUS_R - 1.02, VAULT_Z - 0.2)], 96, GOLD_P, at=c, name="oculusgold", closed=True))
    for k in range(48):
        a0 = 2 * math.pi * k / 48
        if k % 4 == 3:
            continue
        pearl.append(S.glow_obj(ring_strip(OCULUS_R + 1.6, 0.35, VAULT_Z - 1.62, a0, a0 + 2 * math.pi / 48 * 0.7, down=True), "rune"))
    # the stars: scattered, a few bright ones as four-point stars
    rs = random.Random(9)
    for k in range(140):
        x = -HALF + 2 + rs.random() * (2 * HALF - 4)
        a = 2 + rs.random() * (112 - 4)
        if math.hypot(x - CX, a - CA) < OCULUS_R + 6.5:
            continue
        if rs.random() < 0.12:
            gold.append(S.glow_obj(star4((x, a), 0.55 + rs.random() * 0.4, VAULT_Z - 0.03, down=True), "bigstar"))
        else:
            s = bmesh.new()
            rad = 0.1 + rs.random() * 0.18
            vs = [s.verts.new(A(x + math.cos(2 * math.pi * i / 6) * rad, a + math.sin(2 * math.pi * i / 6) * rad, VAULT_Z - 0.03)) for i in range(6)]
            s.faces.new(vs)
            gold.append(S.glow_obj(down_faces(s), "star"))
    # constellations: the moth (south-east) and the crescent (north-west), stars joined by fine gold lines
    for pts in ([(30, 14), (36, 10), (44, 12), (40, 18), (36, 10), (34, 4), (30, 14), (24, 10)],
                [(-44, 98), (-38, 104), (-30, 106), (-24, 102), (-30, 100), (-36, 96), (-44, 98)]):
        stone.append(S.obj(down_faces(flat_line(pts, 0.1, VAULT_Z - 0.035)), "constline", S.flat(GOLD)))
        for (x, a) in pts:
            gold.append(S.glow_obj(star4((x, a), 0.7, VAULT_Z - 0.04, down=True), "conststar"))
    # the ribs: from the four corners and four wall middles, springing at the cornice, curving up to the oculus
    for k in range(8):
        t = math.pi / 4 * k
        if k % 2 == 0:
            r_wall = HALF
        else:
            r_wall = HALF * math.sqrt(2) - 1.0
        pts = []
        for i in range(13):
            u = i / 12
            r = r_wall + (OCULUS_R + 5.0 - r_wall) * u
            z = WALL_H + (VAULT_Z - 0.6 - WALL_H) * math.sin(u * math.pi / 2)
            pts.append(polar(r, t, z))
        stone.append(paint(K.tube(pts, 0.7, 6, "rib", flat=0.6), MARBLE_P))
        gl = [p + Vector((0, 0, -0.55)) for p in pts]
        stone.append(paint(K.tube(gl, 0.12, 4, "ribgold"), GOLD_P))
    # cocoon lanterns on silk threads, round the oculus, high above the fight (bottoms at z >= 19.5)
    for k in range(10):
        t = 2 * math.pi * (k + 0.3) / 10
        r = OCULUS_R + 2.0 + (k % 3) * 1.4
        top = polar(r, t, VAULT_Z - 1.6)
        bot_z = 20.0 + (k % 4) * 1.2
        p = polar(r, t, bot_z)
        thread = K.tube([top, (top + p) / 2 + Vector((0.2, 0.1, 0)), p + Vector((0, 0, 1.2))], 0.03, 4, "thread")
        stone.append(paint(thread, S.flat(SILK)))
        pod = S.lathe([(0.02, -1.2), (0.45, -0.9), (0.62, -0.2), (0.55, 0.6), (0.25, 1.1), (0.02, 1.25)], 10, None, at=p, name="cocoon")
        warm.append(paint(pod, S.flat((1, 1, 1))))
        for w in range(6):
            a = 2 * math.pi * w / 6
            wrap = [p + Vector((math.cos(a + z * 0.9) * (0.66 - 0.18 * abs(z)), math.sin(a + z * 0.9) * (0.66 - 0.18 * abs(z)), z * 0.9)) for z in [(-1.1 + 2.2 * i / 8) for i in range(9)]]
            stone.append(paint(K.tube(wrap, 0.04, 4, "wrap"), S.flat(SILK_S)))
        anchors["Lamp%d" % (k + 1)] = p
        lamps.append(("pod", p))
    anchors["Oculus"] = A(CX, CA, VAULT_Z - 1.0)


# ---------------------------------------------------------------------------------------------------------------
# the corners: stone moth wings planted in rubble (north), rubble and a broken column by the door (south); ivy down
# the walls; silver grass in the outer joints

def stone_wing(x, a, yaw, scale, seed):
    """A colossal statue's broken wing standing upright, planted in rubble: a curved wing slab with carved veins
    (gold) and an eyespot ring."""
    # rev 2: a moth's forewing, not a slab - the costa sweeps up to a hooked apex, the outer margin is scalloped,
    # the root is a jagged break where it left the statue's body
    # rev 3: a moth forewing is a triangle - root, a hooked apex up the costa, and the tornus far out along the
    # inner margin; the outer margin between apex and tornus bows out and is scalloped
    costa = [(0.3, 0.5), (0.9, 2.8), (1.8, 5.2), (3.0, 7.4), (4.4, 9.0), (5.8, 10.0), (6.6, 10.1)]
    margin = []
    for i in range(11):
        u = i / 10
        bx = 6.6 + 3.2 * u + 1.2 * math.sin(math.pi * u)
        bz = 10.1 - 7.6 * u
        sc_ = 0.3 * abs(math.sin(u * math.pi * 6))
        margin.append((bx - sc_ * 0.5, bz - sc_ * 0.3))
    inner = [(8.0, 1.6), (5.6, 0.7), (3.4, 0.2)]
    root_break = [(2.0, -0.1), (1.5, 0.35), (1.0, -0.05), (0.5, 0.3)]
    outline = costa + margin + inner + root_break
    pts = [(s * scale, f * scale) for (s, f) in outline]
    bm = bmesh.new()
    S.prism(bm, [Vector((s, -0.35, f)) for (s, f) in pts], [Vector((s, 0.35, f)) for (s, f) in pts])
    for f_ in list(bm.faces):
        if len(f_.verts) > 4:
            bmesh.ops.triangulate(bm, faces=[f_], quad_method="BEAUTY", ngon_method="EAR_CLIP")
    ob = fin(bm, "stonewing", MARBLE_P)
    M = Matrix.Translation(A(x, a, -0.6)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(-0.1, 4, "Y")
    ob.matrix_world = M
    stone.append(ob)
    for sd in (-1, 1):
        for vein in ([(0.8, 0.9), (3.0, 5.0), (6.0, 8.8)], [(1.2, 0.6), (5.0, 2.6), (9.0, 4.6)], [(1.0, 0.8), (4.6, 4.0), (8.6, 7.0)]):
            vp = [M @ Vector((s * scale, sd * 0.37, f * scale)) for (s, f) in vein]
            stone.append(paint(K.tube(vp, 0.08, 4, "wingvein"), GOLD_P))
        ring = [M @ Vector(((5.6 + 1.1 * math.cos(2 * math.pi * i / 16)) * scale, sd * 0.38, (5.2 + 1.1 * math.sin(2 * math.pi * i / 16)) * scale)) for i in range(17)]
        stone.append(paint(K.tube(ring, 0.1, 4, "wingeye"), GOLD_P))
        cres = [M @ Vector(((5.6 + 0.55 * math.cos(math.radians(a_))) * scale, sd * 0.4, (5.2 + 0.55 * math.sin(math.radians(a_))) * scale)) for a_ in range(30, 151, 15)]
        pearl.append(paint(K.tube(cres, 0.09, 4, "wingcres"), S.flat((1, 1, 1))))
    # collision: three boxes stepping up the slab's lean (a sloped slab, boxes inside it)
    for (s0, s1, f1) in ((0.5, 8.5, 2.4), (2.0, 9.4, 5.6), (3.6, 8.6, 9.0)):
        mid = M @ Vector(((s0 + s1) / 2 * scale, 0, f1 * scale / 2))
        box(Vector((mid.x, mid.y, f1 * scale / 2 - 0.3)), ((s1 - s0) * scale * 0.8, 0.8, f1 * scale - 0.6), yaw)
    for k in range(7):
        q = M @ Vector((rr.random() * 6 * scale, (rr.random() - 0.5) * 3, 0))
        stone.append(chunk(Vector((q.x, q.y, 0)), 0.4 + rr.random() * 0.6, seed * 7 + k))


def corners():
    stone_wing(-47.0, 104.0, math.radians(-30), 1.0, 1)
    stone_wing(47.0, 104.0, math.radians(210), 1.0, 2)
    # by the door: rubble heaps, a stump
    for sd in (-1, 1):
        for k in range(9):
            x = sd * (47 + rr.random() * 6)
            a = 4 + rr.random() * 7
            stone.append(chunk(A(x, a, 0), 0.4 + rr.random() * 0.9, 30 + k + (sd > 0) * 20))
        p = A(sd * 50.0, 8.0, 0)
        stone.append(fluted_shaft(p, 0.0, 3.2, 1.1, 1.05, 0.5, 40 + sd))
        boxat(sd * 50.0, 8.0, 0, 1.5, 1.5, 3.0)
    # ivy down the walls, from the cornice
    rs = random.Random(31)
    for k in range(22):
        side = k % 4
        u = -48 + rs.random() * 96
        if side == 0:
            base, inward = A(u, 112 - 0.95, WALL_H - 0.4), Vector((0, 1, 0))
            if abs(u) < 12:
                continue
        elif side == 1:
            base, inward = A(HALF - 0.95, 56 + u, WALL_H - 0.4), Vector((-1, 0, 0))
        elif side == 2:
            base, inward = A(-HALF + 0.95, 56 + u, WALL_H - 0.4), Vector((1, 0, 0))
        else:
            if abs(u) < 10:
                continue
            base, inward = A(u, 0.95, WALL_H - 0.4), Vector((0, -1, 0))
        Lv = 6 + rs.random() * 9
        pts = []
        for i in range(10):
            z = -Lv * i / 9
            wob = Vector((inward.y, -inward.x, 0)) * 0.6 * math.sin(i * 0.9 + k)
            pts.append(base + Vector((0, 0, z)) + wob + inward * 0.15)
        stone.append(paint(K.tube(pts, 0.06, 4, "ivystem"), S.flat(IVY_S)))
        for i in range(1, 10):
            for sd in (-1, 1):
                p = pts[i]
                along_wall = Vector((inward.y, -inward.x, 0))
                tip = p + along_wall * sd * 0.55 + Vector((0, 0, -0.2)) + inward * 0.1
                sidev = Vector((0, 0, 0.22))
                leaf = bmesh.new()
                leaf.faces.new((leaf.verts.new(p + inward * 0.05), leaf.verts.new((p + tip) / 2 + sidev + inward * 0.12), leaf.verts.new(tip), leaf.verts.new((p + tip) / 2 - sidev + inward * 0.12)))
                lob = S.obj(leaf, "ivyleaf", S.flat(N.mix(IVY, MOSS_L, rs.random() * 0.5)))
                stone.append(lob)
    # silver grass in the joints of the outer paving
    for k in range(70):
        while True:
            x = -HALF + 2 + rs.random() * (2 * HALF - 4)
            a = 2 + rs.random() * 108
            r = math.hypot(x - CX, a - CA)
            if r > STYLO[1] + 1.5 and min(math.hypot(x - bx, a - ba) for (bx, ba) in BRAZIERS) > 6.2 and not (abs(x) < 9 and a < 8):
                break
        tuft = bmesh.new()
        for b in range(7):
            ang = 2 * math.pi * b / 7 + rs.random()
            h = 0.5 + rs.random() * 0.7
            p0 = A(x, a, 0.0)
            p1 = A(x + math.cos(ang) * 0.35, a + math.sin(ang) * 0.35, h)
            sidev = Vector((-math.sin(ang), -math.cos(ang), 0)) * 0.06
            tuft.faces.new((tuft.verts.new(p0 + sidev), tuft.verts.new(p0 - sidev), tuft.verts.new(p1)))
            tuft.faces.new((tuft.verts.new(p0 - sidev), tuft.verts.new(p0 + sidev), tuft.verts.new(p1)))
        stone.append(S.obj(tuft, "grass", S.flat(N.mix(MOSS_L, MARBLE_L, 0.3 + rs.random() * 0.3))))


# ---------------------------------------------------------------------------------------------------------------
# build

import time
for stage in (floor, inlays, moonwell, colonnade, walls, vault, corners):
    t0 = time.time()
    stage()
    print("STAGE %-10s %6.1fs objs %d" % (stage.__name__, time.time() - t0, len(stone)), flush=True)
anchors["Spawn"] = A(0, 6, 0.5)
for i, (x, a) in enumerate(BRAZIERS):
    anchors["Brazier%d" % (i + 1)] = A(x, a, 0)

if "stats" in args:
    agg = {}
    for ob in stone:
        nm = ob.name.split(".")[0]
        n = sum(len(pl.vertices) - 2 for pl in ob.data.polygons)
        a_ = agg.setdefault(nm, [0, 0])
        a_[0] += 1
        a_[1] += n
    tot = sum(v[1] for v in agg.values())
    print("TOTAL TRIS", tot, "glow", sum(sum(len(pl.vertices) - 2 for pl in o.data.polygons) for o in pearl + violet + warm + gold))
    for nm, (cnt, n) in sorted(agg.items(), key=lambda kv: -kv[1][1])[:25]:
        print("STAT %-14s %5d objs %7d tris" % (nm, cnt, n))
    print("BOXES", len(boxes), "LAMPS", len(lamps))

if meshdir:
    S.export_set(meshdir, "SetHeart", stone, {"Pearl": pearl, "Violet": violet, "Warm": warm, "Gold": gold}, boxes, anchors)

if do_render:
    lights = []
    oc = anchors["Oculus"]
    lights.append(((oc.x, oc.y, oc.z + 10), (0.7, 0.8, 1.0), 9000, 14.0))
    lights.append(((oc.x, oc.y, 10), (0.6, 0.7, 1.0), 2200, 6.0))
    for (x, a) in BRAZIERS:
        p = A(x, a, 4.5)
        lights.append(((p.x, p.y, p.z), (1.0, 0.66, 0.38), 900, 1.0))
    for k, l in enumerate(lamps):
        if l[0] == "pod":
            p = l[1]
            lights.append(((p.x, p.y, p.z), (1.0, 0.75, 0.48), 160, 0.6))
    views = [
        ("door", A(0, 3, 4.0), A(0, 60, 5.0)),
        ("high", A(34, 8, 24), A(-4, 62, 0)),
        ("well", A(10, 40, 5.5), A(0, 56, 4.0)),
        ("columns", A(-26, 30, 4.0), A(-40, 58, 9.0)),
        ("relief", A(0, 80, 6.0), A(0, 112, 12.0)),
        ("wing", A(-34, 92, 4.0), A(-47, 104, 4.0)),
        ("window", A(40, 50, 5.0), A(56, 46, 10.0)),
        ("vault", A(0, 30, 3.0), A(-10, 76, 26.0)),
        ("floor", A(-6, 26, 9.0), A(4, 44, 0)),
        ("brazier", A(-26, 12, 5.0), A(-38, 20, 2.0)),
    ]
    sel = [v for v in views if ("only=" + v[0]) in " ".join(args)] or views
    S.render_set(stone, {"pearl": (pearl, (0.86, 0.92, 1.0)), "violet": (violet, (0.42, 0.3, 0.75)), "warm": (warm, (1.0, 0.74, 0.44)), "gold": (gold, (1.0, 0.82, 0.5))},
                 outdir, "heart", sel, lights=lights, world=0.45)
