import glb,numpy as np
secs={1:['Highland95_140','Highland95_210','Highland00_140'],3:['Highland00_350','Highland00_000','Highland95_000','Highland95_350'],4:['Highland00_210','Highland00_280','Highland00_070'],8:['Highland95_280']}
for k,names in secs.items():
    js,b=glb.load(f'C:/Users/Intri/Documents/Nimbara-Uploads/Moonveil_Part{k}.glb')
    for n in js['nodes']:
        if n.get('name') in names:
            Ps=[];Is=[];off=0
            for pr in js['meshes'][n['mesh']]['primitives']:
                P=glb.accessor(js,b,pr['attributes']['POSITION']).astype(np.float64)*1.7
                I=glb.accessor(js,b,pr['indices']).reshape(-1,3).astype(np.int64)+off
                Ps.append(P);Is.append(I);off+=len(P)
            short='h'+n['name'][8:]
            np.save(short+'_P.npy',np.vstack(Ps)); np.save(short+'_I.npy',np.vstack(Is))
            print(short,off,sum(len(i) for i in Is))
