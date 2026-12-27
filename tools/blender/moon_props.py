"""Moonveil props, rebuilt in Blender (model rework 2026-12-25: "some of them are still circles").

    blender -b -P tools/blender/moon_props.py -- <outdir> <kind> <variant> [--export] [--tag rNN]

Kinds (each replaces a ball- or block-built Pockets model):
  Carpet<Colour>      flower ground cover: a low leafy mound with cupped blooms        (was 8 balls)
  Wildflower<Colour>  a clump of curved stems, leaves and five-petal flowers          (was stick + ball heads)
  SpiderLily          red higanbana: bare stems topped with curling thread petals
  Reeds               a clump of tall blades with cattail heads
  Rock                a soft-faceted stone with moss on its upper faces              (was balls)
  Moss                a low moss cushion with clover cards (feet of lanterns, gates) (was balls)
  TeaHedge            a clipped tea-hedge segment of leaf cards                       (was balls along a row)
  Vine                a drooping strand of leaf cards with a few blooms               (was balls on a stick)
  Chochin             a ribbed paper lantern with black caps                          (was a ball)
  Lotus               a lotus bloom: two rings of cupped petals round a seed pod      (was balls)
  Toro                a stone lantern: hex base, shaft, platform, firebox with lit windows, curled roof, finial
  Torii               a vermilion gate: tapered pillars, black sleeves, nuki, plaque, upswept kasagi
  Pavilion            the tea garden azumaya: stone plinth, round posts, beams, brackets, curved hip roof
                      with tile rows, hip ridges and a finial
  Hokora              a small roadside shrine: stone base, wooden box, gabled roof
  Fox                 a sitting stone fox (kitsune) with a red bib
Every model is painted with vertex colours (the only colour the game shows) and exported to
src/shared/Meshes/Prop<Kind><Variant>.luau, its pivot at the foot (origin) so the game places it on the ground.
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N
import nimfoliage as F
from nimfoliage import srgb, mix

a = N.args()
outdir, kind, variant = a[0], a[1], int(a[2])
EXPORT = "--export" in a
TAG = a[a.index("--tag") + 1] if "--tag" in a else "preview"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
rng = random.Random(variant * 7907 + sum(map(ord, kind)))
N.reset()
sc = bpy.context.scene

FLOWER = {
    "Pink": ((246, 150, 190), (255, 220, 234)), "Lilac": ((190, 150, 236), (240, 226, 255)),
    "Gold": ((250, 206, 96), (255, 240, 190)), "Blue": ((120, 160, 240), (220, 232, 255)),
    "White": ((246, 244, 250), (255, 255, 255)), "Red": ((222, 58, 64), (255, 150, 140)),
}
LEAF = ((30, 70, 52), (58, 120, 80), (132, 182, 118))
KEY = Vector((0.35, -0.25, 0.9)).normalized()


def leaf_shade(lo, hi, pal=LEAF):
    shade, base, top = (srgb(c) for c in pal)

    def fn(co, n):
        lf = 0.5 + 0.5 * n.dot(KEY)
        hz = (co.z - lo) / max(1e-3, hi - lo)
        c = mix(shade, base, 0.15 + lf * 0.95)
        c = mix(c, top, max(0.0, lf - 0.62) * 2.2)
        return mix(c, shade, max(0.0, 0.4 - hz) * 0.9)
    return fn, shade, top


def paint(ob, fn):
    me = ob.data
    col = me.color_attributes.get("Col") or me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    me.calc_loop_triangles()
    for p in me.polygons:
        for li in p.loop_indices:
            v = me.vertices[me.loops[li].vertex_index]
            c = fn(v.co, p.normal if not p.use_smooth else v.normal, p)
            col.data[li].color = (c[0], c[1], c[2], 1)


def smooth(ob, on=True):
    for p in ob.data.polygons:
        p.use_smooth = on


def prim(kind_, **kw):
    """a primitive as an object (bmesh ops), placed by kw: loc, rot (euler), scale"""
    bm = bmesh.new()
    if kind_ == "cyl":
        bmesh.ops.create_cone(bm, cap_ends=True, segments=kw.get("seg", 16), radius1=kw["r1"], radius2=kw.get("r2", kw["r1"]), depth=kw["h"])
    elif kind_ == "box":
        bmesh.ops.create_cube(bm, size=1)
        bmesh.ops.scale(bm, vec=Vector(kw["size"]), verts=bm.verts)
    elif kind_ == "ico":
        bmesh.ops.create_icosphere(bm, subdivisions=kw.get("sub", 3), radius=kw["r"])
    elif kind_ == "uv":
        bmesh.ops.create_uvsphere(bm, u_segments=kw.get("u", 16), v_segments=kw.get("v", 10), radius=kw["r"])
    ob = N.obj_from_bmesh(bm, kw.get("name", kind_))
    if "scale" in kw:
        ob.scale = kw["scale"]
    if "rot" in kw:
        ob.rotation_euler = kw["rot"]
    ob.location = kw.get("loc", (0, 0, 0))
    bpy.context.view_layer.objects.active = ob
    for o in sc.objects:
        o.select_set(o == ob)
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if kw.get("bevel"):
        N.bevel(ob, width=kw["bevel"], segments=kw.get("bseg", 2), angle=kw.get("bangle", 35))
        N.apply_mods(ob)
    return ob


def loft(points, frames, profile, closed=True, name="loft"):
    """rings of a 2D profile placed along points with (side, up) frames; returns an object"""
    bm = bmesh.new()
    rings = []
    for p, (s, u) in zip(points, frames):
        rings.append([bm.verts.new(p + s * x + u * y) for (x, y) in profile])
    n = len(rings[0])
    for i in range(len(rings) - 1):
        for j in range(n if closed else n - 1):
            k = (j + 1) % n
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    if closed:
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return N.obj_from_bmesh(bm, name)


def stone_fn(base=(146, 146, 156), dark=(80, 80, 94), light=(204, 204, 210), moss=(96, 150, 84), moss_amt=0.6, seed=0, top_z=None):
    b, d, l, m = srgb(base), srgb(dark), srgb(light), srgb(moss)

    def fn(co, n, p=None):
        k = 0.5 + 0.5 * noise.noise(co * 0.8 + Vector((seed, 2, 5)))
        c = mix(d, b, 0.35 + 0.65 * k)
        c = mix(c, l, max(0.0, n.z) * 0.35 * k)
        c = mix(c, d, max(0.0, -n.z) * 0.5)
        mk = max(0.0, n.z - 0.2) * 1.8 * (0.4 + 0.6 * (0.5 + 0.5 * noise.noise(co * 1.3 + Vector((0, seed, 9)))))
        if mk * moss_amt > 0.12:
            c = mix(c, m, min(1.0, mk * moss_amt))
        return c
    return fn


def export(obs, name, normals=False, boxes=None, sharp=40, extra=None):
    ob = N.join(obs, name) if len(obs) > 1 else obs[0]
    path = os.path.join(ROOT, "src", "shared", "Meshes", name + ".luau")
    nv, nt = N.export_luau(ob, path, name, normals=normals, origin=(0, 0, 0), quant=4, boxes=boxes, sharp=sharp, extra=extra)
    print("EXPORT", name, nv, nt, os.path.getsize(path))
    return ob


def flower5(c, n, R, colour, centre, petals=5):
    """a flat five-petal flower: each petal a rounded 5-point card, slightly cupped, pale at the heart"""
    t = n.cross(Vector((0, 0, 1)))
    if t.length < 0.1:
        t = Vector((1, 0, 0))
    t.normalize()
    b = n.cross(t).normalized()
    pts, cols = [c + n * R * 0.12], [centre]
    rot = rng.uniform(0, math.tau)
    heart = mix(colour, (1, 1, 1), 0.35)
    for k in range(petals * 3):
        ang = rot + k / (petals * 3) * math.tau
        ph = (k % 3)
        rr = R * (1.0 if ph == 1 else 0.78) if ph else R * 0.28
        lift = R * 0.18 if ph else R * 0.04
        pts.append(c + (t * math.cos(ang) + b * math.sin(ang)) * rr + n * lift)
        cols.append(colour if ph else heart)
    # a fan of petals*3 rim points round the heart (n-gon fan in cards_object)
    pts.append(pts[1])
    cols.append(cols[1])
    return (tuple(pts), n, tuple(cols))


def bloom_spots(ob, nrm, n, size, colours, min_nz=-0.1):
    me = ob.data
    cum, tris, area = F._tris(me)
    out = []
    for _ in range(n):
        p, nn = F._sample(me, nrm, cum, tris, area, rng)
        if nn.z < min_nz:
            continue
        out.append((p + nn * size * 0.4, (nn + Vector((0, 0, 0.6))).normalized(), size * rng.uniform(0.75, 1.2), colours[rng.randrange(len(colours))]))
    return out


obs, boxes, normals_mode, dist, views = [], None, False, None, ((30, 18), (200, 28))
floor = 0.0
name = "Prop%s%d" % (kind, variant)

# ------------------------------------------------------------------------------------------------- foliage
if kind.startswith("Carpet"):
    colour = kind[6:]
    W, H = rng.uniform(3.6, 4.6), rng.uniform(0.9, 1.3)
    blobs = []
    for i in range(rng.randint(4, 6)):
        ang = rng.uniform(0, math.tau)
        rr = W * 0.25 * rng.random()
        blobs.append((Vector((math.cos(ang) * rr, math.sin(ang) * rr, 0.15)), W * rng.uniform(0.22, 0.3), H / (W * 0.27), Vector((i, variant, 0)), 0.15))
    hull = F.blob_hull(blobs, W * 0.05, cut_below=-0.2, max_verts=700)
    lo = min(v.co.z for v in hull.data.vertices)
    hi = max(v.co.z for v in hull.data.vertices)
    nrm = F.hull_normals(hull, Vector((0, 0, -0.3)), Vector((W / 2, W / 2, H + 0.3)))
    fn, shade, top = leaf_shade(lo, hi)
    cards = F.scatter_cards(hull, nrm, fn, 380, 0.4, rng, min_z=0.05, shade=shade, top=top)
    fc, fc2 = (srgb(c) for c in FLOWER[colour])
    cards += [flower5(p_, n_, r_, c_, srgb((255, 226, 120))) for (p_, n_, r_, c_) in bloom_spots(hull, nrm, 95, 0.27, [fc, fc, mix(fc, fc2, 0.5), fc2])]
    F.paint_hull(hull, nrm, fn, darken=shade, amount=0.3, pull=0.12)
    obs = [hull, F.cards_object(cards, "cards")]
    normals_mode = True

elif kind.startswith("Wildflower") or kind == "SpiderLily":
    colour = kind[10:] if kind.startswith("Wildflower") else "Red"
    fc, fc2 = (srgb(c) for c in FLOWER[colour])
    stem_c = srgb((62, 118, 70))
    stems = []
    cards = []
    n = rng.randint(7, 11)
    lily = kind == "SpiderLily"
    for i in range(n):
        ang = rng.uniform(0, math.tau)
        r0 = rng.uniform(0, 0.35)
        h = rng.uniform(1.2, 2.3) * (1.15 if lily else 1)
        lean = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0.35, 0.8)
        base = Vector((math.cos(ang) * r0, math.sin(ang) * r0, -0.1))
        pts = [base + lean * (t * t) + Vector((0, 0, h * t)) for t in (0, 0.25, 0.5, 0.75, 1.0)]
        # a thin square-section stem (cheap, reads round at this size)
        fr = []
        for k in range(5):
            d = (pts[min(4, k + 1)] - pts[max(0, k - 1)]).normalized()
            s = d.cross(Vector((1, 0, 0))).normalized()
            fr.append((s, d.cross(s).normalized()))
        w = 0.028
        stems.append(loft(pts, fr, [(-w, -w), (w, -w), (w, w), (-w, w)], name="stem"))
        tip = pts[-1]
        up = (pts[-1] - pts[-2]).normalized()
        if lily:
            # higanbana: 6 thin petals curling back, with long stamens
            for k in range(6):
                ang2 = k / 6 * math.tau + rng.uniform(-0.2, 0.2)
                out = Vector((math.cos(ang2), math.sin(ang2), 0))
                q = [tip, tip + out * 0.25 + up * 0.08, tip + out * 0.45 + up * -0.05, tip + out * 0.5 + up * -0.2]
                for j in range(3):
                    a_, b_ = q[j], q[j + 1]
                    side = out.cross(up).normalized() * 0.05 * (1 - j / 3)
                    cards.append(((a_ - side, a_ + side, b_ + side * 0.6, b_ - side * 0.6), up, (fc, fc, mix(fc, fc2, 0.3), fc)))
                st = tip + out * 0.2 + up * 0.55
                cards.append(((tip, tip + out.cross(up) * 0.01, st), up, (fc, fc, fc2)))
        else:
            R = rng.uniform(0.2, 0.3)
            cards.append(flower5(tip, (up + Vector((0, 0, 0.8))).normalized(), R * 1.1, fc if rng.random() > 0.25 else mix(fc, fc2, 0.5), srgb((255, 226, 120))))
            # two leaves on the stem
            for t in (0.25, 0.5):
                p = pts[1] if t == 0.25 else pts[2]
                out = Vector((math.cos(ang + t * 9), math.sin(ang + t * 9), 0.4)).normalized()
                q = F.leaf_card(p + out * 0.22, out, 0.5, 0.2, rng, tilt=0.2)
                cards.append((q, Vector((0, 0, 1)), (stem_c,) * 6))
    for i in range(10):   # grass blades round the foot
        ang = rng.uniform(0, math.tau)
        out = Vector((math.cos(ang), math.sin(ang), 0))
        side = Vector((-math.sin(ang), math.cos(ang), 0))
        h = rng.uniform(0.6, 1.1)
        base = out * rng.uniform(0, 0.3) + Vector((0, 0, -0.05))
        tip = base + out * h * 0.45 + Vector((0, 0, h))
        mid = base + out * h * 0.12 + Vector((0, 0, h * 0.55))
        c0, c1 = srgb((44, 92, 58)), srgb((120, 170, 100))
        cards.append(((base - side * 0.07, base + side * 0.07, mid + side * 0.05, tip, mid - side * 0.05), Vector((0, 0, 1)), (c0, c0, mix(c0, c1, 0.5), c1, mix(c0, c1, 0.5))))
    st = N.join(stems, "stems")
    smooth(st)
    paint(st, lambda co, n, p: mix(stem_c, srgb((96, 150, 90)), co.z / 2.5))
    obs = [st, F.cards_object(cards, "petals")]
    normals_mode = False
    dist = 7

elif kind == "Reeds":
    blades, heads = [], []
    for i in range(rng.randint(14, 20)):
        ang = rng.uniform(0, math.tau)
        r0 = rng.uniform(0, 0.7)
        h = rng.uniform(3.0, 5.4)
        lean = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0.2, 0.9)
        base = Vector((math.cos(ang) * r0, math.sin(ang) * r0, -0.2))
        side = Vector((-math.sin(ang), math.cos(ang), 0))
        pts = [base + lean * (t * t) + Vector((0, 0, h * t)) for t in (0, 0.33, 0.66, 1.0)]
        w = rng.uniform(0.1, 0.16)
        q = []
        for k, p in enumerate(pts):
            ww = w * (1 - k / 3.2)
            q.append((p - side * ww, p + side * ww))
        c0, c1 = srgb((54, 102, 70)), srgb((150, 176, 110))
        for k in range(3):
            heads.append(((q[k][0], q[k][1], q[k + 1][1], q[k + 1][0]), Vector((0, 0, 1)), (mix(c0, c1, k / 3), mix(c0, c1, k / 3), mix(c0, c1, (k + 1) / 3), mix(c0, c1, (k + 1) / 3))))
        if i % 3 == 0:   # a cattail
            tip = pts[-2] + (pts[-1] - pts[-2]) * 0.6
            ct = prim("uv", r=0.13, u=10, v=8, loc=tip, scale=(1, 1, 3.2))
            blades.append(ct)
    obs = [F.cards_object(heads, "blades")]
    if blades:
        ct = N.join(blades, "cattails")
        smooth(ct)
        paint(ct, lambda co, n, p: srgb((112, 74, 52)))
        obs.append(ct)
    dist = 12

elif kind == "Moss":
    W = rng.uniform(2.6, 3.4)
    blobs = [(Vector((rng.uniform(-0.5, 0.5), rng.uniform(-0.5, 0.5), 0)), W * rng.uniform(0.28, 0.36), 0.35, Vector((i, variant, 1)), 0.25) for i in range(4)]
    # a soft velvet moss cushion (rework 2026-12-26): a smooth mound painted with a gentle gradient and fine
    # speckles of paler moss, a fringe of small cards only round the rim, tiny white star flowers and sprouts
    blobs = [(Vector((rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45), 0)), W * rng.uniform(0.26, 0.36), 0.32, Vector((i, variant, 1)), 0.14) for i in range(5)]
    hull = F.blob_hull(blobs, 0.13, cut_below=-0.1, max_verts=900)
    for v in hull.data.vertices:
        q = v.co
        a = math.atan2(q.y, q.x)
        spread = 1.04 + .09 * math.sin(5*a+variant) + .06*math.cos(3*a)
        q.x *= spread
        q.y *= spread
        q.z = min(0,q.z) + max(0,q.z) * max(.18,.72-.45*(q.x*q.x+q.y*q.y)) - .028
    hull.data.update()
    lo = min(v.co.z for v in hull.data.vertices)
    hi = max(v.co.z for v in hull.data.vertices)
    nrm = F.hull_normals(hull, Vector((0, 0, -0.5)), Vector((W / 2, W / 2, 1.0)))
    pal = ((40, 82, 54), (80, 138, 80), (164, 204, 118))
    fn0, shade, top = leaf_shade(lo, hi, pal)
    speck = srgb((178, 212, 128))

    def fn(co, n_):
        c = fn0(co, n_)
        k = noise.noise(co * 2.4 + Vector((variant, 2, 0)))
        if k > 0.35:
            c = mix(c, speck, min(1.0, (k - 0.35) * 2.5) * 0.6)   # fine paler speckles: velvet
        c = mix(c, shade, max(0.0, 0.08 - co.z) * 4)          # the rim sinks into shadow
        return c
    hm_ = hull.data
    rimcards = F.scatter_cards(hull, nrm, fn, 70, 0.16, rng, min_z=0.0, shade=shade, top=top, width=0.9)
    rimcards = [c for c in rimcards if c[0][0][2] < (lo + hi) * 0.45] if rimcards and isinstance(rimcards[0][0][0], Vector) else rimcards
    F.paint_hull(hull, nrm, fn, darken=shade, amount=0.0, pull=0.0)
    obs = [hull]
    if rimcards:
        obs.append(F.cards_object(rimcards, "fringe"))
    # tiny white star flowers on the cushion, and a few sprouts (two-leaf stalks)
    fl_v, fl_f, fl_c = [], [], []
    wht, yel = srgb((250, 248, 240)), srgb((250, 220, 120))
    me2 = hull.data
    tops = [v for v in me2.vertices if v.co.z > hi * 0.55]
    for k in range(rng.randint(6, 10)):
        v = rng.choice(tops)
        c0 = v.co + Vector((0, 0, 0.03))
        R = rng.uniform(0.07, 0.11)
        o = len(fl_v)
        fl_v.append(tuple(c0 + Vector((0, 0, 0.01))))
        fl_c.append(yel)
        for j in range(10):
            a_ = j / 10 * math.tau
            rr = R if j % 2 == 0 else R * 0.45
            fl_v.append(tuple(c0 + Vector((math.cos(a_) * rr, math.sin(a_) * rr, 0))))
            fl_c.append(wht)
        for j in range(10):
            fl_f.append((o, o + 1 + j, o + 1 + (j + 1) % 10))
            fl_f.append((o, o + 1 + (j + 1) % 10, o + 1 + j))
    for k in range(rng.randint(4, 7)):
        v = rng.choice(tops)
        b0 = v.co.copy()
        h = rng.uniform(0.18, 0.3)
        tip = b0 + Vector((rng.uniform(-0.04, 0.04), rng.uniform(-0.04, 0.04), h))
        o = len(fl_v)
        fl_v += [tuple(b0 + Vector((0.015, 0, 0))), tuple(b0 - Vector((0.015, 0, 0))), tuple(tip)]
        fl_c += [shade, shade, speck]
        fl_f += [(o, o + 1, o + 2), (o, o + 2, o + 1)]
        for sx in (-1, 1):
            o = len(fl_v)
            fl_v += [tuple(tip), tuple(tip + Vector((sx * 0.09, 0.03, 0.03))), tuple(tip + Vector((sx * 0.06, -0.04, 0.0)))]
            fl_c += [speck, speck, speck]
            fl_f += [(o, o + 1, o + 2), (o, o + 2, o + 1)]
    fm = bpy.data.meshes.new("bloom")
    fm.from_pydata(fl_v, [], fl_f)
    fm.update()
    fob = bpy.data.objects.new("bloom", fm)
    sc.collection.objects.link(fob)
    fcol = fm.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in fm.polygons:
        for li in poly.loop_indices:
            c = fl_c[fm.loops[li].vertex_index]
            fcol.data[li].color = (c[0], c[1], c[2], 1)
    obs.append(fob)
    normals_mode = True
    dist = 8

elif kind == "TeaHedge":
    L, Wd, H = 7.0, 2.8, 2.5
    blobs = []
    for i in range(6):
        x = -L / 2 + L * (i + 0.5) / 6 + rng.uniform(-0.3, 0.3)
        blobs.append((Vector((x, rng.uniform(-0.2, 0.2), H * 0.52)), Wd * rng.uniform(0.5, 0.58), 0.9, Vector((i, variant, 3)), 0.1))
    hull = F.blob_hull(blobs, 0.2, cut_below=-0.2, max_verts=1000)
    # clip the ends so segments butt into a continuous row
    hb = bmesh.new()
    hb.from_mesh(hull.data)
    for v in hb.verts:
        v.co.x = max(-L / 2 - 0.4, min(L / 2 + 0.4, v.co.x))
    hb.to_mesh(hull.data)
    hb.free()
    lo = min(v.co.z for v in hull.data.vertices)
    hi = max(v.co.z for v in hull.data.vertices)
    nrm = F.hull_normals(hull, Vector((0, 0, H * 0.3)), Vector((L * 0.7, Wd / 2, H * 0.8)))
    pal = ((22, 62, 46), (44, 108, 70), (124, 178, 104))
    fn, shade, top = leaf_shade(lo, hi, pal)
    cards = F.scatter_cards(hull, nrm, fn, 600, 0.56, rng, min_z=0.3, shade=shade, top=top)
    # fresh tea tips: pale yellow-green flecks on top
    tips = F.scatter_cards(hull, nrm, lambda co, n: srgb((176, 214, 120)), 120, 0.35, rng, min_z=H * 0.7, min_nz=0.5)
    F.paint_hull(hull, nrm, fn, darken=shade, amount=0.3, pull=0.15)
    obs = [hull, F.cards_object(cards + tips, "tea")]
    normals_mode = True
    boxes = [((-L / 2, -Wd * 0.4, 0), (L / 2, Wd * 0.4, H * 0.85))]
    dist = 14

elif kind == "Vine":
    Lv = rng.uniform(6.5, 9.0)
    cards = []
    stem = []
    pts = [Vector((math.sin(t * 5.5 + variant) * 0.45 * t + 0.6 * t * t, math.cos(t * 3.7 + variant) * 0.3 * t, -Lv * t)) for t in [k / 14 for k in range(15)]]
    leafc = ((30, 74, 56), (60, 124, 82), (130, 180, 116))
    for k, p in enumerate(pts):
        for j in range(8):
            out = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.6, 0.3))).normalized()
            q = F.leaf_card(p + out * rng.uniform(0.2, 0.5) + Vector((0, 0, rng.uniform(-0.35, 0.35))), out, 0.75 * (1 - k / 16), 0.5, rng, tilt=0.35)
            c = mix(srgb(leafc[1]), srgb(leafc[2]), rng.random() * 0.5)
            cards.append((q, out, (srgb(leafc[0]), c, c, c, c, c)))
        if k % 3 == 2 and rng.random() < 0.8:
            cards.append(F.bloom(p + Vector((0.3, 0, 0)), Vector((1, 0, 0.3)).normalized(), 0.22, srgb((230, 200, 250)), srgb((255, 240, 180))))
    fr = []
    for k in range(len(pts)):
        d = (pts[min(len(pts) - 1, k + 1)] - pts[max(0, k - 1)]).normalized()
        s = d.cross(Vector((1, 0, 0))).normalized()
        fr.append((s, d.cross(s).normalized()))
    w = 0.06
    st = loft(pts, fr, [(-w, -w), (w, -w), (w, w), (-w, w)], name="vine")
    smooth(st)
    paint(st, lambda co, n, p: srgb((70, 96, 60)))
    obs = [st, F.cards_object(cards, "leaves")]
    dist = 16
    floor = -Lv - 0.4

elif kind == "Lotus":
    cards = []
    pk, wh = srgb((246, 160, 196)), srgb((255, 236, 244))
    for ring, (n, R, lift, L) in enumerate(((9, 0.0, 0.5, 1.2), (7, 0.0, 0.85, 1.0))):
        for k in range(n):
            ang = k / n * math.tau + ring * 0.35
            out = Vector((math.cos(ang), math.sin(ang), 0))
            side = Vector((-math.sin(ang), math.cos(ang), 0))
            base = Vector((0, 0, 0.15 + ring * 0.08))
            mid = base + out * L * 0.5 + Vector((0, 0, L * lift * 0.5))
            tip = base + out * L * (0.75 - ring * 0.15) + Vector((0, 0, L * lift))
            wv = L * 0.32
            q = (base, mid + side * wv, tip, mid - side * wv, base + Vector((0, 0, 0.05)))
            nn = (Vector((0, 0, 1)) - out * 0.5).normalized()
            cards.append((q[:4], nn, (pk, mix(pk, wh, 0.4), wh, mix(pk, wh, 0.4))))
    pod = prim("cyl", r1=0.3, r2=0.24, h=0.25, seg=12, loc=(0, 0, 0.45))
    smooth(pod)
    paint(pod, lambda co, n, p: srgb((246, 214, 96)) if n.z > 0.5 else srgb((186, 190, 90)))
    pad = []
    gp, gl = srgb((52, 118, 74)), srgb((110, 168, 96))
    for k in range(28):   # a round pad with a notch, drawn as a fan
        ang = 0.25 + k / 27 * (math.tau - 0.5)
        pad.append(Vector((math.cos(ang) * 1.9, math.sin(ang) * 1.9, 0.02 + 0.04 * math.sin(k))))
    cards.append(((Vector((0, 0, 0.06)),) + tuple(pad), Vector((0, 0, 1)), (gl,) + tuple(mix(gp, gl, 0.3 + 0.3 * math.sin(k * 1.7)) for k in range(28))))
    obs = [pod, F.cards_object(cards, "petals")]
    dist = 8

elif kind == "Chochin":
    # ribbed paper lantern: an oval lathe with rib grooves, black top and bottom caps
    bm = bmesh.new()
    seg, rings = 36, 32
    Hc, Rc = 1.9, 0.75
    vs = []
    for i in range(rings + 1):
        t = i / rings
        z = -Hc / 2 + Hc * t
        r = Rc * math.sin(math.pi * (0.12 + 0.76 * t)) * (0.979 if i % 2 else 1.0)
        vs.append([bm.verts.new((math.cos(j / seg * math.tau) * r, math.sin(j / seg * math.tau) * r, z)) for j in range(seg)])
    for i in range(rings):
        for j in range(seg):
            k = (j + 1) % seg
            bm.faces.new((vs[i][j], vs[i][k], vs[i + 1][k], vs[i + 1][j]))
    body = N.obj_from_bmesh(bm, "body")
    smooth(body)
    lit, rim, rib = srgb((255,222,157)), srgb((180,37,51)), srgb((107,27,58))
    def washi(co,n,p):
        u=math.atan2(co.y,co.x)
        h=co.z/(Hc*.5)
        c=mix(lit,rim,min(1,abs(h)**1.4+.055))
        if int((h+1)*rings*.5+.5)%2:
            c=mix(c,rib,.19)
        if abs(h-.27*math.sin(3*u)-.10*math.cos(6*u))<.081:
            c=mix(c,rib,.76)
        elif abs(h+.51+.08*math.cos(6*u))<.047:
            c=mix(c,srgb((255,191,83)),.85)
        return c
    paint(body,washi)
    caps = [prim("cyl", r1=0.42, h=0.22, seg=16, loc=(0, 0, Hc / 2 - 0.05)), prim("cyl", r1=0.42, h=0.22, seg=16, loc=(0, 0, -Hc / 2 + 0.05))]
    cp = N.join(caps, "caps")
    paint(cp, lambda co, n, p: srgb((30, 26, 30)))
    rims = [prim("cyl",r1=.428,h=.042,seg=32,loc=(0,0,sign*.834)) for sign in (-1,1)]
    gold = N.join(rims,"brass")
    paint(gold,lambda co,n,p:mix(srgb((148,76,45)),srgb((255,209,118)),.5+.45*math.sin(3*co.x+2*co.y)))
    obs = [body, cp, gold]
    for o in obs:
        for v in o.data.vertices:
            v.co.z += Hc / 2 + 0.1
    dist = 9

elif kind == "LilyPad":
    cards = []
    for j in range(rng.randint(1, 3)):
        R = rng.uniform(1.2, 2.0)
        c = Vector((rng.uniform(-1.5, 1.5), rng.uniform(-1.5, 1.5), 0.03 * j))
        gp, gl = srgb((48, 112, 72)), srgb((112, 170, 98))
        rot = rng.uniform(0, math.tau)
        pad = []
        for k in range(26):
            ang = rot + 0.22 + k / 25 * (math.tau - 0.44)
            pad.append(c + Vector((math.cos(ang) * R, math.sin(ang) * R, 0.03 * math.sin(k * 1.3))))
        cards.append(((c + Vector((0, 0, 0.04)),) + tuple(pad), Vector((0, 0, 1)), (gl,) + tuple(mix(gp, gl, 0.25 + 0.3 * math.sin(k * 1.9 + j)) for k in range(26))))
    obs = [F.cards_object(cards, "pads")]
    dist = 10

elif kind == "Mushroom":
    parts, caps = [], []
    capc, spot, gill = srgb((186, 150, 224)), srgb((246, 236, 255)), srgb((120, 96, 150))
    for j in range(rng.randint(3, 4)):
        h = rng.uniform(0.6, 1.4)
        R = h * rng.uniform(0.45, 0.6)
        ang0 = j * 2.1 + rng.uniform(-0.3, 0.3)
        c = Vector((math.cos(ang0), math.sin(ang0), 0)) * (0 if j == 0 else rng.uniform(0.8, 1.2))
        tilt = (rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 0)
        parts.append(prim("cyl", r1=R * 0.32, r2=R * 0.22, h=h, seg=10, loc=c + Vector((0, 0, h / 2)), rot=tilt))
        # cap: a lathe that bulges out and curls under at the rim
        bm = bmesh.new()
        prof = [(0.0, 1.0), (0.45, 0.92), (0.8, 0.7), (1.0, 0.38), (1.02, 0.2), (0.85, 0.12), (0.3, 0.05)]
        seg = 18
        rings = []
        for (r, z) in prof:
            rings.append([bm.verts.new((math.cos(k / seg * math.tau) * r * R, math.sin(k / seg * math.tau) * r * R, z * R * 0.9)) for k in range(seg)])
        for i in range(len(rings) - 1):
            for k in range(seg):
                kk = (k + 1) % seg
                bm.faces.new((rings[i][k], rings[i + 1][k], rings[i + 1][kk], rings[i][kk]))
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        cap = N.obj_from_bmesh(bm, "cap")
        cap.location = c + Vector((0, 0, h - R * 0.1))
        cap.rotation_euler = tilt
        bpy.context.view_layer.objects.active = cap
        for o in sc.objects:
            o.select_set(o == cap)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        smooth(cap)
        sd = j * 3.1

        def cfn(co, n_, p, sd=sd, R=R):
            if n_.z < -0.2:
                return gill
            k = noise.noise(co * 5.0 / R + Vector((sd, 0, 0)))
            return spot if k > 0.3 and n_.z > 0.2 else mix(capc, srgb((230, 200, 250)), max(0.0, n_.z) * 0.35)
        paint(cap, cfn)
        caps.append(cap)
    st = N.join(parts, "stems")
    smooth(st)
    paint(st, lambda co, n_, p: mix(srgb((200, 196, 210)), srgb((240, 236, 246)), min(1.0, co.z)))
    obs = [st] + caps
    dist = 6

elif kind == "Kasa":
    # a stone-lantern roof on its own (the wonders' lanterns keep their bodies): curled hex roof, neck, finial
    bm = bmesh.new()
    rim = [bm.verts.new((math.cos(k / 6 * math.tau) * 1.55, math.sin(k / 6 * math.tau) * 1.55, 0.15)) for k in range(6)]
    mid = [bm.verts.new((math.cos(k / 6 * math.tau) * 0.85, math.sin(k / 6 * math.tau) * 0.85, 0.55)) for k in range(6)]
    topv = bm.verts.new((0, 0, 0.85))
    under = [bm.verts.new((v.co.x * 0.92, v.co.y * 0.92, 0.0)) for v in rim]
    for k in range(6):
        j = (k + 1) % 6
        bm.faces.new((rim[k], rim[j], mid[j], mid[k]))
        bm.faces.new((mid[k], mid[j], topv))
        bm.faces.new((under[j], under[k], rim[k], rim[j]))
    bm.faces.new(list(reversed(under)))
    roof = N.obj_from_bmesh(bm, "roof")
    sub = roof.modifiers.new("s", "SUBSURF")
    sub.levels = 2
    N.apply_mods(roof)
    for v in roof.data.vertices:
        r = Vector((v.co.x, v.co.y)).length
        ang = math.atan2(v.co.y, v.co.x)
        if r > 1.1:
            v.co.z += (abs(math.cos(3 * ang)) ** 6) * (r - 1.1) * 0.9
    smooth(roof)
    neck = prim("cyl", r1=0.3, h=0.2, loc=(0, 0, 0.85), seg=12)
    hoju = prim("uv", r=0.26, loc=(0, 0, 1.12), u=12, v=8)
    for v in hoju.data.vertices:
        if v.co.z > 1.12:
            v.co.z = 1.12 + (v.co.z - 1.12) * 1.7
    smooth(hoju)
    kfn = stone_fn(seed=variant, moss_amt=0.8)
    obs = []
    for o in (roof, neck, hoju):
        paint(o, lambda co, n_, p: kfn(co, n_))
        obs.append(o)
    dist = 7

elif kind == "Fern":
    # a fern clump (rework 2026-12-26): fewer, longer fronds that rise from a tight crown and arch over, each a
    # feathery blade of overlapping rounded leaflets (dark at the rachis, light at the tips) that shrink to a fine
    # drooping tip; the crown starts upright so the middle reads as a neat tuft, not a tangle
    cards = []
    g0, g1, g2 = srgb((26, 70, 46)), srgb((62, 132, 78)), srgb((150, 198, 116))
    nf = rng.randint(9, 12)
    for i in range(nf):
        ang = i / nf * math.tau + rng.uniform(-0.2, 0.2)
        out = Vector((math.cos(ang), math.sin(ang), 0))
        side = Vector((-math.sin(ang), math.cos(ang), 0))
        L = rng.uniform(2.0, 2.8)
        rise = rng.uniform(0.9, 1.3)
        pts = []
        NK = 15
        for k in range(NK + 1):
            t = k / NK
            # up first (a tight crown), then out, the tip drooping well over
            pts.append(out * (L * t ** 1.15) + Vector((0, 0, rise * math.sin(t * math.pi * 0.92) * (1 - 0.15 * t) - 0.08)))
        for k in range(1, NK):
            t = k / NK
            p_ = pts[k]
            d = (pts[k + 1] - pts[k - 1]).normalized()
            up = d.cross(side).normalized()
            if up.z < 0:
                up = -up
            w = 0.62 * math.sin(min(1.0, t * 2.2) * math.pi * 0.5) * (1 - t) ** 0.55 + 0.07   # wide fast, taper to a fine tip
            for sgn in (-1, 1):
                tipp = p_ + side * sgn * w + d * w * 0.45 - up * w * 0.25   # leaflets sweep forward and droop
                hw = max(0.07, (0.2 + 0.08 * (1 - t)) * min(1.0, w * 2.4))
                m1 = p_ + (tipp - p_) * 0.35 + d * hw + up * 0.04
                m2 = p_ + (tipp - p_) * 0.72 + d * hw * 0.7 + up * 0.03
                m3 = p_ + (tipp - p_) * 0.72 - d * hw * 0.55 + up * 0.03
                m4 = p_ + (tipp - p_) * 0.35 - d * hw * 0.8 + up * 0.04
                cdark = mix(g0, g1, 0.25 + 0.5 * t)
                clight = mix(g1, g2, 0.25 + 0.6 * t)
                cm = mix(cdark, clight, 0.6)
                cards.append(((p_, m1, m2, tipp, m3, m4), up, (cdark, cm, clight, clight, clight, cm)))
        for k in range(NK):
            a_, b_ = pts[k], pts[k + 1]
            cards.append(((a_ - side * 0.035, a_ + side * 0.035, b_ + side * 0.025, b_ - side * 0.025), Vector((0, 0, 1)), (g0, g0, g1, g1)))
    # two fiddleheads: little curled spirals in the middle
    for k in range(2):
        a0 = rng.uniform(0, math.tau)
        base = Vector((math.cos(a0) * 0.15, math.sin(a0) * 0.15, 0))
        prev = None
        for j in range(14):
            t = j / 13
            r_ = 0.18 * (1 - t * 0.8)
            th = t * math.tau * 1.1
            q = base + Vector((0, 0, 0.9 * min(1.0, t * 1.6))) + Vector((math.cos(a0), math.sin(a0), 0)) * (r_ * math.sin(th)) + Vector((0, 0, r_ * math.cos(th)))
            if prev is not None:
                sd = Vector((-math.sin(a0), math.cos(a0), 0)) * 0.04
                cards.append(((prev - sd, prev + sd, q + sd, q - sd), Vector((0, 0, 1)), (g1, g1, g2, g2)))
            prev = q
    obs = [F.cards_object(cards, "fronds")]
    dist = 8

elif kind == "Bamboo":
    # one bamboo culm with its leaf sprays: a tapering, slightly bowed cane in segments with swollen nodes and pale
    # node rings, then thin twigs on the upper half carrying fans of long narrow drooping leaves
    H = rng.uniform(17.0, 19.0)
    R = 0.3
    segs = 9
    bow = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), 0)).normalized() * rng.uniform(0.6, 1.3)
    axis = lambda t: bow * (t * t) + Vector((0, 0, H * t))
    bm = bmesh.new()
    rings = []
    nseg, rs = 12, 0
    zs = []
    for k in range(segs):
        t0, t1 = k / segs, (k + 1) / segs
        for j, tt in enumerate((0.0, 0.06, 0.5, 0.94, 1.0)):
            t = t0 + (t1 - t0) * tt
            zs.append((t, 1.08 if tt in (0.0, 1.0) else (1.02 if tt in (0.06, 0.94) else 1.0), tt in (0.0, 1.0)))
    ringsv = []
    for (t, sw, node) in zs:
        c = axis(t)
        r = R * (1 - 0.45 * t) * sw
        ringsv.append(([bm.verts.new(c + Vector((math.cos(j / nseg * math.tau) * r, math.sin(j / nseg * math.tau) * r, 0))) for j in range(nseg)], node, t))
    for i in range(len(ringsv) - 1):
        for j in range(nseg):
            k = (j + 1) % nseg
            bm.faces.new((ringsv[i][0][j], ringsv[i][0][k], ringsv[i + 1][0][k], ringsv[i + 1][0][j]))
    bm.faces.new(list(reversed(ringsv[0][0])))
    bm.faces.new(ringsv[-1][0])
    cane = N.obj_from_bmesh(bm, "cane")
    smooth(cane)
    c0, c1, cn = srgb((70, 120, 64)), srgb((150, 178, 92)), srgb((196, 204, 140))

    def bfn(co, n_, p):
        t = co.z / H
        frac = (t * segs) % 1.0
        c = mix(c0, c1, 0.25 + 0.5 * t + 0.25 * max(0.0, n_.dot(KEY)))
        if frac < 0.05 or frac > 0.95:
            return mix(c, cn, 0.6)
        if frac < 0.15:
            return mix(c, srgb((220, 226, 200)), 0.25)   # the waxy bloom just below each node
        return c
    paint(cane, bfn)
    cards = []
    lc0, lc1, lc2 = srgb((36, 86, 56)), srgb((80, 146, 82)), srgb((160, 200, 120))
    for k in range(3, segs):
        t = k / segs
        node = axis(t)
        for j in range(rng.randint(3, 4)):
            ang = rng.uniform(0, math.tau)
            out = Vector((math.cos(ang), math.sin(ang), 0))
            twig_end = node + out * rng.uniform(1.2, 2.4) * (1.2 - t * 0.5) + Vector((0, 0, rng.uniform(0.3, 1.0)))
            cards.append(((node - Vector((0, 0, 0.03)), node + Vector((0, 0, 0.03)), twig_end + Vector((0, 0, 0.02)), twig_end - Vector((0, 0, 0.02))), out, (c1, c1, c0, c0)))
            for q in range(rng.randint(9, 13)):
                a2 = ang + rng.uniform(-1.3, 1.3)
                d = Vector((math.cos(a2), math.sin(a2), rng.uniform(-0.9, -0.2))).normalized()
                L = rng.uniform(1.1, 1.7)
                base = twig_end + (node - twig_end) * rng.uniform(0, 0.5)
                sd = d.cross(Vector((0, 0, 1))).normalized()
                w = L * 0.11
                mid = base + d * L * 0.45
                tip = base + d * L - Vector((0, 0, L * 0.12))
                nn = sd.cross(d).normalized()
                if nn.z < 0:
                    nn = -nn
                cl = mix(lc1, lc2, rng.random() * 0.5)
                cards.append(((base, mid + sd * w, tip, mid - sd * w), nn, (lc0, cl, mix(cl, lc2, 0.3), cl)))
    # a crown tuft at the tip
    tipc = axis(1.0)
    for q in range(10):
        a2 = q / 10 * math.tau
        d = Vector((math.cos(a2), math.sin(a2), -0.5)).normalized()
        L = 1.5
        sd = d.cross(Vector((0, 0, 1))).normalized()
        cards.append(((tipc, tipc + d * L * 0.45 + sd * 0.16, tipc + d * L - Vector((0, 0, 0.2)), tipc + d * L * 0.45 - sd * 0.16), Vector((0, 0, 1)), (lc0, lc1, lc2, lc1)))
    obs = [cane, F.cards_object(cards, "leaves")]
    boxes = [((-0.35, -0.35, 0), (0.35, 0.35, 9.0))]
    dist = 34

elif kind == "StepStone":
    # a flat garden stepping stone: a soft-cornered slab, its top nearly flat and a little dished, the sides
    # rounding under; pale granite with darker flecks and moss creeping up from the soil
    W, D = rng.uniform(2.8, 3.3), rng.uniform(2.3, 2.9)
    ob = prim("uv", r=1.0, u=56, v=22)
    me = ob.data
    for v in me.vertices:
        d = v.co.copy()
        rr = 1 + 0.12 * noise.noise(Vector((d.x, d.y, 0)) * 1.1 + Vector((variant, 3, 0))) + 0.03 * noise.noise(Vector((d.x, d.y, 0)) * 4 + Vector((variant, 9, 0)))
        z = d.z
        # squash to a slab: flat-ish top (power curve), rounded edge
        top = 0.45 + 0.02 * noise.noise(d * 3 + Vector((0, variant, 0)))
        if z > 0:
            z = top * (1 - (1 - z) ** 3)
        else:
            z = z * 0.55
        v.co = Vector((d.x * W / 2 * rr, d.y * D / 2 * rr, z))
    smooth(ob)
    me.update()
    sfn = stone_fn(base=(150, 146, 142), dark=(96, 94, 98), light=(206, 200, 190), seed=variant, moss_amt=0.0)   # warm garden granite
    mz = srgb((82, 130, 76))

    def stfn(co, n_, p):
        c = sfn(co, n_)
        k = noise.noise(co * 4 + Vector((variant, 0, 0)))
        if k > 0.4:
            c = mix(c, srgb((120, 120, 134)), 0.5)   # flecks
        if co.z < 0.28 and noise.noise(co * 1.5 + Vector((0, 0, variant))) > -0.25:
            c = mix(c, mz, 0.75)   # moss creeping up the rim from the soil
        elif co.z > 0.3 and noise.noise(co * 0.9 + Vector((variant, 5, 0))) > 0.45:
            c = mix(c, srgb((128, 150, 104)), 0.35)   # a few lichen patches on top
        return c
    paint(ob, stfn)
    obs = [ob]
    dist = 7

elif kind == "Skiff":
    # a small wooden rowing boat: a lofted hull, its sheer line curving up to bow and stern, strakes painted as
    # planks, gunwale rail, a thwart, ribs inside, and an oar resting across
    L, Wd, Hh = 8.6, 3.4, 1.5
    bm = bmesh.new()
    nst, nsec = 15, 13
    grid = []
    for i in range(nst):
        u = i / (nst - 1)
        x = -L / 2 + L * u
        beam = Wd / 2 * math.sin(math.pi * u) ** 0.65
        sheer = Hh + 0.45 * (2 * u - 1) ** 4
        row = []
        for j in range(nsec):
            v_ = j / (nsec - 1)        # 0 = port gunwale, 1 = starboard gunwale
            ang = math.pi * v_
            y = -math.cos(ang) * beam
            z = sheer - math.sin(ang) * (sheer - 0.05) * (0.35 + 0.65 * math.sin(math.pi * u) ** 0.4)
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(nst - 1):
        for j in range(nsec - 1):
            bm.faces.new((grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]))
    hull = N.obj_from_bmesh(bm, "hull")
    sol = hull.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.12
    N.apply_mods(hull)
    smooth(hull)
    wood, woodD, woodL = srgb((140, 92, 60)), srgb((92, 58, 40)), srgb((178, 128, 84))

    def hfn(co, n_, p):
        # strakes: bands up the side, dark seams between
        band = (co.z * 3.2) % 1.0
        c = mix(woodD, wood, 0.6 + 0.4 * noise.noise(Vector((co.x * 0.6, co.y, co.z * 4))))
        if band < 0.08:
            c = mix(c, srgb((60, 38, 28)), 0.6)
        if co.z > Hh - 0.12:
            c = woodL
        return c
    paint(hull, hfn)
    parts = [hull]
    parts.append(prim("box", size=(0.6, Wd * 0.85, 0.12), loc=(0, 0, Hh - 0.35), bevel=0.03, name="thwart"))
    parts.append(prim("box", size=(0.5, Wd * 0.6, 0.1), loc=(-L * 0.3, 0, Hh - 0.25), bevel=0.03, name="seat2"))
    for x in (-2.4, -1.2, 1.2, 2.4):
        u = (x + L / 2) / L
        beam = Wd / 2 * math.sin(math.pi * u) ** 0.65
        parts.append(prim("box", size=(0.14, beam * 1.85, 0.1), loc=(x, 0, 0.3), name="floor"))
    oar = prim("cyl", r1=0.07, h=6.2, seg=8, loc=(0.4, 0.3, Hh + 0.05), rot=(0, math.pi / 2, 0.2))
    blade = prim("box", size=(1.3, 0.42, 0.06), loc=(3.6, 0.95, Hh + 0.05), rot=(0, 0, 0.2), bevel=0.02)
    parts += [oar, blade]
    for o in parts[1:]:
        paint(o, lambda co, n_, p: mix(wood, woodL, 0.5 + 0.5 * noise.noise(co * 2)))
    obs = parts
    dist = 14

elif kind == "Fence":
    # one bay of a bamboo garden fence (yotsume-gaki): two posts with cut tops, three rails, upright canes between,
    # black twine ties at every crossing. Length 3.5 between post centres, local X along the fence.
    Lb = 3.5
    parts = []
    cane, caneL, tie = srgb((168, 160, 102)), srgb((204, 196, 140)), srgb((40, 34, 46))
    posts = []
    for x in (-Lb / 2, Lb / 2):
        posts.append(prim("cyl", r1=0.22, h=3.6, seg=12, loc=(x, 0, 1.6)))
        posts.append(prim("cyl", r1=0.25, h=0.12, seg=12, loc=(x, 0, 3.32)))
    ties = []
    rails = []
    for z in (1.0, 1.9, 2.8):
        rails.append(prim("cyl", r1=0.12, h=Lb + 0.3, seg=10, loc=(0, 0.26, z), rot=(0, math.pi / 2, 0)))
    ups = []
    for k in range(4):
        x = -Lb / 2 + Lb * (k + 1) / 5
        ups.append(prim("cyl", r1=0.1, h=3.0, seg=10, loc=(x, 0.0, 1.45)))
        for z in (1.0, 1.9, 2.8):
            ties.append(prim("cyl", r1=0.11, h=0.1, seg=8, loc=(x, 0.14, z), rot=(math.pi / 2, 0, 0)))
    for x in (-Lb / 2, Lb / 2):
        for z in (1.0, 1.9, 2.8):
            ties.append(prim("cyl", r1=0.235, h=0.07, seg=12, loc=(x, 0.0, z)))

    def canefn(co, n_, p):
        frac = (co.z * 1.1) % 1.0
        c = mix(cane, caneL, 0.3 + 0.5 * max(0.0, n_.dot(KEY)))
        return mix(c, srgb((130, 124, 80)), 0.5) if frac < 0.06 else c
    for o in posts + rails + ups:
        smooth(o)
        paint(o, canefn)
    for o in ties:
        paint(o, lambda co, n_, p: tie)
    obs = posts + rails + ups + ties
    boxes = [((-Lb / 2 - 0.25, -0.3, 0), (Lb / 2 + 0.25, 0.4, 3.0))]
    dist = 9

elif kind == "Monolith":
    # a standing moon-stone of the arrival circle (rework 2026-12-26): a tapering menhir with a flared, mossy
    # foot; chipped soft edges with a few big flat facets (a hand-cut look); a carved rune band near the top with
    # pale inlaid dots; a hairline crack; a thick moss cap dripping down the sides; rubble stones round the base.
    # The front recess (4.4..6.6 up, -Y face) stays where the game's glowing crescent sits.
    Hm = 9.6
    ob = prim("box", size=(1, 1, 1))
    sub = ob.modifiers.new("s", "SUBSURF")
    sub.levels = 4
    sub.subdivision_type = "SIMPLE"
    N.apply_mods(ob)
    me = ob.data
    for v in me.vertices:
        x, y, z = v.co.x, v.co.y, v.co.z + 0.5   # 0..1 up
        taper = 1 - 0.26 * z
        if z < 0.1:
            taper *= 1 + (0.1 - z) * 1.6   # the foot flares into the ground
        nz = noise.noise(Vector((x * 1.6, y * 1.6, z * 2.4)) + Vector((variant, 0, 0)))
        nz += 0.45 * noise.noise(Vector((x * 5, y * 5, z * 7)) + Vector((0, variant, 0)))
        # a few big flat facets: quantise the low-frequency wobble (chisel planes)
        w = 2.7 * taper * (1 + 0.08 * nz)
        d = 1.9 * taper * (1 + 0.08 * nz)
        zz = z * Hm
        if z > 0.95:
            zz -= x * 0.6   # slanted top
        v.co = Vector((x * w, y * d, zz))
    bev = ob.modifiers.new("b", "BEVEL")
    bev.width = 0.42
    bev.segments = 4
    bev.limit_method = "ANGLE"
    N.apply_mods(ob)
    ob.data.update()
    # carve: the rune band (a shallow groove all round) and a hairline crack, pushed in along the normals
    me = ob.data
    for v in me.vertices:
        n_ = v.normal
        z = v.co.z
        cut = 0.0
        if 7.45 < z < 8.05 and abs(n_.z) < 0.6:
            cut = 0.035
        if n_.y > 0.6 and abs(v.co.x - (0.35 + 0.3 * math.sin(z * 0.8 + variant))) < 0.05 and 1.2 < z < 7.0:
            cut = max(cut, 0.05)   # one hairline crack down the back
        v.co -= n_ * cut
    for p_ in ob.data.polygons:
        p_.use_smooth = True
    sfn = stone_fn(base=(128, 134, 150), dark=(70, 74, 92), light=(190, 194, 210), seed=variant, moss_amt=1.6)
    rune = srgb((206, 196, 246))
    mossA, mossB = srgb((66, 112, 70)), srgb((122, 164, 96))

    def mfn(co, n_, p):
        c = sfn(co, n_)
        z = co.z
        k = 0.5 + 0.5 * noise.noise(co * 1.4 + Vector((variant, 4, 0)))
        if n_.y < -0.7 and abs(co.x) < 0.5 and 4.4 < z < 6.6:
            return mix(c, srgb((56, 62, 82)), 0.6)   # glyph recess (the game's crescent glows here)
        ang = math.atan2(co.y, co.x)
        if 7.45 < z < 8.05 and abs(n_.z) < 0.6:
            c = mix(c, srgb((58, 62, 84)), 0.6)   # the rune band's groove
            if abs(math.sin(ang * 7)) > 0.9 and 7.6 < z < 7.9:
                c = mix(c, rune, 0.9)   # pale inlaid rune marks
        if n_.y > 0.6 and abs(co.x - (0.35 + 0.3 * math.sin(z * 0.8 + variant))) < 0.06 and 1.2 < z < 7.0:
            c = mix(c, srgb((48, 50, 64)), 0.75)   # the crack
        # moss: a thick cap, dripping down the sides in tongues; a collar at the foot
        top = Hm - 0.6 - co.x * 0.6
        drip = top - (0.6 + 1.6 * max(0.0, noise.noise(Vector((ang * 3.0, 0, variant * 2)))))
        if z > drip:
            c = mix(c, mix(mossA, mossB, k), 0.85)
        if z < 0.9 + 0.5 * noise.noise(Vector((ang * 2.5, variant, 1))):
            c = mix(c, mix(mossA, mossB, k * 0.7), 0.8)
        return c
    paint(ob, mfn)
    obs = [ob]
    # rubble: a few small mossy stones round the foot (not in front of the glyph face)
    for k in range(4):
        ang = rng.uniform(0.3, math.pi - 0.3) + (0 if k % 2 == 0 else math.pi * 0.0)
        ang = math.pi / 2 + rng.uniform(-1.4, 1.4) if k < 3 else rng.uniform(-0.6, 0.6)
        r = rng.uniform(1.9, 2.6)
        st = prim("ico", r=rng.uniform(0.35, 0.6), sub=3, loc=(math.cos(ang) * r * 1.2, math.sin(ang) * r, 0.1))
        for v in st.data.vertices:
            q = v.co - Vector((math.cos(ang) * r * 1.2, math.sin(ang) * r, 0.1))
            q.z *= 0.6
            q *= 1 + 0.18 * noise.noise(q * 2.5 + Vector((k, variant, 0)))
            v.co = Vector((math.cos(ang) * r * 1.2, math.sin(ang) * r, 0.05)) + q
        smooth(st)
        paint(st, lambda co, n_, p: sfn(co, n_))
        obs.append(st)
    boxes = [((-1.3, -0.9, 0), (1.3, 0.9, Hm))]
    dist = 22

elif kind == "Dais":
    # the arrival pad: a round stone dais 20 studs across, 1.6 high. Top laid as concentric rings of flagstones
    # (dark joints), a raised carved rim with a bead moulding, the foot flaring into a worn plinth with moss.
    R, Hd = 10.0, 1.6
    bm = bmesh.new()
    NR, NS = 26, 96
    prof = []
    # radial profile from centre to the outer foot: (r, z)
    for i in range(NR + 1):
        prof.append((R * 0.95 * i / NR, Hd))
    prof += [(R * 0.97, Hd + 0.06), (R * 1.0, Hd + 0.1), (R * 1.03, Hd + 0.02), (R * 1.04, Hd - 0.25), (R * 1.03, Hd - 0.45),
             (R * 1.05, Hd - 0.55), (R * 1.07, 0.5), (R * 1.1, 0.25), (R * 1.13, -0.2)]
    rings = []
    centre = bm.verts.new((0, 0, Hd))
    for (r, z) in prof[1:]:
        rings.append([bm.verts.new((math.cos(j / NS * math.tau) * r, math.sin(j / NS * math.tau) * r, z)) for j in range(NS)])
    for j in range(NS):
        bm.faces.new((centre, rings[0][j], rings[0][(j + 1) % NS]))
    for i in range(len(rings) - 1):
        for j in range(NS):
            k = (j + 1) % NS
            bm.faces.new((rings[i][j], rings[i + 1][j], rings[i + 1][k], rings[i][k]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = N.obj_from_bmesh(bm, "dais")
    smooth(ob)
    base, joint, rimc = srgb((176, 172, 166)), srgb((96, 96, 104)), srgb((138, 138, 148))

    def dfn(co, n_, p):
        r = Vector((co.x, co.y)).length
        if r > R * 0.955:
            c = stone_fn(base=(140, 140, 150), dark=(84, 84, 96), light=(190, 190, 200), seed=variant, moss_amt=0.9)(co, n_)
            if co.z < 0.6:
                c = mix(c, srgb((76, 118, 72)), 0.6)
            return c
        # flagstone rings: joints on circles and on spokes (more spokes further out)
        ring = r / (R * 0.95) * 5
        k = 0.5 + 0.5 * noise.noise(co * 0.9 + Vector((variant, 1, 0)))
        c = mix(srgb((150, 146, 142)), base, k)
        frac = ring % 1.0
        nsp = 6 + int(ring) * 6
        ang = (math.atan2(co.y, co.x) / math.tau * nsp + int(ring) * 0.5) % 1.0
        if (frac < 0.06 or frac > 0.94 or ang < 0.04 or ang > 0.96) and r > 0.6:
            return joint
        if noise.noise(co * 0.5 + Vector((0, variant, 4))) > 0.45:
            c = mix(c, srgb((112, 140, 104)), 0.35)   # a little lichen
        return c
    paint(ob, dfn)
    obs = [ob]
    dist = 40

elif kind == "Signpost":
    # a Japanese way sign (rework 2026-12-26): a hand-hewn post under a little gabled roof (kasa), two arrow boards
    # with a dark carved border and brushed characters, a straw rope tied round the post with zigzag paper streamers
    # (shide), and mossy stones heaped at its foot.
    import sculpt as K
    parts = []
    post = prim("box", size=(0.55, 0.55, 6.2), loc=(0, 0, 3.1), name="post")
    sub = post.modifiers.new("s", "SUBSURF"); sub.levels = 2; sub.subdivision_type = "SIMPLE"
    N.apply_mods(post)
    for v in post.data.vertices:
        t = v.co.z / 6.2
        k = 1 - 0.12 * t + 0.04 * noise.noise(Vector((v.co.x * 3, v.co.y * 3, v.co.z * 0.6)) + Vector((variant, 0, 0)))
        v.co.x *= k
        v.co.y *= k
    N.bevel(post, width=0.06, segments=2, angle=35); N.apply_mods(post)
    parts.append(post)
    # the kasa: two sloping roof boards with an overhang, a ridge beam, and little end blocks
    for sx in (-1, 1):
        rb = prim("box", size=(0.95, 1.5, 0.1), loc=(sx * 0.4, 0, 6.55), rot=(0, sx * 0.5, 0), bevel=0.03, name="roof")
        parts.append(rb)
    parts.append(prim("box", size=(0.16, 1.62, 0.16), loc=(0, 0, 6.8), bevel=0.04, name="ridge"))
    parts.append(prim("box", size=(0.8, 0.12, 0.3), loc=(0, 0.62, 6.32), bevel=0.03, name="gable"))
    parts.append(prim("box", size=(0.8, 0.12, 0.3), loc=(0, -0.62, 6.32), bevel=0.03, name="gable"))
    boards = []
    for (z, Lb, sgn) in ((4.9, 3.4, 1), (3.7, 2.9, -1)):
        b = prim("box", size=(Lb, 0.18, 0.95), loc=(sgn * (Lb / 2 - 0.1), -0.36, z), name="board")
        sub = b.modifiers.new("s", "SUBSURF"); sub.levels = 3; sub.subdivision_type = "SIMPLE"
        N.apply_mods(b)
        for v in b.data.vertices:
            f = max(0.0, min(1.0, (sgn * v.co.x - (Lb - 0.75)) / 0.65))
            v.co.x += sgn * 0.45 * f
            v.co.z = z + (v.co.z - z) * (1 - 0.96 * f)
            v.co.z += 0.03 * noise.noise(Vector((v.co.x * 2, 0, z)))   # hand-cut, not ruler-straight
        N.bevel(b, width=0.035, segments=2, angle=35); N.apply_mods(b)
        parts.append(b)
        boards.append((z, Lb, sgn))
    # straw rope round the post: two twisted strands, and two paper zigzags hanging from it
    ring = [Vector((math.cos(a_) * 0.36, math.sin(a_) * 0.36, 2.7 + 0.04 * math.sin(a_ * 3))) for a_ in [i_ / 24 * math.tau for i_ in range(25)]]
    for ph_ in (0.0, math.pi):
        pts = [q + Vector((0, 0, 0.05 * math.sin(i_ * 1.6 + ph_))) for i_, q in enumerate(ring)]
        parts.append(K.tube(pts, 0.07, sides=13, name="rope", cap=False))
    for sx in (-1, 1):
        base = Vector((sx * 0.38, -0.12, 2.62))
        zig = []
        for i_ in range(5):
            dx = (0.16 if i_ % 2 == 0 else -0.04) * sx
            zig.append(base + Vector((dx, -0.02 * i_, -0.22 * i_)))
        rows = [[q + Vector((0, -0.002, 0)), q + Vector((0.14 * sx, 0, 0))] for q in zig]
        parts.append(K.sheet(rows, name="shide", thick=0.015))
    wood, woodD, woodL = srgb((126, 88, 60)), srgb((78, 52, 38)), srgb((168, 128, 92))
    ink = srgb((34, 26, 26))
    straw, paper = srgb((196, 170, 110)), srgb((246, 244, 236))
    roofc = srgb((70, 60, 58))

    def sfn2(co, n_, p):
        g = 0.5 + 0.5 * noise.noise(Vector((co.x * 0.6, co.y * 4, co.z * 4)) + Vector((variant, 0, 0)))
        c = mix(woodD, wood, 0.35 + 0.65 * g)
        c = mix(c, woodL, max(0.0, n_.z) * 0.3)
        if co.z > 6.2:
            return mix(roofc, c, 0.25)
        if co.z < 0.7:
            c = mix(c, srgb((70, 110, 66)), 0.55 * (0.7 - co.z) / 0.7 + 0.2)   # moss creeping up from the soil
        for (z, Lb, sgn) in boards:
            if abs(co.z - z) < 0.5 and co.y < -0.2 and 0.0 < sgn * co.x < Lb + 0.4:
                edge = min(0.48 - abs(co.z - z), (Lb + 0.3 - sgn * co.x))
                if n_.y < -0.7:
                    if edge < 0.09:
                        return mix(c, woodD, 0.75)   # carved border
                    u = sgn * co.x
                    # brushed characters: three glyph cells of strokes
                    cell = int(u / 0.8)
                    if 0 < cell < 4 and u < Lb - 0.5:
                        lx = u - cell * 0.8
                        lz = co.z - z
                        r_ = random.Random(cell * 31 + int(z * 10) + variant)
                        if abs(lz - r_.uniform(-0.15, 0.15)) < 0.045 and 0.15 < lx < 0.62:
                            return ink
                        if abs(lx - r_.uniform(0.25, 0.5)) < 0.05 and abs(lz) < 0.3:
                            return ink
                        if abs((lx - 0.4) + (lz) * r_.choice((-1, 1))) < 0.04 and abs(lz) < 0.22:
                            return ink
        return c
    for o in parts:
        if o.name.startswith("rope"):
            paint(o, lambda co, n_, p: mix(straw, srgb((150, 124, 76)), 0.5 + 0.5 * noise.noise(co * 9)))
        elif o.name.startswith("shide"):
            paint(o, lambda co, n_, p: paper)
        else:
            paint(o, sfn2)
    for k in range(4):
        ang = rng.uniform(0, math.tau)
        r = rng.uniform(0.55, 0.9)
        cpos = Vector((math.cos(ang) * r, math.sin(ang) * r, 0.05))
        st = prim("ico", r=rng.uniform(0.25, 0.42), sub=3, loc=tuple(cpos))
        for v in st.data.vertices:
            q = v.co - cpos
            q.z *= 0.6
            q *= 1 + 0.2 * noise.noise(q * 3 + Vector((k, variant, 0)))
            v.co = cpos + q
        smooth(st)
        paint(st, lambda co, n_, p: mix(srgb((120, 122, 134)), srgb((80, 124, 72)), max(0.0, n_.z)))
        parts.append(st)
    obs = parts
    boxes = [((-0.3, -0.3, 0), (0.3, 0.3, 6.4))]
    dist = 14

# ------------------------------------------------------------------------------------------------- stone
elif kind == "Islet":
    # a small floating islet for the sky round Moonveil: a soft grassy dome on top, a rocky underside tapering to
    # a few hanging points (lobes), roots and vines dangling from the rim. Pivot at the middle of the grass.
    import sculpt as K
    R = rng.uniform(7.0, 9.0)
    depth = R * rng.uniform(1.5, 1.9)
    ob = prim("ico", r=1.0, sub=5)
    me = ob.data
    lobes = rng.randint(3, 5)
    ph = rng.uniform(0, math.tau)
    for v in me.vertices:
        d = v.co.normalized()
        ang = math.atan2(d.y, d.x)
        wob = 1 + 0.1 * noise.noise(d * 2.3 + Vector((variant, 1, 0)))
        if d.z >= 0:
            # the grass dome: low and soft
            r = R * wob * math.sqrt(max(0.0, 1 - d.z * d.z)) ** 0.6
            z = d.z * R * 0.16
            v.co = Vector((math.cos(ang) * r * (1 - d.z * 0.02), math.sin(ang) * r, z))
        else:
            t = -d.z  # 0 at the rim .. 1 at the bottom
            lobe = 0.5 + 0.5 * math.cos(lobes * ang + ph)
            reach = depth * (0.4 + 0.6 * lobe ** 3) * (1 + 0.12 * noise.noise(d * 3.1))
            bump = 1 + 0.14 * noise.noise(d * 4.5 + Vector((0, variant, 2))) + (0.05 if t < 0.12 else 0.0)
            r = R * wob * bump * (1 - t) ** 0.7 * (0.7 + 0.3 * lobe)
            v.co = Vector((math.cos(ang) * r, math.sin(ang) * r, -t ** 1.1 * reach))
    smooth(ob)
    me.update()
    rfn = stone_fn(base=(132, 126, 150), dark=(62, 56, 84), light=(196, 190, 214), seed=variant, moss_amt=0.0)
    G1, G2, G3 = srgb((54, 120, 72)), srgb((96, 170, 96)), srgb((176, 214, 140))

    def islet_col(co, n, p):
        if co.z > -0.35 and n.z > 0.25:
            k = 0.5 + 0.5 * noise.noise(co * 0.5 + Vector((variant, 0, 3)))
            c = mix(G1, G2, k)
            c = mix(c, G3, max(0.0, n.z - 0.85) * 2.5 * k)
            return c
        c = rfn(co, n)
        # strata: soft bands of lighter and darker rock down the underside
        band = 0.5 + 0.5 * math.sin(co.z * 1.4 + noise.noise(co * 0.4) * 2.0)
        c = mix(c, srgb((88, 80, 110)), band * 0.3)
        if co.z > -1.6:
            c = mix(c, G1, max(0.0, (co.z + 1.6) / 1.3) * 0.8)  # grass spilling over the lip
        return c
    paint(ob, islet_col)
    parts = [ob]
    # hanging roots and vines from under the rim
    ROOTC, ROOTD = srgb((110, 84, 70)), srgb((60, 44, 40))
    VINE = srgb((70, 140, 90))
    for k in range(rng.randint(10, 16)):
        ang = rng.uniform(0, math.tau)
        rr = R * rng.uniform(0.75, 0.95)
        p0 = Vector((math.cos(ang) * rr, math.sin(ang) * rr, -rng.uniform(0.6, 1.6)))
        L = rng.uniform(3.0, 7.5)
        out_ = Vector((math.cos(ang), math.sin(ang), 0))
        pts = K.bez(p0, p0 + out_ * 0.6 - Vector((0, 0, L * 0.3)), p0 + out_ * 0.4 - Vector((0, 0, L * 0.7)),
                    p0 + out_ * rng.uniform(-0.3, 0.6) - Vector((0, 0, L)), n=12)
        vine = rng.random() < 0.45
        tb = K.tube(pts, lambda t, w=rng.uniform(0.12, 0.22): w * (1 - t) ** 0.8 + 0.02, sides=8, name="root")
        if vine:
            paint(tb, lambda co, n, p: mix(srgb((40, 96, 64)), VINE, max(0.0, n.dot(KEY)) * 0.8 + 0.2))
        else:
            paint(tb, lambda co, n, p: mix(ROOTD, ROOTC, max(0.0, n.dot(KEY)) * 0.8 + 0.2))
        parts.append(tb)
    # a couple of mossy stones on the grass
    for k in range(rng.randint(1, 3)):
        ang = rng.uniform(0, math.tau)
        rr = R * rng.uniform(0.3, 0.7)
        st = prim("ico", r=rng.uniform(0.6, 1.1), sub=3, loc=(math.cos(ang) * rr, math.sin(ang) * rr, 0.25))
        for v in st.data.vertices:
            v.co.z = 0.25 + (v.co.z - 0.25) * 0.6
        smooth(st)
        sf = stone_fn(seed=variant + k, moss_amt=1.2)
        paint(st, lambda co, n, p: sf(co, n))
        parts.append(st)
    obs = [N.join(parts, "islet")]
    normals_mode = False
    boxes = None
    dist = R * 4.2
    floor = -depth - 2
    views = ((30, 12), (200, -10))

elif kind == "Rock":
    # a painted garden boulder (rework 2026-12-26): a few big chisel planes (a flatter top) with softly rounded
    # edges, three-band cel shading (lit planes warm and pale, sides mid, the underside cool and dark), a clean moss
    # cap on the upward planes, and grass tufts and pebbles round the foot so it sits in the ground.
    W = rng.uniform(4.5, 6.5)
    ob = prim("ico", r=1.0, sub=4)
    me = ob.data
    sq = Vector((W / 2, W / 2 * rng.uniform(0.7, 1.0), W / 2 * rng.uniform(0.75, 0.95)))   # a proper boulder, not a step
    planes = [(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-0.2, 0.8))).normalized(), rng.uniform(0.66, 0.86)) for _ in range(10)]
    planes.append((Vector((rng.uniform(-0.15, 0.15), rng.uniform(-0.15, 0.15), 1)).normalized(), rng.uniform(0.72, 0.82)))   # the flat top
    for v in me.vertices:
        d = v.co.normalized()
        r = 1 + 0.08 * noise.noise(d * 1.8 + Vector((variant, 0, 0)))
        q = d * r
        for (pn, off) in planes:
            k = q.dot(pn) - off
            if k > 0:
                q -= pn * k * 0.96
        v.co = Vector((q.x * sq.x, q.y * sq.y, q.z * sq.z))
        if v.co.z < -0.4:
            v.co.z = -0.4 + (v.co.z + 0.4) * 0.3
    bm = bmesh.new()
    bm.from_mesh(me)
    for _ in range(1):   # round the plane edges a little: chiselled, not knife-sharp
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.3, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(me)
    bm.free()
    zmin = min(v.co.z for v in me.vertices)
    for v in me.vertices:
        v.co.z -= zmin + 0.5
    smooth(ob)
    me.update()
    KEYR = Vector((0.35, -0.3, 0.88)).normalized()
    hiC, midC, loC = srgb((188, 184, 178)), srgb((138, 138, 148)), srgb((78, 80, 98))
    mossA, mossB = srgb((78, 124, 72)), srgb((134, 172, 98))

    def rk(co, n_, p):
        lf = n_.dot(KEYR)
        g = noise.noise(co * 0.9 + Vector((variant, 3, 1))) * 0.18
        t = lf + g
        c = loC if t < -0.15 else (midC if t < 0.45 else hiC)   # three cel bands
        c = mix(c, midC, 0.25)
        c = mix(c, loC, max(0.0, 0.35 - co.z) * 0.8)            # occlusion at the foot
        # Tilted weathering seams and cool occlusion under lichen shelves
        vein = math.sin(co.z*9 + co.x*1.7 - co.y*.8 + 4*g)
        c = mix(c, srgb((63,78,104)), .28*max(0,-vein)**3)
        c = mix(c, srgb((214,213,190)), .17*max(0,vein)**4)
        mk = n_.z + 0.39 * noise.noise(co * 1.1 + Vector((0, variant, 9)))
        if mk > 0.66:
            c = mix(mossA, mossB, 0.5 + 0.5 * max(0.0, lf))     # the moss cap
        elif mk > 0.48:
            c = mix(c, mossA, 0.5)                              # its soft edge
        return c
    paint(ob, rk)
    obs = [ob]
    # grass tufts round the foot: little fans of tapered blades, dark at the root, pale at the tips
    blades_v, blades_f, blades_c = [], [], []
    gD, gL = srgb((44, 88, 52)), srgb((128, 176, 96))
    ntuft = int(10 + W * 2)
    for k in range(ntuft):
        ang = rng.uniform(0, math.tau)
        rr = 1.0 + rng.uniform(-0.05, 0.12)
        c0 = Vector((math.cos(ang) * sq.x * rr, math.sin(ang) * sq.y * rr, 0.0))
        for b_ in range(rng.randint(4, 6)):
            a2 = ang + rng.uniform(-0.6, 0.6)
            h = rng.uniform(0.5, 1.1)
            lean = Vector((math.cos(a2), math.sin(a2), 0)) * rng.uniform(0.15, 0.4)
            side = Vector((-math.sin(a2), math.cos(a2), 0)) * 0.07
            base = c0 + Vector((rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), -0.05))
            o = len(blades_v)
            blades_v += [tuple(base - side), tuple(base + side), tuple(base + lean + Vector((0, 0, h)))]
            blades_f += [(o, o + 1, o + 2), (o, o + 2, o + 1)]
            blades_c += [gD, gD, gL]
    gm = bpy.data.meshes.new("tufts")
    gm.from_pydata(blades_v, [], blades_f)
    gm.update()
    gob = bpy.data.objects.new("tufts", gm)
    sc.collection.objects.link(gob)
    gcol = gm.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in gm.polygons:
        for li in poly.loop_indices:
            c = blades_c[gm.loops[li].vertex_index]
            gcol.data[li].color = (c[0], c[1], c[2], 1)
    obs.append(gob)
    for k in range(rng.randint(2, 4)):
        ang = rng.uniform(0, math.tau)
        cpos = Vector((math.cos(ang) * sq.x * 1.15, math.sin(ang) * sq.y * 1.15, 0.0))
        pr = rng.uniform(0.25, 0.45)
        st = prim("ico", r=pr, sub=2, loc=tuple(cpos))
        for v in st.data.vertices:
            q = v.co - cpos
            q.z *= 0.6
            v.co = cpos + q
        smooth(st)
        paint(st, rk)
        obs.append(st)
    topz = max(v.co.z for v in ob.data.vertices)
    boxes = [((-sq.x * 0.75, -sq.y * 0.75, 0), (sq.x * 0.75, sq.y * 0.75, topz * 0.92))]   # no invisible wall above the top
    dist = W * 2.2

elif kind == "Toro":
    parts = []
    s6 = dict(seg=6, bevel=0.06, bangle=30)
    parts.append(prim("cyl", r1=1.35, r2=1.25, h=0.5, loc=(0, 0, 0.25), **s6))                 # kiso
    parts.append(prim("cyl", r1=0.9, r2=0.75, h=0.35, loc=(0, 0, 0.67), **s6))
    parts.append(prim("cyl", r1=0.42, r2=0.38, h=2.0, loc=(0, 0, 1.85), seg=16, bevel=0.04))   # sao
    parts.append(prim("cyl", r1=0.5, h=0.16, loc=(0, 0, 1.9), seg=16, bevel=0.03))              # mid ring
    parts.append(prim("cyl", r1=0.78, r2=1.1, h=0.4, loc=(0, 0, 3.05), **s6))                    # chudai
    # hibukuro: an open firebox, six corner posts and rails round a glowing core
    core = prim("cyl", r1=0.6, h=1.0, loc=(0, 0, 3.83), seg=6)
    for k in range(6):
        ang = (k + 0.5) / 6 * math.tau
        parts.append(prim("box", size=(0.24, 0.24, 1.15), loc=(math.cos(ang) * 0.76, math.sin(ang) * 0.76, 3.83), rot=(0, 0, ang), bevel=0.03))
    parts.append(prim("cyl", r1=0.86, h=0.16, loc=(0, 0, 3.33), seg=6, bevel=0.03))
    parts.append(prim("cyl", r1=0.86, h=0.16, loc=(0, 0, 4.33), seg=6, bevel=0.03))
    # roof: a hex cone whose corners curl up (warabite)
    bm = bmesh.new()
    rim = []
    for k in range(6):
        ang = k / 6 * math.tau
        rim.append(bm.verts.new((math.cos(ang) * 1.65, math.sin(ang) * 1.65, 4.55)))
    mid = [bm.verts.new((math.cos(k / 6 * math.tau) * 0.9, math.sin(k / 6 * math.tau) * 0.9, 4.95)) for k in range(6)]
    topv = bm.verts.new((0, 0, 5.25))
    under = [bm.verts.new((v.co.x * 0.92, v.co.y * 0.92, 4.4)) for v in rim]
    for k in range(6):
        j = (k + 1) % 6
        bm.faces.new((rim[k], rim[j], mid[j], mid[k]))
        bm.faces.new((mid[k], mid[j], topv))
        bm.faces.new((under[j], under[k], rim[k], rim[j]))
    bm.faces.new(list(reversed(under)))
    roof = N.obj_from_bmesh(bm, "roof")
    sub = roof.modifiers.new("s", "SUBSURF")
    sub.levels = 2
    N.apply_mods(roof)
    for v in roof.data.vertices:
        r = Vector((v.co.x, v.co.y)).length
        ang = math.atan2(v.co.y, v.co.x)
        corner = abs(math.cos(3 * ang))   # 1 at the six corners
        if r > 1.2:
            v.co.z += (corner ** 6) * (r - 1.2) * 0.9
    smooth(roof)
    parts.append(roof)
    hoju = prim("uv", r=0.28, loc=(0, 0, 5.45), u=12, v=8)
    for v in hoju.data.vertices:
        if v.co.z > 5.45:
            v.co.z = 5.45 + (v.co.z - 5.45) * 1.7
    smooth(hoju)
    parts.append(hoju)
    parts.append(prim("cyl", r1=0.32, h=0.18, loc=(0, 0, 5.2), seg=12))
    sfn = stone_fn(seed=variant, moss_amt=0.7)
    for o in parts:
        paint(o, lambda co, n, p: sfn(co, n))
    paint(core, lambda co, n, p: srgb((255, 222, 150)) if abs(n.z) < 0.5 else srgb((255, 190, 110)))
    st = N.join(parts + [core], "toro")

    obs = [st]
    boxes = [((-1.0, -1.0, 0), (1.0, 1.0, 5.3))]
    dist = 13

# ------------------------------------------------------------------------------------------------- wood
elif kind == "Torii":
    V, Bk = srgb((214, 66, 44)), srgb((28, 26, 30))
    Hh, half = 13.6, 6.4
    parts = []
    for sx in (-1, 1):
        p = prim("cyl", r1=0.76, r2=0.64, h=Hh - 1.5, loc=(sx * half, 0, 1.5 + (Hh - 1.5) / 2), seg=20, rot=(0, sx * -0.025, 0))
        parts.append(p)
        parts.append(prim("cyl", r1=0.98, r2=0.92, h=1.4, loc=(sx * half, 0, 0.7), seg=20, bevel=0.05, name="sleeve"))
        parts.append(prim("cyl", r1=1.2, r2=1.1, h=0.35, loc=(sx * half, 0, 0.1), seg=8, bevel=0.06, name="foot"))
        parts.append(prim("cyl", r1=0.86, h=0.3, loc=(sx * half, 0, 1.55), seg=20, name="sleevering"))
    parts.append(prim("box", size=(half * 2 + 3.2, 0.62, 0.78), loc=(0, 0, 10.6), bevel=0.06, name="nuki"))
    parts.append(prim("box", size=(0.7, 0.55, 2.2), loc=(0, 0, 11.9), bevel=0.05, name="strut"))
    parts.append(prim("box", size=(1.7, 0.35, 2.3), loc=(0, -0.3, 11.95), bevel=0.06, name="plaque"))
    # shimaki + kasagi: a long beam that sweeps up at both ends
    pts, fr = [], []
    span = half + 3.6
    for i in range(33):
        x = -span + 2 * span * i / 32
        z = Hh + 0.55 + 0.75 * (abs(x) / span) ** 2.6
        pts.append(Vector((x, 0, z)))
        dz = 0.75 * 2.6 * (abs(x) / span) ** 1.6 / span * (1 if x > 0 else -1)
        tang = Vector((1, 0, dz)).normalized()
        up = Vector((-tang.z, 0, tang.x))
        fr.append((Vector((0, 1, 0)), up))
    prof = [(-0.5, -0.5), (0.5, -0.5), (0.55, 0.35), (0.45, 0.55), (-0.45, 0.55), (-0.55, 0.35)]
    kas = loft(pts, fr, prof, name="shimaki")
    smooth(kas, False)
    cap = loft([p + u * 0.75 for p, (s, u) in zip(pts, fr)], fr, [(-0.62, -0.2), (0.62, -0.2), (0.6, 0.18), (-0.6, 0.18)], name="kasagi")
    parts += [kas, cap]
    tor = N.join(parts, "torii")

    def wfn(co, n, p):
        co = p.center
        if co.z < 1.75 or co.z > Hh + 0.9 + 0.75 * (abs(co.x) / span) ** 2.6:
            return mix(Bk, srgb((60, 56, 62)), max(0.0, n.z) * 0.5)
        if -0.6 < co.x < 0.6 and 10.9 < co.z < 13.0 and co.y < -0.4:
            # plaque: dark board with a gold rim
            edge = abs(co.x) > 0.68 or co.z < 10.95 or co.z > 12.95
            return srgb((214, 176, 90)) if edge else srgb((34, 30, 40))
        k = 0.5 + 0.5 * noise.noise(Vector((co.x * 0.3, co.y * 3, co.z * 0.15)) + Vector((variant, 0, 0)))
        c = mix(srgb((176, 48, 36)), V, 0.45 + 0.55 * k)
        return mix(c, srgb((150, 40, 34)), max(0.0, 1 - co.z / 4) * 0.25)
    paint(tor, wfn)
    obs = [tor]
    boxes = [((sx * half - 1.0, -1.0, 0), (sx * half + 1.0, 1.0, Hh)) for sx in (-1, 1)]
    dist = 34

elif kind == "Pavilion":
    E, Hp, ph = 8.6, 8.4, 1.6   # eave half-width, eave height, plinth height
    parts = []
    # plinth: dressed stone, bevelled, with a step band
    parts.append(prim("box", size=(14.6, 14.6, ph), loc=(0, 0, ph / 2), bevel=0.15, bseg=2, name="plinth"))
    parts.append(prim("box", size=(13.8, 13.8, 0.25), loc=(0, 0, ph + 0.12), bevel=0.08, name="plinthtop"))
    posts = []
    P = 5.2
    for sx in (-1, 1):
        for sy in (-1, 1):
            posts.append(prim("cyl", r1=0.42, h=Hp - ph, loc=(sx * P, sy * P, ph + (Hp - ph) / 2), seg=16, name="post"))
            posts.append(prim("cyl", r1=0.62, r2=0.55, h=0.45, loc=(sx * P, sy * P, ph + 0.35), seg=8, bevel=0.05, name="foot"))
            # bracket: a stepped block under the eave
            posts.append(prim("box", size=(1.3, 1.3, 0.4), loc=(sx * P, sy * P, Hp - 0.1), bevel=0.06, name="bracket"))
    for (x, y, sx_, sy_) in ((0, P, 2 * P + 1.2, 0.5), (0, -P, 2 * P + 1.2, 0.5), (P, 0, 0.5, 2 * P + 1.2), (-P, 0, 0.5, 2 * P + 1.2)):
        posts.append(prim("box", size=(sx_, sy_, 0.6), loc=(x, y, Hp - 0.55), bevel=0.05, name="beam"))
        posts.append(prim("box", size=(sx_ * (0.9 if sx_ > 1 else 1), sy_ * (0.9 if sy_ > 1 else 1), 0.25), loc=(x, y, Hp - 1.45), bevel=0.04, name="tiebeam"))
    parts += posts
    # roof: a curved hip roof over a square, concave slopes, corners swept up, tile rows and hip ridges
    bm = bmesh.new()
    n = 44
    grid = {}
    Hr = 4.6

    def roof_z(x, y):
        r = max(abs(x), abs(y)) / E
        z = Hp + 0.2 + Hr * (1 - r) ** 1.7
        c = min(abs(x), abs(y)) / E
        z += 0.9 * (r ** 6) * (c ** 4)   # upswept corners
        # hip ridges: a raised roll along the diagonals
        dd = abs(abs(x) - abs(y))
        if dd < 0.35 and r > 0.05:
            z += 0.22 * (1 - dd / 0.35)
        return z
    for i in range(n + 1):
        for j in range(n + 1):
            x = -E + 2 * E * i / n
            y = -E + 2 * E * j / n
            grid[(i, j)] = bm.verts.new((x, y, roof_z(x, y)))
    for i in range(n):
        for j in range(n):
            bm.faces.new((grid[(i, j)], grid[(i + 1, j)], grid[(i + 1, j + 1)], grid[(i, j + 1)]))
    # underside (a ceiling a little below), and the fascia band joining them round the rim
    under = {}
    for i in range(n + 1):
        for j in range(n + 1):
            v = grid[(i, j)]
            under[(i, j)] = bm.verts.new((v.co.x, v.co.y, v.co.z - 0.45))
    for i in range(n):
        for j in range(n):
            bm.faces.new((under[(i, j + 1)], under[(i + 1, j + 1)], under[(i + 1, j)], under[(i, j)]))
    edge = [(i, 0) for i in range(n)] + [(n, j) for j in range(n)] + [(i, n) for i in range(n, 0, -1)] + [(0, j) for j in range(n, 0, -1)]
    for k in range(len(edge)):
        a_, b_ = edge[k], edge[(k + 1) % len(edge)]
        bm.faces.new((grid[a_], under[a_], under[b_], grid[b_]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    roof = N.obj_from_bmesh(bm, "roof")
    smooth(roof)
    parts.append(roof)
    fin = prim("cyl", r1=0.5, r2=0.2, h=0.9, loc=(0, 0, Hp + 0.2 + Hr + 0.4), seg=12)
    ball = prim("uv", r=0.32, loc=(0, 0, Hp + 0.2 + Hr + 1.05), u=12, v=8)
    spire = prim("cyl", r1=0.08, r2=0.02, h=1.0, loc=(0, 0, Hp + 0.2 + Hr + 1.7), seg=8)
    parts += [fin, ball, spire]
    pav = N.join(parts, "pavilion")
    tile, tileD, ridge = srgb((58, 120, 110)), srgb((34, 78, 76)), srgb((40, 52, 58))
    wood, woodD, stone = srgb((150, 50, 38)), srgb((96, 34, 30)), srgb((150, 150, 158))

    def pfn(co, n_, p):
        if co.z <= ph + 0.26:
            # plinth: stone with block joints
            j = (abs(math.sin(co.x * 1.1)) < 0.06) or (abs(math.sin(co.y * 1.1)) < 0.06) or abs(co.z - ph * 0.5) < 0.05
            c = mix(stone, srgb((110, 112, 122)), 0.5 + 0.5 * noise.noise(co * 0.7))
            c = mix(c, srgb((84, 120, 84)), max(0.0, n_.z - 0.6) * 0.6 * (0.5 + 0.5 * noise.noise(co * 0.9)))
            return mix(c, srgb((80, 80, 90)), 0.6) if j else c
        if co.z > Hp + 0.1 and max(abs(co.x), abs(co.y)) < E + 0.01 and co.z > Hp - 0.2:
            r = max(abs(co.x), abs(co.y))
            dd = abs(abs(co.x) - abs(co.y))
            if r > Hr * 0 and co.z >= Hp + 1.5 + Hr and r < 0.7:
                return srgb((214, 176, 90))   # finial: gilded
            if n_.z < -0.2:
                return srgb((110, 40, 34))     # ceiling and underside of the eaves
            if abs(n_.z) < 0.35 and r > E - 0.05:
                return woodD                   # fascia
            if dd < 0.32:
                return ridge
            # tile rows: stripes running down the slope (along the face's axis)
            along = co.x if abs(co.y) > abs(co.x) else co.y
            s = 0.5 + 0.5 * math.cos(along * 3.4)
            c = mix(tileD, tile, s)
            return mix(c, srgb((120, 170, 150)), max(0.0, 1 - r / E) * 0.25)
        # timber
        return mix(woodD, wood, 0.5 + 0.5 * noise.noise(Vector((co.x * 0.4, co.y * 0.4, co.z * 2.0))))
    paint(pav, pfn)
    obs = [pav]
    boxes = [((-7.3, -7.3, 0), (7.3, 7.3, ph + 0.25))] + [((sx * P - 0.45, sy * P - 0.45, ph), (sx * P + 0.45, sy * P + 0.45, Hp)) for sx in (-1, 1) for sy in (-1, 1)]
    dist = 34

elif kind == "Hokora":
    parts = []
    parts.append(prim("box", size=(3.6, 3.0, 1.2), loc=(0, 0, 0.6), bevel=0.1, name="base"))
    parts.append(prim("box", size=(2.8, 2.3, 0.3), loc=(0, 0, 1.35), bevel=0.05, name="step"))
    parts.append(prim("box", size=(2.0, 1.7, 1.7), loc=(0, 0, 2.35), bevel=0.04, name="box"))
    parts.append(prim("box", size=(1.2, 0.08, 1.2), loc=(0, -0.86, 2.35), bevel=0.02, name="door"))
    # gabled roof: two curved slabs meeting at a ridge, eaves swept out
    bm = bmesh.new()
    for sy in (-1, 1):
        rows = []
        for i in range(9):
            t = i / 8
            y = sy * (0.05 + 1.65 * t)
            z = 4.15 - 1.05 * t ** 1.3
            rows.append([bm.verts.new((x, y, z)) for x in (-1.75, -0.6, 0.6, 1.75)])
        for i in range(8):
            for j in range(3):
                f = (rows[i][j], rows[i][j + 1], rows[i + 1][j + 1], rows[i + 1][j])
                bm.faces.new(f if sy > 0 else tuple(reversed(f)))
    roof = N.obj_from_bmesh(bm, "roof")
    sol = roof.modifiers.new("solid", "SOLIDIFY")
    sol.thickness = 0.22
    N.apply_mods(roof)
    smooth(roof)
    parts.append(roof)
    parts.append(prim("cyl", r1=0.12, h=3.6, loc=(0, 0, 4.2), rot=(0, math.pi / 2, 0), seg=10, name="ridge"))
    hk = N.join(parts, "hokora")
    sfn = stone_fn(seed=variant, moss_amt=0.8)

    def hfn(co, n_, p):
        if co.z < 1.5:
            return sfn(co, n_)
        if co.z > 3.15:
            return srgb((48, 56, 66)) if n_.z > 0 else srgb((90, 60, 44))
        if co.y < -0.8 and abs(co.x) < 0.6:
            return srgb((200, 64, 50)) if abs(co.x) > 0.5 or co.z > 2.85 else srgb((60, 40, 34))
        return mix(srgb((122, 84, 58)), srgb((156, 112, 76)), 0.5 + 0.5 * noise.noise(Vector((co.x * 0.5, co.y * 0.5, co.z * 3))))
    paint(hk, hfn)
    obs = [hk]
    boxes = [((-1.8, -1.5, 0), (1.8, 1.5, 3.3))]
    dist = 14

elif kind == "Fox":
    blobs = [
        (Vector((0, 0.1, 0.75)), 0.62, 1.15, Vector((1, 0, 0)), 0.04),     # haunches
        (Vector((0, -0.1, 1.45)), 0.42, 1.35, Vector((2, 0, 0)), 0.03),    # chest
        (Vector((0, -0.2, 2.15)), 0.36, 0.95, Vector((3, 0, 0)), 0.03),    # head
        (Vector((0, -0.55, 2.05)), 0.17, 0.8, Vector((4, 0, 0)), 0.02),    # snout
        (Vector((0.42, 0.45, 0.55)), 0.3, 1.0, Vector((5, 0, 0)), 0.05),   # tail base
        (Vector((0.55, 0.35, 1.15)), 0.26, 1.2, Vector((6, 0, 0)), 0.05),  # tail rising
        (Vector((0.4, 0.15, 1.65)), 0.2, 1.0, Vector((7, 0, 0)), 0.05),    # tail tip
        (Vector((0.18, -0.3, 0.35)), 0.15, 2.4, Vector((8, 0, 0)), 0.02),  # forelegs
        (Vector((-0.18, -0.3, 0.35)), 0.15, 2.4, Vector((9, 0, 0)), 0.02),
    ]
    body = F.blob_hull(blobs, 0.07, cut_below=0.0, max_verts=3000, name="fox")
    ears = [prim("cyl", r1=0.13, r2=0.01, h=0.42, seg=8, loc=(sx * 0.17, -0.15, 2.5), rot=(0.25, sx * 0.25, 0)) for sx in (-1, 1)]
    bib = prim("cyl", r1=0.42, r2=0.3, h=0.32, seg=16, loc=(0, -0.12, 1.75))
    base = prim("box", size=(1.6, 1.8, 0.5), loc=(0, 0, -0.25), bevel=0.08, name="pedestal")
    for o in [body] + ears + [bib, base]:
        for v in o.data.vertices:
            v.co.z += 0.5
    sfn = stone_fn(base=(176, 176, 182), dark=(104, 104, 114), light=(214, 214, 220), seed=variant, moss_amt=0.5)
    smooth(body)
    paint(body, lambda co, n_, p: sfn(co, n_))
    for e in ears:
        paint(e, lambda co, n_, p: sfn(co, n_))
    paint(bib, lambda co, n_, p: srgb((210, 52, 48)))
    paint(base, lambda co, n_, p: stone_fn(seed=variant + 3)(co, n_))
    obs = [body] + ears + [bib, base]
    boxes = [((-0.8, -0.9, 0), (0.8, 0.9, 3.0))]
    dist = 9

elif kind == "Bridge":
    # the stream's arched drum bridge (taiko-bashi), modelled in the frame of the old part-built one so its hidden
    # planks and rail blocks stay the colliders: length along Blender y (Roblox local Z), deck top 3.0 at the crown
    # and 0.4 at the ends, vermilion rails 2.85 above the deck, bronze-capped newel lanterns, masonry abutments
    # (the Roblox +Z end, Blender -y, is the short one: 2.6 deep; the other end drops 6.0 to the stream bed)
    def zt(y):
        a = min(1.0, abs(y) / 12.9)
        return 0.4 + 2.6 * max(0.0, math.cos(math.pi / 2 * a)) ** 1.2

    def tangent(y):
        return (zt(y + 0.05) - zt(y - 0.05)) / 0.1

    verm, vermD, vermL = srgb((196, 72, 62)), srgb((128, 40, 40)), srgb((232, 120, 96))
    plankC = ((128, 92, 67), (112, 78, 54), (140, 102, 74))
    parts = []
    # planks: 19 slats along the arc, each tangent to it, a hair of gap between, colours varied
    nP = 19
    for i in range(nP):
        y = -13.0 + 26.0 * (i + 0.5) / nP
        ang = math.atan(tangent(y))
        pl = prim("box", size=(6.0 + rng.uniform(-0.08, 0.08), 26.0 / nP - 0.08, 0.36), loc=(rng.uniform(-0.05, 0.05), y, zt(y) - 0.18), rot=(ang, 0, 0), bevel=0.05, name="plank")
        base = srgb(plankC[i % 3])
        paint(pl, lambda co, n_, p, b=base: mix(mix(b, srgb((84, 58, 40)), 0.35), b, 0.55 + 0.45 * noise.noise(Vector((co.x * 0.8, co.y * 6, co.z * 2)))) if n_.z > 0.5 else mix(b, srgb((70, 48, 34)), 0.45))
        parts.append(pl)

    def arc_loft(xc, dz, prof, y0=-13.4, y1=13.4, n=40, name="arc", zf=zt):
        pts, frs = [], []
        for k in range(n + 1):
            y = y0 + (y1 - y0) * k / n
            t = Vector((0, 1, (zf(y + 0.05) - zf(y - 0.05)) / 0.1)).normalized()
            side = Vector((1, 0, 0))
            up = t.cross(side).normalized() * -1
            if up.z < 0:
                up = -up
            pts.append(Vector((xc, y, zf(y) + dz)))
            frs.append((side, up))
        return loft(pts, frs, prof, name=name)

    def rrect(w, h, r=0.06, seg=3):
        pr = []
        for cx, cy, a0 in ((w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90), (-w / 2 + r, -h / 2 + r, 180), (w / 2 - r, -h / 2 + r, 270)):
            for k in range(seg + 1):
                a = math.radians(a0 + 90 * k / seg)
                pr.append((cx + r * math.cos(a), cy + r * math.sin(a)))
        return pr
    # stringers and a deeper arch rib under each side (the drum bridge's curved beams)
    for sx in (-1, 1):
        st = arc_loft(sx * 2.3, -0.75, rrect(0.6, 0.8, 0.08), y0=-13.0, y1=13.0, name="stringer")
        parts.append(st)
        paint(st, lambda co, n_, p: mix(srgb((70, 48, 36)), srgb((104, 72, 52)), 0.5 + 0.5 * noise.noise(co * 1.5)))
        rib = arc_loft(sx * 2.95, -1.0, rrect(0.42, 1.1, 0.08), y0=-12.6, y1=12.6, name="rib",
                       zf=lambda y: zt(y) - 0.25 * (1 - min(1.0, abs(y) / 12.6)) ** 2)
        parts.append(rib)
        paint(rib, lambda co, n_, p: mix(vermD, verm, 0.6 + 0.4 * max(0.0, n_.dot(KEY))))
    # rails: a capped handrail (kasagi) and a lower rail, both following the arc, newel to newel
    rails = []
    for sx in (-1, 1):
        x = sx * 3.2
        rails.append(arc_loft(x, 2.85, rrect(0.5, 0.16, 0.06), y0=-13.6, y1=13.6, n=36, name="cap"))
        rails.append(arc_loft(x, 2.66, rrect(0.32, 0.26, 0.05), y0=-13.6, y1=13.6, n=36, name="rail"))
        rails.append(arc_loft(x, 1.45, rrect(0.24, 0.22, 0.05), y0=-13.6, y1=13.6, n=36, name="low"))
        # a bead along the deck edge where the posts stand
        rails.append(arc_loft(x, 0.06, rrect(0.5, 0.18, 0.05), y0=-13.4, y1=13.4, n=36, name="sill"))
        # posts every 2.2 studs, each with a bronze band where it meets the handrail
        for k in range(-5, 6):
            y = k * 2.25
            z0 = zt(y)
            po = prim("box", size=(0.32, 0.32, 2.85), loc=(x, y, z0 + 1.42), bevel=0.03, bseg=1, name="post")
            rails.append(po)
            band = prim("box", size=(0.38, 0.38, 0.12), loc=(x, y, z0 + 2.45), bevel=0.02, name="band")
            paint(band, lambda co, n_, p: srgb((214, 176, 92)))
            parts.append(band)
    for r_ in rails:
        smooth(r_, not r_.name.startswith("post"))
        paint(r_, lambda co, n_, p: mix(vermD, mix(verm, vermL, max(0.0, n_.z) * 0.6), 0.55 + 0.45 * max(0.0, n_.dot(KEY) + 0.3)))
    parts += rails

    def lathe(profile, seg=16, name="lathe"):
        bm = bmesh.new()
        rings = []
        for r, z in profile:
            rings.append([bm.verts.new((r * math.cos(2 * math.pi * k / seg), r * math.sin(2 * math.pi * k / seg), z)) for k in range(seg)])
        for i in range(len(rings) - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = N.obj_from_bmesh(bm, name)
        smooth(ob)
        return ob
    # newels: octagonal posts, a bronze collar, a small paper lantern, and the onion-shaped giboshi cap
    bronze, bronzeD = srgb((214, 176, 92)), srgb((140, 104, 52))
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 3.4, sy * 13.8
            post = prim("cyl", r1=0.48, r2=0.44, h=4.3, seg=8, loc=(x, y, 2.05), bevel=0.05, name="newel")
            paint(post, lambda co, n_, p: mix(vermD, verm, 0.55 + 0.45 * max(0.0, n_.dot(KEY) + 0.3)))
            collar = prim("cyl", r1=0.56, h=0.28, seg=16, loc=(x, y, 3.9), bevel=0.04, name="ncollar")
            cap = prim("cyl", r1=0.7, r2=0.6, h=0.22, seg=16, loc=(x, y, 4.32), bevel=0.04, name="ncap")
            for o in (collar, cap):
                paint(o, lambda co, n_, p: mix(bronzeD, bronze, 0.5 + 0.5 * max(0.0, n_.dot(KEY))))
            lamp = lathe([(0.0, 4.43), (0.34, 4.45), (0.42, 4.7), (0.42, 5.0), (0.34, 5.2), (0.0, 5.22)], seg=12, name="lamp")
            lamp.location = (x, y, 0)
            gib = lathe([(0.0, 5.18), (0.3, 5.22), (0.36, 5.4), (0.3, 5.56), (0.12, 5.72), (0.05, 5.86), (0.0, 5.95)], seg=16, name="giboshi")
            gib.location = (x, y, 0)
            for o in (lamp, gib):
                bpy.context.view_layer.objects.active = o
                for o2 in sc.objects:
                    o2.select_set(o2 == o)
                bpy.ops.object.transform_apply(location=True)
            paint(lamp, lambda co, n_, p: srgb((255, 232, 178)) if abs(((math.atan2(co.y - y, co.x - x) / (2 * math.pi) * 6) % 1) - 0.5) < 0.42 else srgb((60, 38, 30)))
            paint(gib, lambda co, n_, p: mix(bronzeD, bronze, 0.4 + 0.6 * max(0.0, n_.dot(KEY))))
            parts += [post, collar, cap, lamp, gib]
    # abutments: courses of dressed stone blocks (each its own bevelled stone, staggered joints, a little
    # proud or sunk), a capstone slab, moss creeping up from the foot
    for sy, depth in ((-1, 2.6), (1, 6.0)):
        y = sy * 13.0
        nC = max(2, round(depth / 1.25))
        hC = depth / nC
        for c_ in range(nC):
            z0 = -0.55 - (c_ + 1) * hC
            cuts = [-4.1]
            x = -4.1 + (rng.uniform(1.2, 2.0) if c_ % 2 else rng.uniform(2.2, 3.0))
            while x < 4.1 - 1.0:
                cuts.append(x)
                x += rng.uniform(2.2, 3.4)
            cuts.append(4.1)
            for a_, b_ in zip(cuts[:-1], cuts[1:]):
                x, L_ = a_, b_ - a_
                bl = prim("box", size=(L_ - 0.07, 3.2 + rng.uniform(-0.06, 0.12), hC - 0.07),
                          loc=(x + L_ / 2, y + rng.uniform(-0.04, 0.04), z0 + hC / 2), bevel=0.14, bseg=3, name="block")
                tone = rng.uniform(-0.12, 0.12)
                sfn = stone_fn(base=(int(120 + 40 * tone), int(126 + 40 * tone), int(138 + 40 * tone)), dark=(70, 74, 88), light=(176, 180, 190), seed=c_ * 7 + x, moss_amt=0.8)

                def bfn(co, n_, p, sfn=sfn, depth=depth):
                    cc = sfn(co, n_)
                    if co.z < -0.55 - depth + 0.9 + 0.6 * noise.noise(co * 0.9):
                        cc = mix(cc, srgb((78, 118, 70)), 0.6)
                    return cc
                paint(bl, bfn)
                parts.append(bl)
        # dark mortar core behind the joints
        core = prim("box", size=(8.1, 3.1, depth - 0.05), loc=(0, y, -0.55 - depth / 2), name="core")
        paint(core, lambda co, n_, p: srgb((44, 46, 54)))
        cap = prim("box", size=(8.6, 3.6, 0.5), loc=(0, y, -0.3), bevel=0.12, bseg=3, name="abcap")
        paint(cap, lambda co, n_, p: stone_fn(base=(168, 166, 158), dark=(110, 108, 104), light=(206, 204, 196), seed=7, moss_amt=0.4)(co, n_))
        parts += [core, cap]
    obs = parts
    GROUPS = {"Deck": ("plank", "stringer", "rib"), "Rail": ("cap", "rail", "low", "post"),
              "Newel": ("newel", "ncollar", "ncap", "lamp", "giboshi", "sill", "band"), "Stone": ("block", "core", "abcap")}
    boxes = []   # the old planks, rail blocks and newels stay as the colliders
    dist = 34
    views = ((35, 20), (100, 8))
    floor = -6.2

elif kind == "Dock":
    # the lake's koi dock, in the old part-built dock's frame (bounding box; Blender -y = Roblox local +Z): weathered
    # planks of uneven length with nail heads and gaps, two stringers, round piles with rope lashings and pale caps,
    # a railing along the -X side, a lantern post with an arm (its chochin is a separate prop), a coopered bucket
    wood, woodD, woodL = srgb((126, 90, 62)), srgb((78, 54, 38)), srgb((170, 128, 90))
    rope, ropeD = srgb((206, 180, 128)), srgb((150, 124, 84))

    def grain(b):
        def fn(co, n_, p):
            g = 0.5 + 0.5 * noise.noise(Vector((co.x * 0.7, co.y * 7.0, co.z * 2.0)))
            c = mix(mix(b, woodD, 0.45), b, 0.35 + 0.65 * g)
            if n_.z > 0.6:
                c = mix(c, woodL, 0.18 * max(0.0, noise.noise(co * 0.5)))
            else:
                c = mix(c, woodD, 0.3)
            return c
        return fn
    parts = []
    nP = 24
    for i in range(nP):
        y = -11.5 + 23.0 * (i + 0.5) / nP
        Lp = 6.0 + rng.uniform(-0.25, 0.15)
        pl = prim("box", size=(Lp, 23.0 / nP - 0.1, 0.3), loc=(rng.uniform(-0.12, 0.12), y, 0.0), rot=(0, rng.uniform(-0.012, 0.012), rng.uniform(-0.01, 0.01)), bevel=0.04, name="plank")
        paint(pl, grain(srgb(((117, 84, 59), (131, 94, 65), (124, 88, 61))[i % 3])))
        parts.append(pl)
        for sx in (-1, 1):
            nail = prim("cyl", r1=0.05, h=0.04, seg=6, loc=(sx * 2.4, y, 0.16), name="nail")
            paint(nail, lambda co, n_, p: srgb((58, 56, 60)))
            parts.append(nail)
    for sx in (-1, 1):
        st = prim("box", size=(0.5, 23.0, 0.6), loc=(sx * 2.4, 0, -0.5), bevel=0.05, name="stringer")
        paint(st, grain(srgb((86, 62, 46))))
        parts.append(st)
    # piles: (local Z, bottom, top), each with a pale cap and a rope lashing just under the deck
    for lz, bot, top in ((-10.9, -5.65, 0.45), (-4.9, -4.2, 0.4), (1.1, -3.15, 0.35)):
        for sx in (-1, 1):
            x, y = sx * 2.7, -lz
            h = top - bot
            pile = prim("cyl", r1=0.42, r2=0.38, h=h, seg=14, loc=(x, y, bot + h / 2), name="pile")
            smooth(pile)

            def pfn(co, n_, p, bot=bot):
                c = grain(srgb((88, 64, 47)))(co, n_, p)
                if co.z < -0.9:     # wet below the waterline: darker, a little green
                    c = mix(c, srgb((46, 60, 48)), 0.55)
                return c
            paint(pile, pfn)
            cap = prim("cyl", r1=0.44, r2=0.3, h=0.18, seg=14, loc=(x, y, top + 0.09), bevel=0.04, name="pcap")
            paint(cap, lambda co, n_, p: mix(srgb((150, 118, 86)), srgb((186, 152, 112)), max(0.0, n_.z)))
            parts += [pile, cap]
            for k in range(3):
                bpy.ops.mesh.primitive_torus_add(major_radius=0.46, minor_radius=0.07, major_segments=16, minor_segments=6,
                                                 location=(x, y, -0.25 - k * 0.15), rotation=(0.08 * (k - 1), 0.05, 0))
                tor = bpy.context.active_object
                tor.name = "rope"
                bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
                smooth(tor)
                paint(tor, lambda co, n_, p: mix(ropeD, rope, 0.5 + 0.5 * math.sin(math.atan2(co.y - y, co.x - x) * 10 + co.z * 20)))
                parts.append(tor)
    # railing along -X: five posts, chamfered caps, a top rail and a lower rail
    for lz in (-9.9, -4.9, 0.1, 5.1, 10.1):
        po = prim("box", size=(0.4, 0.4, 2.2), loc=(-2.7, -lz, 1.2), bevel=0.04, name="post")
        cp = prim("cyl", r1=0.3, r2=0.08, h=0.3, seg=4, loc=(-2.7, -lz, 2.45), rot=(0, 0, math.pi / 4), name="post")
        paint(po, grain(srgb((92, 66, 48))))
        paint(cp, grain(srgb((122, 88, 62))))
        parts += [po, cp]
    for z, w in ((2.1, 0.3), (1.15, 0.2)):
        r_ = prim("box", size=(w, 20.4, w), loc=(-2.7, -0.1, z), bevel=0.05, name="rail")
        paint(r_, grain(srgb((122, 88, 62))))
        parts.append(r_)
    # lantern post with a bracket arm and a brace
    lp = prim("box", size=(0.4, 0.4, 5.6), loc=(2.5, 10.7, 2.9), bevel=0.05, name="lpost")
    arm = prim("box", size=(0.3, 2.3, 0.3), loc=(2.5, 9.75, 5.4), bevel=0.04, name="lpost")
    brace = prim("box", size=(0.2, 1.3, 0.2), loc=(2.5, 10.2, 4.95), rot=(-0.8, 0, 0), bevel=0.03, name="lpost")
    for o in (lp, arm, brace):
        paint(o, grain(srgb((86, 62, 46))))
    parts += [lp, arm, brace]
    # coopered bucket: staves (alternating tones), two iron hoops, a rope handle
    bx, by = 1.9, 8.2
    for k in range(12):
        a0 = 2 * math.pi * k / 12
        stv = prim("box", size=(0.26, 0.08, 0.95), loc=(bx + 0.46 * math.cos(a0), by + 0.46 * math.sin(a0), 0.62), rot=(0, 0, a0 + math.pi / 2), bevel=0.02, name="bucket")
        paint(stv, grain(srgb((150, 110, 74) if k % 2 else (132, 96, 64))))
        parts.append(stv)
    bot_ = prim("cyl", r1=0.44, h=0.1, seg=12, loc=(bx, by, 0.2), name="bucket")
    paint(bot_, grain(srgb((120, 86, 58))))
    parts.append(bot_)
    for z in (0.35, 0.95):
        hp = prim("cyl", r1=0.53, h=0.08, seg=16, loc=(bx, by, z), name="hoop")
        paint(hp, lambda co, n_, p: mix(srgb((48, 46, 48)), srgb((96, 92, 90)), max(0.0, n_.dot(KEY))))
        parts.append(hp)
    obs = parts
    GROUPS = {"Deck": ("plank", "nail", "stringer"), "Frame": ("pile", "pcap", "rope", "post", "rail", "lpost", "bucket", "hoop")}
    boxes = []   # the old planks, piles and posts stay as the colliders
    dist = 26
    views = ((40, 25), (150, 12))
    floor = -5.6

elif kind == "FestPole":
    # a festival lantern pole (13.2 tall, foot at the origin): a stone footing with a moss collar, a slightly
    # tapered cedar pole with painted vermilion bands and a twisted straw-rope wrap, an iron ring where the lantern
    # rope ties on, and a bronze cap with a small paper streamer (shide) hanging from it
    Hp = 13.2
    parts = []
    foot = prim("cyl", r1=0.62, r2=0.5, h=0.7, seg=10, loc=(0, 0, 0.15), bevel=0.08, name="stone")
    paint(foot, lambda co, n_, p: stone_fn(seed=variant, moss_amt=1.3)(co, n_))
    parts.append(foot)
    # many rings (not a 2-ring cylinder) so painted bands stay crisp: band edges get their own rings
    zs = sorted(set([round(0.4 + k * 0.4, 3) for k in range(int((Hp - 0.5) / 0.4) + 1)] + [1.2, 1.24, 1.51, 1.55, 9.6, 9.64, 10.06, 10.1, 11.9, 11.94, 12.26, 12.3, Hp - 0.1]))
    circ = [(math.cos(2 * math.pi * j / 14), math.sin(2 * math.pi * j / 14)) for j in range(14)]
    bm = bmesh.new()
    rings = []
    for z in zs:
        r = 0.27 - 0.06 * (z / Hp)
        rings.append([bm.verts.new((r * cx, r * cy, z)) for cx, cy in circ])
    for i in range(len(rings) - 1):
        for j in range(14):
            k = (j + 1) % 14
            bm.faces.new((rings[i][j], rings[i][k], rings[i + 1][k], rings[i + 1][j]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    pole = N.obj_from_bmesh(bm, "pole")
    smooth(pole)
    wood, woodD, verm = srgb((150, 106, 70)), srgb((96, 66, 46)), srgb((198, 70, 58))

    def pfn(co, n_, p):
        g = 0.5 + 0.5 * noise.noise(Vector((co.x * 3, co.y * 3, co.z * 0.6)) + Vector((variant, 0, 0)))
        c = mix(woodD, wood, 0.4 + 0.6 * g)
        if 9.6 < co.z < 10.1 or 11.9 < co.z < 12.3 or 1.2 < co.z < 1.55:
            c = verm
        return mix(c, srgb((60, 44, 34)), 0.25 * max(0.0, -n_.dot(KEY)))
    paint(pole, pfn)
    parts.append(pole)
    # straw rope wrap (two twisted strands) under the ring
    for k in range(2):
        pts, frs = [], []
        for i in range(61):
            t = i / 60
            a = t * 2 * math.pi * 5 + k * math.pi
            z = 10.35 + t * 1.2
            r = 0.27
            pts.append(Vector((r * math.cos(a), r * math.sin(a), z)))
            tg = Vector((-math.sin(a), math.cos(a), 1.2 / (2 * math.pi * 5 * r))).normalized()
            side = Vector((math.cos(a), math.sin(a), 0))
            frs.append((side, tg.cross(side).normalized()))
        circ = [(0.07 * math.cos(2 * math.pi * j / 6), 0.07 * math.sin(2 * math.pi * j / 6)) for j in range(6)]
        st = loft(pts, frs, circ, name="straw")
        smooth(st)
        paint(st, lambda co, n_, p: mix(srgb((176, 150, 92)), srgb((222, 200, 140)), 0.5 + 0.5 * max(0.0, n_.dot(KEY))))
        parts.append(st)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.36, minor_radius=0.06, major_segments=16, minor_segments=6, location=(0, 0, 12.75), rotation=(0, 0, 0))
    ring = bpy.context.active_object
    ring.name = "ring"
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    smooth(ring)
    paint(ring, lambda co, n_, p: mix(srgb((40, 40, 44)), srgb((110, 106, 104)), max(0.0, n_.dot(KEY))))
    parts.append(ring)
    cap = prim("cyl", r1=0.34, r2=0.3, h=0.18, seg=14, loc=(0, 0, Hp - 0.06), bevel=0.04, name="cap")
    tip = prim("cyl", r1=0.24, r2=0.0, h=0.5, seg=14, loc=(0, 0, Hp + 0.28), name="cap")
    smooth(tip)
    for o in (cap, tip):
        paint(o, lambda co, n_, p: mix(srgb((140, 104, 52)), srgb((222, 186, 100)), 0.4 + 0.6 * max(0.0, n_.dot(KEY))))
    parts += [cap, tip]
    # shide: a zigzag paper streamer under the cap
    zz = []
    for j in range(4):
        sh = prim("box", size=(0.03, 0.34, 0.42), loc=(0.3, (0.12 if j % 2 else -0.12), Hp - 0.45 - j * 0.38), rot=(0.25 * (1 if j % 2 else -1), 0, 0), name="shide")
        paint(sh, lambda co, n_, p: srgb((250, 248, 240)))
        zz.append(sh)
    parts += zz
    obs = parts
    boxes = [((-0.3, -0.3, 0), (0.3, 0.3, Hp))]
    dist = 19
    views = ((30, 15), (200, 25))

elif kind == "Shrine":
    # the Moon Shrine on the hill, in the old part-built shrine's frame (bounding-box centre; Roblox local
    # (x, y, z) = Blender (x, -z, y)): three stone tiers, four vermilion columns with bronze collars on footings,
    # a beam ring with a gold-inlaid lintel, bracket blocks, a lower hip roof with curved (sori) slopes and lifted
    # corners, a railed drum, an upper roof, hip ridges with bronze corner tips, a moon finial, a carved altar and
    # a hanging paper lamp. The old parts stay, hidden, as colliders and light hosts; the moon orb stays as it is.
    def L(x, y, z):
        return (x, -z, y)
    cz = 2.0            # the shrine square's centre (local z)
    verm, vermD, vermL = srgb((198, 74, 70)), srgb((126, 42, 46)), srgb((236, 120, 104))
    teal, tealD, tealL = srgb((52, 132, 116)), srgb((26, 74, 70)), srgb((116, 186, 160))
    bronze, bronzeD = srgb((222, 184, 98)), srgb((140, 104, 52))
    parts = []

    def vfn(co, n_, p):
        return mix(vermD, mix(verm, vermL, max(0.0, n_.z) * 0.4), 0.5 + 0.5 * max(0.0, n_.dot(KEY) + 0.2))

    def bfn(co, n_, p):
        return mix(bronzeD, bronze, 0.4 + 0.6 * max(0.0, n_.dot(KEY) + 0.2))
    # --- base: three stone tiers with chamfered edges and dark trim lips, footings
    for (yc, h, w, col, nm) in ((-10.6, 2.1, 18.0, (104, 110, 124), "tier"), (-9.1, 0.9, 16.2, (110, 116, 130), "tier"), (-8.2, 0.9, 14.4, (172, 170, 162), "tier")):
        t = prim("box", size=(w, w, h), loc=L(0, yc, cz), bevel=0.14, bseg=3, name=nm)
        sf = stone_fn(base=col, dark=(70, 74, 88), light=(206, 204, 198), seed=int(w), moss_amt=0.7)
        paint(t, lambda co, n_, p, sf=sf: sf(co, n_))
        parts.append(t)
    for (yc, w) in ((-8.7, 16.4), (-7.8, 14.6)):
        tr = prim("box", size=(w, w, 0.2), loc=L(0, yc, cz), bevel=0.06, name="tier")
        paint(tr, lambda co, n_, p: mix(srgb((54, 58, 70)), srgb((96, 100, 114)), max(0.0, n_.z)))
        parts.append(tr)
    for sx in (-1, 1):
        for sz_ in (-1, 1):
            f_ = prim("box", size=(1.8, 1.8, 0.7), loc=L(sx * 5.4, -7.4, cz + sz_ * 5.4), bevel=0.12, name="tier")
            paint(f_, lambda co, n_, p: stone_fn(base=(90, 96, 110), seed=3, moss_amt=0.6)(co, n_))
            parts.append(f_)
    # altar: a carved stone table (plinth, waisted body, overhanging top with a gold rim)
    ax, ay, az = 0, -6.7, 3.6
    alt = [prim("box", size=(3.6, 2.6, 0.4), loc=L(ax, -7.55, az), bevel=0.08, name="tier"),
           prim("box", size=(3.0, 2.0, 1.5), loc=L(ax, -6.65, az), bevel=0.12, name="tier"),
           prim("box", size=(3.9, 2.9, 0.32), loc=L(ax, -5.4, az), bevel=0.1, name="tier")]
    for o in alt[:2]:
        paint(o, lambda co, n_, p: stone_fn(base=(176, 174, 166), seed=5, moss_amt=0.3)(co, n_))
    paint(alt[2], lambda co, n_, p: mix(srgb((60, 66, 80)), srgb((104, 110, 126)), max(0.0, n_.z)) if abs(n_.z) > 0.5 else bronze)
    parts += alt
    # --- frame: columns (many rings so the collars and the black foot band paint crisply), beams, lintels
    def column(x, z):
        bm = bmesh.new()
        seg = 16
        zs = [-7.1 + k * 0.5 for k in range(19)] + [-6.8, -6.75, -6.45, -6.4, 0.85, 0.9, 1.15, 1.2]
        zs = sorted(set(round(v, 3) for v in zs if v <= 1.9)) + [1.9]
        rings = []
        for yv in zs:
            r = 0.55 + (0.07 if (-6.8 <= yv <= -6.4 or 0.85 <= yv <= 1.2) else 0.0)
            rings.append([bm.verts.new(Vector(L(x + r * math.cos(2 * math.pi * k / seg), yv, z + r * math.sin(2 * math.pi * k / seg)))) for k in range(seg)])
        for i in range(len(rings) - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = N.obj_from_bmesh(bm, "column")
        smooth(ob)

        def cfn(co, n_, p):
            yv = co.z
            if -6.8 <= yv <= -6.4 or 0.85 <= yv <= 1.2:
                return bfn(co, n_, p)
            if yv < -6.85:
                return srgb((40, 34, 36))
            return vfn(co, n_, p)
        paint(ob, cfn)
        return ob
    for sx in (-1, 1):
        for sz_ in (-1, 1):
            parts.append(column(sx * 5.4, cz + sz_ * 5.4))
    for k in range(4):
        horiz = k < 2
        off = (-1 if k % 2 == 0 else 1) * 5.4
        size_b = (13.4, 0.9, 0.9) if horiz else (0.9, 0.9, 13.4)
        loc_b = (0, 2.4, cz + off) if horiz else (off, 2.4, cz)
        bx = prim("box", size=(size_b[0], size_b[2], size_b[1]), loc=L(*loc_b), bevel=0.06, name="beam")
        paint(bx, lambda co, n_, p: mix(srgb((70, 48, 36)), srgb((112, 78, 56)), 0.5 + 0.5 * noise.noise(co)))
        parts.append(bx)
        size_l = (11.6, 0.6, 0.3) if horiz else (0.3, 0.6, 11.6)
        loc_l = (0, 1.3, cz + off) if horiz else (off, 1.3, cz)
        ln = prim("box", size=(size_l[0], size_l[2], size_l[1]), loc=L(*loc_l), bevel=0.04, name="beam")
        paint(ln, lambda co, n_, p: bronze if abs(co.z - 1.3) < 0.07 and abs(n_.z) < 0.5 else vfn(co, n_, p))
        parts.append(ln)
        # bracket blocks (masu) along the beam, under the eave
        for j in range(-3, 4):
            q = j * 2.0
            bl_loc = (q, 3.0, cz + off * 1.06) if horiz else (off * 1.06, 3.0, cz + q)
            bl = prim("box", size=(0.6, 0.6, 0.4), loc=L(*bl_loc), bevel=0.05, name="beam")
            paint(bl, vfn)
            parts.append(bl)

    def hip_roof(W, wt, y0, H, lift, thick, nr=14, nt=96, name="roof"):
        # a square hip roof as a grid: r from the top (0) to the eave (1), t round the perimeter; concave slope
        # (sori) and corners lifted toward the eave; solidified; tiles painted as rows down the slope
        bm = bmesh.new()
        grid = []
        for i in range(nr + 1):
            r = i / nr
            half = wt + (W - wt) * r
            row = []
            for j in range(nt):
                th = 2 * math.pi * j / nt + math.pi / 4
                c, s_ = math.cos(th), math.sin(th)
                m = max(abs(c), abs(s_))
                corner = (min(abs(c), abs(s_)) / m) ** 3
                x, z = c / m * half, s_ / m * half
                y = y0 + H * (1 - r) ** 1.55 + lift * (r ** 2.4) * corner
                row.append(bm.verts.new(Vector(L(x, y, cz + z))))
            grid.append(row)
        for i in range(nr):
            for j in range(nt):
                j2 = (j + 1) % nt
                bm.faces.new((grid[i][j], grid[i][j2], grid[i + 1][j2], grid[i + 1][j]))
        bm.faces.new(list(grid[0]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = N.obj_from_bmesh(bm, name)
        sol = ob.modifiers.new("solid", "SOLIDIFY")
        sol.thickness = thick
        sol.offset = -1
        N.apply_mods(ob)
        smooth(ob)

        def rfn(co, n_, p):
            if n_.z < -0.2:
                return mix(srgb((80, 56, 42)), srgb((120, 86, 62)), 0.5)       # wooden underside
            lx, lz = co.x, -co.y - cz
            ang = math.atan2(lz, lx)
            # tile rows: stripes running down the slope
            stripe = (ang * 40 / math.pi) % 1.0
            c = mix(tealD, teal, 0.55 + 0.45 * max(0.0, n_.dot(KEY)))
            if stripe < 0.18:
                c = mix(c, tealD, 0.55)
            dist_ = max(abs(lx), abs(lz))
            if dist_ > W - 0.45:
                c = mix(c, tealL, 0.5)       # eave tiles catch the light
            return c
        paint(ob, rfn)
        return ob

    def ridges(W, wt, y0, H, lift, tipname):
        obs_ = []
        for k in range(4):
            th = math.pi / 4 + k * math.pi / 2
            sx, sz_ = (1 if math.cos(th) > 0 else -1), (1 if math.sin(th) > 0 else -1)
            pts, frs = [], []
            for i in range(17):
                r = i / 16
                half = wt + (W - wt) * r
                y = y0 + H * (1 - r) ** 1.55 + lift * r ** 2.4 + 0.12
                pts.append(Vector(L(sx * half, y, cz + sz_ * half)))
            for i in range(17):
                a = pts[max(0, i - 1)]
                b = pts[min(16, i + 1)]
                tg = (b - a).normalized()
                side = tg.cross(Vector((0, 0, 1))).normalized()
                up = side.cross(tg).normalized()
                frs.append((side, up))
            prof = [(0.16 * math.cos(2 * math.pi * j / 8), 0.16 * math.sin(2 * math.pi * j / 8)) for j in range(8)]
            rg = loft(pts, frs, prof, name="ridge")
            smooth(rg)
            paint(rg, lambda co, n_, p: mix(tealD, srgb((38, 96, 88)), max(0.0, n_.z)))
            obs_.append(rg)
            tip = prim("cyl", r1=0.2, r2=0.02, h=0.9, seg=8, loc=tuple(pts[-1] + Vector((sx * 0.25, -sz_ * 0.25, 0.35))), rot=(sz_ * 0.5, sx * 0.5, 0), name=tipname)
            paint(tip, bfn)
            obs_.append(tip)
        return obs_
    parts.append(hip_roof(9.0, 3.1, 2.85, 3.15, 1.0, 0.35, name="roof"))
    parts += ridges(9.0, 3.1, 2.85, 3.15, 1.0, "roof")
    # drum: vermilion walls with a balcony rail and posts
    drum = prim("box", size=(6.0, 6.0, 1.6), loc=L(0, 6.5, cz), bevel=0.06, name="drum")
    paint(drum, lambda co, n_, p: vfn(co, n_, p) if abs(n_.z) < 0.5 else srgb((70, 48, 36)))
    parts.append(drum)
    for k in range(4):
        horiz = k < 2
        off = (-1 if k % 2 == 0 else 1) * 3.35
        rl = prim("box", size=(6.9, 0.18, 0.16) if horiz else (0.18, 6.9, 0.16), loc=L(0, 6.75, cz + off) if horiz else L(off, 6.75, cz), bevel=0.03, name="drum")
        paint(rl, vfn)
        parts.append(rl)
        for j in range(-3, 4):
            q = j * 1.1
            pl = prim("box", size=(0.14, 0.14, 0.75), loc=L(q, 6.38, cz + off) if horiz else L(off, 6.38, cz + q), name="drum")
            paint(pl, vfn)
            parts.append(pl)
    parts.append(hip_roof(4.9, 0.45, 7.3, 2.65, 0.7, 0.28, name="roof2"))
    parts += ridges(4.9, 0.45, 7.3, 2.65, 0.7, "roof2")
    # finial: bronze base rings and a crescent moon disc
    fb = [prim("cyl", r1=0.5, r2=0.4, h=0.3, seg=16, loc=L(0, 10.0, cz), name="roof2"),
          prim("cyl", r1=0.3, h=0.6, seg=16, loc=L(0, 10.4, cz), name="roof2")]
    for o in fb:
        paint(o, bfn)
    moon = prim("cyl", r1=0.62, h=0.16, seg=24, loc=L(0, 11.2, cz), rot=(math.pi / 2, 0, 0), name="roof2")
    for v in moon.data.vertices:   # carve the crescent: push the right-hand disc points inward
        rel = Vector((v.co.x, 0, v.co.z - 11.2))
        d = (rel - Vector((0.32, 0, 0.12))).length
        if d < 0.5:
            sc_ = 0.5 / max(d, 1e-3)
            v.co.x = 0.32 + (v.co.x - 0.32) * sc_
            v.co.z = 11.2 + 0.12 + (v.co.z - 11.2 - 0.12) * sc_
    paint(moon, lambda co, n_, p: srgb((246, 222, 150)))
    parts += fb + [moon]
    # hanging paper lamp under the roof (the old neon lamp stays as the light, hidden)
    def lathe2(profile, seg, cx, cyv, czv, name):
        bm = bmesh.new()
        rings = []
        for r, yv in profile:
            rings.append([bm.verts.new(Vector(L(cx + r * math.cos(2 * math.pi * k / seg), yv, czv + r * math.sin(2 * math.pi * k / seg)))) for k in range(seg)])
        for i in range(len(rings) - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = N.obj_from_bmesh(bm, name)
        smooth(ob)
        return ob
    lz = 0.2
    lamp = lathe2([(0.0, -1.15), (0.45, -1.1), (0.68, -0.75), (0.72, -0.3), (0.66, 0.15), (0.44, 0.48), (0.0, 0.52)], 16, 0, 0, lz, "lamp")
    paint(lamp, lambda co, n_, p: srgb((40, 34, 36)) if co.z < -1.0 or co.z > 0.42 else (srgb((255, 236, 186)) if (co.z * 6) % 1.0 > 0.12 else srgb((214, 170, 110))))
    cord = prim("cyl", r1=0.05, h=1.9, seg=6, loc=L(0, 1.45, lz), name="lamp")
    paint(cord, lambda co, n_, p: srgb((86, 58, 42)))
    parts += [lamp, cord]
    obs = parts
    GROUPS = {"Base": ("tier",), "Frame": ("column", "beam", "drum"), "Roof": ("roof", "ridge"), "Top": ("roof2", "lamp")}
    boxes = []
    dist = 40
    views = ((35, 18), (215, 10))
    floor = -11.7

elif kind == "TeaSet":
    # the pavilion's tea set, in the old table top's frame (origin at the top's centre; Roblox local (x, y, z) =
    # Blender (x, -z, y)): a low lacquered table with rounded edges and turned legs, a celadon side-handled teapot
    # (kyusu) with lid and spout, two cups, a small tray of sweets, and two plump cushions with corner tassels
    def L(x, y, z):
        return (x, -z, y)

    def lathe3(profile, seg, c, name):
        bm = bmesh.new()
        rings = []
        for r, yv in profile:
            rings.append([bm.verts.new(Vector(L(c[0] + r * math.cos(2 * math.pi * k / seg), c[1] + yv, c[2] + r * math.sin(2 * math.pi * k / seg)))) for k in range(seg)])
        for i in range(len(rings) - 1):
            for k in range(seg):
                k2 = (k + 1) % seg
                bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
        bm.faces.new(list(reversed(rings[0])))
        bm.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        ob = N.obj_from_bmesh(bm, name)
        smooth(ob)
        return ob
    lac, lacL = srgb((92, 52, 44)), srgb((150, 92, 72))
    parts = []
    top = prim("box", size=(3.4, 2.2, 0.3), loc=L(0, 0, 0), bevel=0.12, bseg=3, name="table")
    paint(top, lambda co, n_, p: mix(lac, lacL, 0.25 + 0.6 * max(0.0, n_.dot(KEY))) if n_.z > -0.5 else srgb((60, 36, 30)))
    parts.append(top)
    for sx in (-1, 1):
        for sz_ in (-1, 1):
            leg = lathe3([(0.0, -1.15), (0.13, -1.15), (0.1, -0.95), (0.14, -0.75), (0.1, -0.55), (0.15, -0.35), (0.15, -0.15), (0.0, -0.15)], 12, (sx * 1.35, 0, sz_ * 0.78), "table")
            paint(leg, lambda co, n_, p: mix(lac, lacL, 0.3 + 0.5 * max(0.0, n_.dot(KEY))))
            parts.append(leg)
    cel, celD = srgb((120, 190, 160)), srgb((70, 130, 110))
    pot = lathe3([(0.0, 0.15), (0.24, 0.15), (0.34, 0.25), (0.36, 0.42), (0.3, 0.6), (0.18, 0.66), (0.0, 0.66)], 18, (0.4, 0, 0), "pot")
    lid = lathe3([(0.0, 0.65), (0.2, 0.65), (0.17, 0.72), (0.06, 0.75), (0.07, 0.82), (0.0, 0.84)], 14, (0.4, 0, 0), "pot")
    for o in (pot, lid):
        paint(o, lambda co, n_, p: mix(celD, cel, 0.4 + 0.6 * max(0.0, n_.dot(KEY))))
    spout = prim("cyl", r1=0.08, r2=0.05, h=0.36, seg=8, loc=L(0.4 + 0.42, 0.45, 0), rot=(0, 0.9, 0), name="pot")
    handle = prim("cyl", r1=0.06, r2=0.05, h=0.45, seg=8, loc=L(0.4, 0.4, -0.5), rot=(math.pi / 2, 0, 0), name="pot")
    paint(spout, lambda co, n_, p: mix(celD, cel, 0.5))
    paint(handle, lambda co, n_, p: srgb((70, 50, 40)))
    parts += [pot, lid, spout, handle]
    for cx, cz2 in ((-0.7, 0.4), (-0.95, -0.35)):
        cup = lathe3([(0.0, 0.15), (0.1, 0.15), (0.15, 0.2), (0.17, 0.42), (0.14, 0.42), (0.12, 0.22), (0.0, 0.22)], 14, (cx, 0, cz2), "pot")
        paint(cup, lambda co, n_, p: srgb((250, 244, 230)) if co.z > 0.4 or n_.z > 0.6 else srgb((236, 226, 206)))
        parts.append(cup)
    tray = prim("box", size=(0.9, 0.6, 0.06), loc=L(-0.2, 0.18, -0.55), bevel=0.03, name="pot")
    paint(tray, lambda co, n_, p: srgb((40, 30, 32)))
    parts.append(tray)
    for k, col in enumerate(((255, 196, 214), (246, 246, 240), (170, 210, 150))):
        sw = prim("uv", r=0.11, u=10, v=6, loc=L(-0.45 + k * 0.25, 0.26, -0.55), scale=(1, 1, 0.7), name="pot")
        paint(sw, lambda co, n_, p, col=col: srgb(col))
        parts.append(sw)
    # cushions: a box puffed by subdivision so the faces bulge, a tufted button in the middle, corner tassels
    for sz_ in (-1, 1):
        cu = prim("box", size=(1.8, 1.8, 0.45), loc=L(0, -0.92, sz_ * 2.4), name="cushion")
        sub = cu.modifiers.new("s", "SUBSURF")
        sub.levels = 3
        sub.subdivision_type = "SIMPLE"
        N.apply_mods(cu)
        for v in cu.data.vertices:
            rel = v.co - Vector(L(0, -0.92, sz_ * 2.4))
            m_ = max(abs(rel.x) / 0.9, abs(rel.y) / 0.9)
            puff = (1 - min(1.0, m_) ** 2)
            v.co.z += math.copysign(0.14 * puff, rel.z) if abs(rel.z) > 0.05 else 0
            # pinch the sides in a little so the edge reads as a sewn seam
            if abs(rel.z) < 0.05:
                v.co.x -= rel.x * 0.04
                v.co.y -= rel.y * 0.04
        bev = cu.modifiers.new("b", "BEVEL")
        bev.width = 0.06
        bev.segments = 2
        N.apply_mods(cu)
        smooth(cu)
        paint(cu, lambda co, n_, p: mix(srgb((84, 66, 150)), srgb((150, 132, 220)), 0.3 + 0.7 * max(0.0, n_.dot(KEY))))
        parts.append(cu)
        btn = prim("cyl", r1=0.08, h=0.06, seg=8, loc=L(0, -0.92 + 0.35, sz_ * 2.4), name="cushion")
        paint(btn, lambda co, n_, p: srgb((238, 196, 112)))
        parts.append(btn)
        for cx in (-1, 1):
            for cz3 in (-1, 1):
                ts = prim("uv", r=0.07, u=8, v=6, loc=L(cx * 0.86, -0.92, sz_ * 2.4 + cz3 * 0.86), name="cushion")
                paint(ts, lambda co, n_, p: srgb((238, 196, 112)))
                parts.append(ts)
    obs = parts
    boxes = []
    dist = 9
    views = ((30, 30), (200, 20))
    floor = -1.15

elif kind == "Offering":
    # a roadside offering on the shrine approach (foot at the origin, the old stone was 1.3 x 0.9 x 1.1): a carved
    # stone stand with a moss foot, a lacquered sanbo tray stand on it, two stacked rice cakes (kagami mochi) with a
    # small orange on top and a folded paper skirt
    parts = []
    st = prim("box", size=(1.3, 1.1, 0.9), loc=(0, 0, 0.45), bevel=0.12, bseg=3, name="stand")
    sfn = stone_fn(base=(164, 170, 192), dark=(90, 94, 112), light=(210, 214, 226), seed=variant, moss_amt=1.0)
    paint(st, lambda co, n_, p: mix(sfn(co, n_), srgb((86, 124, 74)), 0.6) if co.z < 0.18 else sfn(co, n_))
    parts.append(st)
    base = prim("box", size=(0.82, 0.82, 0.18), loc=(0, 0, 1.0), bevel=0.03, name="stand")
    box = prim("box", size=(0.62, 0.62, 0.22), loc=(0, 0, 1.2), bevel=0.02, name="stand")
    rim = prim("box", size=(0.9, 0.9, 0.08), loc=(0, 0, 1.35), bevel=0.02, name="stand")
    for o in (base, box, rim):
        paint(o, lambda co, n_, p: srgb((208, 168, 112)) if n_.z > 0.5 else srgb((172, 132, 86)))
    parts += [base, box, rim]
    paper = prim("box", size=(0.7, 0.7, 0.02), loc=(0, 0, 1.4), rot=(0, 0, math.pi / 4), name="stand")
    paint(paper, lambda co, n_, p: srgb((250, 248, 242)))
    parts.append(paper)
    m1 = prim("uv", r=0.3, u=16, v=8, loc=(0, 0, 1.52), scale=(1, 1, 0.45), name="stand")
    m2 = prim("uv", r=0.23, u=16, v=8, loc=(0, 0, 1.7), scale=(1, 1, 0.5), name="stand")
    for o in (m1, m2):
        smooth(o)
        paint(o, lambda co, n_, p: mix(srgb((226, 222, 214)), srgb((255, 254, 250)), max(0.0, n_.dot(KEY))))
    orange = prim("uv", r=0.13, u=12, v=8, loc=(0, 0, 1.9), name="stand")
    smooth(orange)
    paint(orange, lambda co, n_, p: mix(srgb((220, 110, 30)), srgb((255, 170, 70)), max(0.0, n_.dot(KEY))))
    leaf = prim("box", size=(0.18, 0.08, 0.02), loc=(0.07, 0, 2.03), rot=(0, -0.4, 0.3), name="stand")
    paint(leaf, lambda co, n_, p: srgb((60, 130, 70)))
    parts += [m1, m2, orange, leaf]
    obs = parts
    boxes = [((-0.65, -0.55, 0), (0.65, 0.55, 0.9))]
    dist = 6
    views = ((30, 25), (200, 15))

elif kind in ("GrassPatch", "PetalScatter", "Clover", "GrassCarpet"):
    # anime ground cover (2026-12-26): soft patches laid over the terrain grass so the ground reads painted and
    # full, not flat. Walk-through (no collision), shadowless, lit with near-up normals so a lawn shades as one
    # smooth field. GrassPatch: clumps of curved tapering blades (dark root, sunlit tip), seed heads and a few tiny
    # flowers. PetalScatter: fallen sakura petals for under the blossom trees. Clover: three-heart leaves and white
    # clover flowers.
    V, Fc, C, NR = [], [], [], []
    UP = Vector((0, 0, 1))

    def add_tri_fan(pts, cols, nrm, both=True):
        o = len(V)
        V.extend(tuple(q) for q in pts)
        C.extend(cols)
        NR.extend([tuple(nrm)] * len(pts))
        for k in range(1, len(pts) - 1):
            Fc.append((o, o + k, o + k + 1))
            if both:
                Fc.append((o, o + k + 1, o + k))

    def add_strip(left, right, cols_l, cols_r, nrm):
        o = len(V)
        for a_, b_, ca, cb in zip(left, right, cols_l, cols_r):
            V.extend([tuple(a_), tuple(b_)])
            C.extend([ca, cb])
            NR.extend([tuple(nrm), tuple(nrm)])
        n = len(left)
        for k in range(n - 1):
            a0, b0, a1, b1 = o + 2 * k, o + 2 * k + 1, o + 2 * k + 2, o + 2 * k + 3
            for f in ((a0, b0, b1), (a0, b1, a1)):
                Fc.append(f)
                Fc.append((f[0], f[2], f[1]))

    def star(c0, R, col, centre, nrm=UP, pts_=10):
        t = Vector((1, 0, 0)) if abs(nrm.z) > 0.9 else nrm.cross(UP).normalized()
        b = nrm.cross(t).normalized()
        ring = [c0 + nrm * 0.01]
        cols = [centre]
        for j in range(pts_ + 1):
            a_ = j / pts_ * math.tau
            rr = R if j % 2 == 0 else R * 0.5
            ring.append(c0 + (t * math.cos(a_) + b * math.sin(a_)) * rr)
            cols.append(col)
        add_tri_fan(ring, cols, nrm)

    if kind == "GrassPatch":
        R = 3.0
        hue = rng.uniform(-1, 1)
        gD = srgb((44 + 6 * hue, 98, 56))
        gM = srgb((98 + 12 * hue, 168, 92))
        gL = srgb((170 + 16 * hue, 212, 118 - 10 * hue))
        wheat = srgb((232, 216, 160))
        ntuft = rng.randint(18, 24)
        centres = []
        while len(centres) < ntuft:
            q = Vector((rng.uniform(-R, R), rng.uniform(-R, R), 0))
            if q.length < R*(.91+.1*math.sin(3*math.atan2(q.y,q.x)+variant)) and all((q - c).length > 0.6 for c in centres):
                centres.append(q)
        for c0 in centres:
            tall = rng.uniform(0.55, 0.95) * (1 - 0.59 * c0.length / R)   # taller in the middle: soft dome
            for b_ in range(rng.randint(12, 17)):
                a_ = rng.uniform(0, math.tau)
                out = Vector((math.cos(a_), math.sin(a_), 0))
                side = Vector((-math.sin(a_), math.cos(a_), 0))
                h = tall * rng.uniform(0.6, 1.0)
                lean = rng.uniform(0.15, 0.5) * h
                base = c0 + out * rng.uniform(0, 0.18) - Vector((0, 0, 0.08))
                w0 = rng.uniform(0.035, 0.055)
                L_, R_, cl, cr = [], [], [], []
                for k in range(4):
                    t = k / 3
                    p_ = base + out * (lean * t * t) + Vector((0, 0, h * math.sin(t * math.pi * 0.5)))
                    w = w0 * (1 - t) ** 0.8
                    L_.append(p_ - side * w)
                    R_.append(p_ + side * w)
                    cc = mix(gD, gM, t * 1.6) if t < 0.6 else mix(gM, gL, (t - 0.6) / 0.4)
                    cl.append(cc)
                    cr.append(mix(cc, gL, 0.15))
                nrm = (UP * 0.8 + out * 0.2).normalized()
                add_strip(L_, R_, cl, cr, nrm)
                if rng.random() < 0.12:
                    tip = L_[-1]
                    for j in range(3):
                        add_tri_fan([tip + Vector((0, 0, 0.05 * j)), tip + Vector((0.04, 0, 0.05 * j + 0.06)), tip + Vector((-0.04, 0, 0.05 * j + 0.06))], [wheat] * 3, UP)
        for k in range(rng.randint(3, 6)):
            c0 = Vector((rng.uniform(-R, R) * 0.8, rng.uniform(-R, R) * 0.8, 0))
            h = rng.uniform(0.5, 0.9)
            col = rng.choice([srgb((252, 250, 244)), srgb((250, 222, 120)), srgb((176, 196, 250)), srgb((250, 196, 220))])
            add_strip([c0 - Vector((0.015, 0, 0)), c0 + Vector((0, 0, h)) - Vector((0.012, 0, 0))],
                      [c0 + Vector((0.015, 0, 0)), c0 + Vector((0, 0, h)) + Vector((0.012, 0, 0))], [gD, gM], [gD, gM], UP)
            star(c0 + Vector((0, 0, h + 0.01)), rng.uniform(0.09, 0.13), col, srgb((250, 210, 90)))
        dist = 9
    elif kind == "GrassCarpet":
        # a dense anime lawn: ~1,300 short blades whose roots share the terrain's meadow green and whose tips
        # brighten to sunlit yellow-green, thickest and tallest in the middle and thinning to nothing at the rim so
        # overlapping carpets melt into one painted field; a few taller curved tufts and tiny flowers break it up.
        R = 4.6
        hue = rng.uniform(-1, 1)
        root = srgb((61 + 6 * hue, 119, 101))
        midc = srgb((104 + 10 * hue, 164, 92))
        tipc = srgb((150 + 14 * hue, 206, 96 - 8 * hue))
        cool = srgb((118, 176, 150))
        def dens(r):
            return math.exp(-((r / R) ** 3) * 2.2)
        placed = 0
        while placed < 1200:
            q = Vector((rng.uniform(-R, R), rng.uniform(-R, R), 0))
            # Interlocking scalloped edges. A single seed defines the prevailing wind.
            angle = math.atan2(q.y,q.x)
            rim = 0.90 + .13 * math.sin(angle*3 + variant) + .07 * math.cos(angle*7 - variant)
            r = q.length / rim
            if r > R or rng.random() > dens(r):
                continue
            f = dens(r)
            th = rng.uniform(0.38, 0.70) * (0.32 + 0.68 * f)
            a0 = rng.uniform(0, math.tau)
            nb = rng.randint(4, 6)
            for j in range(nb):
                placed += 1
                a_ = a0 + j * math.tau / nb + rng.uniform(-0.4, 0.4)
                out = Vector((math.cos(a_), math.sin(a_), 0))
                side = Vector((-math.sin(a_), math.cos(a_), 0))
                h = th * rng.uniform(0.7, 1.0)
                lean = out * h * rng.uniform(0.25, 0.55)
                w = rng.uniform(0.028, 0.042)
                base = q + out * 0.04 - Vector((0, 0, 0.05))
                tip = base + lean + Vector((0, 0, h))
                tc = mix(midc, tipc, rng.uniform(0.35, 1.0))
                if rng.random() < 0.08:
                    tc = mix(tc, cool, 0.35)
                o = len(V)
                V.extend([tuple(base - side * w), tuple(base + side * w), tuple(tip)])
                C.extend([root, root, tc])
                nrm = (UP * 0.85 + out * 0.15).normalized()
                NR.extend([tuple(nrm)] * 3)
                Fc.append((o, o + 1, o + 2))
                Fc.append((o, o + 2, o + 1))
        for k in range(rng.randint(9, 13)):
            ang = rng.uniform(0, math.tau)
            c0 = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0, R * 0.55)
            for b_ in range(rng.randint(14, 20)):
                a_ = rng.uniform(0, math.tau)
                out = Vector((math.cos(a_), math.sin(a_), 0))
                side = Vector((-math.sin(a_), math.cos(a_), 0))
                h = rng.uniform(0.6, 1.05)
                lean = rng.uniform(0.25, 0.55) * h
                base = c0 + out * rng.uniform(0, 0.15) - Vector((0, 0, 0.06))
                w0 = rng.uniform(0.05, 0.07)
                L_, R_, cl, cr = [], [], [], []
                for kk in range(3):
                    t = kk / 2
                    p_ = base + out * (lean * t * t) + Vector((0, 0, h * math.sin(t * math.pi * 0.5)))
                    ww = w0 * (1 - t * 0.92)
                    L_.append(p_ - side * ww)
                    R_.append(p_ + side * ww)
                    cc = mix(root, midc, t * 2) if t <= 0.5 else mix(midc, tipc, (t - 0.5) * 2)
                    cl.append(cc)
                    cr.append(mix(cc, tipc, 0.12))
                add_strip(L_, R_, cl, cr, (UP * 0.8 + out * 0.2).normalized())
        for k in range(rng.randint(4, 8)):
            ang = rng.uniform(0, math.tau)
            c0 = Vector((math.cos(ang), math.sin(ang), 0)) * rng.uniform(0, R * 0.7)
            h = rng.uniform(0.45, 0.75)
            col = rng.choice([srgb((252, 250, 244)), srgb((250, 222, 120)), srgb((176, 196, 250)), srgb((250, 196, 220))])
            add_strip([c0 - Vector((0.015, 0, 0)), c0 + Vector((0, 0, h)) - Vector((0.012, 0, 0))],
                      [c0 + Vector((0.015, 0, 0)), c0 + Vector((0, 0, h)) + Vector((0.012, 0, 0))], [root, midc], [root, midc], UP)
            star(c0 + Vector((0, 0, h + 0.01)), rng.uniform(0.09, 0.13), col, srgb((250, 210, 90)))
        dist = 11
    elif kind == "PetalScatter":
        R = 3.6
        pinks = [srgb((255, 196, 214)), srgb((246, 164, 194)), srgb((255, 226, 236)), srgb((236, 150, 182))]
        n = rng.randint(80, 110)
        clumps = [Vector((rng.uniform(-R, R) * 0.7, rng.uniform(-R, R) * 0.7, 0)) for _ in range(4)]
        for k in range(n):
            if rng.random() < 0.45:
                c0 = rng.choice(clumps) + Vector((rng.gauss(0, 0.5), rng.gauss(0, 0.5), 0))
            else:
                c0 = Vector((rng.uniform(-R, R), rng.uniform(-R, R), 0))
            if c0.length > R:
                continue
            c0.z = rng.uniform(0.02, 0.07)
            L = rng.uniform(0.22, 0.34)
            a_ = rng.uniform(0, math.tau)
            t = Vector((math.cos(a_), math.sin(a_), 0))
            b = Vector((-math.sin(a_), math.cos(a_), 0))
            col = rng.choice(pinks)
            dark = mix(col, srgb((220, 130, 168)), 0.15)
            # a rounded petal with a notch at the tip, cupped a little
            pts = [c0 - t * L * 0.5, c0 - t * L * 0.15 + b * L * 0.32 + UP * 0.02, c0 + t * L * 0.3 + b * L * 0.28 + UP * 0.03,
                   c0 + t * L * 0.5 + b * L * 0.08, c0 + t * L * 0.4, c0 + t * L * 0.5 - b * L * 0.08,
                   c0 + t * L * 0.3 - b * L * 0.28 + UP * 0.03, c0 - t * L * 0.15 - b * L * 0.32 + UP * 0.02]
            add_tri_fan([c0 + UP * 0.02] + pts + [pts[0]], [col] + [dark] + [col] * (len(pts) - 1) + [dark], UP)
        dist = 9
    else:   # Clover
        R = 2.0
        gD, gM, gL = srgb((62, 124, 70)), srgb((108, 176, 98)), srgb((176, 224, 136))
        for k in range(rng.randint(170, 190)):
            c0 = Vector((rng.uniform(-R, R), rng.uniform(-R, R), 0))
            if c0.length > R*(.86+.13*math.sin(3*math.atan2(c0.y,c0.x)+variant)+.09*math.cos(5*math.atan2(c0.y,c0.x))) or rng.random()<.21*(c0.length/R)**3:
                continue
            h = rng.uniform(0.1, 0.26) * (1 - 0.4 * c0.length / R)
            top = c0 + Vector((rng.uniform(-0.05, 0.05), rng.uniform(-0.05, 0.05), h))
            add_strip([c0 - Vector((0.012, 0, 0)), top - Vector((0.01, 0, 0))], [c0 + Vector((0.012, 0, 0)), top + Vector((0.01, 0, 0))], [gD, gM], [gD, gM], UP)
            a0 = rng.uniform(0, math.tau)
            for j in range(3):
                a_ = a0 + j * math.tau / 3
                d = Vector((math.cos(a_), math.sin(a_), 0))
                sd = Vector((-math.sin(a_), math.cos(a_), 0))
                s_ = rng.uniform(0.13, 0.19)
                # a heart leaflet: two lobes and the notch at the outer end
                pts = [top, top + d * s_ * 0.5 + sd * s_ * 0.55 + UP * 0.02, top + d * s_ * 1.05 + sd * s_ * 0.35,
                       top + d * s_ * 0.85, top + d * s_ * 1.05 - sd * s_ * 0.35, top + d * s_ * 0.5 - sd * s_ * 0.55 + UP * 0.02]
                add_tri_fan(pts, [gD, gM, gL, gM, gL, gM], UP)
        for k in range(rng.randint(3, 6)):
            c0 = Vector((rng.uniform(-R, R) * 0.7, rng.uniform(-R, R) * 0.7, rng.uniform(0.35, 0.5)))
            for j in range(3):
                star(c0 + Vector((0, 0, j * 0.03)), 0.09 - j * 0.02, srgb((252, 250, 246)), srgb((246, 236, 220)), pts_=12)
        dist = 6
    me_ = bpy.data.meshes.new("cover")
    me_.from_pydata(V, [], Fc)
    me_.update()
    for poly in me_.polygons:
        poly.use_smooth = True
    me_.normals_split_custom_set_from_vertices(NR)
    ccol = me_.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for poly in me_.polygons:
        for li in poly.loop_indices:
            c = C[me_.loops[li].vertex_index]
            ccol.data[li].color = (c[0], c[1], c[2], 1)
    cov = bpy.data.objects.new("cover", me_)
    sc.collection.objects.link(cov)
    obs = [cov]
    normals_mode = True
    views = ((30, 30), (200, 55))

else:
    raise SystemExit("unknown kind " + kind)

os.makedirs(outdir, exist_ok=True)
print("PROP", name, "verts", sum(len(o.data.vertices) for o in obs))
N.render(obs, outdir, "%s_%s" % (name, TAG), views=views, size=(640, 480), mood="day", dist=dist, floor=floor)
if EXPORT and "GROUPS" in globals():
    # a big model goes out as several modules (<name>_<Group>, each under the ~195k-character cap); the marker
    # lists them in its Parts attribute
    sels = {g: [o for o in obs if o.name.split(".")[0] in prefixes] for g, prefixes in GROUPS.items()}
    left = [o.name for o in obs if not any(o in v for v in sels.values())]
    if left:
        print("UNGROUPED", left[:8])
    for g, sel in sels.items():
        if sel:
            export(sel, name + "_" + g, normals=normals_mode, boxes=boxes if g == "Deck" else None)
elif EXPORT:
    export(obs, name, normals=normals_mode, boxes=boxes)
