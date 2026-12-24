"""Moonwell Sanctum style: the stone, moss and moon colours every temple piece shares, and the block builders.

Reference: weathered limestone temples in wet forest (Angkor's moss-capped blocks, Roman ashlar coursing), toned to
the Moonveil dusk palette (PLAN.md): cool moon-grey stone, a few warmer and paler blocks, damp dark feet, moss on
every surface water sits on.
"""
import math, random
import bmesh
import nimlib as N

STONE = N.rgb(150, 156, 176)
DARK = N.rgb(88, 94, 120)
LIGHT = N.rgb(204, 208, 222)
WARM = N.rgb(170, 160, 168)
COOL = N.rgb(128, 140, 170)
PALE = N.rgb(196, 198, 210)
MOSS = N.rgb(86, 138, 84)
MOSS2 = N.rgb(120, 170, 104)
MOON = N.rgb(214, 228, 255)
GROUT = N.rgb(58, 62, 82)

rng = random.Random(7)


def seed(n):
    rng.seed(n)


def block_tint(vary=0.10):
    """Each block is cut from its own stone: mostly moon-grey, some warmer, cooler or weathered pale."""
    r = rng.random()
    base = STONE if r < 0.55 else WARM if r < 0.72 else COOL if r < 0.9 else PALE
    t = rng.uniform(-vary, vary)
    return N.mix(base, LIGHT if t > 0 else DARK, abs(t) * 2.4)


def painter(tint, moss_amt, ground_moss=True, foot=1.6):
    def f(p, n, fi, mi):
        c = N.stone(p, n, tint, DARK, LIGHT, MOSS, moss_amt, 1.1)
        if p.z < foot:
            c = N.mix(c, DARK, (foot - p.z) / foot * 0.45)
        if ground_moss:
            g = N.noise.noise(N.Vector((p.x / 1.3, p.y / 1.3, 3.1)))
            if p.z < 1.5 + g * 1.4 and abs(n.z) < 0.5:
                c = N.mix(c, MOSS, 0.75)
        if n.z < -0.4:
            c = N.mix(c, DARK, 0.35)
        return c
    return f


def box(bm, lo, hi):
    v = [bm.verts.new((x, y, z)) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
        bm.faces.new([v[i] for i in f])


def block(parts, lo, hi, bev=0.1, seg=1, moss=0.15, vary=0.10, tint=None, **kw):
    """One bevelled stone block, painted with its own tint, appended to parts."""
    bm = bmesh.new()
    box(bm, lo, hi)
    ob = N.obj_from_bmesh(bm, "block")
    if bev > 0:
        N.bevel(ob, bev, seg)
        N.apply_mods(ob)
    N.paint(ob, painter(tint or block_tint(vary), moss, **kw))
    parts.append(ob)
    return ob


def lathe(parts, profile, segs=24, name="lathe", colour=None, z0=0.0, cx=0.0, cy=0.0):
    """Spin a (radius, height) profile round the Z axis; capped at both ends."""
    bm = bmesh.new()
    rings = []
    for (r, h) in profile:
        ring = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            ring.append(bm.verts.new((cx + math.cos(a) * r, cy + math.sin(a) * r, z0 + h)))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for i in range(segs):
            k = (i + 1) % segs
            bm.faces.new((rings[j][i], rings[j][k], rings[j + 1][k], rings[j + 1][i]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    ob = N.obj_from_bmesh(bm, name)
    if colour:
        N.paint(ob, colour)
    parts.append(ob)
    return ob


LEAF = N.rgb(92, 150, 96)
LEAF2 = N.rgb(140, 192, 120)
VINE = N.rgb(84, 92, 70)


def ivy(parts, path, leaf_every=0.22, leaf_size=0.75, thick=0.08, seedn=0, cluster=3):
    """A vine along a list of points (a thin tube) with leaves either side, each leaf a small two-sided
    heart-ish shape tilted out from the surface. path: [(Vector point, Vector outward normal)]."""
    r = random.Random(seedn)
    bm = bmesh.new()
    rings = []
    for i, (p, nrm) in enumerate(path):
        nxt = path[min(i + 1, len(path) - 1)][0] - path[max(i - 1, 0)][0]
        t = nxt.normalized()
        s = t.cross(nrm).normalized()
        ring = []
        for k in range(4):
            a = k * math.pi / 2
            ring.append(bm.verts.new(p + (s * math.cos(a) + nrm * math.sin(a)) * thick))
        rings.append(ring)
    for j in range(len(rings) - 1):
        for k in range(4):
            q = (k + 1) % 4
            bm.faces.new((rings[j][k], rings[j][q], rings[j + 1][q], rings[j + 1][k]))
    vine = N.obj_from_bmesh(bm, "vine")
    N.paint(vine, lambda p, n, fi, mi: VINE)
    parts.append(vine)
    # leaves
    bm = bmesh.new()
    dist = 0.0
    for i in range(1, len(path)):
        p0, n0 = path[i - 1]
        p1, _ = path[i]
        seg = (p1 - p0).length
        dist += seg
        while dist > leaf_every:
            dist -= leaf_every
            t = (p1 - p0).normalized()
            sideax = t.cross(n0).normalized()
            for c in range(r.randint(1, cluster)):
                side = sideax * r.uniform(-1, 1)
                sz = leaf_size * r.uniform(0.6, 1.15)
                base = p1 + n0 * 0.05
                # leaves lie mostly flat on the surface, fanned to either side, tips a little out and down
                d = (side * 0.9 + n0 * 0.35 - t * r.uniform(0.1, 0.6)).normalized()
                tip = base + d * sz
                w = d.cross(n0).normalized() * sz * 0.42
                mid = base + (tip - base) * 0.42
                quad = [base, mid + w, tip, mid - w]
                vs = [bm.verts.new(q) for q in quad]
                bm.faces.new(vs)
                vs2 = [bm.verts.new(q - n0 * 0.012) for q in quad]
                bm.faces.new(list(reversed(vs2)))
    leaves = N.obj_from_bmesh(bm, "leaves")
    N.paint(leaves, lambda p, n, fi, mi: N.mix(LEAF, LEAF2, (N.noise.noise(p * 1.3) + 1) / 2))
    parts.append(leaves)
