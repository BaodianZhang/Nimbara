"""caveview: a 3D cutaway of terrain voxels (VoxelSlice.pack, VS2) so caves, tunnels and overhangs can be
looked at from any angle without a Studio viewport.

  python tools/meshlab/caveview.py <dump> -o out/cave.png --views y200p25,y160p35 --cut "x>1396" --cut "y>206"

  --cut AXIS>V / AXIS<V   drop every triangle whose centre is past the plane (cut the near wall away to see
                          inside; repeatable). AXIS is x, y or z in world studs.
  --views                 meshview view names or y<yaw>p<pitch> (yaw 0 looks along -Z... see meshview.rot)
  --persp K               perspective (camera K extents from the centre), 0 = orthographic
  --size N                pixels per view
  --zoom Z                zoom in on the centre (or --focus x,y,z)
  --mesh DUMP             also draw a MeshForge dump in world coordinates (props, crystals, altars), e.g.
                          a scene builder made in Studio; several chunk files join with '+'

Solid terrain is a marching-cubes surface of the solid occupancy, upsampled 2x so it reads like the smooth
terrain Studio draws (not 4-stud blocks); each vertex takes the colour of the nearest solid voxel's
material (custom slots keep their real shades). Water is a separate translucent surface. Marks from the
dump are drawn as glowing yellow octahedra with their labels, so prompts, spawns and props can be
checked against the rock around them.
"""
import argparse
import os
import re
import sys

import numpy as np
from PIL import ImageDraw
from scipy import ndimage
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import meshview  # noqa: E402


def load(path):
    raw = meshview.raw_text(path)
    m = re.search(r"VS2\|[^\s\"]+", raw)
    if not m:
        raise SystemExit("no VS2 dump found (pack with VoxelSlice.pack)")
    parts = m.group(0).split("|")
    o = np.array([float(v) for v in parts[1].split(",")])
    res = float(parts[2])
    nx, ny, nz = (int(v) for v in parts[3].split(","))
    pal = []
    for e in parts[4].split(";"):
        idx, rgb = e.split("=")
        pal.append((int(idx), np.array([float(c) for c in rgb.split(",")]) / 255.0))
    data = parts[5]
    a = np.frombuffer(data[: nx * ny * nz * 2].encode("latin-1"), dtype=np.uint8).astype(np.int32) - 48
    a = a.reshape(ny, nz, nx, 2)
    mat = a[..., 0]
    occ = a[..., 1] / 40.0
    marks = []
    if len(parts) > 6 and parts[6]:
        for t in parts[6].split(";"):
            f = t.split(",")
            marks.append((np.array([float(f[0]), float(f[1]), float(f[2])]), f[3] if len(f) > 3 else ""))
    return o, res, (nx, ny, nz), pal, mat, occ, marks


def surface(field, o, res, level=0.5, up=2):
    """field[y][z][x] -> verts (world xyz), faces. The sides are padded with their own edge values (open
    box: the cut through the hill shows as an edge, not a wall), the top with air so ground has a surface."""
    f = np.pad(field, 1, mode="edge")
    f[-1] = 0.0
    if up > 1:
        f = ndimage.zoom(f, up, order=1)
    if f.max() < level or f.min() > level:
        return np.zeros((0, 3)), np.zeros((0, 3), int)
    v, faces, _, _ = measure.marching_cubes(f, level=level, spacing=(res / up,) * 3)
    # v is (y, z, x) in studs from the padded corner; voxel centres sit at (i + 0.5) * res
    world = np.stack([v[:, 2], v[:, 0], v[:, 1]], 1) - res + res * 0.5 + o
    return world, faces[:, [0, 2, 1]]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump")
    ap.add_argument("-o", "--out", default="tools/meshlab/out/caveview.png")
    ap.add_argument("--views", default="y200p25,y150p40,top")
    ap.add_argument("--cut", action="append", default=[])
    ap.add_argument("--persp", type=float, default=0.0)
    ap.add_argument("--size", type=int, default=520)
    ap.add_argument("--zoom", type=float, default=1.0)
    ap.add_argument("--focus", default=None)
    ap.add_argument("--mesh", default=None)
    a = ap.parse_args()

    o, res, (nx, ny, nz), pal, mat, occ, marks = load(a.dump)
    colours = np.array([c for _, c in pal] + [np.array([0.6, 0.6, 0.6])])
    water_pos = [k for k, (idx, _) in enumerate(pal) if idx == 255]
    liquid = np.isin(mat, water_pos).astype(float) if water_pos else np.zeros_like(occ)
    solid_mask = occ >= 0.3
    # nearest solid voxel for every cell -> its material colour
    _, ind = ndimage.distance_transform_edt(~solid_mask, return_indices=True)
    near_mat = mat[ind[0], ind[1], ind[2]]

    V, F = surface(occ, o, res)
    vi = np.clip(((V - o) / res).astype(int), 0, [nx - 1, ny - 1, nz - 1])
    C = colours[np.clip(near_mat[vi[:, 1], vi[:, 2], vi[:, 0]], 0, len(colours) - 1)]
    G = ["rock"] * len(V)
    WV, WF = surface(liquid, o, res, level=0.5)
    if len(WV):
        F = np.vstack([F, WF + len(V)])
        V = np.vstack([V, WV])
        C = np.vstack([C, np.tile([0.35, 0.6, 0.85], (len(WV), 1))])
        G += ["water"] * len(WV)
    # props from a MeshForge scene dump, already in world studs
    if a.mesh:
        d = meshview.load_any(a.mesh)
        MV = np.array(d["v"], float).reshape(-1, 3)
        MC = np.array(d["c"], float).reshape(-1, 4)[:, :3]
        if "s" in d and not d.get("packed"):
            MV /= d["s"]
            MC /= 255.0
        MF = np.array(d["f"], int).reshape(-1, 3)
        MG = d.get("g") or ["main"] * len(MV)
        if MG and isinstance(MG[0], list):
            MG = [name for name, count in MG for _ in range(count)]
        F = np.vstack([F, MF + len(V)])
        V = np.vstack([V, MV])
        C = np.vstack([C, MC])
        G += MG
    # marks: small octahedra
    for p, _ in marks:
        base = len(V)
        r = 0.9
        pts = [p + d for d in (np.array([r, 0, 0]), np.array([-r, 0, 0]), np.array([0, r, 0]), np.array([0, -r, 0]), np.array([0, 0, r]), np.array([0, 0, -r]))]
        V = np.vstack([V, pts])
        C = np.vstack([C, np.tile([1.0, 0.85, 0.25], (6, 1))])
        G += ["glow"] * 6
        for t in ((0, 2, 4), (4, 2, 1), (1, 2, 5), (5, 2, 0), (4, 3, 0), (1, 3, 4), (5, 3, 1), (0, 3, 5)):
            F = np.vstack([F, [base + t[0], base + t[1], base + t[2]]])
    # cuts
    keep = np.ones(len(F), bool)
    cen = V[F].mean(1)
    for c in a.cut:
        m = re.match(r"([xyz])\s*([<>])\s*(-?[\d.]+)", c)
        if not m:
            raise SystemExit("bad --cut " + c)
        ax = "xyz".index(m.group(1))
        val = float(m.group(3))
        past = cen[:, ax] > val if m.group(2) == ">" else cen[:, ax] < val
        keep &= ~past | np.array([G[f[0]] == "glow" for f in F])
    F = F[keep]
    used = np.unique(F)
    remap = -np.ones(len(V), int)
    remap[used] = np.arange(len(used))
    V, C, G = V[used], C[used], [G[i] for i in used]
    F = remap[F]
    C4 = np.hstack([C, np.ones((len(C), 1))])
    N = meshview.normals(V, F)
    lo, hi = V.min(0), V.max(0)
    centre = (lo + hi) / 2 if a.focus is None else np.array([float(t) for t in a.focus.split(",")])
    ext = np.linalg.norm(hi - lo)
    scale = a.size * 0.85 / ext * a.zoom
    tiles = []
    for vw in a.views.split(","):
        im = meshview.render(V, N, F, C4, G, {"water": 0.55, "crystal": 0.85}, vw, a.size, centre, scale,
                             f"{vw}  cuts {' '.join(a.cut) or '-'}", a.persp, ext, ("glow",))
        # labels for marks
        d = ImageDraw.Draw(im)
        R = meshview.rot(*meshview.view_angles(vw))
        for p, label in marks:
            v = (p - centre) @ R.T
            k = 1.0
            if a.persp > 0:
                dist = a.persp * ext
                k = dist / max(dist - v[2], 1e-3)
            sx = a.size / 2 + v[0] * scale * k
            sy = a.size / 2 - v[1] * scale * k
            if label:
                d.text((sx + 6, sy - 6), label, fill=(255, 230, 120))
        tiles.append(im)
    cols = min(len(tiles), 3)
    rows = (len(tiles) + cols - 1) // cols
    from PIL import Image
    sheet = Image.new("RGB", (cols * a.size, rows * a.size))
    for k, t in enumerate(tiles):
        sheet.paste(t, ((k % cols) * a.size, (k // cols) * a.size))
    os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    sheet.save(a.out)
    print(a.out, sheet.size, "tris", len(F))


if __name__ == "__main__":
    main()
