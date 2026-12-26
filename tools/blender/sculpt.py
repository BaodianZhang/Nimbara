"""sculpt: organic modelling helpers for Nimbara's monsters (the "1/10, too basic" note, 2026-12-24).

The first monster pass built bodies from lathes and boxes: stick limbs, slab cloth, flat colour per face. These
helpers make the forms a sculptor would: a skin-modifier skeleton (radius per joint) smoothed by subdivision for
anatomy; tapered round tubes for hair, claws, tails and veins; cloth with real thickness; cut-crystal facets by
decimating a smooth form; and paint that uses smooth vertex normals and baked ambient occlusion (creases and
undersides darken like a lit model, which the game's flat SmoothPlastic can't do by itself).

    import sculpt as K
    body = K.skin([(0,0,0), (0,0,1)], [(0,1)], [0.3, 0.2], subdiv=2, name="torso")
    K.paint(body, lambda p, n, ao: N.mix(DARK, LIGHT, ao))
"""
import math
import bpy, bmesh
from mathutils import Vector, Matrix, noise
from mathutils.bvhtree import BVHTree
import nimlib as N


def _link(me, name):
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _apply(ob):
    bpy.context.view_layer.objects.active = ob
    for o in bpy.context.scene.objects:
        o.select_set(o == ob)
    for m in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)
    return ob


def skin(points, edges, radii, subdiv=2, name="skin", root=0, smooth=0):
    """An organic form from a skeleton: points (Vector-likes), edges (index pairs), radii (one float or (rx, ry) per
    point). Skin modifier + subdivision, applied. smooth > 0 adds a smooth modifier pass (rounder muscles)."""
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(p) for p in points], list(edges), [])
    ob = _link(me, name)
    m = ob.modifiers.new("skin", "SKIN")
    m.use_smooth_shade = True
    sv = me.skin_vertices[0].data
    for i, r in enumerate(radii):
        rx, ry = (r, r) if isinstance(r, (int, float)) else r
        sv[i].radius = (rx, ry)
    sv[root].use_root = True
    s = ob.modifiers.new("sub", "SUBSURF")
    s.levels = subdiv
    s.render_levels = subdiv
    if smooth:
        sm = ob.modifiers.new("smooth", "SMOOTH")
        sm.iterations = smooth
        sm.factor = 0.5
    return _apply(ob)


def subdivide(ob, levels=1):
    s = ob.modifiers.new("sub", "SUBSURF")
    s.levels = levels
    s.render_levels = levels
    return _apply(ob)


def facet(ob, ratio=0.3):
    """Cut-crystal facets: collapse a smooth form into fewer, irregular flat faces."""
    d = ob.modifiers.new("dec", "DECIMATE")
    d.decimate_type = "COLLAPSE"
    d.ratio = ratio
    return _apply(ob)


def solidify(ob, thick=0.02, offset=0.0):
    s = ob.modifiers.new("sol", "SOLIDIFY")
    s.thickness = thick
    s.offset = offset
    s.use_even_offset = True
    return _apply(ob)


def tube(pts, radius, sides=8, name="tube", cap=True, twist=0.0, flat=1.0):
    """A round (or flattened: flat < 1 squashes the cross-section's second axis) tapered tube along a path.
    radius: a float or a function of t (0 start .. 1 end).
    Anything thicker than a hair gets at least 13 sides: the exporter only smooths across edges under 30 degrees,
    so fewer sides show as hard facets in game (tools/blender/facet_check.py finds them)."""
    rf = radius if callable(radius) else (lambda t, r=radius: r)
    if max(rf(0.0), rf(0.35), rf(0.7)) > 0.045:
        sides = max(sides, 13)
    bm = bmesh.new()
    n = len(pts)
    pts = [Vector(p) for p in pts]
    rings = []
    prev_side = None
    for i, p in enumerate(pts):
        a = pts[max(0, i - 1)]
        b = pts[min(n - 1, i + 1)]
        t_ = (b - a)
        if t_.length < 1e-6:
            t_ = Vector((0, 0, 1))
        t_.normalize()
        # parallel transport a side vector along the path (no sudden flips)
        if prev_side is None:
            up = Vector((0, 0, 1)) if abs(t_.z) < 0.95 else Vector((1, 0, 0))
            side = t_.cross(up).normalized()
        else:
            side = (prev_side - t_ * prev_side.dot(t_))
            side = side.normalized() if side.length > 1e-6 else t_.cross(Vector((0, 0, 1))).normalized()
        prev_side = side
        up2 = side.cross(t_).normalized()
        tt = i / max(1, n - 1)
        r = radius(tt) if callable(radius) else radius
        ring = []
        for k in range(sides):
            ang = 2 * math.pi * k / sides + twist * tt
            ring.append(bm.verts.new(p + side * math.cos(ang) * r + up2 * math.sin(ang) * r * flat))
        rings.append(ring)
    for i in range(n - 1):
        for k in range(sides):
            q = (k + 1) % sides
            bm.faces.new((rings[i][k], rings[i][q], rings[i + 1][q], rings[i + 1][k]))
    if cap:
        r0 = radius(0) if callable(radius) else radius
        r1 = radius(1) if callable(radius) else radius
        if r0 > 1e-4:
            bm.faces.new(list(reversed(rings[0])))
        if r1 > 1e-4:
            bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = _link(me, name)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


def sheet(rows, name="sheet", thick=0.0):
    """A surface from a grid of points (rows of equal length): cloth, a ribbon, a petal. thick > 0 solidifies."""
    bm = bmesh.new()
    V = [[bm.verts.new(Vector(p)) for p in row] for row in rows]
    for i in range(len(V) - 1):
        for j in range(len(V[i]) - 1):
            bm.faces.new((V[i][j], V[i][j + 1], V[i + 1][j + 1], V[i + 1][j]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = _link(me, name)
    for poly in me.polygons:
        poly.use_smooth = True
    if thick > 0:
        solidify(ob, thick)
    return ob


def bez(p0, p1, p2, p3, n=24):
    """Points on a cubic Bezier."""
    p0, p1, p2, p3 = Vector(p0), Vector(p1), Vector(p2), Vector(p3)
    out = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        out.append(p0 * u * u * u + p1 * 3 * u * u * t + p2 * 3 * u * t * t + p3 * t * t * t)
    return out


def crystal(base, direction, length, width, sides=5, name="crystal", lean=0.0, seed=0):
    """A natural crystal point: a prism with a pyramid tip, slightly irregular."""
    import random
    rr = random.Random(seed)
    d = Vector(direction).normalized()
    up = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))
    s1 = d.cross(up).normalized()
    s2 = s1.cross(d).normalized()
    bm = bmesh.new()
    base = Vector(base)
    shaft = length * rr.uniform(0.55, 0.7)
    lo, hi = [], []
    for k in range(sides):
        a = 2 * math.pi * k / sides + rr.uniform(-0.15, 0.15)
        w = width * rr.uniform(0.8, 1.1)
        off = s1 * math.cos(a) * w + s2 * math.sin(a) * w
        lo.append(bm.verts.new(base + off * 0.8))
        hi.append(bm.verts.new(base + d * shaft + off))
    tip = bm.verts.new(base + d * length + s1 * lean * width)
    for k in range(sides):
        q = (k + 1) % sides
        bm.faces.new((lo[k], lo[q], hi[q], hi[k]))
        bm.faces.new((hi[k], hi[q], tip))
    bm.faces.new(list(reversed(lo)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    return _link(me, name)


def ao(ob, rays=10, dist=0.6):
    """Ambient occlusion per vertex by casting rays over the normal's hemisphere against the object itself
    (and its neighbours' BVH if given). Returns a list of 0 (buried) .. 1 (open) per vertex."""
    me = ob.data
    mw = ob.matrix_world
    verts = [mw @ v.co for v in me.vertices]
    polys = [tuple(p.vertices) for p in me.polygons]
    bvh = BVHTree.FromPolygons(verts, polys)
    m3 = mw.to_3x3()
    out = []
    # a fixed set of hemisphere directions (golden spiral)
    dirs = []
    for i in range(rays):
        z = 1 - (i + 0.5) / rays
        r = math.sqrt(max(0, 1 - z * z))
        phi = i * 2.399963
        dirs.append(Vector((math.cos(phi) * r, math.sin(phi) * r, z)))
    for v, p in zip(me.vertices, verts):
        n = (m3 @ v.normal).normalized()
        up = Vector((0, 0, 1)) if abs(n.z) < 0.95 else Vector((1, 0, 0))
        t1 = n.cross(up).normalized()
        t2 = n.cross(t1)
        open_ = 0.0
        for d in dirs:
            w = t1 * d.x + t2 * d.y + n * d.z
            hit = bvh.ray_cast(p + n * 0.004, w, dist)
            if hit[0] is None:
                open_ += 1
            else:
                open_ += min(1.0, hit[3] / dist) * 0.8
        out.append(open_ / rays)
    # blur over the mesh: a few rays per vertex leave vertex-to-vertex noise, and a crisp cel terminator turns that
    # noise into blotchy triangles; three passes of neighbour averaging keep the real creases and drop the noise
    nb = [[] for _ in me.vertices]
    for e in me.edges:
        a_, b_ = e.vertices
        nb[a_].append(b_)
        nb[b_].append(a_)
    for _ in range(3):
        out = [(out[i] * 2 + sum(out[j] for j in nb[i])) / (2 + len(nb[i])) if nb[i] else out[i] for i in range(len(out))]
    return out


def paint(ob, fn, occlusion=True, rays=10, dist=0.5):
    """fn(world_pos, smooth_normal, ao 0..1, face_index) -> (r, g, b). Painted per corner from the vertex's smooth
    normal, so curved forms shade smoothly (the exporter keeps shared vertices smooth under 30 degrees)."""
    me = ob.data
    if "Col" not in me.color_attributes:
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    col = me.color_attributes["Col"]
    mw = ob.matrix_world
    m3 = mw.to_3x3()
    occ = ao(ob, rays, dist) if occlusion else [1.0] * len(me.vertices)
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            v = me.vertices[vi]
            n = (m3 @ v.normal).normalized()
            c = fn(mw @ v.co, n, occ[vi], poly.index)
            col.data[li].color = (max(0, min(1, c[0])), max(0, min(1, c[1])), max(0, min(1, c[2])), 1.0)
    return ob


def paint_faces(ob, fn, occlusion=True, rays=8, dist=0.5):
    """Like paint() but one colour per face (crystal facets: each face its own sparkle)."""
    me = ob.data
    if "Col" not in me.color_attributes:
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
    col = me.color_attributes["Col"]
    mw = ob.matrix_world
    m3 = mw.to_3x3()
    occ = ao(ob, rays, dist) if occlusion else [1.0] * len(me.vertices)
    for poly in me.polygons:
        n = (m3 @ poly.normal).normalized()
        a = sum(occ[v] for v in poly.vertices) / len(poly.vertices)
        c = fn(mw @ poly.center, n, a, poly.index)
        for li in poly.loop_indices:
            col.data[li].color = (max(0, min(1, c[0])), max(0, min(1, c[1])), max(0, min(1, c[2])), 1.0)
    return ob


def surface_path(target, pts, lift=0.006):
    """Snap a path onto a mesh's surface (veins, cracks, engraving): each point moves to the nearest surface point,
    lifted along its normal."""
    me = target.data
    mw = target.matrix_world
    verts = [mw @ v.co for v in me.vertices]
    bvh = BVHTree.FromPolygons(verts, [tuple(p.vertices) for p in me.polygons])
    out = []
    for p in pts:
        loc, nrm, _, _ = bvh.find_nearest(Vector(p))
        if loc is None:
            out.append(Vector(p))
        else:
            out.append(loc + nrm * lift)
    return out


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


KEY = Vector((0.35, 0.55, 0.76)).normalized()


def cel(light, shadow, n, ao, key=None, edge=0.12, rim=None, rim_dir=None):
    """Anime two-tone shading baked into the vertex colour: a lit tone and a hue-shifted shadow tone split at a soft
    terminator against a key light from above-front, creases pushed into shadow by the occlusion, and an optional rim
    colour along the silhouette from behind. Roblox still lights the mesh on top of this, so the bands read as form
    under any light while the engine adds the real direction."""
    k = key or KEY
    d = n.dot(k) * 0.5 + 0.5
    d *= 0.55 + 0.45 * ao
    t = max(0.0, min(1.0, (d - 0.42) / edge + 0.5))
    t = t * t * (3 - 2 * t)
    c = tuple(shadow[i] + (light[i] - shadow[i]) * t for i in range(3))
    if rim:
        rd = rim_dir or Vector((0, -1, 0.25)).normalized()
        r = max(0.0, n.dot(rd))
        r = max(0.0, min(1.0, (r - 0.55) / 0.2))
        c = tuple(c[i] + (rim[i] - c[i]) * r * 0.6 for i in range(3))
    return c
