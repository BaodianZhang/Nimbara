"""Nocturne, the Moon Moth: the Moonwell Sanctum's final boss (DUNGEON.md, the Heart), and its Duskmoth brood.

References (online research, 2026-12-24): the luna moth (Actias luna) - eyespots on both wing pairs (oval on the
forewing, round on the hindwing), long trailing hindwing tails that confuse bats, a white furry body, comb-like
(pectinate) antennae; the comet moth's even longer twisting tails; the maroon leading edge (costa) of the luna's
forewing. Anime boss read: a floating crescent halo behind the head, glowing constellation dots on the wings, cel
shading with a cool lilac shadow tone. Moon-white and lilac wings shading to periwinkle at the margin, indigo veins,
a deep plum costa with a gold line, gold-and-plum eyespots with a glowing crescent pupil.

Pieces in their bone frames (joint at the origin), facing Blender +Y (Roblox -Z): Body, WingFL, WingFR, WingHL,
WingHR (Models.NOCTURNE_JOINTS, MobFx flaps the wings round the body's long axis). With "dusk": the Duskmoth, a small
indigo-and-amber moth of the brood (DuskmothBody, DuskmothWingL, DuskmothWingR).

    blender -b -P tools/blender/mob_nocturne.py -- <outdir> [render] [export <meshdir>] [dusk]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
noise_fn = noise.noise
import nimlib as N
import anime as S
import sculpt as K

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
DUSK = "dusk" in args
N.reset()

RIM = N.rgb(240, 236, 255)
SC = 1.0
OUT = 0.26 if DUSK else 1.0  # the brood moth is built full size, then scaled down for export
if DUSK:
    WING_ROOT = N.rgb(150, 140, 214)
    WING_MID = N.rgb(110, 98, 190)
    WING_EDGE = N.rgb(76, 64, 150)
    COSTA = N.rgb(54, 40, 100)
    VEIN = N.rgb(48, 36, 96)
    EYE_RING = N.rgb(255, 176, 90)
    EYE_IN = N.rgb(40, 20, 30)
    FUR = N.rgb(110, 100, 160)
    FUR_S = N.rgb(48, 40, 90)
    GLOW_T = (1.0, 0.7, 0.35)
else:
    WING_ROOT = N.rgb(246, 244, 255)
    WING_MID = N.rgb(214, 206, 248)
    WING_EDGE = N.rgb(156, 150, 228)
    COSTA = N.rgb(112, 66, 140)
    VEIN = N.rgb(118, 108, 196)
    EYE_RING = N.rgb(246, 206, 120)
    EYE_IN = N.rgb(54, 40, 104)
    FUR = N.rgb(250, 248, 255)
    FUR_S = N.rgb(166, 158, 222)
    GOLD = N.rgb(246, 210, 130)
    GLOW_T = (0.86, 0.8, 1.0)
GOLD = N.rgb(246, 210, 130)
GOLD_S = N.rgb(150, 100, 96)
DARK = N.rgb(28, 22, 52)

J = {
    "Body": Vector((0, 0, 0)),
    "WingFL": Vector((-0.75, 0.55, 0.35)) * SC,
    "WingFR": Vector((0.75, 0.55, 0.35)) * SC,
    "WingHL": Vector((-0.7, -0.45, 0.2)) * SC,
    "WingHR": Vector((0.7, -0.45, 0.2)) * SC,
}
pieces = {k: [] for k in J}
glows = {k: [] for k in J}


def shade_of(c, k=0.58):
    # the cel shadow: darker and shifted toward blue-violet (anime shadows are cool, never grey)
    return (c[0] * k * 0.92, c[1] * k * 0.9, min(1.0, c[2] * k * 1.12 + 0.04))


def toon(light, shadow=None, rim=True):
    sh = shadow or shade_of(light)
    return lambda p, n, ao, fi: K.cel(light, sh, n, ao, rim=RIM if rim else None)


def add(piece, ob, fn, ao=True, dist=0.25):
    K.paint(ob, fn, occlusion=ao, rays=6, dist=dist * SC)
    ob.matrix_world = Matrix.Translation(-J[piece]) @ ob.matrix_world
    pieces[piece].append(ob)
    return ob


def glow(piece, ob):
    N.paint(ob, S.flat((1, 1, 1)))
    ob.matrix_world = Matrix.Translation(-J[piece]) @ ob.matrix_world
    glows[piece].append(ob)
    return ob


def smooth(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------------------------------------------------------
# wings: each a fan-shaped grid from its root (rays out to a smooth outline, so the veins can follow the rays),
# painted by position: root fur, lilac body, costa band, veins, a dark submarginal line, a pale scalloped fringe and
# the eyespot; slightly cambered. The outline is a closed curve in wing space (s outward, f forward).

def catmull(pts, per=8):
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1, p2, p3 = pts[(i - 1) % n], pts[i], pts[(i + 1) % n], pts[(i + 2) % n]
        for k in range(per):
            t = k / per
            t2, t3 = t * t, t * t * t
            out.append(tuple(0.5 * ((2 * p1[j]) + (-p0[j] + p2[j]) * t + (2 * p0[j] - 5 * p1[j] + 4 * p2[j] - p3[j]) * t2 + (-p0[j] + 3 * p1[j] - 3 * p2[j] + p3[j]) * t3) for j in range(2)))
    return out


def ray_hit(poly, ang):
    d = (math.cos(ang), math.sin(ang))
    best = None
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        ex, ey = b[0] - a[0], b[1] - a[1]
        den = d[0] * ey - d[1] * ex
        if abs(den) < 1e-9:
            continue
        t = (a[0] * ey - a[1] * ex) / den
        u = (a[0] * d[1] - a[1] * d[0]) / den
        # the far crossing: the root can sit just outside the outline's inner edge
        if t > 0 and 0 <= u <= 1 and (best is None or t > best):
            best = t
    return best or 0.01


FORE = [(0.1, 0.5), (2.5, 1.5), (6.0, 2.4), (9.2, 2.9), (10.4, 2.4), (9.9, 1.1), (8.6, -0.8), (7.0, -2.4), (4.6, -3.1), (2.0, -2.4), (0.4, -1.1)]
HIND = [(0.1, 0.3), (2.4, 0.2), (5.0, -0.8), (6.6, -2.6), (6.2, -4.6), (4.6, -5.8), (3.0, -6.0), (1.4, -4.6), (0.3, -2.2)]


def wing(piece, side, outline, a0, a1, eye, veins, fore):
    root = J[piece]
    poly = catmull([(p[0] * SC, p[1] * SC) for p in outline], 10)
    NR, NA = (14, 26) if DUSK else (30, 54)
    rows = []
    meta = []
    for i in range(NR + 1):
        t = (i / NR) ** 0.85
        row = []
        for j in range(NA + 1):
            ang = a0 + (a1 - a0) * j / NA
            R = ray_hit(poly, ang)
            r = R * t
            s, f = math.cos(ang) * r, math.sin(ang) * r
            camber = 0.32 * SC * math.sin(math.pi * t) * (0.6 + 0.4 * math.sin(math.pi * j / NA)) - 0.18 * SC * t * t
            row.append(root + Vector((side * s, f, camber)))
        rows.append(row)
    ob = K.sheet(rows, piece, 0.05 * SC)
    ex, ef, erx, ery = eye
    vangs = [a0 + (a1 - a0) * v for v in veins]

    def paint(p, n, ao, fi):
        q = p - root
        s, f = q.x * side, q.y
        r = math.hypot(s, f)
        ang = math.atan2(f, s)
        R = ray_hit(poly, ang)
        t = r / max(R, 1e-3)
        # body colour: white fur at the root, lilac, periwinkle at the margin
        if t < 0.5:
            c = N.mix(WING_ROOT, WING_MID, smooth(t / 0.5))
        else:
            c = N.mix(WING_MID, WING_EDGE, smooth((t - 0.5) / 0.5))
        if t < 0.16:
            c = N.mix(FUR, c, smooth(t / 0.16))
        # rev 3: wing-scale mottling - a soft dappled shimmer, lighter flecks catching the moon
        m = noise_fn(Vector((s * 1.7 / SC, f * 1.7 / SC, 0.3)))
        c = N.mix(c, RIM if m > 0 else WING_EDGE, min(0.22, abs(m) * 0.35))
        # the costa: a plum band along the forewing's leading edge, edged with a thin gold line
        if fore:
            lead = ang - (a1 - 0.02)
            dist = abs(lead) * r
            if dist < 0.55 * SC and t > 0.12:
                c = N.mix(COSTA, c, smooth((dist - 0.25 * SC) / (0.3 * SC)))
                if abs(dist - 0.5 * SC) < 0.05 * SC:
                    c = N.mix(c, GOLD, 0.8)
        # veins: thin darker lines following the rays, fading near the root
        for va in vangs:
            dv = abs(ang - va) * r
            w = 0.05 * SC * (1.2 - 0.5 * t)
            if dv < w and t > 0.1:
                c = N.mix(c, VEIN, 0.75 * (1 - dv / w))
        # submarginal line and the pale scalloped fringe between the veins
        scal = 0.015 * math.cos(len(vangs) * 2 * math.pi * (ang - a0) / (a1 - a0))
        if abs(t - (0.86 + scal)) < 0.012:
            c = N.mix(c, DARK, 0.7)
        if t > 0.94 + scal:
            c = N.mix(c, RIM, 0.65)
        # the eyespot: an oval of rings - outer dark, gold, plum, a dark pupil (the crescent glow sits on top)
        dx, dy = (s - ex * SC) / (erx * SC), (f - ef * SC) / (ery * SC)
        e = math.hypot(dx, dy)
        if e < 1.0:
            if e > 0.86:
                c = DARK
            elif e > 0.66:
                c = EYE_RING
            elif e > 0.48:
                c = COSTA
            else:
                c = EYE_IN
        return K.cel(c, shade_of(c, 0.66), n, ao, edge=0.2, rim=RIM)

    add(piece, ob, paint, dist=0.4)
    # glows: the eyespot's crescent pupil and a thin halo inside its gold ring
    cx, cf = ex * SC, ef * SC
    z = 0.32 * SC * math.sin(math.pi * 0.55) * 0.9 + 0.04 * SC
    pts = [root + Vector((side * (cx + math.cos(u) * erx * SC * 0.38), cf + math.sin(u) * ery * SC * 0.38, z)) for u in [math.pi * (0.6 + 0.8 * k / 10) for k in range(11)]]
    glow(piece, K.tube(pts, lambda tt: 0.07 * SC * math.sin(math.pi * tt) + 0.015 * SC, 6, "eyeglow"))
    # constellation: a few stars along the margin joined by faint lines (only the big moth)
    if not DUSK:
        rr = random.Random(hash(piece) % 1000)
        stars = []
        for k in range(5):
            ang = a0 + (a1 - a0) * (0.15 + 0.7 * k / 4)
            R = ray_hit(poly, ang)
            r = R * rr.uniform(0.7, 0.8)
            stars.append(root + Vector((side * math.cos(ang) * r, math.sin(ang) * r, 0.14 * SC)))
        for st in stars:
            g = S.lathe([(0.01, -0.06), (0.13, 0.0), (0.01, 0.06)], 8, None, name="star")
            g.matrix_world = Matrix.Translation(st)
            glow(piece, g)
        for a_, b_ in zip(stars, stars[1:]):
            glow(piece, K.tube([a_, b_], 0.018, 4, "constline"))
    return poly


def tail(piece, side):
    # the hindwing's long tail: a ribbon twisting as it trails, plum toward a glowing comet tip
    root = J[piece]
    n = 22
    rows = []
    for i in range(n + 1):
        t = i / n
        c = root + Vector((side * (3.6 - 1.2 * t + 0.5 * math.sin(t * 3.0)) * SC, (-5.4 - 8.0 * t) * SC, (-0.1 - 1.4 * t * t) * SC))
        w = (0.75 * (1 - t) ** 0.7 + 0.18 + 0.35 * smooth((t - 0.8) / 0.2)) * SC
        tw = t * 1.6
        across = Vector((math.cos(tw), 0, math.sin(tw)))
        rows.append([c - across * w, c, c + across * w])
    ob = K.sheet(rows, "tail", 0.04 * SC)

    def paint(p, n_, ao, fi):
        q = p - root
        t = max(0.0, min(1.0, (-q.y / SC - 5.4) / 8.0))
        c = N.mix(WING_EDGE, COSTA, smooth(t * 1.4))
        c = N.mix(c, RIM, smooth((t - 0.82) / 0.18) * 0.8)
        return K.cel(c, shade_of(c, 0.66), n_, ao, edge=0.2, rim=RIM)

    add(piece, ob, paint, dist=0.3)
    tip = rows[-1][1]
    g = S.lathe([(0.01, -0.3), (0.32, 0.0), (0.01, 0.3)], 10, None, name="comet")
    g.matrix_world = Matrix.Translation(tip) @ Matrix.Rotation(math.pi / 2, 4, "X")
    glow(piece, g)


# ---------------------------------------------------------------------------------------------------------------
# body: a fluffy thorax with a ruff of fur, a segmented abdomen curling down, a round head with large dark compound
# eyes, feathered (pectinate) antennae, six thin legs; a floating crescent halo behind the head

def body():
    furry = toon(FUR, FUR_S)
    # thorax and abdomen as a skinned spine
    pts = [Vector((0, 1.1, 0.25)), Vector((0, 0.3, 0.3)), Vector((0, -0.5, 0.15)), Vector((0, -1.6, -0.2)), Vector((0, -2.8, -0.75)), Vector((0, -3.7, -1.45)), Vector((0, -4.2, -2.1))]
    pts = [p * SC for p in pts]
    radii = [0.75, 0.95, 0.85, 0.78, 0.66, 0.46, 0.22]
    bd = K.skin(pts, [(i, i + 1) for i in range(len(pts) - 1)], [r * SC for r in radii], subdiv=2, name="body", smooth=2)

    def bodypaint(p, n, ao, fi):
        # abdomen segment bands: alternating fur and lilac rings
        c = FUR
        if p.y < -0.6 * SC:
            band = math.sin((p.y / SC) * 6.5)
            c = N.mix(FUR, WING_MID, 0.55 if band > 0.55 else 0.0)
        return K.cel(c, shade_of(c, 0.62), n, ao, rim=RIM)

    add("Body", bd, bodypaint, dist=0.5)
    # the ruff (rev 2): soft clumps of fur, not spikes - fat teardrops (round where they grow, a soft point at the
    # tip curling down and back), layered in three rings round the neck so it reads as one fluffy collar
    rr = random.Random(5)
    rings = ((0.95, 0.85, 14, 0.62), (0.55, 0.95, 16, 0.7), (0.15, 0.85, 14, 0.6)) if not DUSK else ((0.7, 0.85, 9, 0.62), (0.25, 0.85, 9, 0.6))
    for (y0, rad, cnt, L0) in rings:
        for k in range(cnt):
            a = 2 * math.pi * (k + rr.uniform(-0.25, 0.25)) / cnt
            base = Vector((math.cos(a) * rad * 0.75, y0, 0.3 + math.sin(a) * rad * 0.75)) * SC
            out = Vector((math.cos(a), 0.0, math.sin(a))).normalized()
            down = Vector((0, -0.55, -0.25))
            L = L0 * rr.uniform(0.85, 1.15) * SC
            p1 = base + out * L * 0.55
            p2 = base + out * L * 0.9 + down * L * 0.35
            p3 = base + out * L * 1.0 + down * L * 0.8
            clump = K.tube([base, p1, p2, p3], lambda t: (0.3 * (1 - t) ** 0.8 + 0.02) * SC * (0.8 + 0.4 * math.sin(math.pi * min(1, t * 1.6))), 8, "fur")
            add("Body", clump, furry, ao=True, dist=0.3)
    # the head: round, tucked under the ruff, with two big compound eyes
    hc = Vector((0, 1.75, 0.35)) * SC
    hd = S.lathe([(0.01, -0.5), (0.3, -0.45), (0.46, -0.25), (0.5, 0.0), (0.46, 0.25), (0.3, 0.45), (0.01, 0.5)], 22, None, name="head")
    hd.matrix_world = Matrix.Translation(hc) @ Matrix.Rotation(math.pi / 2, 4, "X")
    add("Body", hd, furry)
    for sd in (-1, 1):
        if DUSK:
            # dense enough to carry the hex facets in vertex colour (rev 6)
            prof = [(max(0.01, 0.3 * math.sin(math.pi * i / 10)), -0.3 * math.cos(math.pi * i / 10)) for i in range(11)]
            ey = S.lathe(prof, 22, None, name="eye")
        else:
            ey = S.lathe([(0.01, -0.3), (0.25, -0.21), (0.3, 0.0), (0.25, 0.21), (0.01, 0.3)], 14, None, name="eye")
        ey.matrix_world = Matrix.Translation(hc + Vector((sd * 0.4, 0.3, 0.1)) * SC) @ Matrix.Rotation(sd * math.pi / 2, 4, "Y") @ Matrix.Scale(1.0, 4)

        ecen = hc + Vector((sd * 0.4, 0.3, 0.1)) * SC

        def eyepaint(p, n, ao, fi, ecen=ecen):
            # rev 2: an anime eye, not a hole - deep indigo on top shading to a violet iris glow underneath, a
            # lighter ring at the rim and a broad specular highlight
            v = (p - ecen).normalized()
            lower = max(0.0, -v.z)
            c = N.mix(N.rgb(30, 24, 70), N.rgb(150, 110, 230), smooth(lower * 1.4))
            c = K.cel(c, shade_of(c, 0.7), n, ao, edge=0.1)
            spec = max(0.0, n.dot(Vector((0.3, 0.6, 0.75)).normalized())) ** 24
            return N.mix(c, (0.95, 0.92, 1.0), spec)

        if not DUSK:
            add("Body", ey, eyepaint, ao=False)
            # a glint in each eye (anime eyes read alive)
            gl = S.lathe([(0.01, -0.03), (0.08, 0.0), (0.01, 0.03)], 8, None, name="glint")
            gl.matrix_world = Matrix.Translation(hc + Vector((sd * 0.58, 0.48, 0.26)) * SC)
            glow("Body", gl)
        else:
            # Duskmoth eyes (rev 4, user note "change the eyes... glowing a different kind"): ember compound eyes,
            # not Nocturne's calm anime ones. A real moth's eye is hundreds of hexagonal facets that catch light
            # (eyeshine); here the facets are a hex lattice in eye-space, each a slightly different plum-to-garnet
            # with dark seams, and the glow is a burning amber iris ring with a cat-slit pupil and a spark.
            ax = Vector((sd * 0.75, 0.62, 0.12)).normalized()  # where the eye looks: out and forward
            up = (Vector((0, 0, 1)) - ax * ax.z).normalized()
            rt = ax.cross(up)

            def facetpaint(p, n, ao, fi, ecen=ecen, ax=ax, up=up, rt=rt):
                v = (p - ecen).normalized()
                # hex cells on the eye's front: axial coordinates from the tangent-plane projection
                x, y = v.dot(rt) * 6.5, v.dot(up) * 6.5
                q = (2 / 3) * x
                r = (-1 / 3) * x + (math.sqrt(3) / 3) * y
                cx, cz = q, -q - r
                rx, ry, rz = round(cx), round(r), round(cz)
                dx, dy, dz = abs(rx - cx), abs(ry - r), abs(rz - cz)
                if dx > dy and dx > dz:
                    rx = -ry - rz
                elif dy > dz:
                    ry = -rx - rz
                seam = max(dx, dy, dz)  # ~0 at a facet centre, ~0.5 on its border
                h = (math.sin(rx * 12.9898 + ry * 78.233) * 43758.5453) % 1.0
                front = max(0.0, v.dot(ax))
                base = N.mix(N.rgb(96, 34, 86), N.rgb(236, 84, 96), smooth(front ** 1.5) * (0.6 + 0.4 * h))
                # eyeshine: facets facing out glint amber, deepest at the iris
                base = N.mix(base, N.rgb(255, 176, 90), 0.55 * smooth(front ** 5) * h)
                base = N.mix(base, N.rgb(40, 12, 36), 0.8 * smooth((seam - 0.38) / 0.12))
                c = K.cel(base, shade_of(base, 0.72), n, ao, edge=0.05)
                spec = max(0.0, n.dot(Vector((0.3, 0.6, 0.75)).normalized())) ** 30
                return N.mix(c, (1.0, 0.9, 0.8), spec * 0.8)

            ey.matrix_world = ey.matrix_world @ Matrix.Scale(1.12, 4)
            add("Body", ey, facetpaint, ao=False)
            er = 0.3 * 1.12 * SC
            # the iris ring: a burning circle on the eye's face, thicker at the bottom like a lit lower lid
            ring = []
            for i in range(25):
                a = 2 * math.pi * i / 24
                d = (ax * math.sqrt(er * er - (0.135 * SC) ** 2) + (rt * math.cos(a) + up * math.sin(a)) * 0.135 * SC)
                ring.append(ecen + d.normalized() * (er + 0.012 * SC))
            glow("Body", K.tube(ring, lambda tt: (0.014 + 0.014 * max(0.0, -math.sin(2 * math.pi * tt))) * SC, 6, "irisring"))
            # the cat-slit pupil, curving over the eye's face
            slit = []
            for i in range(7):
                t = (i / 6) * 2 - 1
                d = ax * er + up * t * 0.105 * SC
                slit.append(ecen + d.normalized() * (er + 0.016 * SC))
            glow("Body", K.tube(slit, lambda tt: 0.042 * SC * math.sin(math.pi * tt) ** 0.7 + 0.004 * SC, 6, "slit"))
            # a four-point spark up and outward on the iris (the anime catchlight, but a star, not a dot)
            sp = ecen + (ax * 0.8 + up * 0.45 + rt * sd * -0.2).normalized() * (er + 0.02 * SC)
            for dv in (up, rt):
                glow("Body", K.tube([sp - dv * 0.07 * SC, sp, sp + dv * 0.07 * SC], lambda tt: 0.022 * SC * math.sin(math.pi * tt) + 0.003 * SC, 4, "spark"))
        # the antenna: a curving shaft with comb barbs on both sides, like a fern frond
        shaft = []
        for i in range(14):
            t = i / 13
            shaft.append(hc + Vector((sd * (0.25 + 1.3 * t), 0.4 + 1.9 * t - 0.5 * t * t, 0.45 + 1.6 * t - 0.9 * t * t)) * SC)
        add("Body", K.tube(shaft, 0.05 * SC, 5, "antenna"), toon(GOLD, GOLD_S))
        for i in range(2, 13):
            t = i / 13
            p = shaft[i]
            d = (shaft[min(13, i + 1)] - shaft[i - 1]).normalized()
            side_v = d.cross(Vector((0, 0, 1))).normalized()
            L = (0.42 * math.sin(math.pi * (t * 0.9 + 0.05))) * SC
            for sg in (-1, 1):
                tipp = p + side_v * sg * L + d * L * 0.6 + Vector((0, 0, -0.05)) * SC
                add("Body", K.tube([p, tipp], lambda tt: 0.025 * SC * (1 - tt) + 0.004, 4, "barb"), toon(GOLD, GOLD_S), ao=False)
    # legs (rev 2): three pairs folded up under the thorax as a flying moth holds them - short, bent at the knee,
    # the upper part furry, the lower lilac with a gold foot
    for k, y in enumerate((0.85, 0.25, -0.35)):
        for sd in (-1, 1):
            a = Vector((sd * 0.35, y, -0.45)) * SC
            b = a + Vector((sd * 0.55, 0.25 - 0.15 * k, -0.35)) * SC
            c = b + Vector((-sd * 0.15, 0.45 - 0.2 * k, -0.4)) * SC
            add("Body", K.tube([a, (a + b) / 2 + Vector((0, 0, 0.05)) * SC, b], lambda t: 0.14 * SC * (1 - 0.35 * t), 7, "femur"), furry)
            add("Body", K.tube([b, c], lambda t: 0.065 * SC * (1 - 0.4 * t), 6, "tibia"), toon(WING_EDGE))
            add("Body", K.tube([c, c + Vector((0, 0.18, -0.08)) * SC], 0.035 * SC, 5, "foot"), toon(GOLD, GOLD_S), ao=False)
    # the crescent halo behind the head (big moth only): gold ring and a glowing crescent inside it
    if not DUSK:
        hcen = Vector((0, 0.5, 2.75))
        ring = [hcen + Vector((math.cos(u) * 1.25, 0, math.sin(u) * 1.25)) for u in [2 * math.pi * i / 40 for i in range(41)]]
        add("Body", K.tube(ring, 0.07, 6, "haloring"), toon(GOLD, GOLD_S), ao=False)
        for i in range(12):
            u = 2 * math.pi * i / 12
            p0 = hcen + Vector((math.cos(u) * 1.32, 0, math.sin(u) * 1.32))
            p1 = hcen + Vector((math.cos(u) * (1.55 if i % 3 == 0 else 1.42), 0, math.sin(u) * (1.55 if i % 3 == 0 else 1.42)))
            add("Body", K.tube([p0, p1], 0.035, 4, "ray"), toon(GOLD, GOLD_S), ao=False)
        cres = [hcen + Vector((math.cos(u) * 0.85, -0.05, math.sin(u) * 0.85)) for u in [math.pi * (0.75 + 1.5 * i / 20) for i in range(21)]]
        glow("Body", K.tube(cres, lambda t: 0.2 * math.sin(math.pi * t) + 0.02, 6, "crescent"))


# ---------------------------------------------------------------------------------------------------------------

body()
fa0, fa1 = math.radians(-62), math.radians(20)
ha0, ha1 = math.radians(-82), math.radians(4)
for side, fk, hk in ((-1, "WingFL", "WingHL"), (1, "WingFR", "WingHR")):
    if DUSK:
        # the brood moth: one wing a side (fore and hind fused, a rounder moth)
        fk2 = "WingFL" if side < 0 else "WingFR"
        wing(fk2, side, [(0.1, 0.5), (3.0, 1.8), (7.0, 1.6), (8.4, -0.5), (7.0, -3.4), (4.0, -4.6), (1.0, -3.0)], math.radians(-75), math.radians(22), (4.9, -1.0, 1.25, 1.25), [0.12, 0.3, 0.5, 0.7, 0.88], True)
    else:
        wing(fk, side, FORE, fa0, fa1, (6.1, 0.2, 1.05, 0.8), [0.1, 0.26, 0.42, 0.58, 0.74, 0.88], True)
        wing(hk, side, HIND, ha0, ha1, (3.6, -3.0, 0.75, 0.75), [0.12, 0.3, 0.5, 0.7, 0.86], False)
        tail(hk, side)

counts = {k: sum(K.tris(o) for o in v) for k, v in pieces.items()}
gcounts = {k: sum(K.tris(o) for o in v) for k, v in glows.items()}
print("TRIS", counts, "GLOW", gcounts, "TOTAL", sum(counts.values()) + sum(gcounts.values()))

if OUT != 1.0:
    for k in J:
        for ob in pieces[k] + glows[k]:
            ob.matrix_world = Matrix.Scale(OUT, 4) @ ob.matrix_world
        J[k] = J[k] * OUT
    print("JOINTS", {k: tuple(round(x, 3) for x in v) for k, v in J.items()})

prefix = "Duskmoth" if DUSK else "Nocturne"
if meshdir:
    for k in J:
        if not pieces[k]:
            continue
        nm = prefix + k
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(pieces[k]))
        print("piece", nm, v, "verts", t, "tris", size)
        if glows[k]:
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + "Glow.luau"), nm + "Glow", S._tris_of(glows[k]))
            print("glow", nm, t, "tris", size)

if do_render:
    allp, allg = [], []
    for k, off in J.items():
        for ob in pieces[k]:
            ob.matrix_world = Matrix.Translation(off) @ ob.matrix_world
            allp.append(ob)
        for ob in glows[k]:
            ob.matrix_world = Matrix.Translation(off) @ ob.matrix_world
            allg.append(ob)
    bpy.ops.mesh.primitive_plane_add(size=120 * OUT, location=(0, 0, -6 * OUT))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(22, 20, 46)))
    allp.append(g)
    c = Vector((0, -1.5, 0)) * OUT
    D = 26 * OUT
    views = [("front", c + Vector((0.3 * D, 0.85 * D, 0.35 * D)), c), ("top", c + Vector((0.01, -0.2 * D, 1.1 * D)), c),
             ("below", c + Vector((-0.5 * D, 0.7 * D, -0.12 * D)), c), ("face", Vector((1.5, 6.5, 1.8)) * OUT, Vector((0, 1.6, 0.6)) * OUT),
             ("eye", Vector((2.6, 3.9, 0.9)) * OUT, Vector((0.35, 2.0, 0.45)) * OUT)]
    S.render_set(allp, {"moon": (allg, GLOW_T)}, outdir, prefix.lower(), views, size=(720, 720),
                 lights=[((8, 10, 14), (0.85, 0.9, 1.0), 4200, 4), ((-8, -6, 8), (0.7, 0.6, 1.0), 1600, 4), ((0, 6, -6), (0.8, 0.7, 1.0), 900, 3)], world=0.35, lens=40)
