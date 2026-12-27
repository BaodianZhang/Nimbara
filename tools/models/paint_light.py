"""Bake cool contact shade, warm broken skylight and directional surface grain.
Run with Python + NumPy after Blender export. Leaves vertex positions, normals,
piece names, hitboxes and triangle data unchanged. Tagged outputs are idempotent.
"""
import json, re
from pathlib import Path
import numpy as np

here=Path(__file__).resolve().parent
root=here.parents[1]/'src/shared/Meshes'
abc=np.frombuffer(b'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/',dtype='u1')
digit=np.zeros(256,dtype=int)
digit[abc]=np.arange(64)
tag='-- Silk: painted light v1'
def apply(name, family, rig):
    path=root/(name+'.luau')
    s=path.read_text()
    if tag in s or name.endswith('Glow'): return
    def get(k): return re.search(r'\b'+k+r' = "([^"]+)"',s)[1]
    v=get('v')
    raw=np.frombuffer(v.encode(),dtype='u1').reshape(-1,11).copy()
    d=digit[raw]
    xyz=(d[:,:9].reshape(-1,3,3)@[4096,64,1]-131072)*.01
    idx=d[:,9]*64+d[:,10]-1
    colors=np.frombuffer(bytes.fromhex(get('pal').replace(';','')),dtype='u1').reshape(-1,3)[idx].astype(float)
    x,y,z=xyz.T
    h=np.clip((y-np.min(y))/max(.1,np.ptp(y)),0,1)
    leaf=family.startswith(('Bush','PropVine','PropFern','PropBamboo','PropWild','PropCarpet','PropTeaHedge','PropLotus','PropLily','PropSpider','PropReeds','PropPetal'))
    # Top visibility from a small orthographic depth map. Shared scale across chunks.
    pitch=.14 if rig else (.36 if leaf else .55)
    occlusion=np.zeros(len(x))
    for dx,dz in [(0,0),(.35,.13),(-.17,.32),(.15,-.25)]:
        uv=np.floor(np.column_stack((x+y*dx,z+y*dz))/pitch).astype(int)
        _,ids=np.unique(uv,axis=0,return_inverse=True)
        ids=ids.ravel()
        sky=np.full(len(x),-np.inf)
        np.maximum.at(sky,ids,y)
        occlusion+=np.minimum(1,(sky[ids]-y)/pitch)*.25
    if rig:
        # Fine pigment variation follows the silhouette, with no height ramp at joints.
        wash=.5+.25*np.sin(3*x+2*y)+.25*np.sin(4*z-1.4*y)
        shade=.095*occlusion
        light=.09*wash
    elif leaf:
        wash=np.sin(1.1*x+1.4*z+.7*np.sin(3*y))
        light=.16*h+.053*wash
        shade=.155*occlusion+.12*(1-h)**2
    else:
        # Fine horizontal grain in timber and longer mineral layers in masonry.
        grain=np.sin(7.4*y+.8*np.sin(x+z)+.38*x)
        light=.075*h+.055*np.maximum(0,grain)**3
        shade=.17*occlusion+.065*(1-h)+.04*np.maximum(0,-grain)**4
    palette=colors*(1-shade[:,None]*[1.18,.96,.58]+light[:,None]*[1,.86,.54])
    palette+=shade[:,None]*[2,9,29]
    palette=np.where((colors.max(axis=1)<27)[:,None],colors,palette)
    budget=min(4095,(199990-len(s)-len(tag)+len(get('pal')))//7)
    for step in (2,3,4,5,6,8,10,12,16):
        c=np.clip(np.round(palette/step)*step,0,255).astype('u1')
        pal,indices=np.unique(c,axis=0,return_inverse=True)
        if len(pal)<=budget: break
    else: raise ValueError(name)
    indices=indices.ravel()+1
    raw[:,9]=abc[indices//64]
    raw[:,10]=abc[indices%64]
    out=tag+'\n'+s.replace('pal = "'+get('pal')+'"','pal = "'+';'.join(row.tobytes().hex() for row in pal)+'"').replace('v = "'+v+'"','v = "'+raw.tobytes().decode()+'"')
    assert len(out.encode())<200000 and np.array_equal(digit[raw[:,:9]],d[:,:9])
    path.write_bytes(out.encode())
if __name__=='__main__':
    for m in json.loads((here/'catalog.json').read_text()):
        family=m['model']
        if family.startswith(('Tree','Rootwarden','Shardbat','MidnightDrake','MoonDrake','PropChochin','PropGrass','PropMoss','PropRock','PropClover')): continue
        for name in m['meshes']: apply(name,family,m['group']=='Creature')
