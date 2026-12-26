"""Moonveil bushes, made like the trees (model rework 2026-12-25).

    blender -b -P tools/blender/moon_bush.py -- <outdir> <kind> <seed> [--export] [--tag rNN]

A bush is a few overlapping rounded clumps sitting on the ground (flattened bottoms, domed tops), crusted with
florets so the outline scallops, fused by a voxel remesh, then covered in small two-sided leaf cards shaded with
the hull's normals (the same anime-foliage method as moon_tree.py). Flowering kinds carry blossom clusters:
small five-petal stars in the flower colour. A short stub of woody stems shows at the foot.
Exports one data module src/shared/Meshes/Bush<Kind><Seed>.luau with a collision box (a solid bush: players
walk round it, not through it).
"""
import sys, os, math, random, bisect
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N

a = N.args()
outdir, kind, seed = a[0], a[1], int(a[2])
EXPORT = "--export" in a
TAG = a[a.index("--tag") + 1] if "--tag" in a else "preview"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = random.Random(seed * 4421 + sum(map(ord, kind)))

KINDS = {
    # leaf (shade, base, light), flower colour or None, size (width, height), card size
    "Camellia": dict(leaf=((26, 66, 56), (50, 112, 84), (122, 176, 122)), flower=(236, 112, 148), fl2=(255, 214, 226),
                     W=7.5, H=4.6, card=0.66, nflower=34),
    "Azalea": dict(leaf=((34, 74, 58), (64, 124, 86), (140, 186, 126)), flower=(214, 140, 226), fl2=(250, 222, 255),
                   W=6.5, H=3.8, card=0.6, nflower=48),
    "Fern": dict(leaf=((22, 60, 50), (46, 104, 76), (118, 170, 110)), flower=None, fl2=None,
                 W=6.0, H=3.4, card=1.1, nflower=0),
    "Moonbell": dict(leaf=((24, 62, 70), (46, 110, 112), (126, 190, 170)), flower=(232, 236, 255), fl2=(255, 255, 255),
                     W=5.5, H=3.6, card=0.62, nflower=28),
}
K = KINDS[kind]
W, H = K["W"] * rng.uniform(0.85, 1.15), K["H"] * rng.uniform(0.85, 1.15)


def srgb(c):
    return tuple(x / 255 for x in c)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


N.reset()
sc = bpy.context.scene
shade, base_c, top = (srgb(c) for c in K["leaf"])

# ------------------------------------------------------------------------------------------------ clumps
# an irregular ring of lobes of different sizes (one leaning higher, one squat at the side) round a raised crown
clumps = []
n = rng.randint(4, 6)
tall = rng.randrange(n)
for i in range(n):
    ang = i / n * math.tau + rng.uniform(-0.45, 0.45)
    rr = W * 0.3 * rng.uniform(0.75, 1.0)
    r = W * rng.uniform(0.19, 0.29) * (1.15 if i == tall else 1.0)
    z = H * rng.uniform(0.3, 0.46) * (1.3 if i == tall else 1.0)
    clumps.append((Vector((math.cos(ang) * rr, math.sin(ang) * rr, z)), r))
clumps.append((Vector((rng.uniform(-0.1, 0.1) * W, rng.uniform(-0.1, 0.1) * W, H * 0.6)), W * 0.27))
bm = bmesh.new()


def blob(c, r, flatz, off, bumps):
    sub = bmesh.new()
    bmesh.ops.create_icosphere(sub, subdivisions=3, radius=1.0)
    me2 = bpy.data.meshes.new("c")
    for v in sub.verts:
        d = v.co.normalized()
        rr = r * (1 + bumps * noise.noise(d * 1.7 + off))
        z = d.z * flatz * (0.7 if d.z < 0 else 1.0)
        v.co = c + Vector((d.x * rr, d.y * rr, z * rr))
    sub.to_mesh(me2)
    sub.free()
    vm = [bm.verts.new(v.co) for v in me2.vertices]
    for p in me2.polygons:
        bm.faces.new([vm[i] for i in p.vertices])
    bpy.data.meshes.remove(me2)


for ci, (c, r) in enumerate(clumps):
    off = Vector((ci * 7.3, seed, 2))
    blob(c, r, H / W * 1.5, off, 0.12)
    for k in range(int(6 + r * 1.5)):
        u = rng.uniform(-0.2, 1.0)
        th = rng.uniform(0, math.tau)
        d = Vector((math.cos(th) * math.sqrt(1 - u * u), math.sin(th) * math.sqrt(1 - u * u), u))
        blob(c + Vector((d.x * r, d.y * r, d.z * r * H / W * 1.5)) * 0.92, r * rng.uniform(0.2, 0.3), 0.9, off + Vector((k, 0, 0)), 0.1)
hull = N.obj_from_bmesh(bm, "hull")
m = hull.modifiers.new("vox", "REMESH")
m.mode = "VOXEL"
m.voxel_size = W * 0.035
N.apply_mods(hull)
# cut the hull flat just under the ground so it sits, not floats
hb = bmesh.new()
hb.from_mesh(hull.data)
bmesh.ops.delete(hb, geom=[v for v in hb.verts if v.co.z < -0.3], context="VERTS")
hb.to_mesh(hull.data)
hb.free()
if len(hull.data.vertices) > 650:
    d = hull.modifiers.new("dec", "DECIMATE")
    d.ratio = 650 / len(hull.data.vertices)
    N.apply_mods(hull)
hm = hull.data
for p in hm.polygons:
    p.use_smooth = True
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for v in hm.vertices:
    lo = Vector(map(min, lo, v.co))
    hi = Vector(map(max, hi, v.co))
hc = Vector((0, 0, (hi.z + lo.z) * 0.38))
hr = (hi - lo) / 2
# each lobe shades as its own soft ball (the painted-bush look); the seams between lobes get a soft crease
FZ = H / W * 1.5
normals, crease = [], []
for v in hm.vertices:
    ks = []
    for (c, r) in clumps:
        d = v.co - c
        d.z /= FZ
        ks.append((d.length / r, c, r))
    ks.sort(key=lambda t: t[0])
    k1, c, r = ks[0]
    k2 = ks[1][0] if len(ks) > 1 else 9
    d = v.co - (c - Vector((0, 0, r * 0.2)))
    e = Vector((d.x, d.y, d.z / (FZ * FZ))).normalized()
    g = v.co - hc
    whole = Vector((g.x / hr.x ** 2, g.y / hr.y ** 2, g.z / max(1e-3, hr.z) ** 2)).normalized()
    normals.append(tuple((e * 0.6 + whole * 0.25 + v.normal * 0.15).normalized()))
    crease.append(max(0.0, 1 - (k2 - k1) / 0.22))
KEY = Vector((0.35, -0.25, 0.9)).normalized()


def leaf_colour(co, nrm):
    lightf = 0.5 + 0.5 * nrm.dot(KEY)
    hz = (co.z - lo.z) / max(1e-3, hi.z - lo.z)
    c = mix(shade, base_c, 0.15 + lightf * 0.95)
    c = mix(c, top, max(0.0, lightf - 0.56) * 2.6)   # a bright painted cap on each lobe
    c = mix(c, shade, max(0.0, 0.4 - hz) * 0.9)
    return c


vcol = [mix(leaf_colour(v.co, Vector(normals[v.index])), shade, crease[v.index] * 0.45) for v in hm.vertices]

# ------------------------------------------------------------------------------------------------ cards
hm.calc_loop_triangles()
cum, tris, area = [], [], 0.0
for lt in hm.loop_triangles:
    area += lt.area
    cum.append(area)
    tris.append([hm.loops[li].vertex_index for li in lt.loops])
L0 = K["card"] * 0.78
NCARD = int(min(720, area / (L0 * L0) * 6.0))   # under Studio's 200k-char script limit   # module stays under Studio's 200k-char script limit
cards = []
tries = 0
while len(cards) < NCARD and tries < NCARD * 4:
    tries += 1
    vs = tris[min(len(tris) - 1, bisect.bisect_left(cum, rng.uniform(0, area)))]
    u, w = rng.random(), rng.random()
    if u + w > 1:
        u, w = 1 - u, 1 - w
    bc = (1 - u - w, u, w)
    p = sum((hm.vertices[vs[j]].co * bc[j] for j in range(3)), Vector())
    nn = sum((Vector(normals[vs[j]]) * bc[j] for j in range(3)), Vector()).normalized()
    if p.z < 0.35 or nn.z < -0.25:
        continue   # nothing under the bush: no leaves floating at ground level
    col = tuple(sum(vcol[vs[j]][ch] * bc[j] for j in range(3)) for ch in range(3))
    L = L0 * rng.uniform(0.8, 1.25)
    Wd = L * 0.6
    c = p + nn * rng.uniform(0.0, 0.3) * L
    t = nn.cross(Vector((0, 0, 1)))
    if t.length < 0.1:
        t = nn.cross(Vector((1, 0, 0)))
    t = Matrix.Rotation(rng.uniform(0, math.tau), 3, nn) @ t.normalized()
    fn = (nn + Vector((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(-0.2, 0.4)))).normalized()
    b = fn.cross(t).normalized()
    t = b.cross(fn).normalized()
    q = (c - t * L * 0.5, c - t * L * 0.2 + b * Wd * 0.4 + fn * L * 0.06, c + t * L * 0.22 + b * Wd * 0.45 + fn * L * 0.1,
         c + t * L * 0.5 - Vector((0, 0, L * 0.1)), c + t * L * 0.22 - b * Wd * 0.45 + fn * L * 0.1,
         c - t * L * 0.2 - b * Wd * 0.4 + fn * L * 0.06)
    jit = rng.uniform(-0.04, 0.04)
    cc = tuple(max(0.0, min(1.0, x * (1 + jit))) for x in col)
    cards.append((q, nn, (mix(cc, shade, 0.12), cc, cc, mix(cc, top, 0.1), cc, cc)))

# blossoms: five-petal stars resting on the surface, facing out
if K["flower"]:
    fc, fc2 = srgb(K["flower"]), srgb(K["fl2"])
    for i in range(K["nflower"]):
        vs = tris[min(len(tris) - 1, bisect.bisect_left(cum, rng.uniform(0, area)))]
        p = sum((hm.vertices[v].co for v in vs), Vector()) / 3
        nn = sum((Vector(normals[v]) for v in vs), Vector()).normalized()
        if nn.z < -0.2:
            continue
        c = p + nn * L0 * 0.35
        t = nn.cross(Vector((0, 0, 1)))
        if t.length < 0.1:
            t = Vector((1, 0, 0))
        t.normalize()
        b = nn.cross(t).normalized()
        R = L0 * rng.uniform(0.3, 0.42)
        pts = [c + nn * R * 0.35]   # a cupped bloom
        for k in range(10):
            ang = k / 10 * math.tau
            rr = R if k % 2 == 0 else R * 0.78
            pts.append(c + (t * math.cos(ang) + b * math.sin(ang)) * rr)
        cols = [fc2] + [fc if k % 2 == 0 else mix(fc, fc2, 0.4) for k in range(10)]
        cards.append((tuple(pts), nn, tuple(cols)))

# pull the hull in and darken it (it shows only through gaps, as depth)
for v in hm.vertices:
    v.co -= Vector(normals[v.index]) * L0 * 0.35
hcol = hm.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for poly in hm.polygons:
    for li in poly.loop_indices:
        c = tuple(x * 0.8 for x in mix(vcol[hm.loops[li].vertex_index], shade, 0.55))
        hcol.data[li].color = (c[0], c[1], c[2], 1)
hm.normals_split_custom_set_from_vertices(normals)

# cards into one mesh (fans, both sides), then join with the hull
verts, faces, cols, nrm = [], [], [], []
for (q, nn, cs) in cards:
    o = len(verts)
    verts += [tuple(x) for x in q]
    cols += list(cs)
    nrm += [tuple(nn)] * len(q)
    if len(q) == 6:
        fan = [(o, o + 1, o + 2), (o, o + 2, o + 3), (o, o + 3, o + 4), (o, o + 4, o + 5)]
    else:   # a star: centre + 10 rim points
        fan = [(o, o + 1 + k, o + 1 + (k + 1) % 10) for k in range(10)]
    faces += fan + [(x, z, y) for (x, y, z) in fan]
me3 = bpy.data.meshes.new("leaves")
me3.from_pydata(verts, [], faces)
me3.update()
for poly in me3.polygons:
    poly.use_smooth = True
me3.normals_split_custom_set_from_vertices(nrm)
lc = me3.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for poly in me3.polygons:
    for li in poly.loop_indices:
        c = cols[me3.loops[li].vertex_index]
        lc.data[li].color = (c[0], c[1], c[2], 1)
leaves = bpy.data.objects.new("leaves", me3)
sc.collection.objects.link(leaves)
bush = N.join([hull, leaves], "bush")

name = "Bush%s%d" % (kind, seed)
print("BUSH", name, "W %.1f H %.1f" % (W, H), "verts", len(bush.data.vertices), "cards", len(cards))
os.makedirs(outdir, exist_ok=True)
N.render([bush], outdir, "%s_%s" % (name, TAG), views=((30, 18), (200, 30)), size=(640, 480), mood="day", dist=W * 2.0, floor=0.0)
if EXPORT:
    hw = W * 0.36
    boxes = [((-hw, -hw, 0.0), (hw, hw, H * 0.72))]
    nv, nt = N.export_luau(bush, os.path.join(ROOT, "src", "shared", "Meshes", name + ".luau"), name, normals=True,
                           origin=(0, 0, 0), quant=6, boxes=boxes, extra={"radius": "%.2f" % (W / 2)})
    print("EXPORT", nv, nt)
