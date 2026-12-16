import glb,numpy as np
def qmat(q):
    x,y,z,w=q
    return np.array([[1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)],[2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)],[2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)]])
want={l.split('|')[0]:np.array([float(v) for v in l.split('|')[1].split(',')]) for l in open('studio_bark.txt').read().split('\n') if l}
found={}
for k in range(1,9):
    js,b=glb.load(f'C:/Users/Intri/Documents/Nimbara-Uploads/Moonveil_Part{k}.glb')
    for n in js['nodes']:
        nm=n.get('name','')
        if nm in want and n.get('mesh') is not None:
            M=qmat(n.get('rotation',[0,0,0,1]))*np.array(n.get('scale',[1,1,1]))
            Ps=[];Is=[];off=0
            for pr in js['meshes'][n['mesh']]['primitives']:
                P=glb.accessor(js,b,pr['attributes']['POSITION']).astype(np.float64)@M.T
                I=glb.accessor(js,b,pr['indices']).reshape(-1,3).astype(np.int64)+off
                Ps.append(P);Is.append(I);off+=len(P)
            P=np.vstack(Ps); err=np.abs((P.max(0)-P.min(0))-want[nm]).max()
            if nm not in found or err<found[nm][0]: found[nm]=(err,k,P,np.vstack(Is),n.get('rotation'))
print('worst size err',max(f[0] for f in found.values()), [ (n,round(f[0],3)) for n,f in found.items() if f[0]>0.02])
for n,f in found.items(): np.save(f'bark/{n}_P.npy',f[2]); np.save(f'bark/{n}_I.npy',f[3])
