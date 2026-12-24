"""Moonwell Sanctum arch (DUNGEON.md, milestone 1): the doorway between rooms.

Semicircular stone arch from the anatomy of a real one: two piers on plinths, an impost moulding where the arch
springs, 13 radial voussoirs with the keystone raised and carved with a crescent, a soft moss cap. Clear opening
10 studs wide and 14 high (Nimbara characters are 1.7x scale).

    blender -b -P tools/blender/sanctum_arch.py -- <outdir> [export.luau]
"""
import sys, os, math
sys.path.insert(0, os.path.dirname(__file__))
import bmesh
from mathutils import Vector
import nimlib as N

a = N.args()
outdir = a[0] if a else "."
N.reset()

SPAN, SPRING = 10.0, 9.0           # clear width; height where the arch springs (crown = SPRING + SPAN/2 = 14)
PIER_W, DEPTH = 2.6, 2.6
RI = SPAN / 2                       # intrados radius
RO = RI + 1.7                       # extrados radius
N_V = 13
GAP = 0.05                          # mortar joint, read as a fine dark line

def box(bm, lo, hi):
    v = [bm.verts.new((x, y, z)) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([v[i] for i in f])

def wedge(bm, a0, a1, ri, ro, y0, y1, cz):
    pts = []
    for (r, ang) in ((ri, a0), (ro, a0), (ro, a1), (ri, a1)):
        pts.append((math.cos(ang) * r, cz + math.sin(ang) * r))
    v = [[bm.verts.new((x, y, z)) for (x, z) in pts] for y in (y0, y1)]
    bm.faces.new(v[0][::-1]); bm.faces.new(v[1])
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((v[0][i], v[0][j], v[1][j], v[1][i]))

parts = []
import bpy, random
rng = random.Random(7)
STONE = N.rgb(150, 156, 176); DARK = N.rgb(88, 94, 120); LIGHT = N.rgb(204, 208, 222)
MOSS = N.rgb(86, 138, 84); MOSS2 = N.rgb(120, 170, 104); MOON = N.rgb(214, 228, 255)

WARM = N.rgb(170, 160, 168); COOL = N.rgb(128, 140, 170); PALE = N.rgb(196, 198, 210)
def block_tint(vary):
    """Each block is cut from its own stone: mostly moon-grey, some warmer, cooler or weathered pale."""
    r = rng.random()
    base = STONE if r < 0.55 else WARM if r < 0.72 else COOL if r < 0.9 else PALE
    t = rng.uniform(-vary, vary)
    return N.mix(base, LIGHT if t > 0 else DARK, abs(t) * 2.4)

def painter(tint, moss_amt):
    def f(p, n, fi, mi):
        c = N.stone(p, n, tint, DARK, LIGHT, MOSS, moss_amt, 1.1)
        # damp, darker stone near the ground and in the soffit (underside of the arch)
        if p.z < 1.6:
            c = N.mix(c, DARK, (1.6 - p.z) / 1.6 * 0.45)
        # moss creeping up from the ground in soft tongues
        g = N.noise.noise(N.Vector((p.x / 1.3, p.y / 1.3, 3.1)))
        if p.z < 1.5 + g * 1.4 and abs(n.z) < 0.5:
            c = N.mix(c, MOSS, 0.75)
        if n.z < -0.4:
            c = N.mix(c, DARK, 0.35)
        return c
    return f

def piece(name, build, bev=0.14, seg=2, moss=0.15, vary=0.10):
    bm = bmesh.new()
    build(bm)
    ob = N.obj_from_bmesh(bm, name)
    if bev > 0:
        N.bevel(ob, bev, seg)
        N.apply_mods(ob)
    # every block is cut from a slightly different stone: the masonry reads even in flat moonlight
    N.paint(ob, painter(block_tint(vary), moss))
    parts.append(ob)
    return ob

hx = SPAN / 2
OUT = hx + PIER_W                   # outer face of each pier
TOP = SPRING + RO + 0.7             # top of the spandrel wall
for s in (-1, 1):
    x0, x1 = sorted((s * hx, s * OUT))
    piece("plinth", lambda bm: box(bm, (x0 - 0.35, -DEPTH / 2 - 0.35, 0), (x1 + 0.35, DEPTH / 2 + 0.35, 0.7)), 0.16, moss=0.3)
    piece("plinth2", lambda bm: box(bm, (x0 - 0.18, -DEPTH / 2 - 0.18, 0.7), (x1 + 0.18, DEPTH / 2 + 0.18, 1.2)), 0.1, moss=0.2)
    # the shaft is laid in four courses so the pier reads as built, not extruded
    courses = 4
    h = (SPRING - 0.9 - 1.2) / courses
    for c in range(courses):
        z0 = 1.2 + c * h
        piece("course", lambda bm, z0=z0: box(bm, (x0, -DEPTH / 2, z0 + 0.03), (x1, DEPTH / 2, z0 + h - 0.03)), 0.09, moss=0.05)
    piece("impost", lambda bm: box(bm, (x0 - 0.3, -DEPTH / 2 - 0.3, SPRING - 0.9), (x1 + 0.3, DEPTH / 2 + 0.3, SPRING - 0.45)), 0.1, moss=0.45)
    piece("impost2", lambda bm: box(bm, (x0 - 0.12, -DEPTH / 2 - 0.12, SPRING - 0.45), (x1 + 0.12, DEPTH / 2 + 0.12, SPRING)), 0.08, moss=0.2)

# spandrel wall: staggered block courses set back 0.22 behind the ring, each block cut by the ring's circle
bpy.ops.mesh.primitive_cylinder_add(vertices=72, radius=RO - 0.02, depth=DEPTH * 2, location=(0, 0, SPRING), rotation=(math.radians(90), 0, 0))
cut = bpy.context.object
nc = 4
ch = (TOP - SPRING) / nc
for c in range(nc):
    z0 = SPRING + c * ch
    joints = [-OUT] + [(-OUT + (j + (0.5 if c % 2 else 0.0)) * 2.4) for j in range(1, 8)] + [OUT]
    joints = sorted(set(min(OUT, max(-OUT, j)) for j in joints))
    for j in range(len(joints) - 1):
        xa, xb = joints[j] + 0.03, joints[j + 1] - 0.03
        if xb - xa < 0.5:
            continue
        # skip blocks wholly inside the opening
        zt = z0 + ch
        if max(abs(xa), abs(xb)) < RO and zt < SPRING + math.sqrt(max(0.0, RO * RO - max(abs(xa), abs(xb)) ** 2)):
            continue
        bm = bmesh.new()
        box(bm, (xa, -DEPTH / 2 + 0.22, z0 + 0.03), (xb, DEPTH / 2 - 0.22, zt - 0.03))
        ob = N.obj_from_bmesh(bm, "ashlar")
        N.bevel(ob, 0.07, 1)
        m = ob.modifiers.new("cut", "BOOLEAN"); m.object = cut; m.operation = "DIFFERENCE"; m.solver = "EXACT"
        N.apply_mods(ob)
        if len(ob.data.polygons) == 0:
            bpy.data.objects.remove(ob); continue
        N.paint(ob, painter(block_tint(0.12), 0.2))
        parts.append(ob)
bpy.data.objects.remove(cut)
# cornice: two stepped slabs that overhang the wall and catch the moon on top
piece("cornice", lambda bm: box(bm, (-OUT - 0.25, -DEPTH / 2 - 0.25, TOP), (OUT + 0.25, DEPTH / 2 + 0.25, TOP + 0.45)), 0.1, moss=0.55, vary=0.04)
piece("cornice2", lambda bm: box(bm, (-OUT - 0.05, -DEPTH / 2 - 0.05, TOP + 0.45), (OUT + 0.05, DEPTH / 2 + 0.05, TOP + 0.8)), 0.1, moss=0.7, vary=0.04)

# voussoirs: 13 wedges from springer to springer; the keystone is taller and stands proud
step = math.pi / N_V
for i in range(N_V):
    a0 = i * step + GAP / RI
    a1 = (i + 1) * step - GAP / RI
    key = i == N_V // 2
    ro = RO + (0.45 if key else 0.0)
    y = DEPTH / 2 + (0.15 if key else 0.0)
    piece("keystone" if key else "voussoir", lambda bm, a0=a0, a1=a1, ro=ro, y=y: wedge(bm, a0, a1, RI, ro, -y, y, SPRING), 0.1, moss=0.1)

# crescent carved on both faces of the keystone: a thin raised moon
for side in (-1, 1):
    bpy.ops.mesh.primitive_torus_add(major_radius=0.42, minor_radius=0.09, major_segments=24, minor_segments=6,
                                     location=(0, side * (DEPTH / 2 + 0.17), SPRING + RI + 1.0), rotation=(math.radians(90), 0, 0))
    t = bpy.context.object
    bm = bmesh.new(); bm.from_mesh(t.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.x > 0.12], context="VERTS")
    bm.to_mesh(t.data); bm.free()
    N.paint(t, lambda p, n, fi, mi: MOON)
    parts.append(t)

# moss lip: a soft overhang under the cornice, its lower edge wavy, thickest at the corners where water runs off
def lip(y, side):
    bm = bmesh.new()
    n = 48
    top, bot = [], []
    for i in range(n + 1):
        x = -OUT + 0.05 + (2 * OUT - 0.1) * i / n
        corner = max(0.0, (abs(x) - (OUT - 1.6)) / 1.6)
        hang = 0.18 + 0.22 * (0.5 + 0.5 * math.sin(x * 2.3 + side)) * (0.5 + 0.5 * math.sin(x * 0.9 + 1.7)) + corner * 0.7
        top.append(bm.verts.new((x, y, TOP + 0.02)))
        bot.append(bm.verts.new((x, y + side * 0.06, TOP + 0.02 - hang)))
    for i in range(n):
        f = (top[i], top[i + 1], bot[i + 1], bot[i]) if side > 0 else (top[i], bot[i], bot[i + 1], top[i + 1])
        bm.faces.new(f)
    ob = N.obj_from_bmesh(bm, "mosslip")
    sol = ob.modifiers.new("thick", "SOLIDIFY"); sol.thickness = 0.08; sol.offset = -1
    N.apply_mods(ob)
    N.paint(ob, lambda p, n_, fi, mi: N.mix(MOSS2, MOSS, min(1.0, (TOP + 0.02 - p.z) / 0.6)))
    parts.append(ob)
for side in (-1, 1):
    lip(side * (DEPTH / 2 + 0.26), side)

arch = N.join(parts, "SanctumArch")
# collision: the piers as built, the cornice, and the opening's curve followed by thin strips (one per 1/28 of the
# half circle, so the soffit is never more than a few tenths of a stud from the stone you see)
COLLIDE = []
for s_ in (-1, 1):
    x0, x1 = sorted((s_ * hx, s_ * OUT))
    COLLIDE.append(((x0 - 0.35, -DEPTH / 2 - 0.35, 0), (x1 + 0.35, DEPTH / 2 + 0.35, 0.7)))
    COLLIDE.append(((x0 - 0.18, -DEPTH / 2 - 0.18, 0.7), (x1 + 0.18, DEPTH / 2 + 0.18, 1.2)))
    COLLIDE.append(((x0, -DEPTH / 2, 1.2), (x1, DEPTH / 2, SPRING - 0.9)))
    COLLIDE.append(((x0 - 0.3, -DEPTH / 2 - 0.3, SPRING - 0.9), (x1 + 0.3, DEPTH / 2 + 0.3, SPRING - 0.45)))
    COLLIDE.append(((x0 - 0.12, -DEPTH / 2 - 0.12, SPRING - 0.45), (x1 + 0.12, DEPTH / 2 + 0.12, SPRING)))
    COLLIDE.append(((x0, -DEPTH / 2 + 0.22, SPRING), (x1, DEPTH / 2 - 0.22, TOP)))
NS = 28
for i in range(NS):
    a0, a1 = math.pi * i / NS, math.pi * (i + 1) / NS
    xa, xb = sorted((RI * math.cos(a0), RI * math.cos(a1)))
    zb = SPRING + RI * math.sin((a0 + a1) / 2)
    COLLIDE.append(((xa, -DEPTH / 2, zb), (xb, DEPTH / 2, TOP)))
COLLIDE.append(((-OUT - 0.25, -DEPTH / 2 - 0.25, TOP), (OUT + 0.25, DEPTH / 2 + 0.25, TOP + 0.45)))
COLLIDE.append(((-OUT - 0.05, -DEPTH / 2 - 0.05, TOP + 0.45), (OUT + 0.05, DEPTH / 2 + 0.05, TOP + 0.8)))

paths = N.render([arch], outdir, "sanctum_arch")
print("RENDERS", paths)
if len(a) > 1:
    nv, nt = N.export_luau(arch, a[1], "SanctumArch", boxes=COLLIDE)
    print("EXPORT", a[1], nv, "verts", nt, "tris")
print("FACES", len(arch.data.polygons))
