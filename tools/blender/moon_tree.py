"""Moonveil trees, rebuilt in Blender (task 019, model rework 2026-12-25).

    blender -b -P tools/blender/moon_tree.py -- <outdir> <species> <seed> [--export] [--tag rNN]

A tree is grown from a skeleton (trunk, limbs, branches, roots), turned into a solid with the Skin modifier and
smoothed (limbs blend into the trunk, roots radiate from the foot, flare and sink into the ground), then the bark
is carved with vertical grooves and painted (moss on the upward faces near the ground). The crown is a cloud of
noise-sculpted clumps at the branch tips (hidden insides removed); its normals are transferred from the crown's
hull (the stylised-foliage trick from the Ghibli/anime tree tutorials) so it shades soft and round, and it is
painted with a top-light / underside gradient, inner occlusion and blossom flecks.

Exports two data modules (src/shared/Meshes/Tree<Species><Seed>_Bark / _Crown) for BlenderMesh; the bark carries
the collision boxes (trunk and the thick root flare), so nobody walks through a tree.
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N

a = N.args()
outdir, species, seed = a[0], a[1], int(a[2])
EXPORT = "--export" in a
TAG = a[a.index("--tag") + 1] if "--tag" in a else "preview"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = random.Random(seed * 7919 + sum(map(ord, species)))

# species: size, shape and palette (sRGB 0..255)
SPECIES = {
    "Sakura": dict(H=46, R0=2.7, limbs=(3, 4), spread=1.0, crown=1.0, flat=0.78,
                   bark=((52, 34, 34), (112, 78, 66), (160, 124, 104)),
                   leaf=((165, 84, 145), (246, 180, 206), (255, 238, 244)), fleck=(255, 250, 252), fleckAmt=0.24, card=1.35, cardW=0.8),
    "Wisteria": dict(H=42, R0=2.9, limbs=(4, 5), spread=1.25, crown=0.95, flat=0.62,
                     bark=((50, 38, 44), (104, 86, 92), (150, 132, 130)),
                     leaf=((72, 64, 142), (173, 142, 229), (255, 222, 247)), fleck=(250, 240, 255), fleckAmt=0.18, drip=True, card=1.3, cardW=0.7),
    "Moonoak": dict(H=48, R0=3.1, limbs=(4, 5), spread=1.1, crown=1.05, flat=0.8,
                    bark=((46, 38, 34), (104, 88, 72), (150, 134, 110)),
                    leaf=((27, 67, 87), (62, 144, 132), (150, 214, 176)), fleck=(214, 246, 206), fleckAmt=0.08, card=1.6, cardW=0.55),
    # momiji: a low, wide Japanese maple (the anime-garden accent): layered flat crowns in vermilion, orange and gold
    "Maple": dict(H=36, R0=2.3, limbs=(4, 5), spread=1.3, crown=0.92, flat=0.6,
                  bark=((44, 34, 36), (96, 76, 72), (140, 118, 108)),
                  leaf=((124, 37, 70), (232, 96, 56), (255, 186, 102)), fleck=(255, 222, 140), fleckAmt=0.16, card=1.15, cardW=0.95),
}
S = SPECIES[species]
H = S["H"] * rng.uniform(0.92, 1.08)
R0 = H * 0.072 * S["R0"] / 2.8
CROWN = os.environ.get("TREE_CROWN", "remesh")   # remesh (one fused surface) | clumps (overlapping balls)


def srgb(c):
    return tuple(x / 255 for x in c)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def fbm(p, octaves=3):
    v, amp, f = 0.0, 0.5, 1.0
    for _ in range(octaves):
        v += amp * noise.noise(p * f)
        f *= 2.03
        amp *= 0.5
    return v


N.reset()
sc = bpy.context.scene

# ------------------------------------------------------------------------------------------------- skeleton
# two skeletons: "core" (trunk, roots, limb bases: smoothed twice) and "twig" (outer branches: once)
class Skel:
    def __init__(self):
        self.p, self.r, self.e = [], [], []

    def add(self, p, r):
        self.p.append(Vector(p))
        self.r.append(r)
        return len(self.p) - 1

    def link(self, i, j):
        self.e.append((i, j))


core, twig = Skel(), Skel()
tips = []          # (position, clump size)
trunkBoxes = []    # (centre, half xy, half z)

lean = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0))
lean = lean.normalized() * rng.uniform(0.06, 0.16) if lean.length > 0 else Vector()
ph = rng.uniform(0, 6.28)
trunkH = H * rng.uniform(0.27, 0.32)
prev = core.add((0, 0, -1.4), R0 * 1.18)
trunk = [prev]
NT = 7
for i in range(1, NT + 1):
    t = i / NT
    p = Vector((0, 0, -1.4 + (trunkH + 1.4) * t)) + lean * trunkH * t + Vector((math.sin(t * 3 + ph), math.cos(t * 2.4 + ph), 0)) * 0.7 * t
    r = R0 * (1.0 - 0.3 * t) * (1.18 if i == 1 else 1.0)
    cur = core.add(p, r)
    core.link(prev, cur)
    trunk.append(cur)
    prev = cur
fork = prev
forkP = core.p[fork]
for i in range(len(trunk) - 1):
    a_, b_ = core.p[trunk[i]], core.p[trunk[i + 1]]
    if b_.z > 0:
        c = (a_ + b_) / 2
        trunkBoxes.append((c, core.r[trunk[i]] * 0.78, (b_.z - max(a_.z, 0)) / 2 + 0.05))

# roots: radiating from the foot, rising a little up the trunk (the flare) and diving into the ground
nroots = rng.randint(8, 10)
for k in range(nroots):
    ang = k / nroots * math.tau + rng.uniform(-0.25, 0.25)
    d = Vector((math.cos(ang), math.sin(ang), 0))
    reach = rng.uniform(0.8, 1.25)   # this root's length, relative
    # (out, up, radius) in trunk radii: born inside the trunk, sweeping out low and flat, then diving into the soil
    pts = [(0.5, 1.35, 0.56), (1.1, 0.5, 0.5), (1.0 + 0.8 * reach, 0.08, 0.36), (1.2 + 1.1 * reach, -0.5, 0.24)]
    last = trunk[1]
    for j, (out, up, rr) in enumerate(pts):
        pos = d * (out * R0) + Vector((0, 0, up * R0))
        pos += Vector((-d.y, d.x, 0)) * math.sin(ang * 3 + j * 1.3) * 0.18 * R0 * j   # a slight snake
        n = core.add(pos, R0 * rr)
        core.link(last, n)
        last = n


def branch(sk, start, d, L, r, depth, first=False):
    """a curving branch of 3-4 segments; splits into two at its end, or ends in a crown clump"""
    segs = 4 if first else 3
    p = sk.p[start]
    cur = start
    up = Vector((0, 0, 1))
    for i in range(1, segs + 1):
        t = i / segs
        bend = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.5))) * 0.42
        d = (d + bend + up * (0.12 if depth > 0 else -0.05)).normalized()
        p = p + d * (L / segs)
        n = sk.add(p, max(R0 * (0.16 if depth > 0 else 0.07), r * (1 - (0.3 if depth > 0 else 0.55) * t)))
        sk.link(cur, n)
        cur = n
        if i == segs - 1 and depth <= 1:
            tips.append((p.copy(), H * 0.1 * S["crown"] * rng.uniform(0.8, 1.05)))
    if depth == 0:
        tips.append((p.copy(), H * 0.13 * S["crown"] * rng.uniform(0.85, 1.1)))
        # the branch end frays into fine twigs that climb up into the blossom cloud (never a blunt stump)
        for k in range(3):
            ang = k / 3 * math.tau + rng.uniform(-0.5, 0.5)
            td = (d * 0.6 + Vector((math.cos(ang), math.sin(ang), 0)) * 0.45 + Vector((0, 0, 0.55))).normalized()
            q, last, rr = p.copy(), cur, sk.r[cur] * 0.6
            for j in range(2):
                q = q + td * (L * 0.22)
                td = (td + Vector((0, 0, 0.25))).normalized()
                rr = max(R0 * 0.025, rr * 0.55)
                nn = sk.add(q, rr)
                sk.link(last, nn)
                last = nn
        return
    target = sk
    base = cur
    if target is not sk:
        base = target.add(sk.p[cur], sk.r[cur])
    for s in (-1, 1):
        rot = Matrix.Rotation(s * rng.uniform(0.45, 0.75), 3, Vector((0, 0, 1)))
        nd = (rot @ d)
        nd.z = nd.z * 0.45 + 0.12
        branch(target, base, nd.normalized(), L * rng.uniform(0.55, 0.68), sk.r[cur] * 0.74, depth - 1)


nl = rng.randint(*S["limbs"])
for k in range(nl):
    ang = k / nl * math.tau + rng.uniform(-0.35, 0.35)
    d = Vector((math.cos(ang) * S["spread"], math.sin(ang) * S["spread"], rng.uniform(0.32, 0.6))).normalized()
    branch(core, fork, d, H * rng.uniform(0.34, 0.42), R0 * 0.66, 2, first=True)
# a top leader
branch(core, fork, Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 1)).normalized(), H * 0.2, R0 * 0.5, 1, first=True)


def skin_object(sk, name, levels):
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in sk.p], sk.e, [])
    ob = bpy.data.objects.new(name, me)
    sc.collection.objects.link(ob)
    m = ob.modifiers.new("skin", "SKIN")
    m.use_smooth_shade = True
    m.branch_smoothing = 0.6
    for i, r in enumerate(sk.r):
        sv = me.skin_vertices[0].data[i]
        sv.radius = (r, r)
    me.skin_vertices[0].data[0].use_root = True
    s = ob.modifiers.new("sub", "SUBSURF")
    s.levels = levels
    s.render_levels = levels
    N.apply_mods(ob)
    return ob


bark = skin_object(core, "bark", int(os.environ.get("TREE_SUB", "2")))
# a game budget for the bark: thin the flat runs, keep the silhouette
if len(bark.data.vertices) > 5400:
    dm = bark.modifiers.new("dec", "DECIMATE")
    dm.ratio = 4300 / len(bark.data.vertices)
    N.apply_mods(bark)
tw = skin_object(twig, "twig", 1) if twig.p else None
if tw:
    bark = N.join([bark, tw], "bark")

# carve the bark: vertical grooves (stretched noise along the trunk), knots, a gentle bulge at the flare
me = bark.data
me.calc_loop_triangles()
gro = {}
for v in me.vertices:
    p = v.co
    n = v.normal
    k = noise.noise(Vector((p.x * 0.9, p.y * 0.9, p.z * 0.08)) + Vector((seed, 0, 0)))
    ridge = 1 - abs(k)
    groove = ridge ** 3
    amp = 0.2 * R0 * max(0.04, 1 - p.z / (H * 0.42))   # deep grooves low on the trunk, smooth slim limbs up top
    v.co = p + n * (groove - 0.5) * amp
    gro[v.index] = groove

col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
dark, mid, light = (srgb(c) for c in S["bark"])  # groove, bark, ridge highlight
moss, mossL = srgb((60, 104, 74)), srgb((116, 158, 100))
for poly in me.polygons:
    for li in poly.loop_indices:
        vi = me.loops[li].vertex_index
        v = me.vertices[vi]
        g = gro[vi]
        h = v.co.z
        c = mix(dark, mid, 0.1 + 0.9 * g ** 0.7)
        c = mix(c, light, max(0.0, g - 0.75) * 2.2)
        # darker toward the ground (occlusion), a touch warmer up the limbs
        c = mix(c, dark, max(0.0, 1 - (h + 1.0) / 3.5) * 0.6)
        # moss on the upward faces of the roots and the foot, patchy
        up = v.normal.z
        mz = max(0.0, 1 - max(h, 0) / (R0 * 2.4))
        patch = 0.5 + 0.5 * noise.noise(v.co * 0.35 + Vector((0, seed, 0)))
        mk = max(0.0, up * 1.4 - 0.15) * mz * (0.4 + patch)
        if mk > 0.05:
            c = mix(c, mix(moss, mossL, patch), min(1.0, mk))
        col.data[li].color = (c[0], c[1], c[2], 1)

# ------------------------------------------------------------------------------------------------ moss mound
mb = bmesh.new()
# a radial disc (rings x spokes): a clean round rim, denser near the trunk where the roots meet it
RINGS, SPOKES = 11, 44
RMAX = R0 * 3.2
centre_v = mb.verts.new((0, 0, R0 * 0.2))
ringv = []
for i in range(1, RINGS + 1):
    t = (i / RINGS) ** 1.25
    row = []
    for j in range(SPOKES):
        ang = j / SPOKES * math.tau
        edge = 0.82 + 0.14 * noise.noise(Vector((math.cos(ang) * 2, math.sin(ang) * 2, seed)))
        r = t * RMAX * edge
        k = max(0.0, 1 - t)
        z = (k ** 1.6) * R0 * 0.24 + 0.12 * noise.noise(Vector((math.cos(ang) * r, math.sin(ang) * r, 0)) * 0.5) * k - 0.25
        if t > 0.8:
            z -= (t - 0.8) / 0.2 * 1.6   # the rim dives under the terrain
        row.append(mb.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))
    ringv.append(row)
for j in range(SPOKES):
    mb.faces.new((centre_v, ringv[0][j], ringv[0][(j + 1) % SPOKES]))
for i in range(RINGS - 1):
    for j in range(SPOKES):
        a_, b_ = ringv[i][j], ringv[i][(j + 1) % SPOKES]
        c_, d_ = ringv[i + 1][(j + 1) % SPOKES], ringv[i + 1][j]
        mb.faces.new((a_, d_, c_, b_))
mossM = N.obj_from_bmesh(mb, "moss")
for p in mossM.data.polygons:
    p.use_smooth = True
mcol = mossM.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
GRASS = srgb((46, 88, 52))   # the island's grass, so the rim disappears into it
for poly in mossM.data.polygons:
    for li in poly.loop_indices:
        v = mossM.data.vertices[mossM.data.loops[li].vertex_index]
        f = 0.5 + 0.5 * noise.noise(v.co * 0.45 + Vector((seed, 9, 0)))
        c = mix(srgb((50, 92, 58)), srgb((112, 154, 88)), f * 0.8)
        rr = Vector((v.co.x, v.co.y)).length / RMAX
        c = mix(c, GRASS, max(0.0, min(1.0, (rr - 0.3) / 0.35)))
        c = mix(c, srgb((70, 58, 50)), max(0.0, 0.18 - rr) * 2.5)   # bare earth right at the foot
        mcol.data[li].color = (c[0], c[1], c[2], 1)
bark = N.join([bark, mossM], "bark")
for poly in bark.data.polygons:
    poly.use_smooth = True

# ---------------------------------------------------------------------------------------------------- crown
# The crown is a set of separate blossom clouds, one per branch end (the painted-sakura look: masses with gaps the
# limbs show through). Each cloud is a flattened shelf (flat underside, domed top) crusted with small round
# florets so its outline scallops; all are fused by a voxel remesh into one clean skin. Each cloud keeps its own
# normals (from its own centre), so it shades as one soft round mass.
groups = []   # greedy clustering of branch ends into clouds
for (p, s) in sorted(tips, key=lambda t: -t[0].z):
    for g in groups:
        c = sum((q for q, _ in g), Vector()) / len(g)
        if (p - c).length < H * 0.15:
            g.append((p, s))
            break
    else:
        groups.append([(p, s)])
masses = []
for g in groups:
    c = sum((q for q, _ in g), Vector()) / len(g)
    r = max((q - c).length + t * 0.8 for q, t in g)
    r = min(H * 0.2, max(H * 0.11, r))
    masses.append((c + Vector((0, 0, r * 0.06)), r))


def cloud_k(p):
    """how deep p is in the nearest blossom cloud (1 = on its skin, <1 inside), with the flat underside"""
    best = 1e9
    for (c, r) in masses:
        d = p - c
        d.z /= S["flat"] * (0.55 if d.z < 0 else 1.0)
        best = min(best, d.length / r)
    return best


# the limbs fade into the cloud's shade as they reach it, so they melt into the blossom (no hard cut)
_deep = tuple(x * 0.6 for x in mix(srgb(S["leaf"][0]), srgb(S["bark"][0]), 0.7))
_bc = bark.data.color_attributes["Col"]
for poly in bark.data.polygons:
    for li in poly.loop_indices:
        v = bark.data.vertices[bark.data.loops[li].vertex_index]
        if v.co.z < trunkH * 0.8:
            continue
        k = cloud_k(v.co)
        f = max(0.0, min(1.0, (1.45 - k) / 0.6))
        if f > 0:
            c0 = _bc.data[li].color
            c = mix((c0[0], c0[1], c0[2]), _deep, f * 0.75)
            _bc.data[li].color = (c[0], c[1], c[2], 1)
# where each limb pierces a cloud's skin: a ring of entry points, later tufted with blossom cards
entries = []
for (i, j) in core.e:
    a_, b_ = core.p[i], core.p[j]
    ka, kb = cloud_k(a_), cloud_k(b_)
    if (ka - 1.0) * (kb - 1.0) < 0:
        t = (ka - 1.0) / (ka - kb)
        entries.append((a_.lerp(b_, t), max(core.r[i], core.r[j])))
bm = bmesh.new()


def blob(c, r, flat, off, bumps, under=0.55):
    sub = bmesh.new()
    bmesh.ops.create_icosphere(sub, subdivisions=3, radius=1.0)
    for v in sub.verts:
        d = v.co.normalized()
        rr = r * (1 + bumps * fbm(d * 1.8 + off, 2))
        z = d.z * flat * (under if d.z < 0 else 1.0)
        v.co = c + Vector((d.x * rr, d.y * rr, z * rr))
    me2 = bpy.data.meshes.new("c")
    sub.to_mesh(me2)
    sub.free()
    vmap = [bm.verts.new(v.co) for v in me2.vertices]
    for poly in me2.polygons:
        bm.faces.new([vmap[i] for i in poly.vertices])
    bpy.data.meshes.remove(me2)


for mi, (c, r) in enumerate(masses):
    off = Vector((mi * 13.1, seed * 3.7, 5))
    blob(c, r, S["flat"], off, 0.12)
    # florets over the top and sides; a few hang below the rim
    nf = int(22 + r * 1.6)
    for k in range(nf):
        u = rng.uniform(-0.6, 1.0)
        th = rng.uniform(0, math.tau)
        d = Vector((math.cos(th) * math.sqrt(1 - u * u), math.sin(th) * math.sqrt(1 - u * u), u))
        rim = Vector((d.x * r, d.y * r, d.z * r * S["flat"] * (0.55 if u < 0 else 1)))
        fr = r * rng.uniform(0.16, 0.4) * (0.8 if u < 0 else 1.0)
        blob(c + rim * rng.uniform(0.88, 0.97), fr, 0.85, off + Vector((k, 0, 0)), 0.1)
    if S.get("drip"):
        # wisteria: flower trails hanging from the underside, chains of shrinking beads that fuse into tapered cones
        for k in range(int(9 + r * 0.9)):
            th = rng.uniform(0, math.tau)
            rr = r * math.sqrt(rng.uniform(0.05, 0.85))
            top = c + Vector((math.cos(th) * rr, math.sin(th) * rr, -r * S["flat"] * 0.4))
            L = r * rng.uniform(0.51, 1.09)
            for j in range(5):
                t = j / 4
                blob(top + Vector((math.sin(k + t*2.1)*0.19 + L*.14*t*t, .19*math.cos(k+t), -L*t)), r * 0.155 * (1 - 0.67 * t), 1.38, off + Vector((k, j, 0)), 0.18)
# soft lobes hanging round each limb where it enters, so the blossom swallows the fork instead of slicing it
for ei, (ep, er) in enumerate(entries):
    blob(ep + Vector((0, 0, -er * 0.6)), er * 2.2 + 1.2, 0.8, Vector((ei * 7.7, seed, 2)), 0.14)
crown = N.obj_from_bmesh(bm, "crown")
m = crown.modifiers.new("vox", "REMESH")
m.mode = "VOXEL"
m.voxel_size = H * 0.014
m.use_smooth_shade = True
N.apply_mods(crown)
target = 3200
if len(crown.data.vertices) > target:
    d = crown.modifiers.new("dec", "DECIMATE")
    d.ratio = target / len(crown.data.vertices)
    N.apply_mods(crown)
cm = crown.data
for p in cm.polygons:
    p.use_smooth = True
lo = Vector((1e9,) * 3)
hi = Vector((-1e9,) * 3)
for v in cm.vertices:
    lo = Vector(map(min, lo, v.co))
    hi = Vector(map(max, hi, v.co))
cm.update()
normals, own = [], []
for v in cm.vertices:
    # the cloud this vertex belongs to: the one whose (flattened) surface it is nearest
    best, bi = 1e9, 0
    for mi, (c, r) in enumerate(masses):
        d = v.co - c
        d.z /= S["flat"]
        k = d.length / r
        if k < best:
            best, bi = k, mi
    c, r = masses[bi]
    d = v.co - (c - Vector((0, 0, r * 0.25)))
    e = Vector((d.x, d.y, d.z / (S["flat"] ** 2))).normalized()
    normals.append(tuple((e * 0.8 + v.normal * 0.2).normalized()))
    own.append((bi, best))
cm.normals_split_custom_set_from_vertices(normals)

shade, base_c, top = (srgb(c) for c in S["leaf"])
fleck = srgb(S["fleck"])
KEY = Vector((0.35, -0.25, 0.9)).normalized()


def leaf_colour(co, n, k, hz, jitter=0.0):
    lightf = 0.5 + 0.5 * n.dot(KEY)   # soft key from above
    c = mix(shade, base_c, 0.15 + lightf * 0.95)
    c = mix(c, top, max(0.0, lightf - 0.6) * 2.3)
    crease = max(0.0, 0.92 - k) * 2.2  # occlusion in the creases and under each cloud
    c = mix(c, shade, min(0.6, crease) + max(0.0, -n.z) * 0.35)
    c = mix(c, shade, max(0.0, 0.45 - hz) * 0.45)
    f = noise.noise(co * 0.9 + Vector((seed, 3, 7)))   # broad patches of paler blossom
    if f > 1 - S["fleckAmt"] * 2.0:
        c = mix(c, fleck, min(1.0, (f - (1 - S["fleckAmt"] * 2.0)) * 3.0) * (0.3 + 0.7 * lightf))
    # Broad skylight on upper crowns, reflected meadow light on low leaves.
    cloud = noise.noise(co * .31 + Vector((seed,0,4)))
    edge = max(0,min(1,.44 + .67*cloud + .38*n.z))
    c = mix(c, shade, .22*(1-edge))
    c = mix(c, top, .20*edge*edge)
    if n.z < -.12:
        c = mix(c, base_c, -.19*n.z)
    if jitter:
        c = tuple(max(0.0, min(1.0, x * (1 + jitter))) for x in c)
    return c


vcol = []
for v in cm.vertices:
    bi, k = own[v.index]
    hz = (v.co.z - lo.z) / max(1e-3, hi.z - lo.z)
    vcol.append(leaf_colour(v.co, Vector(normals[v.index]), k, hz))

# ------------------------------------------------------------------------------------------------- leaf cards
# Thousands of small leaf / blossom cards scattered over the cloud surface (the anime-foliage method: cards on a
# hull, shaded with the hull's normals). Each card is a slightly cupped diamond, two-sided, coloured from the
# hull under it with its own small variation, so the crown reads as many leaves while still lighting as one soft
# mass. The hull itself is pulled in and darkened to fill the gaps between cards.
tri = []
area = 0.0
cm.calc_loop_triangles()
for lt in cm.loop_triangles:
    vs = [cm.loops[li].vertex_index for li in lt.loops]
    a_ = lt.area
    area += a_
    tri.append((area, vs))
NCARD = int(min(S.get("cards", 3700), area / (S.get("card", 2.0) ** 2) * 2.0))
cards = []   # (verts[4] positions, normals[4], colours[4])
import bisect
cum = [t[0] for t in tri]
for i in range(NCARD):
    x = rng.uniform(0, area)
    vs = tri[min(len(tri) - 1, bisect.bisect_left(cum, x))][1]
    u, w = rng.random(), rng.random()
    if u + w > 1:
        u, w = 1 - u, 1 - w
    bc = (1 - u - w, u, w)
    p = sum((cm.vertices[vs[j]].co * bc[j] for j in range(3)), Vector())
    n = sum((Vector(normals[vs[j]]) * bc[j] for j in range(3)), Vector()).normalized()
    col = tuple(sum(vcol[vs[j]][ch] * bc[j] for j in range(3)) for ch in range(3))
    L = S.get("card", 2.0) * rng.uniform(0.75, 1.3)
    W = L * S.get("cardW", 0.62) * .86
    if S.get("drip") and n.z < -0.25:
        L *= 0.38   # wisteria undersides: small soft petals, not big leaf points seen from below
        W = L * 0.85
    c = p + n * rng.uniform(0.0, 0.3) * L
    # card plane: mostly facing out, tilted and twisted at random; tips droop a little
    t = n.cross(Vector((0, 0, 1)))
    if t.length < 0.1:
        t = n.cross(Vector((1, 0, 0)))
    t.normalize()
    t = Matrix.Rotation(rng.uniform(0, math.tau), 3, n) @ t
    fn = (n + Vector((rng.uniform(-0.4, 0.4), rng.uniform(-0.4, 0.4), rng.uniform(-0.2, 0.45)))).normalized()
    b = fn.cross(t).normalized()
    t = b.cross(fn).normalized()
    tip = c + t * L * 0.5 - Vector((0, 0, L * 0.1))
    root = c - t * L * 0.5
    # a rounded leaf: two points each side, cupped toward the light
    a1 = c + t * L * 0.22 + b * W * 0.45 + fn * L * 0.1
    a2 = c - t * L * 0.2 + b * W * 0.4 + fn * L * 0.06
    b1 = c + t * L * 0.22 - b * W * 0.45 + fn * L * 0.1
    b2 = c - t * L * 0.2 - b * W * 0.4 + fn * L * 0.06
    jit = rng.uniform(-0.04, 0.04)
    cc = tuple(max(0.0, min(1.0, x * (1 + jit))) for x in col)
    if rng.random() < S["fleckAmt"] * 0.4:
        cc = mix(cc, fleck, 0.25)   # a few pale blossoms / new leaves catching the light
    tipc = mix(cc, top, 0.1)
    nn = (n * 0.85 + fn * 0.15).normalized()
    cards.append(((root, a2, a1, tip, b1, b2), nn, (mix(cc, shade, 0.12), cc, cc, tipc, cc, cc)))

nMain = len(cards)
# entry tufts: a collar of blossom cards round each limb where it enters a cloud, hiding the seam
for (ep, er) in entries:
    nt = int(min(60, 14 + er * 18))
    cc0 = mix(base_c, shade, 0.35)
    for i in range(nt):
        th = rng.uniform(0, math.tau)
        rad = er * rng.uniform(1.1, 2.6) + rng.uniform(0, 1.2)
        c = ep + Vector((math.cos(th) * rad, math.sin(th) * rad, rng.uniform(-0.8, 0.6)))
        n = Vector((math.cos(th) * 0.7, math.sin(th) * 0.7, -0.5)).normalized()
        L = S.get("card", 2.0) * rng.uniform(0.7, 1.15)
        W = L * S.get("cardW", 0.62) * .86
        t = n.cross(Vector((0, 0, 1))).normalized()
        t = Matrix.Rotation(rng.uniform(0, math.tau), 3, n) @ t
        b = n.cross(t).normalized()
        tip = c + t * L * 0.5 - Vector((0, 0, L * 0.12))
        root = c - t * L * 0.5
        a1 = c + t * L * 0.22 + b * W * 0.45 + n * L * 0.1
        a2 = c - t * L * 0.2 + b * W * 0.4 + n * L * 0.06
        b1 = c + t * L * 0.22 - b * W * 0.45 + n * L * 0.1
        b2 = c - t * L * 0.2 - b * W * 0.4 + n * L * 0.06
        cc = tuple(max(0.0, min(1.0, x * (1 + rng.uniform(-0.06, 0.06)))) for x in cc0)
        nn = (n * 0.5 + Vector((0, 0, 0.5))).normalized()
        cards.append(((root, a2, a1, tip, b1, b2), nn, (mix(cc, shade, 0.2), cc, cc, cc, cc, cc)))

if len(cards) > 3720:   # make room for the tufts: drop random crown cards, keep every tuft
    over = len(cards) - 3720
    drop = set(rng.sample(range(nMain), min(nMain, over)))
    cards = [c for i, c in enumerate(cards) if i not in drop]

# pull the hull in and darken it: it only shows through the gaps, as depth
for v in cm.vertices:
    v.co -= Vector(normals[v.index]) * S.get("card", 2.0) * 0.45
ccol = cm.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
for poly in cm.polygons:
    for li in poly.loop_indices:
        c = mix(vcol[cm.loops[li].vertex_index], shade, 0.22)
        ccol.data[li].color = (c[0], c[1], c[2], 1)
cm.normals_split_custom_set_from_vertices(normals)

leafObs = []
PER = 930   # four leaf pieces of <=930 cards (the island markers list Leaf1-4; a Studio script holds <200k chars)
for gi in range(0, len(cards), PER):
    chunk = cards[gi:gi + PER]
    verts, faces, cols, nrm = [], [], [], []
    for (q, nn, cs) in chunk:
        o = len(verts)
        verts += [tuple(x) for x in q]
        cols += list(cs)
        nrm += [tuple(nn)] * 6
        fan = [(o, o + 1, o + 2), (o, o + 2, o + 3), (o, o + 3, o + 4), (o, o + 4, o + 5)]
        faces += fan + [(x, z, y) for (x, y, z) in fan]   # both sides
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
    ob3 = bpy.data.objects.new("Leaf%d" % (len(leafObs) + 1), me3)
    sc.collection.objects.link(ob3)
    leafObs.append(ob3)

# ------------------------------------------------------------------------------------------------- output
name = "Tree%s%d" % (species, seed)
tb = sum(len(o.data.polygons) for o in (bark, crown))
print("TREE", name, "cards", len(cards), "H %.1f" % H, "tips", len(tips), "masses", len(masses), "bark verts", len(bark.data.vertices), "crown verts", len(crown.data.vertices))
os.makedirs(outdir, exist_ok=True)
if os.environ.get("TREE_HULL"):
    for o in leafObs:
        o.hide_render = True
if os.environ.get("TREE_BARE"):
    for o in [crown] + leafObs:
        o.hide_render = True
N.render(([bark] if os.environ.get("TREE_BARE") else [bark, crown] + leafObs), outdir, "%s_%s" % (name, TAG), views=((30, 10), (150, 22), (260, 4)), size=(800, 600), mood="day", dist=H * 2.3, floor=0.0)
if "--base" in a:   # close look at where the trunk meets the ground
    cam = bpy.context.scene.camera
    cam.location = Vector((R0 * 7, -R0 * 7, R0 * 2.2))
    cam.rotation_euler = (Vector((0, 0, R0 * 1.5)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = os.path.join(outdir, "%s_%s_base.png" % (name, TAG))
    bpy.ops.render.render(write_still=True)
if "--eye" in a:   # a player's view: standing under the crown's edge, looking at the limbs
    cam = bpy.context.scene.camera
    cam.location = Vector((H * 0.62, -H * 0.62, 5.0))
    cam.rotation_euler = (Vector((0, 0, trunkH * 1.7)) - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = os.path.join(outdir, "%s_%s_eye.png" % (name, TAG))
    bpy.ops.render.render(write_still=True)
if EXPORT:
    mdir = os.path.join(ROOT, "src", "shared", "Meshes")
    boxes = []
    for (c, hxy, hz) in trunkBoxes:
        boxes.append(((c.x - hxy, c.y - hxy, c.z - hz), (c.x + hxy, c.y + hxy, c.z + hz)))
    # the root flare: a squat box round the foot, so nobody stands inside the roots
    boxes.append(((-R0 * 1.3, -R0 * 1.3, 0.0), (R0 * 1.3, R0 * 1.3, R0 * 1.1)))
    nv, nt = N.export_luau(bark, os.path.join(mdir, name + "_Bark.luau"), name + "_Bark", sharp=70, boxes=boxes,
                           origin=(0, 0, 0), quant=6)
    cv, ct = N.export_luau(crown, os.path.join(mdir, name + "_Crown.luau"), name + "_Crown", normals=True,
                           origin=(0, 0, 0), quant=6)
    for ob3 in leafObs:
        lv, lt_ = N.export_luau(ob3, os.path.join(mdir, name + "_" + ob3.name + ".luau"), name + "_" + ob3.name,
                                normals=True, origin=(0, 0, 0), quant=6)
        print("EXPORT", ob3.name, lv, lt_)
    print("PARTS", ",".join(["Bark", "Crown"] + [o.name for o in leafObs]))
    print("EXPORT bark", nv, nt, "crown", cv, ct)
