"""20 fighting-move concepts for Nimbara, rendered for the user to choose from (NOT in the game).

The user (2026-12-25): "I want some actual animation fighting vfx, like maybe 20 different styles, just dont
implement but i wanna see if i plan on adding it ... demon slayer, wukong, genshin". Each panel is an original
move in the spirit of those games' readable, layered anime effects (tools/combat/RESEARCH.md, 'Move styles'):
a dark silhouette swordsman, the effect built in 3D from crescents, camera-facing ribbons, spikes, rings and
bolts, a white-hot core inside a saturated body and a hue-shifted outer layer, bloom on top.

  blender -b -P styles_sheet.py -- <outdir> [only_index]
then  python styles_compose.py <outdir>  tiles the panels into one labelled sheet.
"""
import bpy, bmesh, math, random, sys, os
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT = argv[0] if argv else os.path.join(os.path.dirname(__file__), "out", "styles")
ONLY = int(argv[1]) if len(argv) > 1 else None
os.makedirs(OUT, exist_ok=True)

CAM_AT = Vector((1.1, 0.0, 1.45))
CAM_POS = Vector((2.3, -7.4, 2.35))
VIEW = (CAM_AT - CAM_POS).normalized()


# ---------------------------------------------------------------------------------------------- scene
def scene_setup():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 800, 500
    try:
        sc.eevee.taa_render_samples = 24
    except Exception:
        pass
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Medium High Contrast"
    w = bpy.data.worlds.new("bg"); sc.world = w; w.use_nodes = True
    try:
        tree = bpy.data.node_groups.new("bloom", "CompositorNodeTree")
        gout = tree.nodes.new("NodeGroupOutput")
        tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        rl = tree.nodes.new("CompositorNodeRLayers")
        g = tree.nodes.new("CompositorNodeGlare")
        for key, val in (("Type", "Bloom"), ("Quality", "High")):
            try:
                g.inputs[key].default_value = val
            except Exception:
                pass
        for key, val in (("Threshold", 0.85), ("Size", 0.6), ("Strength", 0.9)):
            try:
                g.inputs[key].default_value = val
            except Exception:
                pass
        tree.links.new(rl.outputs["Image"], g.inputs["Image"])
        tree.links.new(g.outputs["Image"], gout.inputs[0])
        sc.compositing_node_group = tree
    except Exception as e:
        print("bloom unavailable:", e)
    cd = bpy.data.cameras.new("cam"); cam = bpy.data.objects.new("cam", cd)
    sc.collection.objects.link(cam); sc.camera = cam
    cd.lens = 26
    cam.location = CAM_POS
    cam.rotation_euler = (CAM_AT - CAM_POS).to_track_quat("-Z", "Y").to_euler()


def clear_scene():
    for ob in list(bpy.context.scene.collection.objects):
        if ob.type != "CAMERA":
            bpy.data.objects.remove(ob, do_unlink=True)
    for m in list(bpy.data.meshes):
        if m.users == 0:
            bpy.data.meshes.remove(m)


_mats = {}


def emit(col, strength=4.0):
    key = ("e", tuple(round(c, 3) for c in col), strength)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("emit"); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0, 0, 0, 1)
    p.inputs["Emission Color"].default_value = (*col, 1)
    p.inputs["Emission Strength"].default_value = strength
    _mats[key] = m
    return m


def solid(col, rough=0.6, rim=None):
    key = ("s", tuple(round(c, 3) for c in col), rough, rim)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("solid"); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*col, 1)
    p.inputs["Roughness"].default_value = rough
    if rim:
        # a coloured sheen so the silhouette picks up the move's light at its edges
        try:
            p.inputs["Sheen Weight"].default_value = 0.35
            p.inputs["Sheen Tint"].default_value = (*rim, 1)
        except Exception:
            pass
    _mats[key] = m
    return m


def mesh_obj(bm, mat, name="fx"):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    me.materials.append(mat)
    for poly in me.polygons:
        poly.use_smooth = True
    return ob


def world(top, ground_col):
    w = bpy.context.scene.world
    w.node_tree.nodes["Background"].inputs[0].default_value = (top[0] * .55, top[1] * .55, top[2] * .55, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    g = bpy.context.object
    g.data.materials.append(solid(ground_col, 0.5))
    bpy.ops.object.light_add(type="SUN", rotation=(math.radians(55), 0, math.radians(-35)))
    bpy.context.object.data.energy = 0.35
    bpy.context.object.data.color = (0.75, 0.8, 1.0)


def point_light(at, col, energy=300, radius=0.5):
    bpy.ops.object.light_add(type="POINT", location=at)
    l = bpy.context.object.data
    l.energy = energy; l.color = col; l.shadow_soft_size = radius


# ---------------------------------------------------------------------------------------------- figure
BODY = (0.012, 0.014, 0.022)


def capsule(a, b, r, mat):
    a, b = Vector(a), Vector(b)
    d = b - a
    L = max(d.length, 1e-3)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=r, depth=L, location=(a + b) / 2)
    ob = bpy.context.object
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.data.materials.append(mat)
    for p in (a, b):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=r, location=p)
        bpy.context.object.data.materials.append(mat)


POSES = {
    # joints: hip chest head  rs re rh  ls le lh  rk rf  lk lf   (+ blade dir), figure faces +X
    "guard": dict(hip=(0, 0, .95), chest=(.05, 0, 1.42), head=(.1, 0, 1.75), rs=(.05, -.2, 1.45), re=(.32, -.25, 1.2), rh=(.5, -.15, 1.25),
                  ls=(.05, .2, 1.45), le=(.25, .25, 1.15), lh=(.45, .05, 1.22), rk=(.35, -.15, .55), rf=(.45, -.18, .05), lk=(-.25, .15, .5), lf=(-.45, .18, .05), blade=(.75, 0, .65)),
    "lunge": dict(hip=(0, 0, .8), chest=(.25, 0, 1.25), head=(.42, 0, 1.55), rs=(.25, -.2, 1.3), re=(.6, -.2, 1.3), rh=(.95, -.1, 1.3),
                  ls=(.2, .2, 1.3), le=(-.05, .3, 1.1), lh=(-.3, .3, 1.0), rk=(.55, -.15, .5), rf=(.75, -.18, .05), lk=(-.4, .15, .4), lf=(-.85, .18, .05), blade=(1, 0, 0)),
    "follow": dict(hip=(0, 0, .9), chest=(.1, 0, 1.38), head=(.2, 0, 1.7), rs=(.08, -.2, 1.42), re=(-.1, -.45, 1.3), rh=(-.35, -.55, 1.2),
                   ls=(.08, .2, 1.42), le=(.3, .3, 1.25), lh=(.5, .3, 1.3), rk=(.4, -.18, .5), rf=(.55, -.2, .05), lk=(-.3, .15, .48), lf=(-.5, .2, .05), blade=(-.7, -.4, -.3)),
    "overhead": dict(hip=(0, 0, .95), chest=(0, 0, 1.43), head=(.05, 0, 1.75), rs=(0, -.2, 1.47), re=(.1, -.2, 1.8), rh=(.2, -.08, 2.1),
                     ls=(0, .2, 1.47), le=(.1, .2, 1.8), lh=(.2, .05, 2.08), rk=(.3, -.15, .52), rf=(.4, -.18, .05), lk=(-.3, .15, .5), lf=(-.45, .18, .05), blade=(.2, 0, 1)),
    "air": dict(hip=(0, 0, 2.4), chest=(.15, 0, 2.85), head=(.25, 0, 3.15), rs=(.12, -.2, 2.9), re=(.35, -.25, 3.2), rh=(.5, -.1, 3.45),
                ls=(.12, .2, 2.9), le=(-.1, .3, 2.7), lh=(-.35, .3, 2.6), rk=(.35, -.15, 2.1), rf=(.15, -.18, 1.7), lk=(.1, .15, 2.0), lf=(-.3, .18, 1.75), blade=(.6, 0, .8)),
    "plunge": dict(hip=(0, 0, 2.0), chest=(.05, 0, 2.48), head=(.1, 0, 2.8), rs=(.05, -.2, 2.5), re=(.25, -.2, 2.25), rh=(.3, -.05, 1.95),
                   ls=(.05, .2, 2.5), le=(.25, .2, 2.25), lh=(.3, .0, 2.0), rk=(.3, -.15, 1.65), rf=(.05, -.18, 1.3), lk=(-.15, .15, 1.6), lf=(-.4, .18, 1.35), blade=(.05, 0, -1)),
    "spin": dict(hip=(0, 0, .9), chest=(0, 0, 1.4), head=(0, 0, 1.72), rs=(0, -.2, 1.45), re=(.15, -.5, 1.4), rh=(.35, -.75, 1.35),
                 ls=(0, .2, 1.45), le=(-.15, .5, 1.4), lh=(-.35, .7, 1.35), rk=(.25, -.2, .5), rf=(.3, -.25, .05), lk=(-.25, .2, .5), lf=(-.3, .25, .05), blade=(.6, -.8, 0)),
    "sheathe": dict(hip=(0, 0, .85), chest=(.12, 0, 1.32), head=(.22, 0, 1.63), rs=(.1, -.2, 1.36), re=(.0, -.35, 1.05), rh=(.15, -.25, .9),
                    ls=(.1, .2, 1.36), le=(0, .3, 1.05), lh=(.1, .15, .92), rk=(.45, -.15, .48), rf=(.55, -.18, .05), lk=(-.35, .15, .42), lf=(-.6, .18, .05), blade=(-.9, -.1, -.35)),
}


def figure(pose, offset=(0, 0, 0), rim=(0.5, 0.6, 1.0), blade_col=(0.85, 0.9, 1.0), scale=1.0, ghost=None):
    P = POSES[pose]
    o = Vector(offset)
    j = {k: o + Vector(v) * scale for k, v in P.items() if k != "blade"}
    mat = ghost or solid(BODY, 0.55, rim)
    if ghost is None:
        # a back light in the move's colour: the anime rim on a dark silhouette
        bpy.ops.object.light_add(type="AREA", location=o + Vector((-.6, 2.2, 2.2)) * scale)
        L = bpy.context.object
        L.data.energy = 260; L.data.color = rim; L.data.size = 1.5
        L.rotation_euler = (o + Vector((0, 0, 1.3)) - L.location).to_track_quat("-Z", "Y").to_euler()
    capsule(j["hip"], j["chest"], .17 * scale, mat)
    capsule(j["chest"], j["chest"] + Vector((0, 0, .05)), .2 * scale, mat)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=.17 * scale, location=j["head"])
    bpy.context.object.data.materials.append(mat)
    # spiky hair tuft and a scarf tail: anime silhouette
    for i in range(4):
        a = j["head"] + Vector((-.1 - .05 * i, (i - 1.5) * .06, .08)) * scale
        capsule(a, a + Vector((-.22, (i - 1.5) * .05, .05 - .05 * i)) * scale, .035 * scale, mat)
    capsule(j["chest"] + Vector((-.05, 0, .12)) * scale, j["chest"] + Vector((-.55, .1, .0)) * scale, .05 * scale, mat)
    for a, b in (("rs", "re"), ("re", "rh"), ("ls", "le"), ("le", "lh")):
        capsule(j[a], j[b], .055 * scale, mat)
    for a, b, c in (("hip", "rk", "rf"), ("hip", "lk", "lf")):
        capsule(j[a] + Vector((0, (-.09 if a == "hip" and b == "rk" else .09), 0)) * scale, j[b], .075 * scale, mat)
        capsule(j[b], j[c], .065 * scale, mat)
    if ghost is None:
        d = Vector(P["blade"]).normalized()
        h = j["rh"]
        capsule(h, h + d * 1.35 * scale, .028 * scale, emit(blade_col, 6))
        capsule(h - d * .05, h + d * .05, .06 * scale, solid((0.2, 0.15, 0.1)))
    return j


# ---------------------------------------------------------------------------------------------- effect kit
def frame_of(n, u):
    n = Vector(n).normalized(); u = Vector(u)
    u = (u - n * u.dot(n)).normalized()
    return n, u, n.cross(u)


def crescent(c, n, u, R, a0, a1, th, mat, steps=48, skew=0.6, lift=0.0):
    """A sharp crescent band in the plane (n), from angle a0 to a1 (radians, about n, from u)."""
    c = Vector(c); n, u, v = frame_of(n, u)
    bm = bmesh.new(); prev = None
    for i in range(steps + 1):
        s = i / steps
        a = a0 + (a1 - a0) * s
        d = u * math.cos(a) + v * math.sin(a)
        t = th * (s ** skew) * ((1 - s) ** 0.35) * 1.9
        po = c + d * R + n * lift * s
        pi = c + d * (R - t) + n * lift * s
        vo, vi = bm.verts.new(po), bm.verts.new(pi)
        if prev:
            bm.faces.new((prev[0], prev[1], vi, vo))
        prev = (vo, vi)
    return mesh_obj(bm, mat, "crescent")


def layered_crescent(c, n, u, R, a0, a1, th, core, body, outer, lift=0.0):
    crescent(c, n, u, R * 1.04, a0 - .08, a1, th * 1.7, emit(outer, 0.9), lift=lift)
    # each layer nudged toward the camera so they never share a surface (no striped z-fighting)
    crescent(Vector(c) - VIEW * .02, Vector(n), u, R, a0, a1, th, emit(body, 1.8), lift=lift)
    crescent(Vector(c) - VIEW * .04, n, u, R * .995, a0 + .15, a1, th * .22, emit(core, 7), lift=lift)


def ribbon(pts, w0, w1, mat, side=None, taper_pow=1.0):
    """A camera-facing (or side-fixed) strip along points, width w0 -> w1."""
    pts = [Vector(p) for p in pts]
    bm = bmesh.new(); prev = None
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        s = (Vector(side) if side else t.cross(VIEW)).normalized()
        k = i / (len(pts) - 1)
        w = w0 + (w1 - w0) * (k ** taper_pow)
        a, b = bm.verts.new(p + s * w / 2), bm.verts.new(p - s * w / 2)
        if prev:
            bm.faces.new((prev[0], prev[1], b, a))
        prev = (a, b)
    return mesh_obj(bm, mat, "ribbon")


def layered_ribbon(pts, w, core, body, outer, w1=None, taper=1.0):
    w1 = w * 0.05 if w1 is None else w1
    ribbon(pts, w * 1.8, w1 * 1.8, emit(outer, 0.9), taper_pow=taper)
    ribbon([Vector(p) - VIEW * .02 for p in pts], w, w1, emit(body, 2.4), taper_pow=taper)
    ribbon([Vector(p) - VIEW * .04 for p in pts], w * .3, w1 * .3, emit(core, 9), taper_pow=taper)


def slash_line(a, b, bow, w, core, body, outer, side=None):
    """A straight-ish cut, bowed, fat in the middle and sharp at both ends (a crossing slash)."""
    a, b = Vector(a), Vector(b)
    mid_off = (b - a).cross(VIEW).normalized() * bow
    pts = [a.lerp(b, t) + mid_off * math.sin(math.pi * t) for t in [i / 30 for i in range(31)]]
    for wmul, col, st in ((1.8, outer, .9), (1.0, body, 2.4), (.3, core, 9)):
        bm = bmesh.new(); prev = None
        for i, p in enumerate(pts):
            t = i / 30
            tan = (pts[min(i + 1, 30)] - pts[max(i - 1, 0)]).normalized()
            sd = tan.cross(VIEW).normalized()
            ww = w * wmul * (math.sin(math.pi * t) ** .7)
            v1, v2 = bm.verts.new(p + sd * ww / 2), bm.verts.new(p - sd * ww / 2)
            if prev:
                bm.faces.new((prev[0], prev[1], v2, v1))
            prev = (v1, v2)
        mesh_obj(bm, emit(col, st), "slash")


def arc_pts(c, n, u, R, a0, a1, steps=40, rise=0.0, rgrow=0.0):
    c = Vector(c); n, u, v = frame_of(n, u)
    out = []
    for i in range(steps + 1):
        s = i / steps
        a = a0 + (a1 - a0) * s
        out.append(c + (u * math.cos(a) + v * math.sin(a)) * (R + rgrow * s) + n * rise * s)
    return out


def spike(base, d, L, r, mat, sides=6):
    base, d = Vector(base), Vector(d).normalized()
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=0, depth=L, location=base + d * L / 2)
    ob = bpy.context.object
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    ob.data.materials.append(mat)
    return ob


def ring(c, n, R, tube, mat, flat=1.0):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=tube, major_segments=72, minor_segments=8, location=c)
    ob = bpy.context.object
    ob.rotation_euler = Vector(n).normalized().to_track_quat("Z", "Y").to_euler()
    ob.scale = (1, 1, flat)
    ob.data.materials.append(mat)
    return ob


def orb(c, r, mat, seg=16):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=max(6, seg // 2), radius=r, location=c)
    bpy.context.object.data.materials.append(mat)
    return bpy.context.object


def bolt(a, b, mat_core, mat_body, segs=9, jit=0.25, w=0.07, rng=None):
    rng = rng or random
    a, b = Vector(a), Vector(b)
    pts = [a]
    side = (b - a).cross(VIEW).normalized()
    up = side.cross((b - a).normalized())
    for i in range(1, segs):
        p = a.lerp(b, i / segs) + side * rng.uniform(-jit, jit) + up * rng.uniform(-jit, jit) * .5
        pts.append(p)
    pts.append(b)
    ribbon(pts, w * 2.6, w * 1.2, mat_body)
    ribbon(pts, w, w * .5, mat_core)
    return pts


def petal(c, size, mat, rng):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=8, ring_count=5, radius=size, location=c)
    ob = bpy.context.object
    ob.scale = (1, .45, .08)
    ob.rotation_euler = (rng.uniform(0, 6.3), rng.uniform(0, 6.3), rng.uniform(0, 6.3))
    ob.data.materials.append(mat)


def shard(c, d, L, mat, rng):
    spike(c, d, L, L * .22, mat, sides=4)
    spike(c, -Vector(d), L * .35, L * .22, mat, sides=4)


def ground_crack(c, R, n, mat, rng, w=0.06):
    c = Vector(c)
    for i in range(n):
        a = i / n * 2 * math.pi + rng.uniform(-.2, .2)
        pts = [c + Vector((0, 0, .02))]
        p = c.copy()
        for k in range(5):
            a += rng.uniform(-.4, .4)
            p = p + Vector((math.cos(a), math.sin(a), 0)) * R / 5 * rng.uniform(.7, 1.2)
            pts.append(Vector((p.x, p.y, .02)))
        ribbon(pts, w, w * .2, mat, side=None)


def ghost_mat(col, strength, alpha):
    m = bpy.data.materials.new("ghost"); m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (0, 0, 0, 1)
    p.inputs["Emission Color"].default_value = (*col, 1)
    p.inputs["Emission Strength"].default_value = strength
    p.inputs["Alpha"].default_value = alpha
    p.inputs["Specular IOR Level"].default_value = 0
    for attr, val in (("surface_render_method", "BLENDED"), ("blend_method", "BLEND")):
        try:
            setattr(m, attr, val)
        except Exception:
            pass
    return m


def afterimage(pose, offset, col, alpha_strength):
    # a see-through coloured ghost, fainter the older it is (the real swordsman keeps the bright blade)
    figure(pose, offset, ghost=ghost_mat(col, 0.7, min(.45, .14 * alpha_strength)))


# ---------------------------------------------------------------------------------------------- the 20 moves
def mv_tidal_crescent(rng):
    world((0.01, 0.025, 0.06), (0.02, 0.04, 0.07))
    figure("follow", rim=(0.3, 0.7, 1))
    # a rolling wave follows the cut: upright crescents stacked like a breaking wave, each curling over at
    # its head into a hooked tip (ukiyo-e wave), foam beads thrown off the crest
    c = Vector((0.4, 0, 1.3))
    for k, (R, yoff, a0, a1) in enumerate(((1.75, 0, -.9, 2.5), (1.45, -.25, -.6, 2.6), (2.05, .25, -1.1, 2.2))):
        n = Vector((0, -1, .25 - .1 * k))
        layered_crescent(c + Vector((0, yoff, 0)), n, (1, 0, 0), R, a0, a1, .3 - .05 * k,
                         (0.88, 0.97, 1), (0.1, 0.5, 1.0), (0.04, 0.2, 0.6), lift=.0)
        # hooked crest: a small reverse crescent at the head
        hd = Vector((math.cos(a1), 0, math.sin(a1)))
        head = c + Vector((0, yoff, 0)) + hd * R
        layered_crescent(head + hd * -.35, n, -hd, .35, -.3, 2.4, .12, (0.9, 0.98, 1), (0.15, 0.6, 1), (0.05, 0.25, 0.7))
    for i in range(36):
        a = rng.uniform(1.2, 2.8)
        p = c + Vector((math.cos(a), rng.uniform(-.4, .4), math.sin(a))) * rng.uniform(1.9, 2.5)
        orb(p, rng.uniform(.025, .06), emit((0.85, 0.95, 1), 6), 8)
    point_light((1.2, -1, 1.6), (0.3, 0.6, 1), 500)


def mv_thunderclap_dash(rng):
    world((0.02, 0.02, 0.04), (0.03, 0.03, 0.05))
    figure("sheathe", (3.0, 0, 0), rim=(1, .9, .3))
    # the dash already happened: a burnt straight streak from where they stood, zigzag bolts along it
    layered_ribbon([(-2.2, 0, 1.1), (-1.0, 0, 1.12), (2.8, 0, 1.15)], .12, (1, 1, .85), (1, .8, .15), (.9, .4, .05), w1=.2)
    for i in range(6):
        x = -2 + i * .9
        bolt((x, 0, 1.1), (x + .9, rng.uniform(-.3, .3), 1.1 + rng.uniform(-.6, .6)), emit((1, 1, .9), 14), emit((1, .7, .1), 4), rng=rng)
    for i in range(3):
        afterimage("lunge", (-1.6 + i * 1.3, 0, 0), (1, .75, .2), 0.6 + i * .4)
    ground_crack((-2.0, 0, 0), 1.3, 7, emit((1, .6, .1), 5), rng)
    point_light((1, -1, 1.5), (1, .8, .3), 600)


def mv_blazing_arc(rng):
    world((0.05, 0.015, 0.01), (0.05, 0.02, 0.02))
    figure("overhead", rim=(1, .5, .2))
    # a full vertical wheel of flame: crescent body with flame tongues licking off its outer edge
    layered_crescent((.6, 0, 1.6), (0, -1, 0), (1, 0, 0), 1.6, -1.2, 4.4, .35, (1, .97, .8), (1, .45, .08), (.8, .12, .05))
    for i in range(26):
        a = -1.2 + 5.6 * i / 26
        d = Vector((math.cos(a), 0, math.sin(a)))
        base = Vector((.6, 0, 1.6)) + d * 1.62
        tip = base + d * rng.uniform(.25, .6) + Vector((0, 0, rng.uniform(.1, .4)))
        ribbon([base, base.lerp(tip, .5) + Vector((rng.uniform(-.1, .1), 0, 0)), tip], .2, .0, emit((1, .55, .1), 5))
    for i in range(25):
        orb(Vector((rng.uniform(-1, 2.4), rng.uniform(-.5, .5), rng.uniform(.2, 3.4))), rng.uniform(.02, .05), emit((1, .7, .2), 10), 6)
    point_light((.6, -1.2, 1.6), (1, .5, .2), 700)


def mv_petal_storm(rng):
    world((0.04, 0.02, 0.05), (0.05, 0.03, 0.05))
    figure("spin", rim=(1, .6, .8))
    for i in range(3):
        pts = arc_pts((0, 0, .4 + i * .7), (0, 0, 1), (1, 0, 0), 1.2 + i * .25, i, i + 5.5, 60, rise=.6)
        layered_ribbon(pts, .16, (1, .95, .97), (1, .45, .7), (.55, .15, .45), w1=.02)
    for i in range(140):
        a = rng.uniform(0, 6.3); h = rng.uniform(.1, 2.8); r = rng.uniform(.9, 2.3)
        petal((math.cos(a) * r, math.sin(a) * r, h), rng.uniform(.05, .09), emit((1, .55 + rng.uniform(0, .3), .75), rng.uniform(2, 6)), rng)
    point_light((0, -1.5, 1.4), (1, .5, .8), 500)


def mv_moon_cross(rng):
    world((0.015, 0.015, 0.05), (0.02, 0.02, 0.05))
    figure("follow", (-.6, 0, 0), rim=(.7, .7, 1))
    c = Vector((1.7, 0, 1.4))
    slash_line(c + Vector((-1.5, 0, 1.4)), c + Vector((1.5, 0, -1.4)), .35, .42, (1, 1, 1), (.62, .55, 1), (.28, .18, .7))
    slash_line(c + Vector((-1.5, 0, -1.3)), c + Vector((1.5, 0, 1.3)), -.35, .42, (1, 1, 1), (.62, .55, 1), (.28, .18, .7))
    orb(c, .14, emit((1, 1, 1), 14))
    ring(c, (0, 1, 0), .5, .02, emit((.75, .7, 1), 5))
    for i in range(16):
        a = rng.uniform(0, 6.283)
        d = Vector((math.cos(a), 0, math.sin(a)))
        ribbon([c + d * .6, c + d * rng.uniform(1.0, 1.6)], .05, .0, emit((.85, .8, 1), 6))
    point_light(c + Vector((0, -1, 0)), (.7, .7, 1), 600)


def mv_pillar_slam(rng):
    world((0.035, 0.025, 0.02), (0.05, 0.04, 0.03))
    figure("overhead", (-.8, 0, 0), rim=(1, .8, .4), blade_col=(1, .85, .4))
    # the staff/greatsword comes down: a stone ring erupts outward, gold shock wave, debris
    c = Vector((1.2, 0, 0))
    for i in range(14):
        a = i / 14 * 6.283 + rng.uniform(-.1, .1)
        d = Vector((math.cos(a), math.sin(a), 0))
        spike(c + d * rng.uniform(1.0, 1.6), (d.x * .5, d.y * .5, 1), rng.uniform(.8, 1.6), rng.uniform(.15, .28), solid((.25, .2, .17), .9, (1, .7, .3)), sides=5)
    ring(c + Vector((0, 0, .1)), (0, 0, 1), 2.0, .07, emit((1, .8, .3), 8), .3)
    ring(c + Vector((0, 0, .08)), (0, 0, 1), 2.4, .2, emit((.8, .4, .1), 2), .15)
    layered_ribbon([c + Vector((0, 0, 3.2)), c + Vector((0, 0, .1))], .4, (1, 1, .9), (1, .75, .2), (.7, .3, .05))
    ground_crack(c, 2.2, 9, emit((1, .6, .2), 6), rng)
    for i in range(30):
        orb(c + Vector((rng.uniform(-2, 2), rng.uniform(-2, 2), rng.uniform(.2, 2.5))), rng.uniform(.04, .1), solid((.3, .25, .2), .9), 6)
    point_light(c + Vector((0, -1, 1)), (1, .7, .3), 800)


def mv_cloud_clones(rng):
    world((0.03, 0.035, 0.06), (0.04, 0.05, 0.07))
    figure("lunge", rim=(.6, .9, 1))
    # three clones burst out of wisps of cloud, each mid-strike on a different line
    for off, pose, col in (((1.6, 1.4, 0), "overhead", (.6, .85, 1)), ((2.4, -.9, 0), "follow", (.8, .7, 1)), ((-1.2, -1.2, 0), "lunge", (.6, 1, .9))):
        afterimage(pose, off, col, 1.4)
        for k in range(10):
            orb(Vector(off) + Vector((rng.uniform(-.7, .7), rng.uniform(-.5, .5), rng.uniform(.0, .45))), rng.uniform(.18, .34), emit((.55, .65, .85), .5), 16)
    point_light((1, -1, 1.6), (.6, .8, 1), 400)


def mv_spin_vortex(rng):
    world((0.02, 0.04, 0.04), (0.03, 0.05, 0.05))
    figure("spin", rim=(.4, 1, .8))
    for i in range(5):
        pts = arc_pts((0, 0, .2 + i * .55), (0, 0, 1), (1, 0, 0), 1.0 + i * .2, i * 1.1, i * 1.1 + 5.6, 60, rise=.25)
        layered_ribbon(pts, .22 - .02 * i, (.9, 1, .95), (.3, .95, .7), (.05, .4, .4), w1=.0, taper=1.4)
    ring((0, 0, .05), (0, 0, 1), 1.8, .05, emit((.4, 1, .8), 6), .3)
    for i in range(40):
        a = rng.uniform(0, 6.3); r = rng.uniform(1.2, 2.2)
        ribbon([(math.cos(a) * r, math.sin(a) * r, h) for h in (rng.uniform(.1, 2), )] + [(math.cos(a + .4) * r, math.sin(a + .4) * r, rng.uniform(.1, 2.5))], .04, .0, emit((.7, 1, .9), 6))
    point_light((0, -1.6, 1.3), (.4, 1, .8), 500)


def mv_elemental_burst(rng):
    world((0.025, 0.02, 0.05), (0.03, 0.03, 0.06))
    figure("overhead", rim=(.8, .6, 1))
    # a burst dome: rune circle on the ground, rising pillar of light, dome shell of hexes
    c = Vector((0, 0, 0))
    for R, w, s in ((2.4, .04, 8), (2.1, .02, 6), (1.2, .03, 8)):
        ring(c + Vector((0, 0, .03)), (0, 0, 1), R, w, emit((.8, .6, 1), s), .2)
    for i in range(12):
        a = i / 12 * 6.283
        p = c + Vector((math.cos(a) * 1.65, math.sin(a) * 1.65, .04))
        spike(p, (0, 0, 1), .01, .12, emit((1, .9, 1), 10), sides=3)
        ribbon([p, p + Vector((math.cos(a + .5) * .3, math.sin(a + .5) * .3, 0))], .06, .06, emit((.9, .7, 1), 8), side=(0, 0, 1))
    layered_ribbon([c + Vector((0, 0, 0)), c + Vector((0, 0, 4.5))], .9, (1, .95, 1), (.7, .45, 1), (.3, .15, .6), w1=.2)
    for i in range(36):
        a = rng.uniform(0, 6.283); e = rng.uniform(.1, 1.3)
        d = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e), math.sin(e)))
        shard(c + d * 2.2, d, .3, emit((.75, .55, 1), 3), rng)
    point_light((0, -1.2, 2), (.7, .5, 1), 700)


def mv_rising_dragon(rng):
    world((0.04, 0.01, 0.02), (0.05, 0.02, 0.03))
    figure("air", (0, 0, -.6), rim=(1, .3, .3), blade_col=(1, .8, .7))
    # a double helix spirals up with the uppercut: a dragon's body in two colours
    for ph, col in ((0, ((1, .9, .8), (1, .25, .15), (.5, .05, .1))), (math.pi, ((1, .95, .8), (1, .65, .15), (.6, .2, .05)))):
        pts = [Vector((.5 + math.cos(ph + t * 2.2) * .6, math.sin(ph + t * 2.2) * .6, t * 1.0)) for t in [i / 12 for i in range(0, 48)]]
        layered_ribbon(pts, .26, *col, w1=.05, taper=.8)
    spike((.5, 0, 3.9), (0, 0, 1), .6, .25, emit((1, .9, .7), 12))
    ring((.5, 0, .05), (0, 0, 1), 1.3, .06, emit((1, .4, .2), 6), .3)
    point_light((.5, -1.2, 2), (1, .4, .2), 700)


def mv_iaido(rng):
    world((0.01, 0.01, 0.02), (0.02, 0.02, 0.03))
    figure("sheathe", (2.6, 0, 0), rim=(1, 1, 1))
    # one perfect hairline across the whole frame, then the cuts open late in a scatter of thin lines
    ribbon([(-3.5, 0, 1.25), (4.5, 0, 1.3)], .03, .03, emit((1, 1, 1), 25))
    ribbon([(-3.5, 0, 1.25), (4.5, 0, 1.3)], .18, .1, emit((.6, .75, 1), 2))
    for i in range(9):
        c = Vector((rng.uniform(-2.8, 1.5), 0, rng.uniform(.6, 2.0)))
        a = rng.uniform(-1, 1)
        d = Vector((math.cos(a), 0, math.sin(a))) * rng.uniform(.4, .9)
        ribbon([c - d, c + d], .05, .0, emit((1, 1, 1), 14))
        ribbon([c - d, c + d], .2, .0, emit((.5, .6, 1), 1.5))
    for i in range(20):
        orb((rng.uniform(-2.8, 2), rng.uniform(-.3, .3), rng.uniform(.6, 2)), .02, emit((1, 1, 1), 10), 6)
    point_light((0, -1, 1.3), (.8, .9, 1), 300)


def mv_shadow_rift(rng):
    world((0.015, 0.005, 0.03), (0.02, 0.01, 0.035))
    figure("follow", (-.8, 0, 0), rim=(.7, .3, 1))
    # space tears open along the slash: black core, violet burning edges, motes sucked inward
    c = Vector((1.3, 0, 1.4))
    pts = [c + Vector((-1.8 + 3.6 * t, 0, math.sin(t * 7) * .12 + (t - .5) * 1.4)) for t in [i / 30 for i in range(31)]]
    ribbon(pts, .9, .1, emit((.6, .2, 1), 3), taper_pow=.5)
    ribbon(pts, .55, .05, solid((0, 0, 0), 1), taper_pow=.5)
    for p in pts[::3]:
        bolt(p, p + Vector((rng.uniform(-.6, .6), 0, rng.uniform(-.8, .8))), emit((1, .7, 1), 10), emit((.5, .1, .9), 3), segs=5, jit=.12, w=.03, rng=rng)
    for i in range(40):
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        p = c + d * rng.uniform(1.2, 2.4)
        ribbon([p, p.lerp(c, .2)], .05, .0, emit((.8, .5, 1), 6))
    point_light(c + Vector((0, -1, 0)), (.6, .2, 1), 500)


def mv_frost_bloom(rng):
    world((0.02, 0.035, 0.06), (0.06, 0.08, 0.1))
    figure("plunge", (0, 0, -1.3), rim=(.6, .9, 1), blade_col=(.8, .95, 1))
    # the blade bites the ground and a flower of ice grows outward: tall crystals, frost lace on the floor
    c = Vector((.1, 0, 0))
    for i in range(22):
        a = i / 22 * 6.283 + rng.uniform(-.1, .1)
        r = rng.uniform(.6, 2.4)
        d = Vector((math.cos(a) * .5, math.sin(a) * .5, 1)).normalized()
        L = (2.6 - r) * rng.uniform(.6, 1.0) + .3
        shard(c + Vector((math.cos(a) * r, math.sin(a) * r, 0)), d, L, solid((.25, .55, .85), .15, (.6, .9, 1)) if i % 3 else emit((.35, .7, 1), 1.4), rng)
    for i in range(8):
        a = i / 8 * 6.283
        ribbon(arc_pts(c + Vector((0, 0, .02)), (0, 0, 1), (1, 0, 0), .8 + i * .2, a, a + 1.2, 12), .05, .0, emit((.8, .95, 1), 8), side=None)
    ring(c + Vector((0, 0, .03)), (0, 0, 1), 2.6, .04, emit((.7, .9, 1), 6), .2)
    point_light((0, -1.4, 1.4), (.6, .85, 1), 600)


def mv_wind_volley(rng):
    world((0.02, 0.04, 0.035), (0.03, 0.06, 0.05))
    figure("follow", (-1.6, 0, 0), rim=(.5, 1, .7))
    # three flying crescents chase a target down the field, each leaving wind streaks
    for k in range(3):
        x = -.2 + k * 1.7
        layered_crescent((x, 0, 1.2 + .25 * (k % 2)), (.55, -1, .1), (0, 0, 1), .9 - .1 * k, -1.4, 1.4, .22,
                         (.95, 1, .95), (.35, 1, .6), (.1, .45, .35))
        for s in range(4):
            z = 1.2 + .25 * (k % 2) + (s - 1.5) * .3
            ribbon([(x - 1.4, 0, z), (x - .1, 0, z)], .0, .05, emit((.6, 1, .8), 5))
    point_light((1.2, -1, 1.3), (.4, 1, .6), 500)


def mv_meteor_plunge(rng):
    world((0.04, 0.02, 0.015), (0.05, 0.03, 0.02))
    figure("plunge", (.4, 0, .4), rim=(1, .6, .2))
    # dropping out of the sky: a fire trail behind, then the crater ring and a shock dome on the ground
    c = Vector((.5, 0, 0))
    layered_ribbon([(-1.8, 0, 5.5), (-.6, 0, 3.6), (.4, 0, 2.4)], .9, (1, .95, .8), (1, .5, .1), (.6, .15, .05), w1=.35, taper=.6)
    ring(c + Vector((0, 0, .06)), (0, 0, 1), 1.6, .1, emit((1, .6, .15), 8), .25)
    ring(c + Vector((0, 0, .3)), (0, 0, 1), 2.4, .3, emit((1, .35, .05), 1.5), .2)
    ground_crack(c, 2.6, 10, emit((1, .45, .1), 7), rng)
    for i in range(24):
        a = rng.uniform(0, 6.283)
        p = c + Vector((math.cos(a) * rng.uniform(.6, 2), math.sin(a) * rng.uniform(.6, 2), rng.uniform(.1, 1.6)))
        orb(p, rng.uniform(.05, .12), solid((.25, .15, .1), .9, (1, .5, .1)), 6)
    point_light(c + Vector((0, -1.2, .8)), (1, .5, .15), 900)


def mv_thousand_cuts(rng):
    world((0.03, 0.01, 0.03), (0.04, 0.02, 0.04))
    figure("sheathe", (-1.6, 0, 0), rim=(1, .4, .6))
    # a target is caught in a sphere of slashes that all land at once
    c = Vector((1.4, 0, 1.3))
    for i in range(34):
        d = Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1))).normalized()
        e = d.cross(Vector((rng.uniform(-1, 1), rng.uniform(-1, 1), rng.uniform(-1, 1)))).normalized()
        L = rng.uniform(.6, 1.3)
        p = c + d * rng.uniform(0, .6)
        ribbon([p - e * L, p + e * L], .06, .0, emit((1, .9, .95), 14))
        ribbon([p - e * L, p + e * L], .22, .0, emit((1, .3, .5), 2))
    orb(c, .35, emit((1, .95, 1), 6))
    ring(c, (0, -1, 0), 1.5, .02, emit((1, .5, .7), 6))
    point_light(c + Vector((0, -1, 0)), (1, .4, .6), 500)


def mv_sun_halo(rng):
    world((0.05, 0.035, 0.015), (0.06, 0.045, 0.02))
    figure("overhead", rim=(1, .85, .4), blade_col=(1, .95, .7))
    # a halo wheel behind the swordsman, rays fanning out, the blade raised into it
    c = Vector((-.2, .6, 1.9))
    ring(c, (0, -1, 0), 1.5, .06, emit((1, .85, .4), 10))
    ring(c, (0, -1, 0), 1.75, .025, emit((1, .95, .7), 12))
    for i in range(24):
        a = i / 24 * 6.283
        d = Vector((math.cos(a), 0, math.sin(a)))
        L = 2.4 if i % 2 == 0 else 1.9
        ribbon([c + d * 1.85, c + d * L], .12, .0, emit((1, .8, .35), 5))
    for i in range(8):
        a = i / 8 * 6.283
        spike(c + Vector((math.cos(a), 0, math.sin(a))) * 1.5, (math.cos(a), 0, math.sin(a)), .35, .1, emit((1, .95, .8), 10), sides=4)
    point_light((0, -1, 2), (1, .8, .4), 600)


def mv_ink_sweep(rng):
    world((0.09, 0.085, 0.075), (0.12, 0.11, 0.1))
    figure("follow", rim=(.2, .2, .2), blade_col=(.1, .1, .1))
    # sumi-e: a black ink stroke with dry-brush gaps, a red accent seal, ink splatter
    ink = solid((0.01, 0.01, 0.012), .9)
    for k in range(5):
        crescent((.3, -.05 * k, 1.3 + .04 * k), (0, -.3, 1), (-1, 0, 0), 1.9 - .05 * k, -.3 + .05 * k, 3.3 - .2 * k, .16 + .02 * (k % 2), ink)
    crescent((.3, -.3, 1.3), (0, -.3, 1), (-1, 0, 0), 1.75, 2.6, 3.2, .1, emit((.85, .08, .05), 3))
    for i in range(30):
        a = rng.uniform(-.3, 3.3)
        p = Vector((.3, 0, 1.3)) + Vector((-math.cos(a), math.sin(a) * .3, math.sin(a))) * rng.uniform(1.9, 2.7)
        orb(p, rng.uniform(.02, .08), ink, 6)
    point_light((0, -1, 2), (1, .95, .9), 200)


def mv_lightning_pierce(rng):
    world((0.015, 0.02, 0.05), (0.02, 0.025, 0.06))
    figure("lunge", (-1.2, 0, 0), rim=(.5, .7, 1))
    # a thrust that becomes a lance of lightning: rings pop along it, branches crawl off
    a, b = Vector((-.2, 0, 1.3)), Vector((4.5, 0, 1.3))
    layered_ribbon([a, b], .3, (1, 1, 1), (.4, .6, 1), (.15, .2, .7), w1=.05)
    for i in range(5):
        p = a.lerp(b, .15 + i * .18)
        ring(p, (1, 0, 0), .45 - i * .05, .025, emit((.7, .85, 1), 10))
    for i in range(7):
        p = a.lerp(b, rng.uniform(.1, .9))
        bolt(p, p + Vector((rng.uniform(-.3, .6), rng.uniform(-.4, .4), rng.uniform(-1, 1))), emit((1, 1, 1), 12), emit((.4, .55, 1), 4), segs=6, jit=.15, w=.04, rng=rng)
    point_light((1.5, -1, 1.3), (.5, .7, 1), 600)


def mv_starfall(rng):
    world((0.01, 0.012, 0.035), (0.02, 0.02, 0.045))
    figure("overhead", (-1.4, 0, 0), rim=(.8, .8, 1), blade_col=(1, 1, .9))
    # the blade is raised and stars rain down in streaks, each landing in a small ring
    for i in range(9):
        x, y = rng.uniform(-.2, 3.4), rng.uniform(-1.2, 1.2)
        h = rng.uniform(.6, 3.5)
        layered_ribbon([(x - 1.0, y, h + 2.0), (x, y, h)], .12, (1, 1, .95), (.75, .8, 1), (.3, .3, .8), w1=.02 if h > .7 else .2)
        spike((x, y, h), (0, 0, 1), .01, .12, emit((1, 1, .9), 15), sides=4)
        if h < 1.2:
            ring((x, y, .04), (0, 0, 1), .45, .03, emit((.8, .85, 1), 8), .3)
    for i in range(40):
        orb((rng.uniform(-2, 4), rng.uniform(-2, 2), rng.uniform(2, 5)), .02, emit((1, 1, 1), 8), 6)
    point_light((1.5, -1, 1.6), (.75, .8, 1), 400)


MOVES = [
    ("Tidal Crescent", mv_tidal_crescent),
    ("Thunderclap Dash", mv_thunderclap_dash),
    ("Blazing Wheel", mv_blazing_arc),
    ("Petal Storm", mv_petal_storm),
    ("Moon Cross", mv_moon_cross),
    ("Pillar Slam", mv_pillar_slam),
    ("Cloud Clones", mv_cloud_clones),
    ("Gale Vortex", mv_spin_vortex),
    ("Rune Burst", mv_elemental_burst),
    ("Rising Dragon", mv_rising_dragon),
    ("Hairline Iaido", mv_iaido),
    ("Shadow Rift", mv_shadow_rift),
    ("Frost Bloom", mv_frost_bloom),
    ("Wind Volley", mv_wind_volley),
    ("Meteor Plunge", mv_meteor_plunge),
    ("Thousand Cuts", mv_thousand_cuts),
    ("Sun Halo", mv_sun_halo),
    ("Ink Sweep", mv_ink_sweep),
    ("Lightning Pierce", mv_lightning_pierce),
    ("Starfall", mv_starfall),
]

if __name__ == "__main__":
    scene_setup()
    for i, (name, fn) in enumerate(MOVES):
        if ONLY is not None and i != ONLY:
            continue
        clear_scene()
        fn(random.Random(100 + i))
        bpy.context.scene.render.filepath = os.path.join(OUT, f"{i:02d}.png")
        bpy.ops.render.render(write_still=True)
        print("rendered", i, name)
