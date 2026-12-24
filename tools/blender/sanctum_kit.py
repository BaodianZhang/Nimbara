"""Moonwell Sanctum temple kit (DUNGEON.md milestone 2): the pieces every room is built from.

    blender -b -P tools/blender/sanctum_kit.py -- <outdir> <piece> [export.luau]
    pieces: floor, wall, pillar, lantern

Sizes are in studs and fit a 16-stud grid: a floor tile is 16x16, a wall panel 16 wide, pillars stand on the grid
corners. Each piece returns its mesh and the collision boxes FitCheck compares with it.
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bmesh, bpy
from mathutils import Vector
import nimlib as N
import sanctum_style as S

a = N.args()
outdir = a[0] if a else "."
which = a[1] if len(a) > 1 else "floor"
N.reset()

TILE = 16.0


# ---------------------------------------------------------------------------------------------------------------
# floor: irregular flagstones on a dark bed, worn soft at the edges, moss in the joints

def floor():
    S.seed(11)
    parts = []
    # split the tile into flagstones: rows of varied depth, each row cut into varied lengths (like laid paving)
    rects = []
    y = 0.0
    while y < TILE - 0.01:
        d = min(TILE - y, S.rng.choice((2.6, 3.2, 4.0)))
        if TILE - (y + d) < 1.5:
            d = TILE - y
        x = 0.0
        while x < TILE - 0.01:
            w = min(TILE - x, S.rng.uniform(2.4, 5.2))
            if TILE - (x + w) < 1.6:
                w = TILE - x
            rects.append((x, y, w, d))
            x += w
        y += d
    for (x, y, w, d) in rects:
        h = 1.0 + S.rng.uniform(-0.05, 0.04)
        j = 0.06  # joint
        S.block(parts, (x + j - TILE / 2, y + j - TILE / 2, 0.55), (x + w - j - TILE / 2, y + d - j - TILE / 2, h),
                bev=0.12, seg=2, moss=0.04, vary=0.12, ground_moss=False, foot=0.0)
    # the bed the stones lie in: dark grout, moss creeping through the joints in places
    def bed(p, n, fi, mi):
        m = N.noise.noise(N.Vector((p.x / 3.0, p.y / 3.0, 1.7)))
        return N.mix(S.GROUT, S.MOSS, 0.85) if m > 0.15 else S.GROUT
    bm = bmesh.new()
    S.box(bm, (-TILE / 2, -TILE / 2, 0.0), (TILE / 2, TILE / 2, 0.9))
    ob = N.obj_from_bmesh(bm, "bed")
    N.paint(ob, bed)
    parts.append(ob)
    boxes = [((-TILE / 2, -TILE / 2, 0.0), (TILE / 2, TILE / 2, 1.0))]
    return parts, boxes, {}


# ---------------------------------------------------------------------------------------------------------------
# wall: a 16-stud panel, 22 high: a plinth course, ashlar courses, a carved moon frieze and a moss-topped cornice.
# Its face is +Y (into the room); the back is plain dark stone (it faces the cavern rock).

WALL_H, WALL_T = 22.0, 2.0

def wall(variant="A"):
    """A: ivy strands from the cornice. B: a carved moon niche with an offering ledge. C: moss streaks where water
    runs down, one long ivy strand. The layout mixes them so no two neighbours match."""
    S.seed({"A": 23, "B": 57, "C": 91}[variant])
    parts = []
    hw = TILE / 2
    # plinth: one tall course that stands proud of the face
    for x0 in (-hw, -hw + 5.4, -hw + 10.6):
        x1 = min(hw, x0 + 5.4)
        S.block(parts, (x0 + 0.03, -WALL_T / 2, 0.0), (x1 - 0.03, WALL_T / 2 + 0.35, 1.5), bev=0.14, seg=2, moss=0.4)
    # ashlar courses, staggered joints
    courses = [1.5]
    z = 1.5
    while z < 17.5:
        z += S.rng.choice((2.0, 2.3, 2.6))
        courses.append(min(z, 17.6))
    courses[-1] = 17.6
    for c in range(len(courses) - 1):
        z0, z1 = courses[c], courses[c + 1]
        x = -hw + (S.rng.uniform(0.8, 2.6) if c % 2 else 0.0)
        cuts = [-hw]
        while x < hw:
            x += S.rng.uniform(2.8, 4.6)
            if x < hw - 1.2:
                cuts.append(x)
        cuts.append(hw)
        for k in range(len(cuts) - 1):
            S.block(parts, (cuts[k] + 0.04, -WALL_T / 2, z0 + 0.04), (cuts[k + 1] - 0.04, WALL_T / 2, z1 - 0.04),
                    bev=0.12, seg=2, moss=0.12, vary=0.12)
    # frieze: a band of square panels, each carved with a raised crescent
    S.block(parts, (-hw, -WALL_T / 2, 17.6), (hw, WALL_T / 2 + 0.15, 19.8), bev=0.08, seg=1, moss=0.1, vary=0.04)
    for i in range(4):
        cx = -hw + 2 + i * 4
        S.block(parts, (cx - 1.5, WALL_T / 2 + 0.15, 17.85), (cx + 1.5, WALL_T / 2 + 0.3, 19.55), bev=0.06, seg=1,
                moss=0.0, vary=0.03)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.55, minor_radius=0.11, major_segments=24, minor_segments=6,
                                         location=(cx, WALL_T / 2 + 0.33, 18.7), rotation=(math.radians(90), 0, 0))
        t = bpy.context.object
        bm = bmesh.new(); bm.from_mesh(t.data)
        flip = -1 if i % 2 else 1
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x * flip > 0.15], context="VERTS")
        bm.to_mesh(t.data); bm.free()
        N.paint(t, lambda p, n, fi, mi: S.MOON)
        parts.append(t)
    # cornice: two steps, the top one mossy
    S.block(parts, (-hw, -WALL_T / 2, 19.8), (hw, WALL_T / 2 + 0.5, 20.5), bev=0.1, seg=2, moss=0.5, vary=0.04)
    S.block(parts, (-hw, -WALL_T / 2, 20.5), (hw, WALL_T / 2 + 0.25, WALL_H), bev=0.12, seg=2, moss=0.8, vary=0.04)
    def strand(x, L, k, wob=0.35):
        path = []
        for i in range(60):
            t = i / 59
            z = 20.4 - t * L
            path.append((Vector((x + math.sin(t * 5 + k) * wob, WALL_T / 2 + 0.55 - t * 0.4 * (1 - t), z)), Vector((0, 1, 0))))
        S.ivy(parts, path, seedn=9 + k + ord(variant))
    extra_boxes = []
    if variant == "A":
        # ivy hanging from the cornice in three strands, swinging a little as it falls
        for k, (x, L) in enumerate(((-5.6, 11.0), (-4.6, 6.5), (3.8, 8.5))):
            strand(x, L, k)
    elif variant == "B":
        # a moon niche: a framed recess (dark), a raised full moon with a crescent shadow, an offering ledge with moss
        F0, F1, NW = 5.0, 14.6, 2.6
        S.block(parts, (-NW - 0.7, WALL_T / 2, F0 - 0.5), (NW + 0.7, WALL_T / 2 + 0.45, F0), bev=0.1, seg=2, moss=0.6,
                vary=0.04)  # ledge
        for sx in (-1, 1):
            S.block(parts, (sx * NW - 0.35 if sx > 0 else -NW - 0.35, WALL_T / 2, F0),
                    (sx * NW + 0.35 if sx > 0 else -NW + 0.35, WALL_T / 2 + 0.3, F1), bev=0.08, seg=1, moss=0.05, vary=0.04)
        S.block(parts, (-NW - 0.35, WALL_T / 2, F1), (NW + 0.35, WALL_T / 2 + 0.35, F1 + 0.6), bev=0.08, seg=1, moss=0.4,
                vary=0.04)  # lintel
        bm = bmesh.new()
        S.box(bm, (-NW + 0.35, WALL_T / 2 + 0.01, F0), (NW - 0.35, WALL_T / 2 + 0.03, F1))
        ob = N.obj_from_bmesh(bm, "recess")
        N.paint(ob, lambda p, n, fi, mi: N.mix(S.GROUT, S.DARK, 0.4))
        parts.append(ob)
        # the moon: a low disc, pale, its left side shadowed into a crescent by colour
        bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=1.55, depth=0.25, location=(0, WALL_T / 2 + 0.16, 10.6),
                                            rotation=(math.radians(90), 0, 0))
        moon = bpy.context.object
        N.bevel(moon, 0.08, 2, 30); N.apply_mods(moon)
        # the shadowed part of the disc is a circle offset to the left: what's left lit is a crescent
        N.paint(moon, lambda p, n, fi, mi: N.rgb(70, 80, 116) if (p.x + 0.62) ** 2 + (p.z - 10.75) ** 2 < 1.42 ** 2
                and n.y > 0.5 else S.MOON)
        parts.append(moon)
        # three small stones and a moss tuft on the ledge: an offering left by someone long ago
        for (ox, r) in ((-1.4, 0.32), (-0.9, 0.22), (1.3, 0.28)):
            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r, location=(ox, WALL_T / 2 + 0.22, F0 + r * 0.8))
            st = bpy.context.object
            st.scale = (1.0, 0.85, 0.75)
            N.apply_mods(st)
            N.paint(st, lambda p, n, fi, mi: N.mix(S.PALE, S.MOON, 0.3))
            parts.append(st)
        extra_boxes = [((-NW - 0.7, WALL_T / 2, F0 - 0.5), (NW + 0.7, WALL_T / 2 + 0.45, F0))]
        strand(5.4, 7.0, 3, 0.25)
    else:
        # water has run down this panel for centuries: dark streaks with moss at their feet, one long strand
        strand(-2.2, 15.5, 5, 0.5)
    if variant == "C":
        # three wet streaks: ragged dark strips a hair in front of the stone, mossy where they reach the plinth
        for (sx, w, top) in ((-5.0, 0.42, 17.4), (1.2, 0.3, 13.0), (5.6, 0.5, 17.4)):
            bm = bmesh.new()
            rows = []
            nz = 24
            for j in range(nz + 1):
                t = j / nz
                z = top - (top - 1.5) * t
                wig = math.sin(z * 0.45 + sx) * 0.08
                ww = w * (0.55 + 0.45 * math.sin(t * math.pi) + 0.25 * N.noise.noise(N.Vector((sx, z * 0.6, 1.0))))
                rows.append([bm.verts.new((sx + wig + dx * ww, WALL_T / 2 + 0.015, z)) for dx in (-1, 1)])
            for j in range(nz):
                bm.faces.new((rows[j][0], rows[j][1], rows[j + 1][1], rows[j + 1][0]))
            ob = N.obj_from_bmesh(bm, "streak")
            N.paint(ob, lambda p, n, fi, mi, top=top: N.mix(N.mix(N.mix(S.STONE, S.DARK, 0.55), S.MOSS, max(0.0, min(0.8, (4.5 - p.z) / 3.0))),
                                                            S.STONE, max(0.0, (p.z - (top - 2.5)) / 2.5) * 0.8))
            parts.append(ob)
    boxes = [
        ((-hw, -WALL_T / 2, 0.0), (hw, WALL_T / 2 + 0.35, 1.5)),
        ((-hw, -WALL_T / 2, 1.5), (hw, WALL_T / 2, 17.6)),
        ((-hw, -WALL_T / 2, 17.6), (hw, WALL_T / 2 + 0.15, 19.8)),
        ((-hw, -WALL_T / 2, 19.8), (hw, WALL_T / 2 + 0.5, 20.5)),
        ((-hw, -WALL_T / 2, 20.5), (hw, WALL_T / 2 + 0.25, WALL_H)),
    ] + extra_boxes
    return parts, boxes, {}


# ---------------------------------------------------------------------------------------------------------------
# pillar: square plinth, a rounded base moulding, a fluted shaft with a slight swell (entasis), a lotus capital
# and a square abacus; 22 high to meet the wall cornice

def pillar():
    S.seed(31)
    parts = []
    S.block(parts, (-2.0, -2.0, 0.0), (2.0, 2.0, 1.0), bev=0.15, seg=2, moss=0.5, vary=0.05)
    S.block(parts, (-1.75, -1.75, 1.0), (1.75, 1.75, 1.5), bev=0.1, seg=2, moss=0.3, vary=0.05)
    tint = S.block_tint(0.05)
    paint = S.painter(tint, 0.2)
    # base moulding: torus over scotia over torus (the Attic base)
    S.lathe(parts, [(1.7, 0.0), (1.78, 0.12), (1.76, 0.3), (1.62, 0.42), (1.5, 0.55), (1.55, 0.68), (1.6, 0.8),
                    (1.54, 0.95), (1.44, 1.05)], 32, "base", paint, z0=1.5)
    # fluted shaft: 20 flutes, each a shallow scoop; radius swells a little a third of the way up
    bm = bmesh.new()
    FL, SUB = 20, 4
    segs = FL * SUB
    H0, H1 = 2.55, 18.4
    rows = []
    NZ = 14
    for j in range(NZ + 1):
        t = j / NZ
        z = H0 + (H1 - H0) * t
        R = 1.42 - 0.16 * t + 0.06 * math.sin(math.pi * min(1.0, t * 1.5))
        ring = []
        for i in range(segs):
            ang = 2 * math.pi * i / segs
            u = (i % SUB) / SUB
            scoop = 0.09 * math.sin(math.pi * u)
            r = R - scoop
            ring.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))
        rows.append(ring)
    for j in range(NZ):
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((rows[j][i], rows[j][k], rows[j + 1][k], rows[j + 1][i]))
    bm.faces.new(list(reversed(rows[0]))); bm.faces.new(rows[-1])
    ob = N.obj_from_bmesh(bm, "shaft")
    N.paint(ob, paint)
    parts.append(ob)
    # necking ring, then the lotus bell: petals as bulges round the bell
    S.lathe(parts, [(1.28, 0.0), (1.38, 0.08), (1.38, 0.3), (1.26, 0.38)], 32, "neck", paint, z0=18.35)
    bm = bmesh.new()
    P, SUBP = 12, 6
    segs = P * SUBP
    rows = []
    prof = [(1.26, 0.0), (1.32, 0.4), (1.52, 0.9), (1.8, 1.4), (2.0, 1.8), (2.08, 2.05)]
    for (R, h) in prof:
        ring = []
        for i in range(segs):
            ang = 2 * math.pi * i / segs
            u = (i % SUBP) / SUBP
            bulge = 0.12 * math.sin(math.pi * u) * min(1.0, h / 1.0)
            r = R + bulge
            ring.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, 18.73 + h)))
        rows.append(ring)
    for j in range(len(rows) - 1):
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((rows[j][i], rows[j][k], rows[j + 1][k], rows[j + 1][i]))
    bm.faces.new(list(reversed(rows[0]))); bm.faces.new(rows[-1])
    ob = N.obj_from_bmesh(bm, "lotus")
    def lotus(p, n, fi, mi):
        # petal tips catch the moon: paler toward the rim, moss in the grooves
        t = max(0.0, min(1.0, (p.z - 18.73) / 2.05))
        return N.mix(N.mix(tint, S.DARK, 0.25), S.LIGHT, t * 0.8)
    N.paint(ob, lotus)
    parts.append(ob)
    # ivy climbing the shaft in a loose spiral from the base, thinning out two thirds of the way up
    path = []
    for i in range(90):
        t = i / 89
        z = 1.6 + t * 11.5
        ang = 0.4 + t * math.pi * 2.6 + math.sin(t * 9) * 0.15
        R = 1.42 - 0.16 * ((z - 2.55) / 15.85) + 0.07
        nrm = Vector((math.cos(ang), math.sin(ang), 0))
        path.append((Vector((math.cos(ang) * R, math.sin(ang) * R, z)), nrm))
    S.ivy(parts, path, seedn=5)
    S.block(parts, (-2.2, -2.2, 20.8), (2.2, 2.2, 21.5), bev=0.1, seg=2, moss=0.3, vary=0.04)
    S.block(parts, (-2.35, -2.35, 21.5), (2.35, 2.35, 22.0), bev=0.1, seg=2, moss=0.85, vary=0.04)
    boxes = [
        ((-2.0, -2.0, 0.0), (2.0, 2.0, 1.0)),
        ((-1.75, -1.75, 1.0), (1.75, 1.75, 1.5)),
        ((-1.6, -1.6, 1.5), (1.6, 1.6, 2.55)),
        ((-1.05, -1.05, 2.55), (1.05, 1.05, 18.7)),  # inscribed square of the shaft (players slide round it)
        ((-1.3, -1.3, 18.7), (1.3, 1.3, 19.6)),
        ((-1.75, -1.75, 19.6), (1.75, 1.75, 20.8)),
        ((-2.35, -2.35, 20.8), (2.35, 2.35, 22.0)),
    ]
    return parts, boxes, {}


# ---------------------------------------------------------------------------------------------------------------
# lantern: a stone toro (the moon temple's garden lantern): hex foot, post, a fire box with four windows, a roof
# with upturned corners and a jewel finial. The light inside is a Neon part in game (`light` in the export).

def lantern():
    S.seed(41)
    parts = []
    tint = S.block_tint(0.04)
    paint = S.painter(tint, 0.35, foot=0.8)
    S.lathe(parts, [(1.25, 0.0), (1.3, 0.15), (1.2, 0.35), (0.95, 0.5), (0.9, 0.62)], 6, "foot", paint)
    S.lathe(parts, [(0.56, 0.0), (0.52, 0.3), (0.5, 1.2), (0.46, 2.2), (0.46, 2.25)], 16, "post", paint, z0=0.6)
    # platform under the fire box
    S.lathe(parts, [(0.5, 0.0), (0.95, 0.25), (1.05, 0.42), (1.05, 0.55)], 6, "platform", paint, z0=2.8)
    # fire box: corner posts and lintels leave four windows
    FB0, FB1, HW = 3.35, 4.75, 0.78
    for sx in (-1, 1):
        for sy in (-1, 1):
            S.block(parts, (sx * HW - 0.16, sy * HW - 0.16, FB0), (sx * HW + 0.16, sy * HW + 0.16, FB1), bev=0.04,
                    seg=1, moss=0.0, vary=0.02, tint=tint, ground_moss=False, foot=0.0)
    S.block(parts, (-HW - 0.2, -HW - 0.2, FB0), (HW + 0.2, HW + 0.2, FB0 + 0.18), bev=0.04, seg=1, moss=0.0,
            tint=tint, ground_moss=False, foot=0.0)
    S.block(parts, (-HW - 0.2, -HW - 0.2, FB1 - 0.2), (HW + 0.2, HW + 0.2, FB1), bev=0.04, seg=1, moss=0.0,
            tint=tint, ground_moss=False, foot=0.0)
    # the glow you see through the windows in renders (in game: a Neon cube at the same place)
    bm = bmesh.new(); S.box(bm, (-0.45, -0.45, FB0 + 0.18), (0.45, 0.45, FB1 - 0.2))
    g = N.obj_from_bmesh(bm, "glow"); N.paint(g, lambda p, n, fi, mi: N.rgb(255, 226, 170)); parts.append(g)
    # roof: a square hip roof, concave slopes, eaves that sweep up at the four corners (like a stone toro's kasa)
    bm = bmesh.new()
    rings = []
    K = 8  # points per side
    prof = [(1.5, 0.0), (1.58, 0.16), (1.32, 0.34), (0.98, 0.54), (0.62, 0.8), (0.34, 1.02), (0.26, 1.12)]
    for j, (R, h) in enumerate(prof):
        ring = []
        for side in range(4):
            for q in range(K):
                u = q / K * 2 - 1                      # -1..1 along the side
                ang = side * math.pi / 2
                # a point on the square's side, the corners pulled out and up (strongest on the eave)
                eave = 1 - j / (len(prof) - 1)
                cu = abs(u) ** 3
                x0, y0 = R, u * R
                out = 1 + 0.16 * cu * eave
                lift = 0.42 * cu * eave ** 1.5
                x, y = x0 * out, y0 * out
                ring.append(bm.verts.new((x * math.cos(ang) - y * math.sin(ang), x * math.sin(ang) + y * math.cos(ang),
                                          FB1 + h + lift)))
        rings.append(ring)
    n = 4 * K
    for j in range(len(rings) - 1):
        for i in range(n):
            k = (i + 1) % n
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])
    ob = N.obj_from_bmesh(bm, "roof")
    N.paint(ob, S.painter(tint, 0.9, ground_moss=False, foot=0.0))
    parts.append(ob)
    # jewel finial
    S.lathe(parts, [(0.0, 0.0), (0.22, 0.02), (0.3, 0.18), (0.26, 0.36), (0.12, 0.52), (0.0, 0.62)], 16, "jewel",
            S.painter(N.mix(tint, S.LIGHT, 0.2), 0.0, ground_moss=False, foot=0.0), z0=FB1 + 1.12)
    boxes = [
        ((-1.2, -1.2, 0.0), (1.2, 1.2, 0.5)),
        ((-0.9, -0.9, 0.5), (0.9, 0.9, 0.62)),
        ((-0.5, -0.5, 0.62), (0.5, 0.5, 2.85)),
        ((-0.98, -0.98, 2.85), (0.98, 0.98, FB1)),
        ((-1.62, -1.62, FB1), (1.62, 1.62, FB1 + 0.22)),
        ((-1.25, -1.25, FB1 + 0.22), (1.25, 1.25, FB1 + 0.45)),
        ((-0.85, -0.85, FB1 + 0.45), (0.85, 0.85, FB1 + 0.7)),
        ((-0.45, -0.45, FB1 + 0.7), (0.45, 0.45, FB1 + 1.12)),
        ((-0.22, -0.22, FB1 + 1.12), (0.22, 0.22, FB1 + 1.7)),
    ]
    extra = {"light": "Vector3.new(0, %.2f, 0)" % ((FB0 + FB1) / 2), "lightSize": "Vector3.new(0.9, 1.2, 0.9)"}
    return parts, boxes, extra


PIECES = {"floor": floor, "wall": wall, "wallB": lambda: wall("B"), "wallC": lambda: wall("C"), "pillar": pillar,
          "lantern": lantern}
NAMES = {"floor": "SanctumFloor", "wall": "SanctumWall", "wallB": "SanctumWallB", "wallC": "SanctumWallC",
         "pillar": "SanctumPillar", "lantern": "SanctumLantern"}

parts, boxes, extra = PIECES[which]()
ob = N.join(parts, NAMES[which])
VIEWS = {"floor": ((35, 55), (200, 35)), "wall": ((70, 12), (120, 25)), "wallB": ((80, 10),), "wallC": ((80, 10),), "pillar": ((35, 12), (200, 30)),
         "lantern": ((35, 18), (160, 30))}
views = VIEWS[which]
print("RENDERS", N.render([ob], outdir, which, views))
if len(a) > 2:
    nv, nt = N.export_luau(ob, a[2], NAMES[which], boxes=boxes, extra=extra)
    print("EXPORT", a[2], nv, "verts", nt, "tris")
print("FACES", len(ob.data.polygons))
