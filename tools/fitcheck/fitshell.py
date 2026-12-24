"""FitShell: fitted invisible collision for a mesh, cut from its real triangles.

The visible surface is cut into small patches; each patch is extruded a little inward into a closed solid, so a
PreciseConvexDecomposition MeshPart made from it hugs the art (Roblox's own collision for a whole mesh is a loose
hull). Generalises tools/moonveil/bark/barkshell2.py.

  python fitshell.py extract LIST WORK        # LIST lines: name|sx,sy,sz  (Studio Size). Finds each mesh in the
                                              # Moonveil source GLBs by size, saves WORK/<name>_P.npy, _I.npy
  python fitshell.py cut LIST WORK OUT.glb [top=4] [side=8] [thick=1.5]
                                              # cells for every listed mesh -> one GLB + OUT.glb.json manifest
  python fitshell.py pack LIST WORK PREFIX [maxcells=1500] [top=8] [side=24] [thick=1.5]
                                              # same, split into upload-sized PREFIX_00.glb, PREFIX_01.glb ...

Frames: vertices are the GLB node's mesh with its rotation and scale applied, centred on the bounding-box centre,
which is the MeshPart's own frame in Studio after upload. Install a cell at
    rock.CFrame * CFrame.new(-cx, cy, -cz)
where (cx, cy, cz) is the cell centre from the manifest (the same flip the ground tiles use).
Cells: walkable patches (normal.Y >= 0.6) on a `top`-stud grid, other upward or sideways patches on a `side`-stud
grid; patches facing down (normal.Y < -0.35) are skipped (undersides nobody stands on).
"""
import sys, os, json, struct
import numpy as np
from collections import defaultdict

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'moonveil', 'tiles'))
import glb  # noqa: E402

SOURCES = [f'C:/Users/Intri/Documents/Nimbara-Uploads/Moonveil_Part{k}.glb' for k in range(1, 9)]


def qmat(q):
    x, y, z, w = q
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def read_list(path):
    out = []
    for line in open(path).read().split('\n'):
        if line.strip():
            parts = line.split('|')
            out.append((parts[0], np.array([float(v) for v in parts[1].split(',')])))
    return out


def extract(list_path, work, prefix='Outcrop'):
    want = read_list(list_path)
    os.makedirs(work, exist_ok=True)
    cands = []  # (size, k, P, I)
    for k, src in enumerate(SOURCES, 1):
        js, b = glb.load(src)
        for n in js['nodes']:
            if n.get('mesh') is None or not n.get('name', '').startswith(prefix):
                continue
            M = qmat(n.get('rotation', [0, 0, 0, 1])) * np.array(n.get('scale', [1, 1, 1]))
            Ps, Is, off = [], [], 0
            for pr in js['meshes'][n['mesh']]['primitives']:
                P = glb.accessor(js, b, pr['attributes']['POSITION']).astype(np.float64) @ M.T
                I = glb.accessor(js, b, pr['indices']).reshape(-1, 3).astype(np.int64) + off
                Ps.append(P); Is.append(I); off += len(P)
            P = np.vstack(Ps)
            cands.append((P.max(0) - P.min(0), k, P, np.vstack(Is)))
    sizes = np.array([c[0] for c in cands])
    worst, missing = 0.0, []
    for name, size in want:
        err = np.abs(sizes - size).max(1)
        i = int(err.argmin())
        if err[i] > 0.01:
            missing.append((name, float(err[i])))
            continue
        worst = max(worst, float(err[i]))
        _, _, P, I = cands[i]
        c = (P.min(0) + P.max(0)) / 2
        np.save(os.path.join(work, f'{name}_P.npy'), P - c)
        np.save(os.path.join(work, f'{name}_I.npy'), I)
    print(f'{len(want) - len(missing)}/{len(want)} matched, worst size error {worst:.4f}; missing {missing[:10]}')


def cells_for(L, I, top, side, thick, cap=None):
    tri = L[I]
    fn = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
    area = np.linalg.norm(fn, axis=1)
    ny = fn[:, 1] / np.maximum(area, 1e-12)
    vn = np.zeros_like(L)
    for k in range(3):
        np.add.at(vn, I[:, k], fn)
    vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 1e-9)
    cent = tri.mean(1)
    mn = L.min(0)
    groups = defaultdict(list)
    for t in range(len(I)):
        if area[t] < 1e-9 or ny[t] < -0.35:
            continue
        if cap is not None and cent[t, 1] < cap:
            continue
        if ny[t] >= 0.6:
            key = ('T',) + tuple(np.floor((cent[t] - mn) / top).astype(int))
        else:
            key = ('S',) + tuple(np.floor((cent[t] - mn) / side).astype(int))
        groups[key].append(t)
    out = []
    for key, tris in sorted(groups.items()):
        T = I[tris]
        used = np.unique(T)
        remap = {v: i for i, v in enumerate(used)}
        surf = L[used]
        n = len(surf)
        inner = surf - vn[used] * thick
        V = np.vstack([surf, inner])
        F = []
        for t3 in T:
            x, y, z = [remap[v] for v in t3]
            F.append((x, y, z)); F.append((z + n, y + n, x + n))
        ec, ed = defaultdict(int), {}
        for t3 in T:
            r = [remap[v] for v in t3]
            for e in ((r[0], r[1]), (r[1], r[2]), (r[2], r[0])):
                kk = tuple(sorted(e)); ec[kk] += 1; ed[kk] = e
        for kk, cnt in ec.items():
            if cnt == 1:
                u, v = ed[kk]
                F.append((v, u, u + n)); F.append((v, u + n, v + n))
        out.append((key, V.astype(np.float32), np.array(F, dtype=np.uint32), len(T)))
    return out


def write_glb(meshes, out):
    buf = bytearray(); bviews = []; accs = []; jm = []; nodes = []

    def add(arr, target, typ, ctype, minmax=False):
        while len(buf) % 4:
            buf.append(0)
        off = len(buf); buf.extend(arr.tobytes())
        bviews.append({'buffer': 0, 'byteOffset': off, 'byteLength': arr.nbytes, 'target': target})
        a = {'bufferView': len(bviews) - 1, 'componentType': ctype,
             'count': len(arr) if arr.ndim == 1 else arr.shape[0], 'type': typ}
        if minmax:
            a['min'] = arr.min(0).tolist(); a['max'] = arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    for cn, V, F in meshes:
        pa = add(V, 34962, 'VEC3', 5126, True)
        ia = add(F.reshape(-1), 34963, 'SCALAR', 5125)
        jm.append({'name': cn, 'primitives': [{'attributes': {'POSITION': pa}, 'indices': ia, 'material': 0}]})
        nodes.append({'name': cn, 'mesh': len(jm) - 1})
    while len(buf) % 4:
        buf.append(0)
    js = {'asset': {'version': '2.0'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}], 'nodes': nodes,
          'meshes': jm, 'materials': [{'name': 'Collision', 'pbrMetallicRoughness': {'baseColorFactor': [0.5, 0.5, 0.5, 1]}}],
          'accessors': accs, 'bufferViews': bviews, 'buffers': [{'byteLength': len(buf)}]}
    jb = json.dumps(js).encode(); jb += b' ' * ((4 - len(jb) % 4) % 4)
    with open(out, 'wb') as f:
        f.write(struct.pack('<4sII', b'glTF', 2, 12 + 8 + len(jb) + 8 + len(buf)))
        f.write(struct.pack('<II', len(jb), 0x4E4F534A) + jb)
        f.write(struct.pack('<II', len(buf), 0x004E4942) + bytes(buf))
    return len(buf)


def cut(list_path, work, out, top=4.0, side=8.0, thick=1.5, caps=None):
    want = read_list(list_path)
    caps = caps or {}
    meshes, manifest = [], []
    for name, _ in want:
        pf = os.path.join(work, f'{name}_P.npy')
        if not os.path.exists(pf):
            continue
        L = np.load(pf); I = np.load(os.path.join(work, f'{name}_I.npy'))
        for key, V, F, nt in cells_for(L, I, top, side, thick, caps.get(name)):
            cn = f'{name}_{key[0]}{key[1]:02d}_{key[2]:02d}_{key[3]:02d}'
            lo, hi = V.min(0), V.max(0)
            meshes.append((cn, V, F))
            manifest.append({'part': name, 'name': cn, 'center': ((lo + hi) / 2).tolist(), 'tris': nt})
    nbytes = write_glb(meshes, out)
    json.dump(manifest, open(out + '.json', 'w'))
    per = defaultdict(int)
    for m in manifest:
        per[m['part']] += 1
    print(f'{len(meshes)} cells for {len(per)} meshes; {nbytes / 1e6:.1f} MB; per mesh min {min(per.values())} '
          f'max {max(per.values())}')


def pack(list_path, work, prefix, maxcells=1500, top=8.0, side=24.0, thick=1.5):
    """Like cut, but splits into prefix_00.glb, prefix_01.glb ... of at most maxcells cells each (Roblox's
    Open Cloud model import fails with 'Unknown Error' on files of ~5,000 meshes; ~1,500 import fine)."""
    want = read_list(list_path)
    batches, cur, n = [], [], 0
    for name, _ in want:
        pf = os.path.join(work, f'{name}_P.npy')
        if not os.path.exists(pf):
            continue
        L = np.load(pf); I = np.load(os.path.join(work, f'{name}_I.npy'))
        cells = cells_for(L, I, top, side, thick)
        if cur and n + len(cells) > maxcells:
            batches.append(cur); cur, n = [], 0
        cur.append((name, cells)); n += len(cells)
    if cur:
        batches.append(cur)
    for k, batch in enumerate(batches):
        meshes, manifest = [], []
        for name, cells in batch:
            for key, V, F, nt in cells:
                cn = f'{name}_{key[0]}{key[1]:02d}_{key[2]:02d}_{key[3]:02d}'
                lo, hi = V.min(0), V.max(0)
                meshes.append((cn, V, F))
                manifest.append({'part': name, 'name': cn, 'center': ((lo + hi) / 2).tolist(), 'tris': nt})
        out = f'{prefix}_{k:02d}.glb'
        nbytes = write_glb(meshes, out)
        json.dump(manifest, open(out + '.json', 'w'))
        print(f'{out}: {len(meshes)} cells, {len(batch)} meshes, {nbytes / 1e6:.1f} MB')


if __name__ == '__main__':
    cmd = sys.argv[1]
    if cmd == 'extract':
        extract(sys.argv[2], sys.argv[3])
    elif cmd == 'pack':
        kw = {k: float(v) for k, v in (a.split('=') for a in sys.argv[5:])}
        if 'maxcells' in kw:
            kw['maxcells'] = int(kw['maxcells'])
        pack(sys.argv[2], sys.argv[3], sys.argv[4], **kw)
    elif cmd == 'cut':
        kw = dict(a.split('=') for a in sys.argv[5:])
        caps = json.load(open(kw.pop('caps'))) if 'caps' in kw else None
        cut(sys.argv[2], sys.argv[3], sys.argv[4], caps=caps, **{k: float(v) for k, v in kw.items()})
