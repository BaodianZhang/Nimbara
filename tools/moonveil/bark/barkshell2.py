import sys,json,struct,numpy as np,os
from collections import defaultdict
CELL=float(sys.argv[1]); THICK=float(sys.argv[2]); out=sys.argv[3]; only=sys.argv[4].split(',') if len(sys.argv)>4 else None
names=[l.split('|')[0] for l in open('studio_bark.txt').read().split('\n') if l]
if only: names=[n for n in names if n in only]
meshes=[];manifest=[]
for nm in names:
    P=np.load(f'bark/{nm}_P.npy'); I=np.load(f'bark/{nm}_I.npy')
    c=(P.min(0)+P.max(0))/2; L=P-c; H=L[:,1].max()-L[:,1].min(); y0=L[:,1].min()
    cut=y0+min(max(H*0.6,8),24)
    tri=L[I]; fn=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
    vn=np.zeros_like(L)
    for k in range(3): np.add.at(vn,I[:,k],fn)
    vn/=np.maximum(np.linalg.norm(vn,axis=1,keepdims=True),1e-9)
    cent=tri.mean(1); keep=np.where(cent[:,1]<cut)[0]
    mn=L.min(0)
    low=y0+8
    key3=np.floor((cent-mn)/3).astype(int); key6=np.floor((cent-mn)/6).astype(int)
    cells=defaultdict(list)
    for t in keep:
        if cent[t,1]<low: cells[('L',)+tuple(key3[t])].append(t)
        else: cells[('H',)+tuple(key6[t])].append(t)
    short=nm.replace('_Bark0','').replace('_Bark_','B')
    for (zone,a,b,d),tris in sorted(cells.items()):
        T=I[tris]; used=np.unique(T); remap={v:i for i,v in enumerate(used)}
        top=L[used]; n=len(top); inner=top-vn[used]*THICK
        V=np.vstack([top,inner]); F=[]
        for t3 in T:
            x,y,z=[remap[v] for v in t3]; F.append((x,y,z)); F.append((z+n,y+n,x+n))
        ec=defaultdict(int); ed={}
        for t3 in T:
            r=[remap[v] for v in t3]
            for e in ((r[0],r[1]),(r[1],r[2]),(r[2],r[0])):
                k=tuple(sorted(e)); ec[k]+=1; ed[k]=e
        for k,cnt in ec.items():
            if cnt==1:
                u,v=ed[k]; F.append((v,u,u+n)); F.append((v,u+n,v+n))
        V=V.astype(np.float32); F=np.array(F,dtype=np.uint32)
        lo,hi=V.min(0),V.max(0)
        cn=f'{short}_{zone}{a:02d}_{b:02d}_{d:02d}'
        meshes.append((cn,V,F)); manifest.append({'tree':nm,'name':cn,'center':((lo+hi)/2).tolist(),'tris':len(T)})
buf=bytearray(); bviews=[]; accs=[]; jm=[]; nodes=[]
def add(arr,target,typ,ctype,minmax=False):
    while len(buf)%4: buf.append(0)
    off=len(buf); buf.extend(arr.tobytes())
    bviews.append({'buffer':0,'byteOffset':off,'byteLength':arr.nbytes,'target':target})
    a={'bufferView':len(bviews)-1,'componentType':ctype,'count':len(arr) if arr.ndim==1 else arr.shape[0],'type':typ}
    if minmax: a['min']=arr.min(0).tolist(); a['max']=arr.max(0).tolist()
    accs.append(a); return len(accs)-1
for cn,V,F in meshes:
    pa=add(V,34962,'VEC3',5126,True); ia=add(F.reshape(-1),34963,'SCALAR',5125)
    jm.append({'name':cn,'primitives':[{'attributes':{'POSITION':pa},'indices':ia,'material':0}]}); nodes.append({'name':cn,'mesh':len(jm)-1})
while len(buf)%4: buf.append(0)
js={'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],'nodes':nodes,'meshes':jm,'materials':[{'name':'Collision','pbrMetallicRoughness':{'baseColorFactor':[0.5,0.5,0.5,1]}}],'accessors':accs,'bufferViews':bviews,'buffers':[{'byteLength':len(buf)}]}
jb=json.dumps(js).encode(); jb+=b' '*((4-len(jb)%4)%4)
open(out,'wb').write(struct.pack('<4sII',b'glTF',2,12+8+len(jb)+8+len(buf))+struct.pack('<II',len(jb),0x4E4F534A)+jb+struct.pack('<II',len(buf),0x004E4942)+bytes(buf))
json.dump(manifest,open(os.path.basename(out)+'.json','w'))
from collections import Counter
cc=Counter(m['tree'] for m in manifest)
print(len(meshes),'cells; bytes',len(buf),'max tris',max(m['tris'] for m in manifest),'per tree min/max',min(cc.values()),max(cc.values()),'ref',manifest[0]['name'],manifest[0]['center'])
