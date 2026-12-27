"""Midnight Drake, remade for the new island: a moon dragon curled up asleep on the spring mesa.

A navy-indigo dragon curled like a sleeping cat: the body loops round, the head rests on its crossed forepaws,
eyes closed in two soft anime arcs, pearl horns swept back, a lilac mane along the neck and spine with small
glowing moon crystals, wings folded along its back, and the tail wrapped round to the front with a fluffy tip.
A crescent moon glows on its brow. One Body piece in the Root frame (it only breathes, client-side).

Writes Meshes/DrakeBody*.luau (+DrakeBodyGlow) and tools/moonveil2/DrakeBoxes.luau (collision boxes, Root frame).

    blender -b -P tools/blender/mob_drake.py -- <outdir> [render] [export <meshdir> <boxfile>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K
from nimcast import ball, petal

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
boxfile = args[args.index("export") + 2] if "export" in args else None
N.reset()

NAVY = N.rgb(70, 80, 156)
NAVY_SH = N.rgb(30, 30, 84)
BELLY = N.rgb(206, 214, 244)
BELLY_SH = N.rgb(120, 124, 186)
MANE = N.rgb(200, 176, 240)
MANE_SH = N.rgb(118, 92, 180)
PEARL = N.rgb(250, 244, 230)
PEARL_SH = N.rgb(186, 170, 196)
GOLD = N.rgb(255, 214, 140)
MEMB = N.rgb(150, 116, 214)
MEMB_SH = N.rgb(76, 54, 150)
MEMB_LT = N.rgb(226, 190, 250)
INK = N.rgb(24, 20, 50)
RIM = N.rgb(190, 214, 255)
ROOT_Z = 2.4  # the Root part's centre above the ground (Blender z)


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def hide(p, n, ao, fi):
    """Navy scales on the back, pearl belly where it faces down/inward, a moonlit top."""
    under = max(0.0, -n.z * 1.3 + 0.05)
    under = max(under, min(1.0, (0.75 - p.z) / 0.35) * 0.9) if p.z < 0.75 else under
    base = N.mix(NAVY, BELLY, min(1.0, under) ** 1.4)
    sh = N.mix(NAVY_SH, BELLY_SH, min(1.0, under) ** 1.4)
    if n.z > 0.2:
        base = N.mix(base, N.rgb(110, 124, 210), (n.z - 0.2) * 0.5)
    # scale hints: soft darker scallops on the back
    sc = noise.noise(p * 3.2)
    if n.z > -0.1 and sc > 0.28:
        base = N.mix(base, NAVY_SH, 0.25)
    c = K.cel(base, sh, n, ao, rim=RIM)
    # tiny star freckles on the back (midnight drake)
    if n.z > 0.35 and noise.noise(p * 9.0 + Vector((7, 3, 1))) > 0.55:
        c = N.mix(c, N.rgb(236, 240, 255), 0.85)
    return c


def tuft(base, d, L, w, col=(MANE, MANE_SH), bend=Vector((0, 0, 0)), name="tuft"):
    d = Vector(d).normalized()
    # Follow the ridge with a full root, rising crest and wind-swept tip.
    lift = Vector((0,0,1))
    arc = (lift - d*d.z) * L
    sway = math.sin(base.y*5.1+base.x*3.4+base.z*2)
    sweep = Vector((sway*.13,0,0))*L
    pts = K.bez(base-d*w*.56, base+d*L*.33+arc*.32, base+d*L*.83+arc*.24+bend*.4+sweep, base+d*L*1.15+bend-arc*.12+sweep, n=8)
    ob = K.tube(pts, lambda t: w*(1.14+.22*math.sin(t*5.6))*(1-t**1.65)**.84+.003, sides=7,flat=.77,name=name)
    def silk(p,n,ao,fi):
        t=max(0,min(1,(p-base).dot(d)/L))
        tint=N.mix(col[0],N.rgb(235,235,255),.44*t**2)
        return K.cel(N.mix(col[1],tint,.42+.58*t),col[1],n,ao,rim=RIM)
    return K.paint(ob,silk,occlusion=False)


A, B = 4.0, 3.4  # the curl: an ellipse in plan


def spine(th):
    """The body's centre line: th = 0 at the chest (front), going round clockwise (seen from above)."""
    return Vector((A * math.sin(th), B * math.cos(th), 0.0))


def radius(th):
    if th < 0.4:
        return 1.1 + 0.45 * th / 0.4
    if th < 2.6:
        return 1.55 + 0.12 * math.sin((th - 0.4) / 2.2 * math.pi)
    if th < 3.5:
        return 1.55 - 0.4 * (th - 2.6) / 0.9
    return max(0.16, 1.15 - 1.0 * (th - 3.5) / 2.3)


boxes = []
out, gl = [], []

# body: a skinned loop from the chest round to the hips
ths = [i * 3.5 / 9 for i in range(10)]
# One uninterrupted hide from shoulder through tail. Fit rings to the ellipse.
verts, faces = [], []
steps, sides = 76, 24
for j in range(steps+1):
    t = 5.85*j/steps
    along = max(0,(t-3.5)/2.35)
    center = spine(t)*(1-.06*along**2)
    side = Vector((math.sin(t),math.cos(t),0))
    rib = math.exp(-((t-.87)/.53)**2)
    hip = math.exp(-((t-2.92)/.44)**2)
    waist = math.exp(-((t-2.15)/.43)**2)
    r = radius(t)
    for i in range(sides):
        a = i*2*math.pi/sides
        width = r*(1+.045*rib+.07*hip-.12*waist)
        z = .82*r*(1+math.cos(a))*(1+.035*rib+.05*hip-.075*waist)
        verts.append(center+side*width*math.sin(a)+Vector((0,0,z)))
        if j:
            q = j*sides+i
            k = j*sides+(i+1)%sides
            faces.append((q-sides,q,k,k-sides))
faces.extend([tuple(range(sides)),tuple(reversed(range(steps*sides,(steps+1)*sides)))])
mesh = bpy.data.meshes.new('Continuous hide')
mesh.from_pydata(verts,[],faces)
mesh.update()
body = bpy.data.objects.new('body',mesh)
bpy.context.collection.objects.link(body)
for poly in mesh.polygons: poly.use_smooth=True
out.append(K.paint(body, hide, dist=0.8, rays=8))
for t in ths[:-1]:
    c = spine(t + 0.19)
    r = radius(t + 0.19)
    boxes.append((c - Vector((r * 0.95, r * 0.95, 0)), c + Vector((r * 0.95, r * 0.95, r * 1.55))))

# tail: wraps on round to the front, tapering, with a fluffy mane tip by the head
tpts = [spine(3.5 + 2.35 * i / 12) * (1 - 0.06 * i / 12) + Vector((0, 0, radius(3.5 + 2.35 * i / 12) * 0.75)) for i in range(13)]
for i in range(0, 12, 3):
    c = tpts[i + 1]
    r = radius(3.5 + 2.35 * (i + 1) / 12)
    boxes.append((c - Vector((r, r, c.z)), c + Vector((r, r, r * 0.8))))
tip = tpts[-1]
dtip = (tpts[-1] - tpts[-2]).normalized()
for k in range(9):
    a = 2 * math.pi * k / 9
    side = dtip.cross(Vector((0, 0, 1))).normalized()
    up = side.cross(dtip)
    off = side * math.cos(a) + up * math.sin(a) * 0.8
    out.append(tuft(tip - dtip * 0.2 + off * 0.12, dtip + off * 0.55, 1.0, 0.24, name="tailtip"))

# dorsal mane along the neck and back, with small glowing moon crystals between
rng = random.Random(3)
for i in range(16):
    t = 0.15 + 3.4 * i / 15
    c = spine(t)
    r = radius(t)
    top = c + Vector((0, 0, r * 0.82 + r * 0.8))
    outward = Vector((math.sin(t), math.cos(t), 0)).normalized()
    back = Vector((math.cos(t), -math.sin(t), 0))  # the direction the loop runs (toward the tail)
    out.append(tuft(top - Vector((0, 0, 0.15)), back * 0.9 + Vector((0, 0, 0.8)) + outward * rng.uniform(-0.3, 0.3), 1.25 - 0.45 * (t / 3.5), 0.3,
                    bend=Vector((0, 0, -0.15)), name="mane"))
    if i % 3 == 1:
        gl.append(K.crystal(top - Vector((0, 0, 0.1)), Vector((0, 0, 1)) + back * 0.4, 0.55, 0.11, sides=5, name="moonspine", seed=i))

# folded wings: a membrane draped down each flank from beside the mane, the trailing edge scalloped between
# finger bones, like a sleeping bat-winged dragon tucked in
for s, (t0, t1) in ((1, (0.5, 2.3)), (-1, (0.6, 2.1))):
    NV, NU = 43, 10
    rows = []
    tops, tipsv = [], []
    for j in range(NV):
        v = j / (NV - 1)
        t = t0 + (t1 - t0) * v
        c = spine(t)
        r = radius(t)
        outward = Vector((math.sin(t), math.cos(t), 0)).normalized()
        w = math.sin(math.pi * v) ** 0.55
        scal = abs(math.cos(v * math.pi * 3.5)) ** 0.7  # 1 at the finger tips, 0 between them
        amax = 0.32 + w * (1.0 + 0.32 * scal)
        row = []
        for i in range(NU):
            u = i / (NU - 1)
            ang = 0.32 + (amax - 0.32) * u
            off = .082 + .055*u + .075*math.sin(u*math.pi)*scal
            row.append(c + outward * s * math.sin(ang) * (r + off) + Vector((0, 0, r * 0.82 + math.cos(ang) * (r * 0.82 + off))))
        rows.append(row)
        tops.append(row[0])
        tipsv.append((scal, row[-1]))
    wing = K.sheet(rows, name="wing", thick=0.05)

    def wcol(p, n, ao, fi):
        lt = N.mix(MEMB, MEMB_LT, max(0.0, n.z) * 0.6)
        return K.cel(lt, MEMB_SH, n, max(ao, 0.75), edge=0.2, rim=RIM)
    out.append(K.paint(wing, wcol, occlusion=False))
    # the arm bone along the top, a pearl claw at the wrist and finger bones fanning to the scallop tips
    out.append(K.paint(K.tube(tops, lambda t: 0.16 * math.sin(math.pi * min(1, 0.15 + t)) + 0.05, sides=8, name="wingarm"),
                       cel(NAVY, NAVY_SH), occlusion=False))
    wrist = tops[8]
    out.append(K.paint(K.tube(K.bez(wrist, wrist + Vector((0, 0, 0.25)), wrist + Vector((0, 0, 0.42)) - (tops[5] - tops[3]) * 0.4,
                                    wrist + Vector((0, 0, 0.45)) - (tops[5] - tops[3]) * 0.9, n=6),
                              lambda t: 0.09 * (1 - t) + 0.01, sides=6, name="wingclaw"), cel(PEARL, PEARL_SH), occlusion=False))
    for vk in (1 / 3.5, 2 / 3.5, 3 / 3.5):
        j = round(vk * (NV - 1))
        fp = []
        for h in range(19):
            u = h/18
            a = 8+(j-8)*u**.8
            b = (NU-1)*u
            ia, ib = min(NV-2,int(a)),min(NU-2,int(b))
            def sample(k):
                return rows[k][ib].lerp(rows[k][ib+1],b-ib)
            fp.append(sample(ia).lerp(sample(ia+1),a-ia))
        out.append(K.paint(K.tube(fp, lambda t:.097*(1-t)+.038,sides=7,name="finger"),cel(NAVY,NAVY_SH),occlusion=False))
    out.append(K.paint(K.tube([row[-1] for row in rows],lambda t:.027+.014*math.sin(t*math.pi),sides=6,name="hem"),cel(PEARL,PEARL_SH),occlusion=False))

# Layer short, swept guard scales over the hips, narrowing at the tail.
for i in range(14):
    t = 2.45+i*.19
    r = radius(t)
    d = Vector((math.cos(t),-math.sin(t),0))
    side = Vector((math.sin(t),math.cos(t),0))
    for sign in (-1,1):
        base = spine(t)* (1-.06*(max(0,t-3.5)/2.35)**2)+side*sign*.47*r+Vector((0,0,r*1.45))
        out.append(tuft(base,d+side*sign*.22+Vector((0,0,.24)),.65*r,.19*r,(NAVY,MANE_SH),bend=Vector((0,0,-.12*r)),name='mantle'))

# neck and head: from the chest the neck curves in and down so the head rests on the paws at the front
chest = spine(0.0) + Vector((0, 0, 1.2))
hc = Vector((-1.3, 4.9, 1.05))  # the head's centre
neck = K.skin([spine(0.25) + Vector((0, 0, 1.5)), chest + Vector((0, 0.6, 0.2)), Vector((-0.6, 4.6, 1.2)), hc + Vector((0.5, -0.3, 0.1))],
              [(0, 1), (1, 2), (2, 3)], [(1.5, 1.3), (1.25, 1.1), (0.95, 0.85), (0.8, 0.75)], subdiv=2, name="neck", smooth=2)
out.append(K.paint(neck, hide, dist=0.5, rays=6))
fwd = Vector((-0.55, 0.83, 0)).normalized()  # the way the face points
side = fwd.cross(Vector((0, 0, 1))).normalized()  # to the head's right
skull = ball(hc, (1.0, 1.15, 0.78), name="skull", u=30, v=20)
skull.data.transform(Matrix.Translation(hc) @ Matrix.Rotation(math.atan2(-fwd.x, fwd.y), 4, 'Z') @ Matrix.Translation(-hc))
out.append(K.paint(skull, hide, dist=0.4, rays=6))
snout = K.skin([hc + fwd * 0.6, hc + fwd * 1.4 + Vector((0, 0, -0.12)), hc + fwd * 1.95 + Vector((0, 0, -0.2))], [(0, 1), (1, 2)],
               [(0.62, 0.5), (0.5, 0.4), (0.38, 0.3)], subdiv=2, name="snout", smooth=1)
out.append(K.paint(snout, hide, dist=0.3, rays=6))
boxes.append((hc - Vector((1.3, 1.3, hc.z)), hc + Vector((1.3, 1.3, 0.9))))
# nostrils and a small smile line
for s in (-1, 1):
    out.append(K.paint(ball(snout.closest_point_on_mesh(hc + fwd * 2.2 + side * s * 0.16 + Vector((0, 0, -0.05)))[1], (0.06, 0.06, 0.04), name="nostril", u=8, v=6), cel(INK, INK), occlusion=False))
def brow(q):
    ok, pt, normal, _ = skull.closest_point_on_mesh(q)
    assert ok
    return pt+normal*.006

# closed eyes: two soft arcs (sleeping), with lashes
for s in (-1, 1):
    ec = hc + fwd * 0.62 + side * s * 0.6 + Vector((0, 0, 0.32))
    arc = []
    for j in range(21):
        t = j/20
        a = .84-.49*t
        h = .305-.075*math.sin(t*math.pi)
        arc.append(brow(hc+side*s*a+fwd*(1.15*math.sqrt(1-a*a-(h/.78)**2))+Vector((0,0,h))))
    browline = [brow(q+Vector((0,0,.12))) for q in arc]
    out.append(K.paint(K.tube(browline,lambda t:.004+.025*math.sin(t*math.pi),sides=7,name="brow"),cel(MANE,MANE_SH),occlusion=False))
    out.append(K.paint(K.tube(arc, lambda t:.014+.031*math.sin(math.pi*t), sides=5, name="lid"), cel(INK, INK), occlusion=False))
    for k in range(3):
        b = arc[1+k*2]
        out.append(K.paint(K.tube([b, b + side * s * 0.12 + Vector((0, 0, 0.06))], lambda t: 0.02 * (1 - t) + 0.004, sides=4, name="lash"), cel(INK, INK), occlusion=False))
    # a soft blush under each eye
    fleck = [brow(hc + fwd*.74 + side*s*(.64+.28*k/10) + Vector((0,0,.062+.055*k/10))) for k in range(11)]
    out.append(K.paint(K.tube(fleck,lambda t:.006+.032*math.sin(math.pi*t),sides=6,name="blush"),
                       cel(N.rgb(230, 150, 200), N.rgb(170, 90, 150)), occlusion=False))
# horns: pearl, swept back, ridged
for s in (-1, 1):
    b = hc + side * s * 0.5 + Vector((0, 0, 0.6)) - fwd * 0.1
    hp = K.bez(b, b - fwd * 0.55 + Vector((0, 0, 0.32)) + side * s * 0.12, b - fwd * 1.35 + Vector((0, 0, 0.38)) + side * s * 0.28, b - fwd * 1.95 + Vector((0, 0, 0.12)) + side * s * 0.4, n=14)
    out.append(K.paint(K.tube(hp, lambda t: 0.22 * (1 - t) ** 0.9 + 0.015, sides=8, name="horn"),
                       lambda p, n, ao, fi: K.cel(N.mix(PEARL, GOLD, 0.25), PEARL_SH, n, ao, rim=RIM), occlusion=False))
    # fin-like ear frill
    out.append(petal(hc + side * s * 0.85 + Vector((0, 0, 0.2)), side * s - fwd * 0.6 + Vector((0, 0, 0.2)), Vector((0, 0, 1)), 0.8, 0.3,
                     cup=-0.2, curl=0.05, nu=5, nv=7, thick=0.03, col=(MANE, MANE_SH), edge=(PEARL, PEARL_SH), rim=RIM, name="frill", point=0.6))
# the brow crescent (glow)
cc = hc + fwd * 0.85 + Vector((0, 0, 0.66))
cres = [cc + side * 0.22 * math.sin(a) + fwd * 0.2 * math.cos(a) for a in [math.radians(-135 + 270 * i / 26) for i in range(27)]]
cres = [brow(q) for q in cres]
gl.append(K.tube(cres, lambda t: 0.034 * math.sin(math.pi * t) + 0.008, sides=5, name="crescent"))
# cheek and chin mane
for s in (-1, 1):
    for k in range(4):
        b = hc + side * s * 0.8 - fwd * (0.2 + 0.2 * k) + Vector((0, 0, -0.1 - 0.08 * k))
        out.append(tuft(b, side * s - fwd * 0.8 + Vector((0, 0, -0.2)), 0.6, 0.15, name="cheekmane"))
# forepaws crossed in front, the head resting on them
for s, base in ((1, Vector((0.9, 4.2, 0.35))), (-1, Vector((-0.4, 5.2, 0.3)))):
    leg = K.skin([spine(0.3 * s if s > 0 else 0.0) + Vector((0.3 * s, 0, 0.9)), base - fwd * 0.2], [(0, 1)], [(0.75, 0.7), (0.45, 0.4)], subdiv=2, name="foreleg")
    out.append(K.paint(leg, hide, dist=0.3, rays=6))
    pw = ball(base + fwd * 0.35, (0.5, 0.58, 0.32), name="paw", u=16, v=10)
    out.append(K.paint(pw, hide, occlusion=False))
    for k in (-1, 0, 1):
        cl = base + fwd * 0.82 + side * k * 0.2 + Vector((0, 0, -0.08))
        out.append(K.paint(K.tube(K.bez(cl, cl + fwd * 0.08, cl + fwd * 0.14 + Vector((0, 0, -0.05)), cl + fwd * 0.16 + Vector((0, 0, -0.14)), n=4),
                                  lambda t: 0.06 * (1 - t) + 0.008, sides=5, name="claw"), cel(PEARL, PEARL_SH), occlusion=False))
# hind leg: a haunch on the outside of the curl with a paw tucked forward
hh = spine(2.7)
out_ = Vector((math.sin(2.7), math.cos(2.7), 0))
tan_ = Vector((math.cos(2.7), -math.sin(2.7), 0))
hcen = hh + out_ * 0.85 + Vector((0, 0, 1.0))
# Tucked hock, shin and ankle. The upper thigh rolls into the flank.
hiproot = hh + out_*.74 + Vector((0,0,1.28))
ankle = hh + out_*1.45 - tan_*1.5 + Vector((0,0,.25))
haunch = K.skin([hiproot, hiproot+out_*.60-tan_*.35, hh+out_*1.68+tan_*.15+Vector((0,0,.63)), ankle+tan_*.8+out_*.26, ankle-tan_*.18],
                [(0,1),(1,2),(2,3),(3,4)],[(.83,.72),(.88,.78),(.56,.51),(.44,.33),(.31,.27)],subdiv=2,name="haunch",smooth=1)
out.append(K.paint(haunch, hide, dist=0.4, rays=6))
hp_ = hh + out_ * 1.45 - tan_ * 1.55 + Vector((0, 0, 0.25))
out.append(K.paint(ball(hp_, (0.42, 0.48, 0.25), name="hindpaw", u=16, v=10), hide, occlusion=False))
for k in (-1, 0, 1):
    toe = hp_ - tan_*.27 + out_*k*.185
    out.append(K.paint(ball(toe,(.21,.145,.17),name="toe",u=12,v=7),hide,occlusion=False))
    cl = hp_ - tan_ * 0.42 + out_ * k * 0.17 + Vector((0, 0, -0.05))
    out.append(K.paint(K.tube(K.bez(cl, cl - tan_ * 0.08, cl - tan_ * 0.13 + Vector((0, 0, -0.05)), cl - tan_ * 0.15 + Vector((0, 0, -0.13)), n=4),
                              lambda t: 0.05 * (1 - t) + 0.008, sides=5, name="hclaw"), cel(PEARL, PEARL_SH), occlusion=False))
boxes.append((hcen - Vector((1.1, 1.1, hcen.z)), hcen + Vector((1.1, 1.1, 0.9))))

# Compress the resting underside to a shared floor, including the paws.
for ob in out:
    mat = ob.matrix_world.copy()
    inv = mat.inverted()
    for v in ob.data.vertices:
        q = mat @ v.co
        if q.z < .14:
            q.z = .14*math.exp((q.z-.14)/.14)
            v.co = inv @ q
    ob.data.update()
print("parts", len(out), "tris", sum(K.tris(o) for o in out), "boxes", len(boxes))

if meshdir:
    # rest the lowest point (paws, belly) on the Root's bottom, sunk 0.1 into the grass
    zmin = min((o.matrix_world @ v.co).z for o in out for v in o.data.vertices)
    print("lowest point", round(zmin, 3))
    shift = Matrix.Translation((0, 0, -ROOT_Z - zmin - 0.1))
    for ob in out + gl:
        ob.matrix_world = shift @ ob.matrix_world
    tris = S._tris_of(out)
    CH = 8000
    for ci in range(0, len(tris), CH):
        nm = "DrakeBody" + ("" if ci == 0 else str(ci // CH + 1))
        v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
        print("piece", nm, v, "verts", t, "tris", size, "bytes")
    v, t, size = S._write_chunk(os.path.join(meshdir, "DrakeBodyGlow.luau"), "DrakeBodyGlow", S._tris_of(gl))
    print("glow DrakeBodyGlow", t, "tris")
    with open(boxfile, "w") as f:
        f.write("-- generated by tools/blender/mob_drake.py: the Midnight Drake's collision boxes in its Root frame\n")
        f.write("-- (centre x, y, z, size x, y, z; Roblox axes)\nreturn {\n")
        for lo, hi in boxes:
            c = (lo + hi) / 2
            sz = hi - lo
            # Blender (x, y, z) -> Roblox (x, z, -y), Root at ROOT_Z
            f.write("\t{ %.2f, %.2f, %.2f, %.2f, %.2f, %.2f },\n" % (c.x, c.z - ROOT_Z, -c.y, abs(sz.x), abs(sz.z), abs(sz.y)))
        f.write("}\n")
    for ob in out + gl:
        ob.matrix_world = shift.inverted() @ ob.matrix_world

if do_render:
    allp = list(out)
    bpy.ops.mesh.primitive_plane_add(size=60, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(120, 170, 120)))
    allp.append(g)
    c = Vector((0, 0.5, 1.6))
    views = [("front", c + Vector((-6, 16, 7)), c), ("side", c + Vector((17, 3, 6)), c), ("back", c + Vector((6, -16, 9)), c),
             ("face", c + Vector((-5.5, 9.5, 1.6)), Vector((-1.3, 4.9, 1.1)))]
    S.render_set(allp, {"moon": (gl, (0.75, 0.88, 1.0))}, outdir, "drake", views, size=(800, 600),
                 lights=[((5, 8, 9), (1.0, 0.96, 0.92), 3000, 3), ((-6, -4, 6), (0.6, 0.65, 1.0), 1400, 3),
                         ((0, 8, 2), (1.0, 0.85, 0.85), 500, 2)], world=0.55, lens=50)
