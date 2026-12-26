"""Moonveil cast dumps (tools/moonveil2/CastDump.luau) in Blender: the old model, assembled in the Root frame, as
a reference for its remake, and the rig's joints.

    blender -b -P tools/blender/nimcast.py -- <outdir> <dumpdir> <Name>     renders the old model, 4 views
"""
import os, sys, math
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix


import bmesh
import nimlib as N
import sculpt as K


def R(x, y, z):
    """Roblox (x, y, z) -> Blender."""
    return Vector((x, -z, y))


def ball(c, r, name="ball", u=22, v=14):
    """A smooth ellipsoid: centre c, radii r = (x, y, z) in Blender axes."""
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    for vt in bm.verts:
        vt.co = Vector((vt.co.x * r[0], vt.co.y * r[1], vt.co.z * r[2])) + Vector(c)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


def mirror(obs):
    """Mirror pieces across the bone's X (left side from right) and keep the faces pointing out."""
    M = Matrix.Scale(-1, 4, (1, 0, 0))
    for ob in obs:
        ob.data.transform(M)
        ob.data.flip_normals()
        ob.data.update()
    return obs


def petal(base, along, normal, length, width, cup=0.25, curl=0.0, notch=0.08, nu=7, nv=9, thick=0.022,
          col=((1, 0.8, 0.84), (0.8, 0.5, 0.66)), edge=((1, 0.93, 0.8), (0.84, 0.66, 0.67)), vein=None, twist=0.0,
          name="petal", rim=(0.84, 0.78, 1.0), point=0.0):
    """A rounded camellia petal: a grid sheet, widest past the middle, a soft notch at the tip, cupped across its
    width and curled along its length, solidified thin. Painted from col at the base to edge at the rim."""
    along = Vector(along).normalized()
    normal = Vector(normal)
    normal = (normal - along * normal.dot(along)).normalized()
    side = along.cross(normal).normalized()
    base = Vector(base)
    rows = []
    for j in range(nv + 1):
        v = j / nv
        w = width * (math.sin(math.pi * min(1.0, 0.08 + v * 0.92)) ** 0.75) * (0.45 + 0.55 * v ** 0.35) * (1 - point * v ** 2.2)
        row = []
        for i in range(nu + 1):
            u = -1 + 2 * i / nu
            tip = length * (v - notch * (1 - abs(u)) ** 2 * v ** 6)  # the notch: the centre of the tip dips in
            a = twist * v
            s = side * math.cos(a) + normal * math.sin(a)
            nn = normal * math.cos(a) - side * math.sin(a)
            p = base + along * tip + s * (u * w) + nn * (cup * (u * u) * w + curl * v * v * length)
            row.append(p)
        rows.append(row)
    ob = K.sheet(rows, name=name, thick=thick)
    origin = base

    def f(p, n, ao, fi):
        q = p - origin
        v = max(0.0, min(1.0, q.dot(along) / length))
        u = abs(q.dot(side)) / max(1e-3, width)
        t = max(0.0, min(1.0, (max(v, u * 0.9) - 0.5) / 0.45))
        light = N.mix(col[0], edge[0], t * t)
        shadow = N.mix(col[1], edge[1], t * t)
        if vein and u < 0.06 + 0.02 * (1 - v) and v < 0.85:
            light, shadow = N.mix(light, vein, 0.35), N.mix(shadow, vein, 0.35)
        return K.cel(light, shadow, n, max(ao, 0.75), edge=0.2, rim=rim)
    K.paint(ob, f, occlusion=False)
    return ob



def joints(path_prefix):
    """{bone name: Roblox position rel Root} from the J rows."""
    out = {"Root": (0.0, 0.0, 0.0)}
    i = 1
    while os.path.exists("%s_%d.txt" % (path_prefix, i)):
        with open("%s_%d.txt" % (path_prefix, i)) as f:
            for ln in f:
                a = ln.strip().split(",")
                if a[0] == "J":
                    out[a[1]] = (float(a[2]), float(a[3]), float(a[4]))
        i += 1
    return out


def load_ref(path_prefix):
    """The old mantis from the CastDump rows, assembled in the Root frame (Blender axes)."""
    rows = []
    i = 1
    while os.path.exists("%s_%d.txt" % (path_prefix, i)):
        with open("%s_%d.txt" % (path_prefix, i)) as f:
            rows += [ln.strip() for ln in f if ln.strip()]
        i += 1
    J, P, V, T = {"Root": Matrix.Identity(4)}, [], {}, {}

    def cf(c):
        x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = [float(q) for q in c]
        return Matrix(((r00, r01, r02, x), (r10, r11, r12, y), (r20, r21, r22, z), (0, 0, 0, 1)))
    for ln in rows:
        a = ln.split(",")
        if a[0] == "J":
            J[a[1]] = cf(a[2:14])
        elif a[0] == "P":
            P.append((a[1], a[2], a[3], cf(a[4:16]), [float(q) for q in a[16:19]], [float(q) for q in a[19:22]]))
        elif a[0] == "V":
            V[a[1]] = [tuple(float(q) for q in s.split()) for s in ",".join(a[2:]).split(";")]
        elif a[0] == "T":
            T[a[1]] = [tuple(int(q) - 1 for q in s.split()) for s in ",".join(a[2:]).split(";")]
    obs = []
    for (name, bone, key, pcf, sc, col) in P:
        if key not in V:
            continue
        M = J.get(bone, J["Root"]) @ pcf
        vs = []
        for (x, y, z) in V[key]:
            w = M @ Vector((x * sc[0], y * sc[1], z * sc[2]))
            vs.append((w.x, -w.z, w.y))
        me = bpy.data.meshes.new(name)
        me.from_pydata(vs, [], [(a, c, b) for (a, b, c) in T[key]])
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        me.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        for d in me.color_attributes["Col"].data:
            d.color = (*col, 1)
        obs.append(ob)
    return obs


if __name__ == "__main__" and "--" in sys.argv:
    import nimlib as N
    import anime as S
    a = N.args()
    outdir, dumpdir, name = a[0], a[1], a[2]
    N.reset()
    obs = load_ref(os.path.join(dumpdir, "cast_" + name))
    lo = Vector((1e9, 1e9, 1e9)); hi = -lo
    for ob in obs:
        for v in ob.data.vertices:
            lo = Vector(map(min, lo, v.co)); hi = Vector(map(max, hi, v.co))
    lift = Matrix.Translation((0, 0, -lo.z))
    for ob in obs:
        ob.matrix_world = lift
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(150, 176, 160)))
    obs.append(g)
    c = Vector(((lo.x + hi.x) / 2, (lo.y + hi.y) / 2, (hi.z - lo.z) / 2))
    R = max(hi - lo) * 2.2
    views = [("front", c + Vector((0.4, 1, 0.3)).normalized() * R, c), ("side", c + Vector((1, -0.1, 0.25)).normalized() * R, c),
             ("back", c + Vector((-0.6, -1, 0.5)).normalized() * R, c), ("top", c + Vector((0.2, 0.3, 1)).normalized() * R, c)]
    S.render_set(obs, {}, outdir, "ref_" + name, views, size=(640, 640),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 2600, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1200, 3)], world=0.55, lens=50)
