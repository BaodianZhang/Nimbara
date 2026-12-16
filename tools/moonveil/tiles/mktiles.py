import sys, json, struct, numpy as np
from collections import defaultdict
name, TILE, DEPTH, out = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), sys.argv[4]
P=np.load(name+'_P.npy'); I=np.load(name+'_I.npy')
c=(P.min(0)+P.max(0))/2; L=P-c           # section-local frame (GLB axes)
cent=L[I].mean(1)
kx=np.floor((cent[:,0]-L[:,0].min())/TILE).astype(int); kz=np.floor((cent[:,2]-L[:,2].min())/TILE).astype(int)
tiles=defaultdict(list)
for t,(a,b) in enumerate(zip(kx,kz)): tiles[(a,b)].append(t)
meshes=[]; manifest=[]
for (a,b),tris in sorted(tiles.items()):
    T=I[tris]; used=np.unique(T); remap={v:i for i,v in enumerate(used)}
    top=L[used]; n=len(top)
    bot=top.copy(); bot[:,1]-=DEPTH
    V=np.vstack([top,bot])
    F=[]
    for tri in T:
        x,y,z=[remap[v] for v in tri]
        F.append((x,y,z)); F.append((z+n,y+n,x+n))
    # boundary edges (used once) -> side walls
    ec=defaultdict(int); ed={}
    for tri in T:
        r=[remap[v] for v in tri]
        for e in ((r[0],r[1]),(r[1],r[2]),(r[2],r[0])):
            k=tuple(sorted(e)); ec[k]+=1; ed[k]=e
    for k,cnt in ec.items():
        if cnt==1:
            u,v=ed[k]
            F.append((v,u,u+n)); F.append((v,u+n,v+n))
    V=V.astype(np.float32); F=np.array(F,dtype=np.uint32)
    mn,mx=V.min(0),V.max(0)
    meshes.append((f'{name}_T{a:02d}_{b:02d}',V,F))
    manifest.append({'name':f'{name}_T{a:02d}_{b:02d}','tris':len(T),'center':((mn+mx)/2).tolist(),'size':(mx-mn).tolist()})
# write GLB
buf=bytearray(); bviews=[]; accs=[]; jm=[]; nodes=[]
def add(arr,target,typ,ctype,minmax=False):
    while len(buf)%4: buf.append(0)
    off=len(buf); buf.extend(arr.tobytes())
    bviews.append({'buffer':0,'byteOffset':off,'byteLength':arr.nbytes,'target':target})
    a={'bufferView':len(bviews)-1,'componentType':ctype,'count':len(arr) if arr.ndim==1 else arr.shape[0],'type':typ}
    if minmax: a['min']=arr.min(0).tolist(); a['max']=arr.max(0).tolist()
    accs.append(a); return len(accs)-1
for nm,V,F in meshes:
    pa=add(V,34962,'VEC3',5126,True); ia=add(F.reshape(-1),34963,'SCALAR',5125)
    jm.append({'name':nm,'primitives':[{'attributes':{'POSITION':pa},'indices':ia,'material':0}]})
    nodes.append({'name':nm,'mesh':len(jm)-1})
while len(buf)%4: buf.append(0)
js={'asset':{'version':'2.0'},'scene':0,'scenes':[{'nodes':list(range(len(nodes)))}],'nodes':nodes,'meshes':jm,
    'materials':[{'name':'Collision','pbrMetallicRoughness':{'baseColorFactor':[0.5,0.5,0.5,1]}}],
    'accessors':accs,'bufferViews':bviews,'buffers':[{'byteLength':len(buf)}]}
jb=json.dumps(js).encode(); jb+=b' '*((4-len(jb)%4)%4)
glb=struct.pack('<4sII',b'glTF',2,12+8+len(jb)+8+len(buf))+struct.pack('<II',len(jb),0x4E4F534A)+jb+struct.pack('<II',len(buf),0x004E4942)+bytes(buf)
open(out,'wb').write(glb)
json.dump({'section':name,'tile':TILE,'depth':DEPTH,'glbCenter':c.tolist(),'tiles':manifest},open(name+'_manifest.json','w'))
print(len(meshes),'tiles', 'max tris',max(m['tris'] for m in manifest),'bytes',len(glb))
