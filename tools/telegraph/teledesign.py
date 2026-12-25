"""teledesign: the Moonwell Sanctum's attack telegraphs, designed and previewed offline, exported for the game.

Every monster gets its own warning shape, drawn in its own material, instead of one red circle (the brief: "use
references from Genshin or Wukong"). Genshin's enemy tells are shaped and themed (a Ruin Guard's missile circles, a
Lawachurl's shockwave rings, Raiden's rune circles), they fill from the source and flash on the last beat; Black
Myth: Wukong draws almost nothing on the ground and leans on the body's wind-up, so our ground marks stay thin and
elegant (bright edge, faint fill) and the monster's own pose carries the rest; FFXIV's AoE grammar (circle, cone,
line, donut) keeps every shape readable at a glance.

Each design is two flat meshes in a unit frame (radius 1, or length 1 forward): an OUTLINE (crisp edge and the
pattern, shown at once) and a FILL (soft body, the game scales it from the source over the wind-up: when it reaches
the edge the blow lands). Vertex alpha makes soft edges. Forward is -Z (Roblox's look direction), x to the right.

    python tools/telegraph/teledesign.py preview <outdir> [design ...]   # game-camera renders, 0% / 60% / 100% / hit
    python tools/telegraph/teledesign.py export                          # src/shared/Meshes/Tele<Design><Part>.luau
    python tools/telegraph/teledesign.py sheet <outdir>                  # all designs on one contact sheet

Revisions are logged in tools/telegraph/REVISIONS.md.
"""
import math, os, random, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
MESHES = os.path.join(HERE, "..", "..", "src", "shared", "Meshes")

# ---------------------------------------------------------------------------------------------------------------
# geometry: a design is a list of triangles; a vertex is (x, f, alpha, tint) in the unit frame, f forward


class Mesh:
    def __init__(self):
        self.tris = []

    def tri(self, a, b, c):
        self.tris.append((a, b, c))

    def quad(self, a, b, c, d):
        self.tri(a, b, c)
        self.tri(a, c, d)

    def extend(self, other):
        self.tris.extend(other.tris)


def V(x, f, a, t=1.0):
    return (x, f, a, t)


def ribbon(m, pts, width, core=1.0, soft=0.55, tint=1.0, taper=None, closed=False):
    """A glowing stroke along a polyline: five lanes across (0, soft, core, soft, 0 alpha) so the line is crisp in
    the middle and feathered at the sides. width: total; taper(t) scales width and alpha along the stroke (0..1)."""
    n = len(pts)
    if n < 2:
        return
    rows = []
    for i in range(n):
        p = pts[i]
        if closed:
            a, b = pts[(i - 1) % n], pts[(i + 1) % n]
        else:
            a = pts[max(0, i - 1)]
            b = pts[min(n - 1, i + 1)]
        tx, tf = b[0] - a[0], b[1] - a[1]
        L = math.hypot(tx, tf) or 1.0
        nx, nf = -tf / L, tx / L
        t = i / (n - 1) if not closed else 0.5
        k = taper(t) if taper else 1.0
        w = width * k / 2
        al = k if taper else 1.0
        offs = [(-1.0, 0.0), (-0.45, soft), (0.0, core), (0.45, soft), (1.0, 0.0)]
        rows.append([V(p[0] + nx * w * o, p[1] + nf * w * o, al * aa, tint) for (o, aa) in offs])
    last = n if closed else n - 1
    for i in range(last):
        r0, r1 = rows[i], rows[(i + 1) % n]
        for j in range(4):
            m.quad(r0[j], r1[j], r1[j + 1], r0[j + 1])


def arc_pts(r, a0, a1, steps=None, cx=0.0, cf=0.0):
    """An arc; angles like polar(): 0 = forward, positive to the right."""
    steps = steps or max(6, int(abs(a1 - a0) * r * 40))
    return [(cx + math.sin(a0 + (a1 - a0) * i / steps) * r, cf + math.cos(a0 + (a1 - a0) * i / steps) * r) for i in range(steps + 1)]


def fan(m, centre, rim, a_centre, a_rim, tint=1.0, closed=True):
    """Triangles from a centre to a rim loop: a soft-filled shape."""
    c = V(centre[0], centre[1], a_centre, tint)
    n = len(rim)
    for i in range(n if closed else n - 1):
        p, q = rim[i], rim[(i + 1) % n]
        m.tri(c, V(p[0], p[1], a_rim, tint), V(q[0], q[1], a_rim, tint))


def band(m, inner, outer, a_in, a_out, tint=1.0):
    """A strip between two equal-length point lists (alpha from inner to outer)."""
    for i in range(len(inner) - 1):
        m.quad(V(*inner[i], a_in, tint), V(*inner[i + 1], a_in, tint), V(*outer[i + 1], a_out, tint), V(*outer[i], a_out, tint))


def dot(m, cx, cf, r, a=1.0, tint=1.0, n=10):
    rim = [(cx + math.cos(2 * math.pi * i / n) * r, cf + math.sin(2 * math.pi * i / n) * r) for i in range(n)]
    c = V(cx, cf, a, tint)
    for i in range(n):
        p, q = rim[i], rim[(i + 1) % n]
        m.tri(c, V(p[0], p[1], 0.0, tint), V(q[0], q[1], 0.0, tint))


def polar(r, ang):
    # ang 0 = forward (+f), positive to the right (+x)
    return (math.sin(ang) * r, math.cos(ang) * r)


# ---------------------------------------------------------------------------------------------------------------
# the designs: each returns (outline Mesh, fill Mesh, info)

DESIGNS = {}


def design(name, kind, colour, about):
    def deco(fn):
        DESIGNS[name] = {"fn": fn, "kind": kind, "colour": colour, "about": about}
        return fn
    return deco


@design("Glass", "circle", (196, 168, 255), "Shardveil shard circle: a pane about to shatter, faceted fill, radial cracks")
def glass():
    rr = random.Random(7)
    o, f = Mesh(), Mesh()
    n = 15
    rim = []
    for i in range(n):
        a = 2 * math.pi * (i + rr.uniform(-0.25, 0.25)) / n
        rim.append(polar(1.0 + rr.uniform(-0.035, 0.02), a))
    ribbon(o, rim, 0.05, closed=True)
    # shards breaking off the rim, pointing out
    for i in rr.sample(range(n), 6):
        p = rim[i]
        a = math.atan2(p[0], p[1])
        tip = polar(1.0 + rr.uniform(0.07, 0.13), a + rr.uniform(-0.04, 0.04))
        l, r = polar(0.98, a - 0.05), polar(0.98, a + 0.05)
        o.tri(V(*l, 0.9), V(*tip, 0.5), V(*r, 0.9))
    # cracks from the impact point, zigzagging, a branch or two
    for i in range(9):
        a = 2 * math.pi * (i + rr.uniform(-0.3, 0.3)) / 9
        pts = [(0.0, 0.0)]
        r = 0.0
        while r < 0.93:
            r = min(0.95, r + rr.uniform(0.16, 0.26))
            pts.append(polar(r, a + rr.uniform(-0.09, 0.09)))
        ribbon(o, pts, 0.022, core=0.75, soft=0.35, taper=lambda t: 0.35 + 0.65 * (1 - abs(t - 0.6)))
        if rr.random() < 0.7:
            k = rr.randint(1, len(pts) - 2)
            b = pts[k]
            bb = polar(math.hypot(*b) + 0.2, math.atan2(b[0], b[1]) + rr.choice((-0.3, 0.3)))
            ribbon(o, [b, bb], 0.016, core=0.55, soft=0.25, taper=lambda t: 1 - t * 0.8)
    # a broken inner ring where the pane is weakest
    for k in range(6):
        a0 = 2 * math.pi * k / 6 + 0.12
        ribbon(o, arc_pts(0.5, a0, a0 + 0.62), 0.02, core=0.6, soft=0.25, taper=lambda t: math.sin(math.pi * t))
    # fill: glass facets, every other one a shade brighter
    for i in range(n):
        p, q = rim[i], rim[(i + 1) % n]
        a = 0.34 if i % 2 == 0 else 0.2
        f.tri(V(0, 0, 0.1, 1.15), V(p[0], p[1], a, 1.15), V(q[0], q[1], a, 1.15))
    return o, f, {}


@design("Ink", "cone", (176, 150, 255), "Hollowmask claw: a calligraphy crescent, its wet lip glowing, bristle streaks, drips")
def ink():
    rr = random.Random(11)
    o, f = Mesh(), Mesh()
    half = math.radians(62)
    # the crescent stroke: thick in the middle, tapering to points, like one sweep of a brush
    steps = 40
    outer, inner = [], []
    for i in range(steps + 1):
        t = i / steps
        a = -half + 2 * half * t
        th = math.sin(math.pi * t) ** 0.8
        outer.append(polar(1.0, a))
        inner.append(polar(1.0 - 0.28 * th - 0.01, a))
    band(o, inner, outer, 0.0, 0.95, tint=1.0)
    # the hard outer lip of the stroke
    ribbon(o, outer, 0.035, taper=lambda t: 0.25 + 0.75 * math.sin(math.pi * t) ** 0.5)
    # ink pooling at the two ends of the sweep (where the brush lands and lifts)
    for s_ in (-1, 1):
        c = polar(0.97, s_ * half * 0.97)
        dot(o, c[0], c[1], 0.05, a=0.85)
        ribbon(o, [c, polar(1.1, s_ * half * 1.02)], 0.02, core=0.6, soft=0.2, taper=lambda t: 1 - t)
    # bristle streaks: many thin dry lines following the sweep
    for k in range(14):
        r = rr.uniform(0.74, 0.97)
        t0 = rr.uniform(0.03, 0.4)
        t1 = t0 + rr.uniform(0.2, 0.6)
        ribbon(o, arc_pts(r, -half + 2 * half * t0, -half + 2 * half * min(t1, 0.95)), 0.012, core=0.7, soft=0.3, taper=lambda t: math.sin(math.pi * t))
    # splatter flung past the edge
    for k in range(12):
        a = rr.uniform(-half * 0.9, half * 0.9)
        r = rr.uniform(1.04, 1.18)
        dot(o, *polar(r, a), rr.uniform(0.012, 0.035), a=0.9)
    # faint guide edges back to the claw (the reach)
    for s in (-1, 1):
        ribbon(o, [polar(0.15, s * half), polar(0.86, s * half)], 0.012, core=0.35, soft=0.15, taper=lambda t: t)
    # fill: the whole fan, darker toward the monster
    rim = [polar(1.0, -half + 2 * half * i / 30) for i in range(31)]
    fan(f, (0, 0), rim, 0.04, 0.3, closed=False)
    return o, f, {}


@design("Foxfire", "line", (150, 214, 255), "Hollowmask fox-fire bolt: a lane with flame-tongue edges and running chevrons")
def foxfire():
    o, f = Mesh(), Mesh()
    # unit lane: x -0.5..0.5 (scaled by width), forward 0..1 (scaled by length)
    for s in (-1, 1):
        pts = []
        for i in range(61):
            t = i / 60
            lick = 0.5 + 0.035 * max(0.0, math.sin(t * math.pi * 14)) ** 2
            pts.append((s * lick, t))
        ribbon(o, pts, 0.05, taper=lambda t: min(1.0, t * 8, (1 - t) * 8))
    for k in range(5):
        t = 0.18 + 0.16 * k
        ribbon(o, [(-0.3, t - 0.06), (0.0, t), (0.3, t - 0.06)], 0.05, core=0.7, soft=0.3)
    # the far end: a fox-fire flame mark
    tip = [(0, 1.02), (0.16, 0.94), (0.1, 0.9), (0.2, 0.84), (0, 0.88), (-0.2, 0.84), (-0.1, 0.9), (-0.16, 0.94)]
    fan(o, (0, 0.92), tip, 0.7, 0.35)
    f.quad(V(-0.5, 0, 0.14), V(0.5, 0, 0.14), V(0.5, 1, 0.3), V(-0.5, 1, 0.3))
    return o, f, {"lane": True}


@design("Ripple", "circle", (110, 236, 226), "Koi Wraith landing: broken ripple rings, koi-scale arcs, a splash crown")
def ripple():
    rr = random.Random(5)
    o, f = Mesh(), Mesh()
    for (r, w, gaps, al) in ((1.0, 0.05, 3, 1.0), (0.72, 0.035, 2, 0.75), (0.45, 0.028, 2, 0.6)):
        off = rr.uniform(0, 6.28)
        seg = 2 * math.pi / gaps
        for k in range(gaps):
            a0 = off + seg * k + 0.12
            a1 = off + seg * (k + 1) - 0.12
            ribbon(o, arc_pts(r, a0, a1), w, core=al, soft=al * 0.5, taper=lambda t: min(1.0, t * 6, (1 - t) * 6))
    # koi scales between the rings
    for k in range(18):
        a = 2 * math.pi * k / 18 + rr.uniform(-0.05, 0.05)
        r = rr.choice((0.585, 0.86))
        c = polar(r, a)
        ribbon(o, arc_pts(0.06, a - 1.2, a + 1.2, steps=8, cx=c[0] * 0.98, cf=c[1] * 0.98), 0.014, core=0.5, soft=0.2)
    # splash crown: drops round the middle
    for k in range(7):
        a = 2 * math.pi * k / 7
        p = polar(0.2, a)
        q = polar(0.3, a)
        ribbon(o, [p, q], 0.04, core=0.8, soft=0.3, taper=lambda t: 1 - t * 0.7)
    rim = [polar(1.0, 2 * math.pi * i / 48) for i in range(48)]
    fan(f, (0, 0), rim, 0.06, 0.24)
    return o, f, {}


@design("Lotus", "circle", (255, 178, 214), "Lotus Knight bloom: two layers of petals and a seed pod")
def lotus():
    o, f = Mesh(), Mesh()

    def petal(a, r0, r1, w):
        pts = []
        for i in range(17):
            t = i / 16
            r = r0 + (r1 - r0) * t
            side = w * math.sin(math.pi * t) ** 0.9
            pts.append((r, side))
        left = [polar(r, a + s / max(r, 0.05)) for (r, s) in pts]
        right = [polar(r, a - s / max(r, 0.05)) for (r, s) in pts]
        return left, right

    for k in range(8):
        a = 2 * math.pi * k / 8
        l, r = petal(a, 0.16, 1.0, 0.17)
        ribbon(o, l + r[::-1][1:], 0.04, closed=True)
        ribbon(o, [polar(0.24, a), polar(0.82, a)], 0.014, core=0.45, soft=0.2, taper=lambda t: math.sin(math.pi * t))
        fan(f, polar(0.55, a), l + r[::-1][1:], 0.34, 0.2)
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        l, r = petal(a, 0.16, 0.66, 0.12)
        ribbon(o, l + r[::-1][1:], 0.03, core=0.8, soft=0.4, closed=True)
    ribbon(o, arc_pts(0.15, 0, 2 * math.pi, steps=24), 0.035, closed=True)
    for k in range(6):
        dot(o, *polar(0.08, 2 * math.pi * k / 6), 0.02)
    return o, f, {}


@design("Glaive", "cone", (255, 196, 150), "Lotus Knight sweep: a 160-degree crescent with petal-tip serrations")
def glaive():
    o, f = Mesh(), Mesh()
    half = math.radians(80)
    pts = []
    n = 16
    for i in range(n * 6 + 1):
        t = i / (n * 6)
        a = -half + 2 * half * t
        bump = 0.045 * (1 - abs(((t * n) % 1.0) * 2 - 1)) ** 3
        pts.append(polar(1.0 + bump, a))
    ribbon(o, pts, 0.045, taper=lambda t: min(1.0, t * 10, (1 - t) * 10))
    for s in (-1, 1):
        ribbon(o, [polar(0.12, s * half), polar(1.0, s * half)], 0.028, core=0.8, soft=0.35, taper=lambda t: 0.2 + 0.8 * t)
    for r in (0.5, 0.76):
        for k in range(5):
            a0 = -half + 2 * half * (k + 0.15) / 5
            ribbon(o, arc_pts(r, a0, a0 + 2 * half * 0.7 / 5), 0.014, core=0.4, soft=0.15, taper=lambda t: math.sin(math.pi * t))
    rim = [polar(1.0, -half + 2 * half * i / 40) for i in range(41)]
    fan(f, (0, 0), rim, 0.05, 0.3, closed=False)
    return o, f, {}


@design("Moonfall", "circle", (206, 222, 255), "a leap's landing: a moon-rune circle, phases between two rings, an inner star")
def moonfall():
    o, f = Mesh(), Mesh()
    ribbon(o, arc_pts(1.0, 0, 2 * math.pi, steps=72), 0.05, closed=True)
    ribbon(o, arc_pts(0.84, 0, 2 * math.pi, steps=64), 0.02, core=0.7, soft=0.3, closed=True)
    for k in range(8):
        a = 2 * math.pi * k / 8
        c = polar(0.92, a)
        # a moon phase: a disc outline with a lit crescent that waxes round the ring
        ribbon(o, arc_pts(0.045, 0, 2 * math.pi, steps=14, cx=c[0], cf=c[1]), 0.012, core=0.6, soft=0.2, closed=True)
        ph = (k / 8) * 2 * math.pi
        ribbon(o, arc_pts(0.03, ph, ph + math.pi, steps=8, cx=c[0], cf=c[1]), 0.025, core=0.9, soft=0.4)
    star = [polar(0.78 if i % 2 == 0 else 0.42, 2 * math.pi * i / 16) for i in range(16)]
    ribbon(o, star, 0.022, core=0.65, soft=0.25, closed=True)
    ribbon(o, arc_pts(0.2, 0, 2 * math.pi, steps=24), 0.03, closed=True)
    rim = [polar(1.0, 2 * math.pi * i / 64) for i in range(64)]
    fan(f, (0, 0), rim, 0.06, 0.24)
    return o, f, {"spin": 0.25}


@design("Wing", "cone", (232, 204, 255), "Nocturne wing beat: a moth-wing cone, scalloped edge, veins and eye-spots")
def wing():
    o, f = Mesh(), Mesh()
    half = math.radians(52)
    # each side: a broad forewing reaching the full radius, its outer edge scalloped like a moth's, and a rounder
    # hindwing tucked behind; together they fill the cone the gust covers
    for sgn in (-1, 1):
        fore = [(0.0, 0.0)]
        for i in range(41):
            t = i / 40
            a = sgn * (0.04 + (half - 0.04) * t)
            r = 0.55 + 0.45 * math.sin(math.pi * (0.1 + 0.8 * t)) ** 0.35
            r *= 1.0 - 0.035 * (0.5 + 0.5 * math.cos(t * math.pi * 12))  # the scallops
            fore.append(polar(r, a))
        ribbon(o, fore[1:], 0.045, taper=lambda t: 0.4 + 0.6 * math.sin(math.pi * t) ** 0.3)
        ribbon(o, [fore[0], fore[1]], 0.03, core=0.7, soft=0.3)
        ribbon(o, [fore[0], fore[-1]], 0.03, core=0.7, soft=0.3)
        fan(f, (0, 0), fore[1:], 0.04, 0.3, closed=False)
        # veins: from the root, branching once near the edge
        for k in range(5):
            a = sgn * half * (0.14 + 0.18 * k)
            r_end = 0.8
            ribbon(o, [(0, 0), polar(0.5, a), polar(r_end, a + sgn * 0.06)], 0.014, core=0.5, soft=0.2, taper=lambda t: 0.3 + 0.7 * t)
            ribbon(o, [polar(0.5, a), polar(r_end - 0.05, a - sgn * 0.08)], 0.01, core=0.35, soft=0.15)
        # an eye-spot on each forewing: a ring, a pupil and a crescent of light
        c = polar(0.66, sgn * half * 0.52)
        ribbon(o, arc_pts(0.1, 0, 2 * math.pi, steps=20, cx=c[0], cf=c[1]), 0.03, closed=True)
        ribbon(o, arc_pts(0.06, -0.8, 0.8, steps=10, cx=c[0], cf=c[1]), 0.02, core=0.8, soft=0.3)
        dot(o, c[0], c[1], 0.035)
    # the body's line down the middle
    ribbon(o, [(0, 0.02), (0, 0.42)], 0.03, core=0.6, soft=0.25, taper=lambda t: 1 - t * 0.6)
    return o, f, {}


@design("Halo", "donut", (255, 214, 160), "a ring blast with a safe middle: hatched band, inner dashed ring")
def halo():
    o, f = Mesh(), Mesh()
    r0 = 0.45
    ribbon(o, arc_pts(1.0, 0, 2 * math.pi, steps=72), 0.05, closed=True)
    for k in range(16):
        a0 = 2 * math.pi * k / 16
        ribbon(o, arc_pts(r0, a0 + 0.06, a0 + 2 * math.pi / 16 - 0.06), 0.035, core=0.9, soft=0.4)
    for k in range(24):
        a = 2 * math.pi * k / 24
        ribbon(o, [polar(r0 + 0.06, a), polar(0.94, a + 0.18)], 0.016, core=0.4, soft=0.15, taper=lambda t: math.sin(math.pi * t))
    inner = [polar(r0, 2 * math.pi * i / 48) for i in range(49)]
    outer = [polar(1.0, 2 * math.pi * i / 48) for i in range(49)]
    band(f, inner, outer, 0.26, 0.18)
    return o, f, {"donut": r0}


# ---------------------------------------------------------------------------------------------------------------
# preview: a game camera over dark sanctum stone, Neon drawn as emissive, bloom like the sanctum grade


W, H = 720, 405


def ground_image():
    rr = np.random.default_rng(3)
    img = np.zeros((H, W, 3), np.float32)
    return img


def project(points, cam, target, fov=62):
    # points: (N, 3) world (x, y up, z); returns screen (N, 2) and depth
    fwd = target - cam
    fwd /= np.linalg.norm(fwd)
    right = np.cross(fwd, np.array([0, 1.0, 0]))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    rel = points - cam
    x = rel @ right
    y = rel @ up
    z = rel @ fwd
    f = 0.5 * W / math.tan(math.radians(fov) / 2)
    sx = W / 2 + f * x / z
    sy = H / 2 - f * y / z
    return np.stack([sx, sy], 1), z


def raster(acc, tris_xy, tris_a):
    """Accumulate alpha (over-blended) for 2D triangles with per-vertex alpha."""
    for (p, a) in zip(tris_xy, tris_a):
        x0 = int(max(0, math.floor(min(p[:, 0]))))
        x1 = int(min(W - 1, math.ceil(max(p[:, 0]))))
        y0 = int(max(0, math.floor(min(p[:, 1]))))
        y1 = int(min(H - 1, math.ceil(max(p[:, 1]))))
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        (ax, ay), (bx, by), (cx, cy) = p
        den = (by - cy) * (ax - cx) + (cx - bx) * (ay - cy)
        if abs(den) < 1e-9:
            continue
        w1 = ((by - cy) * (xs - cx) + (cx - bx) * (ys - cy)) / den
        w2 = ((cy - ay) * (xs - cx) + (ax - cx) * (ys - cy)) / den
        w3 = 1 - w1 - w2
        inside = (w1 >= -1e-4) & (w2 >= -1e-4) & (w3 >= -1e-4)
        if not inside.any():
            continue
        al = w1 * a[0] + w2 * a[1] + w3 * a[2]
        sub = acc[y0:y1 + 1, x0:x1 + 1]
        val = np.where(inside, al, 0.0)
        # "over" compositing of coverage
        sub[...] = sub + val * (1 - sub)


def stone_floor():
    """Dark sanctum flagstones lit by a dim moon, seen from the game camera (a rough match for the grade)."""
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    base = np.array([24, 26, 44], np.float32) / 255
    img = np.ones((H, W, 3), np.float32) * base
    # perspective tile lines: approximate by projecting a world grid
    return img


def render_design(name, scale, t_fill, out_path, extra_label="", hit=False, cam=None):
    d = DESIGNS[name]
    o, f, info = d["fn"]()
    col = np.array(d["colour"], np.float32) / 255
    cam = np.array(cam or (0.0, 11.0, 17.0))
    target = np.array((0.0, 0.0, -3.0))
    # the floor: a world grid of flagstones, shaded, projected (sampled per pixel by inverse ray)
    img = floor_render(cam, target)
    layers = []
    kind = d["kind"]
    lane = info.get("lane")
    z0 = 6.0 if kind in ("cone", "line") else 0.0  # a cone or lane starts at the monster, near the camera

    def to_world(m, s_fill):
        pts, al = [], []
        for tri in m.tris:
            for (x, fw, a, t) in tri:
                if lane:
                    wx, wz = x * 4.0 * scale, -fw * 14.0 * scale * s_fill
                else:
                    wx, wz = x * scale * s_fill, -fw * scale * s_fill
                pts.append((wx, 0.05, wz + z0))
                al.append(a)
        return np.array(pts, np.float32).reshape(-1, 3, 3), np.array(al, np.float32).reshape(-1, 3)

    def draw(m, s_fill, strength, tint):
        if not m.tris:
            return
        P, A = to_world(m, s_fill)
        flat = P.reshape(-1, 3)
        sc, z = project(flat, cam, target)
        sc = sc.reshape(-1, 3, 2)
        acc = np.zeros((H, W), np.float32)
        raster(acc, sc, A)
        layers.append((acc, strength, tint))

    # a player for scale (2 studs wide, 5 tall) standing just inside the edge
    fx = scale * 0.62 if not lane else 3.2
    fz = (-scale * 0.55 if not lane else -9.0) + z0
    pts3 = np.array([(fx - 1, 0, fz), (fx + 1, 0, fz), (fx + 1, 5, fz), (fx - 1, 5, fz)], np.float32)
    figure_sc, _ = project(pts3, cam, target)
    expand = 1.0
    if hit:
        expand = 1.1
    if t_fill > 0:
        draw(f, min(1.0, t_fill) if not hit else 1.0, 1.0, col * 0.9 + 0.1)
    draw(o, expand, 1.0, col * 0.7 + 0.3 if not hit else np.array([1, 1, 1], np.float32))
    # composite: Neon is emissive; in the sanctum grade (exposure -0.25) a bright edge sits near 1.0
    emis = np.zeros_like(img)
    for (acc, strength, tint) in layers:
        a = acc[..., None]
        img = img * (1 - a * 0.85) + tint[None, None, :] * a * 1.05 * strength
        emis += tint[None, None, :] * np.clip(acc - 0.55, 0, 1)[..., None] * 2.2
    # bloom: only what passes the threshold (the sanctum's bloom 0.62 / size 22 / threshold 0.95)
    bright = np.clip(img - 0.95, 0, None) + emis * 0.25
    bimg = Image.fromarray(np.uint8(np.clip(bright, 0, 1) * 255))
    blur = np.asarray(bimg.filter(ImageFilter.GaussianBlur(9)), np.float32) / 255
    img = img + blur * 0.62 * 1.6
    out = Image.fromarray(np.uint8(np.clip(img, 0, 1) ** (1 / 1.0) * 255))
    dr = ImageDraw.Draw(out)
    xs, ys = figure_sc[:, 0], figure_sc[:, 1]
    dr.rounded_rectangle([min(xs), min(ys), max(xs), max(ys)], radius=int((max(xs) - min(xs)) / 2), fill=(70, 74, 96), outline=(120, 124, 150))
    dr.text((8, 6), "%s  %s" % (name, extra_label), fill=(220, 220, 240))
    # a player-sized marker for scale (2 x 5 studs) at the edge
    out.save(out_path)
    return out_path


FLOOR_CACHE = {}


def floor_render(cam, target, fov=62):
    key = (tuple(cam), tuple(target))
    if key in FLOOR_CACHE:
        return FLOOR_CACHE[key].copy()
    fwd = target - cam
    fwd = fwd / np.linalg.norm(fwd)
    right = np.cross(fwd, np.array([0, 1.0, 0]))
    right /= np.linalg.norm(right)
    up = np.cross(right, fwd)
    f = 0.5 * W / math.tan(math.radians(fov) / 2)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    dx = (xx + 0.5 - W / 2) / f
    dy = -(yy + 0.5 - H / 2) / f
    dirs = fwd[None, None, :] + dx[..., None] * right[None, None, :] + dy[..., None] * up[None, None, :]
    t = -cam[1] / np.minimum(dirs[..., 1], -1e-4)
    px = cam[0] + dirs[..., 0] * t
    pz = cam[2] + dirs[..., 2] * t
    hitf = dirs[..., 1] < -1e-3
    # flagstones 4 studs, offset rows, each a slightly different shade; grout lines darker
    row = np.floor(pz / 4)
    colx = np.floor((px + (row % 2) * 2) / 4)
    h = np.sin(row * 12.9898 + colx * 78.233) * 43758.5453
    shade = (h - np.floor(h)) * 0.25 + 0.85
    gx = np.abs(((px + (row % 2) * 2) / 4) % 1 - 0.5)
    gz = np.abs((pz / 4) % 1 - 0.5)
    grout = np.clip(np.minimum(0.5 - gx, 0.5 - gz) * 30, 0, 1) * 0.35 + 0.65
    base = np.array([30, 33, 56], np.float32) / 255
    dist = np.sqrt((px - cam[0]) ** 2 + (pz - cam[2]) ** 2)
    fog = np.clip(dist / 70, 0, 1)
    img = base[None, None, :] * (shade * grout)[..., None]
    img = img * (1 - fog[..., None]) + np.array([14, 16, 34], np.float32)[None, None, :] / 255 * fog[..., None]
    img[~hitf] = np.array([10, 12, 26], np.float32) / 255
    # a figure for scale: a pale capsule 5 studs tall at x 6, z 2
    FLOOR_CACHE[key] = img
    return img.copy()


def preview(outdir, names):
    os.makedirs(outdir, exist_ok=True)
    paths = []
    for nm in names:
        d = DESIGNS[nm]
        scale = 7.0 if d["kind"] != "line" else 1.0
        row = []
        for (label, t, hit) in (("appear", 0.0, False), ("60%", 0.6, False), ("100%", 1.0, False), ("hit", 1.0, True)):
            p = os.path.join(outdir, "tele_%s_%s.png" % (nm, label.replace("%", "")))
            render_design(nm, scale, t, p, label, hit)
            row.append(p)
        paths.append(row)
    return paths


def sheet(outdir, names=None):
    names = names or list(DESIGNS)
    rows = preview(outdir, names)
    tw, th = 360, 202
    out = Image.new("RGB", (tw * 4, th * len(rows)), (8, 8, 16))
    for j, row in enumerate(rows):
        for i, p in enumerate(row):
            im = Image.open(p).resize((tw, th))
            out.paste(im, (i * tw, j * th))
    path = os.path.join(outdir, "tele_sheet.png")
    out.save(path)
    print(path)
    return path


# ---------------------------------------------------------------------------------------------------------------
# export: BlenderMesh's b64 format plus a per-vertex alpha string `a` (one digit 0..63)

B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
OFF = 131072


def b64(n, width):
    s = ""
    for _ in range(width):
        s = B64[n % 64] + s
        n //= 64
    return s


def write_mesh(path, name, m, unit=10.0):
    """unit: the frame's 1.0 becomes this many studs in the file (the game scales by radius / unit)."""
    verts, rows, arows, trows = {}, [], [], []
    pal = []
    pal_i = {}
    for tri in m.tris:
        ids = []
        for (x, fw, a, t) in tri:
            c = max(0.0, min(1.0, t / 1.2))
            hexc = "%02x%02x%02x" % (int(255 * c), int(255 * c), int(255 * c))
            if hexc not in pal_i:
                pal.append(hexc)
                pal_i[hexc] = len(pal)
            key = (round(x * unit * 100), round(-fw * unit * 100), round(a * 63), hexc)
            if key not in verts:
                verts[key] = len(verts) + 1
                rows.append(b64(key[0] + OFF, 3) + b64(OFF, 3) + b64(key[1] + OFF, 3) + b64(pal_i[hexc], 2))
                arows.append(B64[max(0, min(63, key[2]))])
            ids.append(verts[key])
        # face up (+Y): Roblox wants counter-clockwise seen from above; flip if needed
        trows.append(ids)
    # winding: compute from the stored positions
    pos = {}
    for key, idx in verts.items():
        pos[idx] = (key[0], key[1])
    out_t = []
    for ids in trows:
        (ax, az), (bx, bz), (cx, cz) = pos[ids[0]], pos[ids[1]], pos[ids[2]]
        cross = (bx - ax) * (cz - az) - (bz - az) * (cx - ax)
        if cross > 0:
            ids = [ids[0], ids[2], ids[1]]
        out_t.append(b64(ids[0], 3) + b64(ids[1], 3) + b64(ids[2], 3))
    with open(path, "w", encoding="utf-8", newline="\n") as f:
        f.write("-- generated by tools/telegraph/teledesign.py (%s); do not edit by hand\n" % name)
        f.write("return {\n\tname = %r,\n\tenc = \"b64\",\n\tframe = \"tele\",\n\tunit = %g,\n" % (name, unit))
        f.write('\tpal = "' + ";".join(pal) + '",\n')
        f.write('\tv = "' + "".join(rows) + '",\n')
        f.write('\ta = "' + "".join(arows) + '",\n')
        f.write('\tt = "' + "".join(out_t) + '",\n}\n')
    return len(verts), len(m.tris), os.path.getsize(path)


def export():
    index = []
    for nm, d in DESIGNS.items():
        o, f, info = d["fn"]()
        for part, m in (("Edge", o), ("Fill", f)):
            mod = "Tele%s%s" % (nm, part)
            v, t, size = write_mesh(os.path.join(MESHES, mod + ".luau"), mod, m)
            print(mod, v, "verts", t, "tris", size, "bytes")
        extra = ", ".join("%s = %s" % (k, ("true" if v is True else repr(v))) for k, v in info.items())
        index.append('\t%s = { kind = "%s", colour = Color3.fromRGB(%d, %d, %d)%s },' % (nm, d["kind"], *d["colour"], (", " + extra) if extra else ""))
    with open(os.path.join(MESHES, "TeleIndex.luau"), "w", encoding="utf-8", newline="\n") as f:
        f.write("-- generated by tools/telegraph/teledesign.py: the telegraph designs (Telegraphs.luau plays them)\nreturn {\n")
        f.write("\n".join(index) + "\n}\n")


if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else "sheet"
    if cmd == "preview":
        preview(sys.argv[2], sys.argv[3:] or list(DESIGNS))
    elif cmd == "sheet":
        sheet(sys.argv[2] if len(sys.argv) > 2 else os.path.join(HERE, "out"), sys.argv[3:] or None)
    elif cmd == "export":
        export()
