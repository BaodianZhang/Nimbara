"""nimfoliage: shared pieces for Nimbara's Blender foliage and props (model rework 2026-12-25).

The anime-foliage method used by moon_tree.py and moon_bush.py, as functions:
    hull = blob_hull(blobs, voxel, cut_below=None, max_verts=1300)   # fused rounded clumps -> one clean skin
    nrm = hull_normals(hull, centre, radii)                           # soft "one mass" normals from an ellipsoid
    cards = scatter_cards(hull, nrm, colour_fn, n, size, rng, ...)    # rounded two-sided leaf cards on the hull
    cards += blooms(hull, nrm, n, size, colours, rng)                 # cupped five-petal flowers
    ob = cards_object(cards, "leaves")                                # one mesh, custom normals, vertex colour
Card = (points, normal, colours): 6 points = rounded leaf, 11 points = bloom (centre + 10 rim).
"""
import math, bisect
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N


def srgb(c):
    return tuple(x / 255 for x in c)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def blob_hull(blobs, voxel, cut_below=None, max_verts=1300, name="hull"):
    """blobs: [(centre Vector, radius, zscale, noise offset Vector, bumpiness)] -> one remeshed object"""
    bm = bmesh.new()
    for (c, r, zs, off, bump) in blobs:
        sub = bmesh.new()
        bmesh.ops.create_icosphere(sub, subdivisions=3, radius=1.0)
        for v in sub.verts:
            d = v.co.normalized()
            rr = r * (1 + bump * noise.noise(d * 1.7 + off))
            z = d.z * zs * (0.7 if d.z < 0 else 1.0)
            v.co = c + Vector((d.x * rr, d.y * rr, z * rr))
        me2 = bpy.data.meshes.new("b")
        sub.to_mesh(me2)
        sub.free()
        vm = [bm.verts.new(v.co) for v in me2.vertices]
        for p in me2.polygons:
            bm.faces.new([vm[i] for i in p.vertices])
        bpy.data.meshes.remove(me2)
    ob = N.obj_from_bmesh(bm, name)
    m = ob.modifiers.new("vox", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    N.apply_mods(ob)
    if cut_below is not None:
        hb = bmesh.new()
        hb.from_mesh(ob.data)
        bmesh.ops.delete(hb, geom=[v for v in hb.verts if v.co.z < cut_below], context="VERTS")
        hb.to_mesh(ob.data)
        hb.free()
    if len(ob.data.vertices) > max_verts:
        d = ob.modifiers.new("dec", "DECIMATE")
        d.ratio = max_verts / len(ob.data.vertices)
        N.apply_mods(ob)
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def hull_normals(ob, centre, radii, blend=0.8):
    out = []
    for v in ob.data.vertices:
        d = v.co - centre
        e = Vector((d.x / radii.x ** 2, d.y / radii.y ** 2, d.z / max(1e-3, radii.z) ** 2)).normalized()
        out.append(tuple((e * blend + v.normal * (1 - blend)).normalized()))
    return out


def _tris(me):
    me.calc_loop_triangles()
    cum, tris, area = [], [], 0.0
    for lt in me.loop_triangles:
        area += lt.area
        cum.append(area)
        tris.append([me.loops[li].vertex_index for li in lt.loops])
    return cum, tris, area


def _sample(me, nrm, cum, tris, area, rng):
    vs = tris[min(len(tris) - 1, bisect.bisect_left(cum, rng.uniform(0, area)))]
    u, w = rng.random(), rng.random()
    if u + w > 1:
        u, w = 1 - u, 1 - w
    bc = (1 - u - w, u, w)
    p = sum((me.vertices[vs[j]].co * bc[j] for j in range(3)), Vector())
    n = sum((Vector(nrm[vs[j]]) * bc[j] for j in range(3)), Vector()).normalized()
    return p, n


def leaf_card(c, n, L, W, rng, tilt=0.4):
    t = n.cross(Vector((0, 0, 1)))
    if t.length < 0.1:
        t = n.cross(Vector((1, 0, 0)))
    t = Matrix.Rotation(rng.uniform(0, math.tau), 3, n) @ t.normalized()
    fn = (n + Vector((rng.uniform(-tilt, tilt), rng.uniform(-tilt, tilt), rng.uniform(-tilt * 0.5, tilt)))).normalized()
    b = fn.cross(t).normalized()
    t = b.cross(fn).normalized()
    return (c - t * L * 0.5, c - t * L * 0.2 + b * W * 0.4 + fn * L * 0.06, c + t * L * 0.22 + b * W * 0.45 + fn * L * 0.1,
            c + t * L * 0.5 - Vector((0, 0, L * 0.1)), c + t * L * 0.22 - b * W * 0.45 + fn * L * 0.1,
            c - t * L * 0.2 - b * W * 0.4 + fn * L * 0.06)


def scatter_cards(ob, nrm, colour_fn, n, size, rng, width=0.6, min_z=None, min_nz=-0.45, shade=None, top=None):
    me = ob.data
    cum, tris, area = _tris(me)
    cards = []
    for _ in range(n):
        p, nn = _sample(me, nrm, cum, tris, area, rng)
        if (min_z is not None and p.z < min_z) or nn.z < min_nz:
            continue
        L = size * rng.uniform(0.8, 1.25)
        c = p + nn * rng.uniform(0.0, 0.3) * L
        q = leaf_card(c, nn, L, L * width, rng)
        col = colour_fn(p, nn)
        jit = rng.uniform(-0.04, 0.04)
        cc = tuple(max(0.0, min(1.0, x * (1 + jit))) for x in col)
        dark = mix(cc, shade, 0.12) if shade else cc
        tip = mix(cc, top, 0.1) if top else cc
        cards.append((q, nn, (dark, cc, cc, tip, cc, cc)))
    return cards


def bloom(c, n, R, colour, centre_colour, cup=0.35, round_=0.78):
    t = n.cross(Vector((0, 0, 1)))
    if t.length < 0.1:
        t = Vector((1, 0, 0))
    t.normalize()
    b = n.cross(t).normalized()
    pts = [c + n * R * cup]
    for k in range(10):
        ang = k / 10 * math.tau
        rr = R if k % 2 == 0 else R * round_
        pts.append(c + (t * math.cos(ang) + b * math.sin(ang)) * rr)
    cols = [centre_colour] + [colour if k % 2 == 0 else mix(colour, centre_colour, 0.3) for k in range(10)]
    return (tuple(pts), n, tuple(cols))


def blooms(ob, nrm, n, size, colours, rng, centre=(1.0, 0.92, 0.6), min_nz=-0.2):
    me = ob.data
    cum, tris, area = _tris(me)
    out = []
    for _ in range(n):
        p, nn = _sample(me, nrm, cum, tris, area, rng)
        if nn.z < min_nz:
            continue
        col = colours[rng.randrange(len(colours))]
        out.append(bloom(p + nn * size * 0.35, nn, size * rng.uniform(0.75, 1.15), col, centre))
    return out


def cards_object(cards, name):
    verts, faces, cols, nrm = [], [], [], []
    for (q, nn, cs) in cards:
        o = len(verts)
        verts += [tuple(x) for x in q]
        cols += list(cs)
        nrm += [tuple(nn)] * len(q)
        if len(q) == 6:
            fan = [(o, o + 1, o + 2), (o, o + 2, o + 3), (o, o + 3, o + 4), (o, o + 4, o + 5)]
        elif len(q) == 11:
            fan = [(o, o + 1 + k, o + 1 + (k + 1) % 10) for k in range(10)]
        else:
            fan = [(o, o + k, o + k + 1) for k in range(1, len(q) - 1)]
        faces += fan + [(x, z, y) for (x, y, z) in fan]
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, [], faces)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    me.normals_split_custom_set_from_vertices(nrm)
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            c = cols[me.loops[li].vertex_index]
            col.data[li].color = (c[0], c[1], c[2], 1)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def paint_hull(ob, nrm, colour_fn, darken=None, amount=0.0, pull=0.0):
    """colour the hull (and pull it in under its cards); keeps the custom normals"""
    me = ob.data
    vc = [colour_fn(v.co, Vector(nrm[v.index])) for v in me.vertices]
    for v in me.vertices:
        v.co -= Vector(nrm[v.index]) * pull
    col = me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    for p in me.polygons:
        for li in p.loop_indices:
            c = vc[me.loops[li].vertex_index]
            if darken:
                c = mix(c, darken, amount)
            col.data[li].color = (c[0], c[1], c[2], 1)
    me.normals_split_custom_set_from_vertices(nrm)
