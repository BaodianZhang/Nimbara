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
    # rev 5: the rim is a crown of crystal points (a regular polygon outline read as "hexagon", not glass): between
    # every two rim corners the edge kinks in, so the outline alternates sharp points and notches
    crown = []
    for i in range(n):
        p, q = rim[i], rim[(i + 1) % n]
        a_p, a_q = math.atan2(p[0], p[1]), math.atan2(q[0], q[1])
        if a_q < a_p:
            a_q += 2 * math.pi
        crown.append(p)
        # rev 12: notches of uneven depth, at uneven places, and some edges left straight: a regular zigzag read as a
        # gear or a saw blade; broken glass is irregular
        if rr.random() < 0.65:
            crown.append(polar(rr.uniform(0.86, 0.96), a_p + (a_q - a_p) * rr.uniform(0.3, 0.7)))
    ribbon(o, crown, 0.045, closed=True)
    # rev 6: a starburst where the blow lands, the first thing to read
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.2
        L = 0.16 if k % 2 == 0 else 0.09
        ribbon(o, [(0.0, 0.0), polar(L, a)], 0.03, core=1.0, soft=0.5, taper=lambda t: 1 - t * 0.9)
    dot(o, 0.0, 0.0, 0.035, a=1.0)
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
        # rev 6: facets in three uneven shades (alternating two read as a pinwheel)
        a = (0.36, 0.2, 0.28)[(i * 7) % 3] + rr.uniform(-0.03, 0.03)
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
    for k in range(26):
        # rev 7: dry-brush streaks across the whole sweep, not only near the lip (the 100% frame was a flat wedge)
        r = rr.uniform(0.32, 0.97) if k >= 12 else rr.uniform(0.74, 0.97)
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
    # rev 8/13: kitsunebi flames in two staggered rows instead of arrow chevrons. Rev 13: thin teardrop outlines read
    # as raindrops, so each flame is now filled and has a second tongue inside, a round body at the front and a tip
    # flicking back toward the monster (fire trails behind a bolt that flies forward), with a wobble in the tip
    for k in range(6):
        t = 0.16 + 0.125 * k
        x = -0.19 if k % 2 == 0 else 0.19
        h = 0.085 + 0.008 * k
        def flame_pts(scale, wob):
            pts = []
            for i in range(17):
                u = 2 * math.pi * i / 16
                body = (1 + math.cos(u)) / 2            # 1 at the round front, 0 at the tip
                r = h * scale * (0.25 + 0.75 * body ** 0.6)
                ff = t + math.cos(u) * h * scale * 0.55 - (1 - body) * h * scale * 0.9
                xx = x + math.sin(u) * r * 0.75 + wob * (1 - body) ** 2 * h
                pts.append((xx, ff))
            return pts
        outer = flame_pts(1.0, 0.35 if x > 0 else -0.35)
        inner = flame_pts(0.5, 0.2 if x > 0 else -0.2)
        ribbon(o, outer, 0.024, core=0.9, soft=0.35, closed=True)
        fan(o, (x, t), outer, 0.32, 0.12)
        fan(o, (x, t + h * 0.15), inner, 0.85, 0.45)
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
    # rev 10: speed lines that follow the swing (the dotted inner arcs read as decoration, not motion): long thin arcs
    # at scattered radii, each fading at its trailing end, brighter toward the rim where the blade travels fastest
    rs = random.Random(23)
    for k in range(12):
        r = rs.uniform(0.38, 0.95)
        t0 = rs.uniform(0.0, 0.45)
        t1 = min(0.98, t0 + rs.uniform(0.3, 0.55))
        ribbon(o, arc_pts(r, -half + 2 * half * t0, -half + 2 * half * t1), 0.012 + 0.01 * r, core=0.3 + 0.5 * r, soft=0.15, taper=lambda t: t ** 1.5)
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
        # rev 11: wing-scale dust shaken off the scalloped edge, a scatter of fine dots just past it
        rd = random.Random(31 if sgn > 0 else 37)
        for k in range(14):
            t = rd.uniform(0.08, 0.95)
            dot(o, *polar(rd.uniform(1.03, 1.14), sgn * half * t), rd.uniform(0.008, 0.02), a=0.8)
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
    # rev 9: eight rune marks around the band (a plain ring read as a UI circle) and sun-ray ticks outside the rim
    for k in range(8):
        a = 2 * math.pi * k / 8 + math.pi / 8
        c = polar(0.73, a)
        tang = (math.cos(a), -math.sin(a))
        rad = (math.sin(a), math.cos(a))
        g = 0.055
        # rev 14: moon glyphs alternate with the rune (the crossed strokes read as asterisks): a crescent and a dot
        crescent = [(math.cos(w) * 0.9, math.sin(w) * 0.9) for w in [math.pi * (0.25 + 1.5 * i / 8) for i in range(9)]]
        strokes = ([(-1, -1), (1, -1)], [(0, -1), (0, 1)], [(-1, 1), (0, 0.4), (1, 1)]) if k % 2 == 0 else (crescent,)
        if k % 2 == 1:
            dot(o, c[0] + tang[0] * g * 0.3, c[1] + tang[1] * g * 0.3, 0.012, a=0.9)
        for st in strokes:
            pts = [(c[0] + (tang[0] * u + rad[0] * v) * g, c[1] + (tang[1] * u + rad[1] * v) * g) for (u, v) in st]
            ribbon(o, pts, 0.014, core=0.85, soft=0.3)
    for k in range(32):
        a = 2 * math.pi * k / 32
        L = 0.07 if k % 4 == 0 else 0.035
        ribbon(o, [polar(1.04, a), polar(1.04 + L, a)], 0.014, core=0.7, soft=0.25, taper=lambda t: 1 - t * 0.7)
    inner = [polar(r0, 2 * math.pi * i / 48) for i in range(49)]
    outer = [polar(1.0, 2 * math.pi * i / 48) for i in range(49)]
    band(f, inner, outer, 0.26, 0.18)
    return o, f, {"donut": r0}


@design("Lance", "line", (206, 176, 255), "Shardveil crystal lance (long range): a long narrow lane, faceted double edges, shard marks running toward a spearhead")
def lance():
    """Rev 15 (user: 'some areas bigger, longer range, unique'). A long-range shot: the lane is drawn for a length
    about ten times its width, so marks along it are pre-squashed (AR) to come out the right shape once stretched."""
    o, f = Mesh(), Mesh()
    AR = 10.0
    # a faceted double edge: an outer line and a thinner inner one, kinking slightly like cut crystal
    for s_ in (-1, 1):
        outer = [(s_ * (0.5 - 0.02 * (i % 2)), i / 24) for i in range(25)]
        ribbon(o, outer, 0.05, taper=lambda t: min(1.0, t * 12, (1 - t) * 6 + 0.3))
        ribbon(o, [(s_ * 0.36, 0.04), (s_ * 0.36, 0.9)], 0.02, core=0.5, soft=0.2, taper=lambda t: math.sin(math.pi * t))
    # shard marks: crystal diamonds pointing down the lane, brighter and closer together toward the tip (speed)
    t = 0.1
    k = 0
    while t < 0.84:
        L = 0.045 - 0.015 * t
        w = 0.22 - 0.06 * t
        dia = [(0, t + L), (w, t), (0, t - L * 0.6), (-w, t)]
        ribbon(o, dia, 0.022, core=0.6 + 0.4 * t, soft=0.3, closed=True)
        fan(o, (0, t), dia, 0.5 * t, 0.15)
        t += 0.11 - 0.05 * t
        k += 1
    # the spearhead at the far end, with two barbs
    head = [(0, 1.0), (0.42, 0.93), (0.16, 0.935), (0.3, 0.875), (0, 0.9), (-0.3, 0.875), (-0.16, 0.935), (-0.42, 0.93)]
    ribbon(o, head, 0.03, core=1.0, soft=0.45, closed=True)
    fan(o, (0, 0.93), head, 0.75, 0.3)
    # the launch burst at the monster's end
    for k in range(5):
        a = -0.9 + 0.45 * k
        ribbon(o, [(0, 0.0), (math.sin(a) * 0.45, 0.03 * math.cos(a))], 0.02, core=0.8, soft=0.3, taper=lambda t: 1 - t)
    f.quad(V(-0.5, 0, 0.12), V(0.5, 0, 0.12), V(0.5, 1, 0.3), V(-0.5, 1, 0.3))
    return o, f, {"lane": True, "pw": 3.5, "pl": 34.0}


@design("Snare", "donut", (140, 220, 255), "Hollowmask foxfire snare (surrounds you): a ring of kitsunebi closing in, the centre safe")
def snare():
    """Rev 16 (user: 'things that surround you'). Drawn round the target, not the monster: twelve foxfire flames
    pointing inward round a burning band, a dashed safe circle at the centre. Step into the middle or out."""
    o, f = Mesh(), Mesh()
    r0 = 0.34
    ribbon(o, arc_pts(1.0, 0, 2 * math.pi, steps=72), 0.045, closed=True)
    # rev 18: hitodama (spirit fire): a bright round head with a tail curling behind it, twelve chasing each other
    # round the ring and spiralling a little inward, so the ring reads as circling and closing (filled teardrops read
    # as arrowheads or paper planes)
    for k in range(12):
        a = 2 * math.pi * k / 12
        head_r = 0.78
        c = polar(head_r, a)
        dot(o, c[0], c[1], 0.055, a=1.0)
        ribbon(o, arc_pts(0.07, 0, 2 * math.pi, steps=14, cx=c[0], cf=c[1]), 0.02, core=0.8, soft=0.35, closed=True)
        tail = []
        for i in range(13):
            t = i / 12
            ang = a - t * 0.55                      # trails behind (they circle clockwise)
            r = head_r + 0.1 * t + 0.03 * math.sin(t * math.pi * 2)
            tail.append(polar(r, ang))
        ribbon(o, tail, 0.06, core=0.85, soft=0.4, taper=lambda t: (1 - t) ** 1.3)
    # the safe circle: dashed, with four small ticks pointing in (the way out)
    for k in range(20):
        a0 = 2 * math.pi * k / 20
        ribbon(o, arc_pts(r0, a0 + 0.05, a0 + 2 * math.pi / 20 - 0.08), 0.025, core=0.8, soft=0.3)
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        ribbon(o, [polar(r0 + 0.12, a), polar(r0 + 0.03, a)], 0.02, core=0.7, soft=0.25, taper=lambda t: 1 - t * 0.6)
    inner = [polar(r0, 2 * math.pi * i / 48) for i in range(49)]
    outer = [polar(1.0, 2 * math.pi * i / 48) for i in range(49)]
    band(f, inner, outer, 0.3, 0.2)
    return o, f, {"donut": r0, "spin": -0.9}


# ---------------------------------------------------------------------------------------------------------------
# Nocturne, the moon moth (the Moonwell Heart's boss): six marks of its own, all built from a moth's anatomy -
# wing scales, eye-spots, feathered antennae, moon phases - so its attacks never borrow another monster's look.


@design("Dust", "circle", (206, 190, 255), "Nocturne moonscale rain: overlapping wing scales falling into a circle, a moth eye at the heart")
def dust():
    """Rev N1. Moth wing scales are tiny overlapping shingles; three rings of them (like roof tiles, each row offset
    half a scale) read as 'scales are falling here' at a glance, and the eye-spot in the middle says whose they are."""
    o, f = Mesh(), Mesh()
    ribbon(o, arc_pts(1.0, 0, 2 * math.pi, steps=64), 0.045, closed=True)
    for row, (r, n) in enumerate(((0.86, 22), (0.68, 17), (0.5, 12))):
        for k in range(n):
            a = 2 * math.pi * (k + 0.5 * (row % 2)) / n
            c = polar(r, a)
            w = 2 * math.pi * r / n * 0.62
            # a scale: a little rounded shingle whose open end faces outward
            pts = [(c[0] + math.sin(a + math.pi / 2) * w * math.cos(u) + math.sin(a) * w * 0.9 * math.sin(u) * 0.8,
                    c[1] + math.cos(a + math.pi / 2) * w * math.cos(u) + math.cos(a) * w * 0.9 * math.sin(u) * 0.8)
                   for u in [math.pi * i / 8 for i in range(9)]]
            ribbon(o, pts, 0.016 + 0.004 * (2 - row), core=0.75 - 0.15 * row, soft=0.3)
    # the eye-spot: a ring, an inner ring and a pupil with a crescent highlight
    ribbon(o, arc_pts(0.27, 0, 2 * math.pi, steps=36), 0.035, closed=True)
    ribbon(o, arc_pts(0.17, 0, 2 * math.pi, steps=28), 0.02, core=0.7, soft=0.3, closed=True)
    dot(o, 0, 0, 0.09, n=16)
    ribbon(o, arc_pts(0.12, -2.2, -0.9, steps=10), 0.02, core=0.9, soft=0.35)
    fan(f, (0, 0), [polar(1.0, 2 * math.pi * i / 48) for i in range(48)], 0.32, 0.2)
    return o, f, {"spin": 0.25}


@design("Gust", "cone", (176, 226, 255), "Nocturne wing gust: a cone of wind swirling off the wingbeat, curling streaks and loose feathers")
def gust():
    """Rev N1. Wind is drawn as curling streaks (a spiral that starts at the moth and curls at the rim, like an
    anime wind slash), not filled: the cone stays readable but looks like air moving."""
    o, f = Mesh(), Mesh()
    half = math.radians(40)
    rim = [polar(1.0, -half + 2 * half * i / 40) for i in range(41)]
    ribbon(o, rim, 0.04, taper=lambda t: 0.5 + 0.5 * math.sin(math.pi * t) ** 0.4)
    ribbon(o, [(0, 0), rim[0]], 0.025, core=0.6, soft=0.25)
    ribbon(o, [(0, 0), rim[-1]], 0.025, core=0.6, soft=0.25)
    rr = random.Random(41)
    # rev N2: wind slashes - concentric crescent arcs across the cone, thick in the middle and tapering to hooked
    # tips, staggered so each sits a little off the last (the anime 'wind blade' read; radial streaks read as grass)
    for k, r in enumerate((0.3, 0.5, 0.68, 0.86)):
        span = half * (0.55 + 0.35 * (k % 2))
        off = (0.12 if k % 2 else -0.12) * half
        pts = arc_pts(r, off - span, off + span, steps=30)
        # rev N3: one end of each slash curls into a little spiral (the Ghibli wind swirl), alternating sides, so the
        # arcs stop reading as a signal icon and start reading as moving air
        end = pts[-1] if k % 2 == 0 else pts[0]
        a_end = off + span if k % 2 == 0 else off - span
        sg = 1 if k % 2 == 0 else -1
        curl = []
        cr = 0.07 + 0.012 * k
        cc = polar(r - cr, a_end)
        for i in range(1, 19):
            u = i / 18
            ang = a_end + sg * 0.0 + sg * u * 4.2
            rad = cr * (1 - 0.6 * u)
            # spiral around cc, starting at the arc's end and turning inward
            base_ang = math.atan2(end[0] - cc[0], end[1] - cc[1])
            curl.append((cc[0] + math.sin(base_ang + sg * u * 4.2) * rad, cc[1] + math.cos(base_ang + sg * u * 4.2) * rad))
        body = pts + curl if k % 2 == 0 else list(reversed(curl)) + pts
        ribbon(o, body, 0.05 + 0.01 * k, core=0.95, soft=0.4, taper=lambda t: (math.sin(math.pi * t) ** 0.6) * (0.5 + 0.5 * t if k % 2 == 0 else 1 - 0.5 * t))
    # loose feathers caught in the wind near the rim
    for k in range(6):
        a = rr.uniform(-half * 0.8, half * 0.8)
        c = polar(rr.uniform(0.55, 0.92), a)
        d = polar(0.06, a + 0.4)
        ribbon(o, [(c[0] - d[0], c[1] - d[1]), (c[0] + d[0], c[1] + d[1])], 0.028, core=0.7, soft=0.35, taper=lambda t: math.sin(math.pi * t))
    fan(f, (0, 0), rim, 0.08, 0.3, closed=False)
    return o, f, {}


@design("Dive", "line", (222, 200, 255), "Nocturne lunar dive: a wide lane fringed like a moth's feathered antenna, the moon waxing toward the far end")
def dive():
    """Rev N1. The edges are the moth's antennae: a spine with comb barbs swept back, so the lane looks feathered;
    down the middle the moon waxes from new to full, which is the order the dive lands in (the far end hits last)."""
    o, f = Mesh(), Mesh()
    AR = 6.0
    for s_ in (-1, 1):
        ribbon(o, [(s_ * 0.48, i / 20) for i in range(21)], 0.045, taper=lambda t: min(1.0, t * 10, (1 - t) * 8 + 0.3))
        for i in range(26):
            t = 0.03 + 0.94 * i / 25
            ribbon(o, [(s_ * 0.48, t), (s_ * 0.3, t - 0.025)], 0.016, core=0.6, soft=0.2, taper=lambda u: 1 - u * 0.7)
    for i in range(5):
        t = 0.14 + 0.18 * i
        r = 0.16
        phase = i / 4  # 0 new .. 1 full
        ring = [(math.cos(u) * r, t + math.sin(u) * r / AR) for u in [2 * math.pi * j / 28 for j in range(28)]]
        ribbon(o, ring, 0.02, core=0.55, soft=0.25, closed=True)
        if phase > 0:
            # the lit part: a lens between the rim and a terminator ellipse
            lit = [(math.cos(u) * r * 0.92, t + math.sin(u) * r * 0.92 / AR) for u in [-math.pi / 2 + math.pi * j / 14 for j in range(15)]]
            term = [(math.cos(u) * r * 0.92 * (1 - 2 * phase), t + math.sin(u) * r * 0.92 / AR) for u in [math.pi / 2 - math.pi * j / 14 for j in range(15)]]
            fan(o, (r * 0.92 * (1 - phase), t), lit + term, 0.7, 0.55)
    f.quad(V(-0.5, 0, 0.1), V(0.5, 0, 0.1), V(0.5, 1, 0.3), V(-0.5, 1, 0.3))
    return o, f, {"lane": True, "pw": 6.0, "pl": 36.0}


@design("Sanctuary", "circle", (255, 238, 190), "a pool of moonlight that keeps you safe during the Eclipse: warm gold, soft rays, no hard rim")
def sanctuary():
    """Rev N1. A safe zone must not look like a danger zone: warm instead of violet, a soft double rim with gaps,
    rays pointing in (come here), and a gentle fill that does not grow (it is lit from the start)."""
    o, f = Mesh(), Mesh()
    for k in range(12):
        a0 = 2 * math.pi * k / 12
        ribbon(o, arc_pts(1.0, a0 + 0.08, a0 + 2 * math.pi / 12 - 0.08), 0.04, core=0.9, soft=0.4)
    ribbon(o, arc_pts(0.9, 0, 2 * math.pi, steps=60), 0.015, core=0.45, soft=0.2, closed=True)
    for k in range(12):
        a = 2 * math.pi * (k + 0.5) / 12
        ribbon(o, [polar(1.12, a), polar(0.95, a)], 0.03, core=0.9, soft=0.35, taper=lambda t: 1 - 0.6 * t)
    for k in range(8):
        a = 2 * math.pi * k / 8
        ribbon(o, [polar(0.12, a), polar(0.55, a)], 0.02, core=0.4, soft=0.15, taper=lambda t: math.sin(math.pi * t))
    # rev N2: a four-point star of light in the middle (a crescent there read as a loading spinner)
    star = []
    for k in range(8):
        star.append(polar(0.2 if k % 2 == 0 else 0.06, 2 * math.pi * k / 8))
    ribbon(o, star, 0.03, core=0.95, soft=0.4, closed=True)
    fan(o, (0, 0), star, 0.8, 0.4)
    fan(f, (0, 0), [polar(1.0, 2 * math.pi * i / 48) for i in range(48)], 0.35, 0.22)
    return o, f, {"spin": 0.15, "safe": True}


@design("Crescent", "line", (190, 170, 255), "Nocturne crescent beam: a long thin beam of moonlight with crescents along it, it sweeps round the moth")
def crescent():
    """Rev N1. The beam sweeps, so it is drawn as a lane with crescent moons along it all facing the way it turns
    (their horns point back), which reads as motion even before it moves."""
    o, f = Mesh(), Mesh()
    AR = 14.0
    for s_ in (-1, 1):
        ribbon(o, [(s_ * 0.5, i / 24) for i in range(25)], 0.06, taper=lambda t: min(1.0, t * 20, (1 - t) * 10 + 0.2))
    t = 0.08
    while t < 0.96:
        r = 0.28
        pts = [(math.cos(u) * r, t + math.sin(u) * r / AR) for u in [math.pi * (0.2 + 1.6 * j / 14) for j in range(15)]]
        ribbon(o, pts, 0.06, core=0.9, soft=0.35, taper=lambda u: math.sin(math.pi * u) ** 0.5)
        t += 0.13
    f.quad(V(-0.5, 0, 0.25), V(0.5, 0, 0.25), V(0.5, 1, 0.2), V(-0.5, 1, 0.2))
    return o, f, {"lane": True, "pw": 3.0, "pl": 44.0}


@design("Nova", "donut", (230, 214, 255), "Nocturne halo wave: a thin ring of wing chevrons that rolls outward from the moth - jump it")
def nova():
    """Rev N1. Played as a travelling wave (Telegraphs.wave grows it from the moth to the walls): a thin bright ring
    with chevrons pointing outward, the way it travels, and a soft trailing band behind it."""
    o, f = Mesh(), Mesh()
    r0 = 0.88
    ribbon(o, arc_pts(1.0, 0, 2 * math.pi, steps=96), 0.05, closed=True)
    ribbon(o, arc_pts(0.93, 0, 2 * math.pi, steps=96), 0.02, core=0.6, soft=0.25, closed=True)
    for k in range(36):
        a = 2 * math.pi * k / 36
        ribbon(o, [polar(0.9, a - 0.035), polar(0.965, a), polar(0.9, a + 0.035)], 0.014, core=0.8, soft=0.3)
    inner = [polar(r0, 2 * math.pi * i / 64) for i in range(65)]
    outer = [polar(1.0, 2 * math.pi * i / 64) for i in range(65)]
    band(f, inner, outer, 0.0, 0.35)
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
                    wx, wz = x * info.get("pw", 4.0) * scale, -fw * info.get("pl", 14.0) * scale * s_fill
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
