"""Reassemble exported Luau geometry using Studio bind poses. Run after catalog.py.
Python 3, NumPy, Pillow, Numba. Outputs contact proofs and variant comparisons.
"""
from pathlib import Path
import re, json, math, os, sys
import numpy as np
from numba import njit
from PIL import Image, ImageDraw
from paint_light import here, root, digit, abc
poses=json.loads((here/'poses.json').read_text())
items=json.loads((here/'catalog.json').read_text())
out=here/'review'
out.mkdir(exist_ok=True)
prefix=['Wolf','Mantis','Warden','Bat','Tidepin','Fox','Garden','Drake','DrakeB']
@njit
def raster(points,faces,sz):
    uv=np.zeros((sz,sz,3),np.float32)
    depth=np.full((sz,sz),-1.e9)
    ids=np.full((sz,sz),-1)
    for i in range(len(faces)):
        a,b,c=faces[i]
        x,y,z=points[a]
        x1,y1,z1=points[b]
        x2,y2,z2=points[c]
        dx=x1-x;dy=y1-y;ex=x2-x;ey=y2-y
        det=dx*ey-dy*ex
        if abs(det)<.00001:continue
        for iy in range(max(0,int(min(y,y1,y2))),min(sz,int(max(y,y1,y2))+1)):
            for ix in range(max(0,int(min(x,x1,x2))),min(sz,int(max(x,x1,x2))+1)):
                u=((ix-x)*ey-(iy-y)*ex)/det
                v=((iy-y)*dx-(ix-x)*dy)/det
                w=1-u-v
                if min(u,v,w)<-.000001:continue
                d=w*z+u*z1+v*z2
                if d>depth[iy,ix]:
                    ids[iy,ix]=i
                    depth[iy,ix]=d
                    uv[iy,ix,0]=w;uv[iy,ix,1]=u;uv[iy,ix,2]=v
    return uv,ids
def model(m,variant=1):
    name=m['model'].split(' ')[0]
    rig=poses.get(name)
    loc=[];rgb=[];faces=[];norm=[];parts=[];count=0
    for part in m['meshes']:
        if not rig and not part.startswith(name+str(variant)):continue
        src=(root/(part+'.luau')).read_text()
        def field(k):return re.search(r'\b'+k+r' = "([^"]+)"',src)[1]
        def digits(k):return digit[np.frombuffer(field(k).encode(),dtype='u1')]
        v=digits('v').reshape(-1,11)
        xyz=(v[:,:9].reshape(-1,3,3)@[4096,64,1]-131072)*.01
        f=digits('t').reshape(-1,3,3)@[4096,64,1]-1
        assert f.min()>=0 and f.max()<len(xyz)
        if rig:
            key=part[len(prefix[items.index(m)]):].removesuffix('Glow')
            if key not in rig:key=key[:-1]
            mat=np.array(rig[key])
            xyz=xyz@mat[3:].reshape(3,3).T+mat[:3]
        palette=np.frombuffer(bytes.fromhex(field('pal').replace(';','')),dtype='u1').reshape(-1,3)
        col=palette[v[:,9]*64+v[:,10]-1].astype(float)
        if part.endswith('Glow'):col[:]=[195,240,255]
        if 'n = "' in src:
            n=(digits('n').reshape(-1,3,2)@[64,1])/2047.5-1
        else:
            fn=np.cross(xyz[f[:,1]]-xyz[f[:,0]],xyz[f[:,2]]-xyz[f[:,0]])
            n=np.zeros_like(xyz)
            for k in range(3):np.add.at(n,f[:,k],fn)
            n/=np.maximum(1.e-8,np.linalg.norm(n,axis=1,keepdims=True))
        loc.append(xyz);faces.append(f+count);rgb.append(col);norm.append(n)
        parts.append((part,slice(count,count+len(xyz))))
        count+=len(xyz)
    return np.vstack(loc),np.vstack(faces),np.vstack(rgb),np.vstack(norm),parts
def projection(xyz,faces,az,tilt,S):
    a,t=np.radians([az,tilt])
    front=np.array([np.sin(a)*np.cos(t),np.sin(t),-np.cos(a)*np.cos(t)])
    right=np.array([-np.cos(a),0,-np.sin(a)])
    axes=np.stack([right,np.cross(front,right)*-1,front])
    pts=xyz@axes.T
    pts-=(pts.max(0)+pts.min(0))/2
    pts*=S*.91/np.ptp(pts[:,:2],axis=0).max()
    pts[:,:2]+=S/2
    uv,ids=raster(pts,faces,S)
    mask=ids>=0
    return mask,faces[ids[mask]],uv[mask]
def draw(proj,colors):
    mask,faces,bary=proj
    px=np.zeros(mask.shape+(3,),dtype=np.uint8)
    px[:]=np.linspace([35,46,68],[12,19,34],mask.shape[0])[:,None,:]
    px[mask]=np.clip(np.einsum('ijk,ij->ik',colors[faces],bary),0,255)
    return Image.fromarray(px)
def levels(name,pos,faces,col,n):
    # Ten cumulative material studies. Light-space terms are limited to upper-facing
    # surfaces so rotating a rig never makes its side carry a painted sun direction.
    rig=name in poses
    leaves=name.startswith(('Tree','Bush','PropGrass','PropCarpet','PropWild','PropClover','PropFern','PropVine','PropReeds','PropBamboo','PropTeaHedge','PropMoss'))
    x,y,z=pos.T
    h=(y-y.min())/max(.01,np.ptp(y))
    sky=np.clip(n[:,1],-1,1)
    luma=col@[.2126,.7152,.0722]/255
    # Variation based on local curvature, avoiding seams at repeated points.
    count=np.zeros(len(n))
    bend=np.zeros(len(n))
    for i,j in ((0,1),(1,2),(2,0)):
        a,b=faces[:,i],faces[:,j]
        turn=1-np.einsum('ij,ij->i',n[a],n[b])
        for ix in (a,b):
            np.add.at(count,ix,1)
            np.add.at(bend,ix,turn)
    bend=np.clip(bend/np.maximum(count,1)*3,0,1)
    c=col.copy()
    def step(label,delta):
        nonlocal c
        # Preserve authored near-black contours and highlights.
        c=np.clip(c+delta*np.clip((1-abs(luma-.48)*1.91)*2.4,0,1)[:,None],0,255)
        return label,c.copy()
    yield step('Value separation',(luma-.42)[:,None]*[11,11,12])
    yield step('Cool occlusion',np.maximum(0,.52-luma)[:,None]*[-9,-3,13])
    yield step('Reflected light',np.maximum(0,-sky)[:,None]*([3,9,8] if leaves else [3,5,10]))
    yield step('Warm planes',np.maximum(0,sky)[:,None]*([12,9,2] if leaves else [9,6,1]))
    yield step('Pigment',.07*(col-luma[:,None]*255))
    var=np.sin(x*.86+z*.55+np.sin(y*1.4)) if leaves else np.sin(y*7+x*.8+np.sin(z*1.8))
    yield step('Broken tone',var[:,None]*([7,4,-1] if leaves else [3,3,4]))
    yield step('Base contact',-(1-h[:,None])**4*([14,10,6] if not rig else [7,4,2]))
    yield step('Edge accent',bend[:,None]*[6,6,9])
    yield step('Crown lift',h[:,None]**3*([9,7,5] if leaves else [3,4,6]))
    yield step('Highlight rolloff',-np.maximum(0,c-229)*.46)
def review(m):
    name=m['model'].split(' ')[0]
    pos,fac,col,n,parts=model(m)
    vert=np.clip(n@np.array([-.32,.77,-.46]),-1,1)
    light=(.88+.22*vert)[:,None]
    tilt=13 if name in poses else 29
    proof=Image.new('RGB',(5*258,2*278),(14,21,35))
    dr=ImageDraw.Draw(proof)
    proj=projection(pos,fac,-38,tilt,336)
    choices=list(levels(name,pos,fac,col,n))
    for k,(title,c) in enumerate(choices):
        x=k%5*258;y=k//5*278
        im=draw(proj,c*light)
        proof.paste(im.resize((254,254),Image.Resampling.LANCZOS),(x,y))
        dr.text((x+6,y+256),str(k+1)+'  '+title,fill='white')
    proof.save(out/(name+'_passes.jpg'),quality=91)
    # Keep the in-game palette as the default three-angle review. Studies stay optional.
    angles=Image.new('RGB',(3*448,448),(14,21,35))
    for k,az in enumerate((-38,78,155)):
        im=draw(projection(pos,fac,az,tilt,768),col*light)
        angles.paste(im.resize((448,448),Image.Resampling.LANCZOS),(448*k,0))
    angles.save(out/(name+'.jpg'),quality=94)
    print(name,len(pos),len(fac),flush=True)
if __name__=='__main__':
    for m in items:review(m)
