"""Midnight Drake, awake (Moonveil world boss): the moon dragon standing up to fight, built in pieces so it can move.

Same palette and style as the sleeping drake (mob_drake.py): navy scales with star freckles, a pearl belly, a lilac
mane with small glowing moon crystals, pearl horns, a crescent on the brow. Awake: open anime eyes with glowing
moon-blue irises, a hinged jaw with pearl fangs, wings half-raised (the rig spreads and beats them), a long tail in
two segments with a fluffy tip, and four legs on big clawed paws.

Pieces, each in its bone's frame (MobDress welds <Kind><Bone> to Bone<Bone>; Body rides the Root):
    Body, Neck, Head, Jaw, WingL, WingR, Tail, Tail2, LegFL, LegFR, LegBL, LegBR   (+ BodyGlow, HeadGlow)
Modelled at unit scale; the Studio rig (tools/moonveil2/DrakeBossRig.luau, written here) is scaled up in Studio.

    blender -b -P tools/blender/mob_drakeboss.py -- <outdir> [render] [export <meshdir> <rigfile>]
"""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(__file__))
import bpy, bmesh
from mathutils import Vector, Matrix, noise
import nimlib as N
import anime as S
import sculpt as K
from nimcast import ball, petal

args = N.args()
outdir = args[0]
do_render = "render" in args
meshdir = args[args.index("export") + 1] if "export" in args else None
rigfile = args[args.index("export") + 2] if "export" in args else None
N.reset()

KIND = "DrakeB"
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
MOUTH = N.rgb(200, 90, 140)
MOUTH_SH = N.rgb(110, 40, 90)
WHITE = N.rgb(250, 250, 255)

UP = Vector((0, 0, 1))


def cel(light, shadow, rim=RIM, edge=0.14):
    return lambda p, n, ao, fi: K.cel(light, shadow, n, ao, edge=edge, rim=rim)


def hide(p, n, ao, fi):
    """Navy scales on top and sides, pearl belly where the surface faces down, star freckles on the back."""
    under = min(1.0, max(0.0, -n.z * 1.4 - 0.1))
    base = N.mix(NAVY, BELLY, under ** 1.3)
    sh = N.mix(NAVY_SH, BELLY_SH, under ** 1.3)
    if n.z > 0.2:
        base = N.mix(base, N.rgb(110, 124, 210), (n.z - 0.2) * 0.5)
    if n.z > -0.1 and noise.noise(p * 3.2) > 0.28:
        base = N.mix(base, NAVY_SH, 0.25)
    c = K.cel(base, sh, n, ao, rim=RIM)
    if n.z > 0.35 and noise.noise(p * 9.0 + Vector((7, 3, 1))) > 0.55:
        c = N.mix(c, N.rgb(236, 240, 255), 0.85)
    return c


def tuft(base, d, L, w, col=(MANE, MANE_SH), bend=Vector((0, 0, 0)), name="tuft"):
    """A soft lock of mane: thick at the root, swelling, then curling to a fine tip (an anime hair clump)."""
    d = Vector(d).normalized()
    # Follow the ridge with a full root, rising crest and wind-swept tip.
    lift = Vector((0,0,1))
    arc = (lift - d*d.z) * L
    sway = math.sin(base.y*5.1+base.x*3.4+base.z*2)
    sweep = Vector((sway*.13,0,0))*L
    pts = K.bez(base-d*w*.56, base+d*L*.33+arc*.32, base+d*L*.83+arc*.24+bend*.4+sweep, base+d*L*1.15+bend-arc*.12+sweep, n=8)
    ob = K.tube(pts, lambda t: w*((.08+1.22*math.sin(t*math.pi)**.61))*(1-t**1.65)**.84+.003, sides=7,flat=.68,name=name)
    def silk(p,n,ao,fi):
        t=max(0,min(1,(p-base).dot(d)/L))
        tint=N.mix(col[0],N.rgb(235,235,255),.44*t**2)
        return K.cel(N.mix(col[1],tint,.42+.58*t),col[1],n,ao,rim=RIM)
    return K.paint(ob,silk,occlusion=False)


def claw(base, d, L, r):
    d = Vector(d).normalized()
    pts = K.bez(base, base + d * L * 0.4, base + d * L * 0.8 - UP * L * 0.15, base + d * L - UP * L * 0.45, n=5)
    return K.paint(K.tube(pts, lambda t: r * (1 - t) + 0.01, sides=6, name="claw"), cel(PEARL, PEARL_SH), occlusion=False)


# ---------------------------------------------------------------------------------------------------- the joints
# Blender coordinates, unit scale, ground at z = 0, the drake faces +y
P = {
    "Root": Vector((0, 0, 2.3)),
    "Neck": Vector((0, 1.9, 3.1)),
    "Head": Vector((0, 3.05, 5.0)),
    "Jaw": Vector((0, 3.55, 4.82)),
    "WingL": Vector((-0.8, 0.9, 3.45)),
    "WingR": Vector((0.8, 0.9, 3.45)),
    "Tail": Vector((0, -1.85, 2.35)),
    "Tail2": Vector((0, -4.6, 1.45)),
    "LegFL": Vector((-0.95, 1.15, 2.05)),
    "LegFR": Vector((0.95, 1.15, 2.05)),
    "LegBL": Vector((-1.0, -1.15, 2.0)),
    "LegBR": Vector((1.0, -1.15, 2.0)),
}
PARENT = {"Neck": "Root", "Head": "Neck", "Jaw": "Head", "WingL": "Root", "WingR": "Root", "Tail": "Root", "Tail2": "Tail",
          "LegFL": "Root", "LegFR": "Root", "LegBL": "Root", "LegBR": "Root"}
pieces = {k: [] for k in ["Body", "Neck", "Head", "Jaw", "WingL", "WingR", "Tail", "Tail2", "LegFL", "LegFR", "LegBL", "LegBR"]}
glows = {"Body": [], "Head": []}
rng = random.Random(7)

# ---------------------------------------------------------------------------------------------------- body
spine_pts = [Vector((0, 1.75, 2.7)), Vector((0, 0.7, 2.55)), Vector((0, -0.5, 2.45)), Vector((0, -1.75, 2.3))]
body = K.skin(spine_pts, [(0, 1), (1, 2), (2, 3)], [(1.3, 1.2), (1.45, 1.3), (1.4, 1.25), (1.15, 1.05)], subdiv=2, name="body", smooth=3)
pieces["Body"].append(K.paint(body, hide, dist=0.8, rays=8))
# Lateral overlapping shields echo the crescent on the brow.
for s in (-1,1):
    for row in range(2):
        for i in range(7):
            t=i/6
            b=Vector((s*(.91+.17*row),1.21-2.26*t-.18*row,3.09-.34*row-.17*t))
            pieces["Body"].append(tuft(b,Vector((s*.32,-1,-.21-.16*row)),.81+.14*math.sin(i),.21,(N.rgb(102,136,194),NAVY_SH),-UP*.19,"mantle"))
# dorsal mane and moon crystals along the back
for i in range(9):
    t = i / 8
    y = 1.6 - 3.3 * t
    top = Vector((0, y, 2.55 + 1.25 - 0.15 * t))
    pieces["Body"].append(tuft(top - UP * 0.34, Vector((rng.uniform(-0.25, 0.25), -0.9, 0.85)), 1.05 - 0.35 * t, 0.28, bend=-UP * 0.15, name="mane"))
    if i % 2 == 1:
        glows["Body"].append(K.crystal(top - UP * 0.32, UP + Vector((0, -0.35, 0)), 0.55, 0.11, sides=5, name="moonspine", seed=i))
# Taper the neck through the shoulder girdle. Each row shares its vertices all around.
npts=[P['Neck']+Vector((0,-.2,-.1)),Vector((0,2.45,3.9)),Vector((0,2.85,4.55)),P['Head']+Vector((0,.15,.05))]
bm=bmesh.new()
neckrows=[]
for i in range(33):
    t=i/32
    mid=Vector((0,1.21+1.87*t+.18*math.sin(math.pi*t),2.30+2.94*t))
    radius=1.20-.59*t+.072*math.cos(t*math.tau)-.37*(1-t)**12
    row=[]
    for j in range(40):
        a=j*math.tau/40
        v=Vector((math.sin(a),math.cos(a)*.91,-.46*math.cos(a)))
        ledge=.041*math.cos(14*math.pi*t+1.6*math.cos(a*3))*max(0,math.cos(a))**3
        row.append(bm.verts.new(mid+v*(radius+ledge)))
    if neckrows:
        for j in range(40):
            bm.faces.new((neckrows[-1][j-1],neckrows[-1][j],row[j],row[j-1]))
    neckrows.append(row)
bm.faces.new(neckrows[0])
bm.faces.new(neckrows[-1])
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
neck=N.obj_from_bmesh(bm,"throat")
for f in neck.data.polygons:f.use_smooth=True
def gorget(p,n,ao,fi):
    if n.y>.34 and abs(p.x)<.74-.095*(p.z-2.5):
        wave=.5+.5*math.cos((p.z+.47*p.y)*12-4*p.x*p.x)
        return K.cel(N.mix(N.rgb(115,141,211),N.rgb(218,221,243),wave),N.rgb(82,93,157),n,1,rim=RIM)
    return hide(p,n,ao,fi)
pieces["Neck"].append(K.paint(neck,gorget,occlusion=False))
for s in (-1,1):
    for i in range(6):
        t=i/5
        root=Vector((s*(.72-.19*t),2.1+1.12*t,2.49+1.62*t))
        pieces["Neck"].append(tuft(root,Vector((s*.60,-.88,-.52+.85*t)),.91+.35*math.sin(i*1.3),.265,(N.rgb(128,160,222),NAVY_SH),-UP*.22,"collar"))
for i in range(6):
    t = i / 5
    q = npts[0].lerp(npts[3], t) + Vector((0, -0.46 + 0.1 * t, 0.47 - 0.09 * t))
    pieces["Neck"].append(tuft(q, Vector((rng.uniform(-0.2, 0.2), -1.0, 0.55)), 1.14 - 0.16 * t, 0.256, bend=-UP * 0.12, name="neckmane"))

# ---------------------------------------------------------------------------------------------------- head
hc = Vector((0, 3.45, 5.3))
fwd = Vector((0, 1, -0.12)).normalized()
side = Vector((1, 0, 0))
# Continuous skull and muzzle. Each cross-section is (forward, half-width, jawline, crown).
# Interpolate along the nasal ridge and wrap the lids directly on that surface.
profile=[(-1.10,.05,-.16,.02),(-.92,.69,-.59,.60),(-.5,1.04,-.69,.89),
         (-.06,1.12,-.67,.94),(.31,1.04,-.62,.84),(.64,.85,-.57,.62),
         (.94,.625,-.535,.365),(1.32,.485,-.515,.20),(1.66,.47,-.48,.18),
         (1.94,.42,-.45,.24),(2.09,.29,-.40,.15),(2.15,.03,-.26,-.06)]
def section(y):
    for i in range(len(profile)-1):
        a,b=profile[i:i+2]
        if y<=b[0]: break
    h=b[0]-a[0]
    t=max(0,min(1,(y-a[0])/h))
    before,after=profile[max(0,i-1)],profile[min(len(profile)-1,i+2)]
    return [a[k]+(b[k]-a[k])*t*t*(3-2*t)+h*t*(1-t)*((1-t)*(b[k]-before[k])/(b[0]-before[0])-t*(after[k]-a[k])/(after[0]-a[0])) for k in (1,2,3)]
def shell(y,z,s,offset=0):
    width,low,high=section(y)
    u=(z-(low+high)*.5)/((high-low)*.5)
    # flatten the cheek plane, carve the orbital fossa, flare the zygomatic ridge
    x=width*max(0,1-abs(u)**2.35)**.48
    x*=1-.108*math.exp(-((y-.53)/.37)**2-((z-.205)/.20)**2)+.078*math.exp(-((y-.33)/.4)**2-((z+.12)/.13)**2)
    return hc+Vector((s*(x+offset),y,z))
bm=bmesh.new()
rings=[]
for i in range((len(profile)-1)*5+1):
    k=min(len(profile)-2,i//5)
    y=profile[k][0]+(profile[k+1][0]-profile[k][0])*(i/5-k)
    width,lo,hi=section(y)
    ring=[]
    for j in range(36):
        a=math.tau*j/36
        z=(hi+lo)*.5+math.sin(a)*(hi-lo)*.5
        ring.append(bm.verts.new(shell(y,z,1 if math.cos(a)>0 else -1)))
    if rings:
        for j in range(36):
            bm.faces.new((rings[-1][j-1],rings[-1][j],ring[j],ring[j-1]))
    rings.append(ring)
bm.faces.new(rings[0])
bm.faces.new(rings[-1])
bmesh.ops.recalc_face_normals(bm,faces=list(bm.faces))
skull=N.obj_from_bmesh(bm,"carved_face")
for f in skull.data.polygons: f.use_smooth=True
def visage(p,n,ao,fi):
    x,y,z=p-hc
    shadow=N.rgb(21,24,64)
    high=N.rgb(89,118,190)
    arch=abs(z-(.42-.25*y))
    if arch<.19 and abs(y-.49)<.53 and abs(x)>.38: high=N.rgb(39,42,98)
    if z<-.31+.05*math.sin(y*3):
        high,shadow=N.rgb(171,191,225),N.rgb(64,80,143)
    if z>.15:
        high=N.mix(high,N.rgb(136,177,216),math.exp(-x*x*11)*min(1,(z-.15)*3.8))
    return K.cel(high,shadow,n,ao,rim=RIM)
pieces["Head"].append(K.paint(skull,visage,occlusion=False))
def line(points,width,colors,name):
    ob=K.tube(points,lambda t:.004+width*math.sin(math.pi*t)**.73,sides=9,name=name)
    pieces["Head"].append(K.paint(ob,cel(*colors),occlusion=False))
for s in (-1,1):
    # almond socket, lower waterline, gemstone iris, narrow vertical pupil
    def eye(u,v,depth):
        y=.535-.387*u
        z=.178+.127*u+.035*(1-u*u)+v
        return shell(y,z,s,depth)
    def patch(label,rad,tall,depth,pigment,center=0,power=.71):
        rows=[]
        for i in range(23):
            t=i/11-1
            h=tall*max(.0002,1-t*t)**power
            rows.append([eye(center+rad*t,h*j/4,depth+.028*(1-t*t)*(1-(j/4)**2)) for j in range(-4,5)])
        if s<0: rows.reverse()
        mesh=K.sheet(rows,name=label)
        pieces["Head"].append(K.paint(mesh,pigment,occlusion=False))
    patch("socket",1.12,.186,.012,cel(INK,INK))
    patch("sclera",.95,.132,.047,cel(N.rgb(153,201,221),N.rgb(79,97,158)))
    patch("iris",.365,.131,.079,lambda p,n,ao,fi:N.mix(N.rgb(124,255,228),N.rgb(31,133,187),min(1,max(0,(p.z-hc.z-.067)*4.6))),-.12,.52)
    patch("pupil",.109,.124,.112,cel(INK,INK),-.13,.91)
    pieces["Head"].append(K.paint(ball(eye(-.27,.054,.138),(.017,.036,.023),name="gleam",u=10,v=7),cel(WHITE,WHITE),occlusion=False))
    line([eye(t,.136*max(0,1-t*t)**.68,.061) for t in [i/10 for i in range(-10,14)]],.031,(INK,INK),"lash")
    line([shell(.94-.065*j,.166+.037*j+.055*math.sin(j*.29),s,.006) for j in range(19)],.105,(N.rgb(121,155,218),NAVY_SH),"orbital")
    for j in range(2):
        line([shell(.94-.065*k,-.075+.009*k+.0011*k*k-j*.126,s,.017) for k in range(18)],.032 if not j else .016,(N.rgb(159,233,237),N.rgb(79,91,162)),"tear")
    line([shell(1.74+.022*j,.032+.034*math.sin(j*.23),s,.004) for j in range(13)],.047,(INK,INK),"nares")
    line([shell(.29+.099*j,-.405+.062*math.cos(j*.31),s,.003) for j in range(17)],.024,(INK,INK),"lip")
    for k in range(3):
        b=shell(1.76-.206*k,-.349,s,-.045)
        tip=b-UP*(.33 if k==0 else .19)-Vector((s*.03,.07,0))
        pieces["Head"].append(K.paint(K.tube(K.bez(b,b-UP*.11,tip+UP*.06,tip,n=8),lambda t:.077*(1-t)**.85+.005,sides=10,name="canine"),cel(PEARL,PEARL_SH),occlusion=False))
    # A lifted nasal fold makes the nostril part of the taper, rather than a black dot.
    line([shell(1.697+.026*j,.035+.079*math.sin(j*.206),s,.004) for j in range(16)],.024,(N.rgb(124,152,196),NAVY_SH),"nose_fold")
    # Teardrop winged eyeliner and a narrow copper ring at the base of each horn.
    line([shell(.115-.048*i,.315+.017*i+.00092*i*i,s,.018) for i in range(12)],.033,(INK,INK),"kohl")
    # Inlaid moon-metal runs with the brow, ending in the horn's root.
    line([shell(.94-.065*i,.166+.037*i+.055*math.sin(i*.29),s,.015+.103*math.sin(math.pi*i/18)**.73) for i in range(19)],.018,(GOLD,PEARL_SH),"inlay")
    for k in range(3):
        at=shell(.53-.16*k,-.248+.044*k,s,.012)
        pieces["Head"].append(K.paint(ball(at,(.022,.038,.027),name="pearl",u=9,v=6),cel(GOLD,PEARL_SH),occlusion=False))
    # swept ear fan, with a folded upper edge
    for j in range(3):
        b=shell(-.16-.14*j,.31-.26*j,s,-.18)
        pieces["Head"].append(tuft(b,Vector((s*.51,-1,.52-.31*j)),1.63-.14*j,.205,(N.rgb(139,181,228),NAVY_SH),-UP*.21,"temple"))
for s in (-1,1):
    for i in range(7):
        t=i/6
        b=Vector((s*.32,1.57-3.2*t,3.39-.26*t))
        pieces["Body"].append(tuft(b,Vector((s*.49,-.97,.52)),1.12-.26*t,.24,bend=-UP*.22,name="mantle"))
    for i in range(6):
        t=i/5
        b=npts[0].lerp(npts[-1],t)+Vector((s*(.62-.19*t),-.32,.28))
        pieces["Neck"].append(tuft(b,Vector((s*.65,-.90,.28)),1.28-.19*t,.29,bend=-UP*(.35+.15*t),name="cascade"))
# horns: pearl, swept back, plus fin frills
for s in (-1, 1):
    b = hc + side * s * 0.48 + UP * 0.55 - fwd * 0.1
    hp = K.bez(b, b - fwd * 0.55 + UP * 0.4 + side * s * 0.12, b - fwd * 1.35 + UP * 0.48 + side * s * 0.28, b - fwd * 2.0 + UP * 0.2 + side * s * 0.4, n=14)
    pieces["Head"].append(K.paint(K.tube(hp, lambda t: 0.22 * (1 - t) ** 0.9 + 0.015, sides=8, name="horn"),
                                  lambda p, n, ao, fi: K.cel(N.mix(PEARL, GOLD, 0.25), PEARL_SH, n, ao, rim=RIM), occlusion=False))
    for k in (2,3):
        n=(hp[k+1]-hp[k-1]).normalized()
        a=n.cross(UP).normalized()
        b=n.cross(a)
        r=.225*(1-k/(len(hp)-1))**.9+.014
        hoop=[hp[k]+(a*math.cos(j*math.pi/12)+b*math.sin(j*math.pi/12))*r for j in range(25)]
        pieces["Head"].append(K.paint(K.tube(hoop,.019 if k==2 else .012,sides=6,name="ferrule"),cel(GOLD,PEARL_SH),occlusion=False))
    pieces["Head"].append(petal(hc + side * s * 0.85 + UP * 0.15, side * s - fwd * 0.6 + UP * 0.25, UP, 0.85, 0.32,
                                cup=-0.2, curl=0.05, nu=5, nv=7, thick=0.03, col=(MANE, MANE_SH), edge=(PEARL, PEARL_SH), rim=RIM, name="frill", point=0.86))
    for k in range(4):
        q = hc + side * s * 0.78 - fwd * (0.15 + 0.2 * k) - UP * (0.15 + 0.08 * k)
        pieces["Head"].append(tuft(q, side * s - fwd * 0.8 - UP * 0.2, 1.04+.10*k, 0.185, name="cheekmane"))
cc = hc + fwd * 0.45 + UP * 0.824
glows["Head"].append(K.tube([cc + side * 0.18 * math.cos(a) + Vector((0,.16,-.09)) * math.sin(a) for a in [math.radians(40 + 280 * i / 14) for i in range(15)]],
                            lambda t: 0.035 * math.sin(math.pi * t) + 0.008, sides=5, name="crescent"))

# ---------------------------------------------------------------------------------------------------- jaw (hinged)
j0 = P["Jaw"]
jaw = K.skin([j0 + fwd * 0.05, j0 + fwd * 0.8 - UP * 0.03, j0 + fwd * 1.92 + UP * .068], [(0, 1), (1, 2)],
             [(0.55, 0.28), (0.42, 0.22), (0.3, 0.17)], subdiv=2, name="jaw", smooth=1)
pieces["Jaw"].append(K.paint(jaw, hide, dist=0.3, rays=6))
# the mouth's pink inside along the top of the jaw, and small lower fangs
pieces["Jaw"].append(K.paint(ball(j0 + fwd * 0.75 + UP * 0.16, (0.32, 0.65, 0.06), name="mouth", u=14, v=8), cel(MOUTH, MOUTH_SH), occlusion=False))
for s in (-1, 1):
    f0 = j0 + fwd * 1.25 + side * s * 0.22 + UP * 0.1
    pieces["Jaw"].append(K.paint(K.tube([f0, f0 + UP * 0.16], lambda t: 0.04 * (1 - t) + 0.005, sides=5, name="lfang"), cel(PEARL, PEARL_SH), occlusion=False))
for k in range(2):
    q = j0 + fwd * (0.2 + 0.2 * k) - UP * 0.1
    pieces["Jaw"].append(tuft(q, Vector((rng.uniform(-0.3, 0.3), -0.3, -1.0)), 0.31+.11*k, 0.13, name="beard"))

# ---------------------------------------------------------------------------------------------------- wings
def wing(s):
    """A half-raised bat wing on the side s (+1 right): the arm climbs out and back to a pearl-clawed wrist, three
    finger bones fan down and back, and the lilac membrane hangs between them with a scalloped trailing edge."""
    out = []
    sh_ = P["WingR"] * Vector((s, 1, 1))
    # Generate both the fingers and their connecting sails from the same curves.
    # Vary the leading radius at the joint. The inner fan folds into the flank.
    elbow = sh_ + Vector((s*1.22,-.38,1.34))
    wrist = sh_ + Vector((s*2.02,-1.47,2.26))
    tips=[wrist+Vector((s*x,y,z)) for x,y,z in [(1.73,-1.58,-.84),(1.36,-2.24,-1.94),(.63,-2.82,-2.36),(-.32,-2.92,-2.53)]]
    anchor=sh_ + Vector((0,-2.32,-.34))
    tendons=[]
    for k,tp in enumerate(tips+[anchor,sh_]):
        d=tp-wrist
        arc=UP*(.50-.059*k)+Vector((s*.20,-.05,0))
        if k==5:
            curve=K.bez(wrist,elbow+UP*.3,elbow-Vector((s*.53,0,.21)),sh_,n=17)
        else:
            curve=K.bez(wrist,wrist+d*.32+arc,wrist+d*.8+arc*.68,tp,n=17)
        tendons.append(curve)
        radius=(.105 if k<4 else .132)
        tube=K.tube(curve,lambda t:radius*(1-.76*t) if k<4 else radius*(1+t*.75),sides=12,name="wing_finger")
        out.append(K.paint(tube,cel(N.rgb(85,110,176),N.rgb(22,26,67)),occlusion=False))
        if k<4:
            out.append(claw(tp-d.normalized()*.06,d,.24,.046))
    out.append(claw(wrist-Vector((s*.04,0,.08)),Vector((s*.14,.15,.93)),.56,.139))
    for k in range(5):
        A,B=tendons[k:k+2]
        def point(i,j):
            f=i/(len(A)-1)
            t=j/10
            q=A[i].lerp(B[i],t)
            bow=math.sin(t*math.pi)
            return q+(wrist-q)*bow*f**4*(.168 if k<4 else .018)+Vector((s*.11,.13,.08))*math.sin(f*math.pi)*bow
        grid=[[point(i,j) for j in range(11)] for i in range(1,len(A))]
        grid.insert(0,[wrist.lerp(p,.035) for p in grid[0]])
        mem=K.sheet(grid,name="sail",thick=.033)
        def wcol(p,n,ao,fi):
            f=max(0,min(1,(p-wrist).length/(A[-1]-wrist).length))
            high=N.mix(N.rgb(60,65,146),N.rgb(179,159,238),f)
            edge=.5+.5*math.cos(15*f-1.2*k)
            high=N.mix(high,N.rgb(84,185,219),edge*.37*f)
            return K.cel(high,N.mix(N.rgb(48,44,110),N.rgb(138,130,205),f),n,1,rim=RIM)
        out.append(K.paint(mem,wcol,occlusion=False))
        if k<4:
            # Broken tapered streaks follow the membrane's actual bend.
            for j in (3,6,8):
                arc=[grid[i][j] for i in range(3+j%3,len(grid)-1-j%2)]
                stripe=K.tube(arc,lambda t:.006+.027*math.sin(math.pi*t),sides=6,name="ray")
                for v in stripe.data.vertices:
                    axis=(grid[7][j+1]-grid[7][j]).cross(grid[8][j]-grid[7][j]).normalized()
                    v.co+=axis*(.019*s)
                out.append(K.paint(stripe,cel(N.rgb(137,197,230),N.rgb(77,103,165)),occlusion=False))
            for row,width,col in [(-1,.035,PEARL),(-2,.016,N.rgb(118,214,239))]:
                out.append(K.paint(K.tube(grid[row],lambda t:.006+width*math.sin(t*math.pi),sides=7,name="lace"),cel(col,MANE_SH),occlusion=False))
    return out
pieces["WingR"] = wing(1)
pieces["WingL"] = wing(-1)

# ---------------------------------------------------------------------------------------------------- tail
t1 = K.bez(P["Tail"] + Vector((0, 0.3, 0.1)), P["Tail"] + Vector((0, -1.0, -0.1)), P["Tail2"] + Vector((0, 1.0, 0.25)), P["Tail2"] + Vector((0, -0.15, 0)), n=12)
pieces["Tail"].append(K.paint(K.tube(t1, lambda t: .94 - .41 * t, sides=14, flat=0.85, name="tail1"), hide, dist=0.5, rays=6))
t2 = K.bez(P["Tail2"] + Vector((0, 0.26, 0.06)), P["Tail2"] + Vector((0, -1.2, -0.25)), P["Tail2"] + Vector((0, -2.2, -0.2)), P["Tail2"] + Vector((0, -2.9, 0.05)), n=12)
pieces["Tail2"].append(K.paint(K.tube(t2, lambda t: .54 - .39 * t, sides=12, flat=0.85, name="tail2"), hide, dist=0.4, rays=6))
for s in (-1,1):
    for j in range(3):
        b=t1[9+j]+Vector((s*.34,-.07,.07+.13*j))
        pieces["Tail"].append(tuft(b,Vector((s*.16,-1,.045+.14*j)),1.03+.13*j,.168,(N.rgb(119,160,218),NAVY_SH),-UP*.13,"veil"))
for j in range(7):
    q=t2[1+j]+UP*(.44-.036*j)
    pieces["Tail2"].append(tuft(q,Vector((0,-1,.48)),.61-.044*j,.14,bend=-UP*.12,name="finlet"))
for i in range(5):
    q = t1[2 + i * 2] + UP * (0.85 - 0.08 * i)
    pieces["Tail"].append(tuft(q, Vector((0, -1, 0.5)), 0.75 - 0.08 * i, 0.22, bend=-UP * 0.1, name="tailmane"))
tip = t2[-1]
dtip = (t2[-1] - t2[-3]).normalized()
for k in range(10):
    a = 2 * math.pi * k / 10
    sd = dtip.cross(UP).normalized()
    up = sd.cross(dtip)
    off = sd * math.cos(a) + up * math.sin(a) * 0.8
    pieces["Tail2"].append(tuft(tip - dtip * 0.25 + off * 0.1, dtip + off * 0.6, 1.05, 0.25, name="tailtip"))

# ---------------------------------------------------------------------------------------------------- legs
def leg(s, front):
    key = ("LegF" if front else "LegB") + ("R" if s > 0 else "L")
    p0 = P[key]
    out = []
    if front:
        elbow = p0 + Vector((s * 0.12, 0.25, -1.0))
        paw = Vector((p0.x + s * 0.12, p0.y + 0.45, 0.28))
        sk = K.skin([p0 + UP * 0.1, elbow, paw + UP * 0.15], [(0, 1), (1, 2)], [(0.7, 0.62), (0.48, 0.44), (0.38, 0.34)], subdiv=2, name="foreleg", smooth=1)
    else:
        haunch = p0 + Vector((s * 0.1, -0.1, -0.2))
        hock = p0 + Vector((s * 0.12, -0.55, -1.25))
        paw = Vector((p0.x + s * 0.12, p0.y - 0.15, 0.28))
        sk = K.skin([haunch + UP * 0.2, hock, paw + UP * 0.15], [(0, 1), (1, 2)], [(0.95, 0.85), (0.45, 0.42), (0.38, 0.34)], subdiv=2, name="hindleg", smooth=1)
    out.append(K.paint(sk, hide, dist=0.4, rays=6))
    # a muscled shoulder / haunch where the leg meets the body
    mus = ball(p0 + Vector((s * 0.12, 0.05 if front else -0.15, -0.15)), (0.61, 0.74, 1.0) if front else (0.77, .93, 1.03), name="muscle", u=18, v=12)
    for vert in mus.data.vertices:
        q=vert.co
        z=q.z-p0.z
        q.y+=z*(.26 if front else -.23)
        q.x+=s*.1*math.sin(z*3)
    mus.data.update()
    out.append(K.paint(mus, hide, dist=0.4, rays=6))
    for k in range(3):
        z=.48-.27*k
        anchor=p0+Vector((s*(.34 if front else .46),.06 if front else -.17,z))
        out.append(tuft(anchor,Vector((.53*s,-1,.38-.26*k)),.89-.07*k,.22,(N.rgb(105,139,213),NAVY_SH),-UP*.22,"scute"))
    for k in (-1,0,1):
        toe=paw+Vector((k*.225,.48-.045*abs(k),-.035))
        out.append(K.paint(ball(toe,(.168,.28,.19),name="toe",u=12,v=8),hide,occlusion=False))
    ankle = paw + UP*.11
    cuff=K.bez(p0 + Vector((s*.11,.2 if front else -.4,-.82)),paw+UP*.68-fwd*.14,ankle+UP*.23,ankle,n=8)
    out.append(K.paint(K.tube(cuff,lambda t:.31+.055*math.cos(t*math.tau),sides=11,name="ankle"),hide,occlusion=False))
    pw = ball(paw + Vector((0, 0.18, 0)), (0.46, 0.56, 0.28), name="paw", u=16, v=10)
    out.append(K.paint(pw, hide, occlusion=False))
    for k in (-1, 0, 1):
        c0 = paw + Vector((k * 0.2, 0.62, -0.02))
        out.append(claw(c0, Vector((k * 0.2, 1, 0)), 0.3, 0.07))
    # a soft fringe of mane at the back of the elbow / hock
    for k in range(3):
        out.append(tuft(p0 + Vector((s * (0.2 + 0.08 * k), -0.35 if front else -0.7, -0.75 - 0.12 * k)), Vector((s * 0.3, -1, -0.5)), 0.56, 0.13, name="legtuft"))
    # Fuse the load-bearing volume across ankle, hock and toes; keep claws and scales crisp.
    solids=[o for o in out if o.name.split('.')[0] in {"muscle","ankle","toe","paw","foreleg","hindleg"}]
    if solids:
        out=[o for o in out if o not in solids]
        limb=N.join(solids,"articulated_leg")
        rem=limb.modifiers.new("fuse","REMESH")
        rem.mode="VOXEL"
        rem.voxel_size=.058
        rem.use_smooth_shade=True
        sm=limb.modifiers.new("polish","SMOOTH")
        sm.iterations=5
        sm.factor=.68
        dec=limb.modifiers.new("retopology","DECIMATE")
        dec.ratio=.29
        N.apply_mods(limb)
        out.append(K.paint(limb,hide,occlusion=False))
    return key, out


for s in (-1, 1):
    for front in (True, False):
        k, obs = leg(s, front)
        pieces[k] = obs

print("pieces", {k: (len(v), sum(K.tris(o) for o in v)) for k, v in pieces.items()})


def to_rbx(v):
    return (v.x, v.z, -v.y)


if meshdir:
    for k, obs in pieces.items():
        bone = "Root" if k == "Body" else k
        shift = Matrix.Translation(-P[bone])
        gl = glows.get(k, [])
        for ob in obs + gl:
            ob.matrix_world = shift @ ob.matrix_world
        tris = S._tris_of(obs)
        CH = 7000
        for ci in range(0, len(tris), CH):
            nm = KIND + k + ("" if ci == 0 else str(ci // CH + 1))
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, tris[ci:ci + CH])
            print("piece", nm, v, "verts", t, "tris", size, "bytes")
        if gl:
            nm = KIND + k + "Glow"
            v, t, size = S._write_chunk(os.path.join(meshdir, nm + ".luau"), nm, S._tris_of(gl))
            print("glow", nm, t, "tris")
        for ob in obs + gl:
            ob.matrix_world = shift.inverted() @ ob.matrix_world
    with open(rigfile, "w") as f:
        f.write("-- generated by tools/blender/mob_drakeboss.py: the awake Midnight Drake's joints at unit scale (Roblox axes).\n")
        f.write("-- root = the Root's height above the ground; bones: offset of each Bone<Name> from its parent bone.\n")
        f.write("return {\n\troot = %.3f,\n\tbones = {\n" % P["Root"].z)
        order = ["Neck", "Head", "Jaw", "WingL", "WingR", "Tail", "Tail2", "LegFL", "LegFR", "LegBL", "LegBR"]
        for b in order:
            par = PARENT[b]
            d = P[b] - P[par]
            r = to_rbx(d)
            f.write('\t\t{ "%s", "%s", %.3f, %.3f, %.3f },\n' % (b, par, r[0], r[1], r[2]))
        f.write("\t},\n}\n")
    print("rig written", rigfile)

if do_render:
    allp = []
    for k, obs in pieces.items():
        allp += obs
    gall = glows["Body"] + glows["Head"]
    bpy.ops.mesh.primitive_plane_add(size=80, location=(0, 0, 0))
    g = bpy.context.object
    N.paint(g, S.flat(N.rgb(58, 77, 103)))
    allp.append(g)
    c = Vector((0, -.2, 2.8))
    views = [("front", c + Vector((-12, 17, 5)), c), ("side", c + Vector((24, 1, 4)), c), ("back", c + Vector((10, -21, 10)), c),
             ("face", hc + Vector((-5.5, 6.5, 1.3)), hc + Vector((0, 0.6, -0.1)))]
    S.render_set(allp, {"moon": (gall, (0.75, 0.88, 1.0))}, outdir, "drakeboss", views, size=(1440, 1080),
                 lights=[((5, 8, 9), (1.0, 0.90, 0.83), 3000, 3), ((-6, -4, 6), (0.49, 0.78, 1.0), 2500, 3),
                         ((0, 8, 4), (1.0, 0.85, 0.85), 500, 2)], world=0.55, lens=50)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(outdir,"MoonDrake.blend"),compress=True)
