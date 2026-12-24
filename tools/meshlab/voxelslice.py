"""voxelslice: draw terrain slices from a VoxelSlice.pack() string.

  python tools/meshlab/voxelslice.py <dump> --plan 191 --plan 197 --sx 1394 --sz 798 -o out/cave.png

  --plan Y   horizontal slice at world height Y (what you would see cutting the hill flat)
  --sx X     vertical section at world X (looking along -X: right = +Z)
  --sz Z     vertical section at world Z (looking along +Z: right = +X)
  --scale N  pixels per stud (default 4)

The dump may be a tool-result file; the VS2 (or old VS1) line is found inside it. Solid voxels are coloured by
material and shaded by occupancy, open air is dark, a white contour marks the 50% surface, and
marks (prompt spots, crystals, spawns) are drawn as yellow dots with their height in the label.
A 4-stud grid helps read thicknesses: count squares between cave air and outside air.
"""
import argparse
import json
import re

import numpy as np
from PIL import Image, ImageDraw

COL = {
    "Air": (18, 20, 30), "Grass": (92, 150, 70), "LeafyGrass": (80, 140, 64), "Ground": (120, 95, 70),
    "Mud": (90, 70, 52), "Rock": (120, 120, 125), "Slate": (88, 96, 110), "Basalt": (60, 62, 70),
    "Sand": (200, 185, 140), "Water": (60, 120, 200), "Limestone": (190, 180, 160), "Sandstone": (180, 140, 100),
    "Granite": (130, 120, 115), "Cobblestone": (130, 125, 118), "Concrete": (150, 150, 150), "Glacier": (170, 210, 230),
    "Snow": (235, 240, 245), "Salt": (220, 220, 225), "Pavement": (140, 140, 140), "Asphalt": (70, 70, 72),
    "Ice": (180, 220, 240), "WoodPlanks": (140, 100, 60), "Brick": (150, 80, 60), "CrackedLava": (200, 80, 40),
}


def load(path):
    raw = open(path, encoding="utf-8", errors="replace").read()
    try:
        d = json.loads(raw)
        if isinstance(d, list):
            raw = "".join(i.get("text", "") for i in d if isinstance(i, dict))
        elif isinstance(d, str):
            raw = d
    except Exception:
        pass
    m = re.search(r"VS2\|[^\s\"]+", raw)
    if m:
        # VS2 (VoxelSlice.pack): palette of real slot colours, two chars per voxel (palette pos, occ*40)
        parts = m.group(0).split("|")
        x0, y0, z0 = (float(v) for v in parts[1].split(","))
        res = float(parts[2])
        nx, ny, nz = (int(v) for v in parts[3].split(","))
        cols = []
        for e in parts[4].split(";"):
            _, rgb = e.split("=")
            cols.append(tuple(float(c) for c in rgb.split(",")))
        a = np.frombuffer(parts[5][: nx * ny * nz * 2].encode("latin-1"), dtype=np.uint8).astype(np.int32) - 48
        a = a.reshape(ny, nz, nx, 2)
        mat = a[..., 0]
        occ = a[..., 1] / 40.0
        marks = []
        if len(parts) > 6 and parts[6]:
            for t in parts[6].split(";"):
                f = t.split(",")
                marks.append((float(f[0]), float(f[1]), float(f[2])))
        return dict(o=(x0, y0, z0), res=res, n=(nx, ny, nz), cols=cols, mat=mat, occ=occ, marks=marks)
    m = re.search(r"VS1\|[^\s\"]+", raw)
    if not m:
        raise SystemExit("no VS1/VS2 dump found")
    parts = m.group(0).split("|")
    x0, y0, z0 = (float(v) for v in parts[1].split(","))
    res = float(parts[2])
    nx, ny, nz = (int(v) for v in parts[3].split(","))
    names = parts[4].split(",")
    data = parts[5]
    marks = []
    if len(parts) > 6 and parts[6]:
        for t in parts[6].split(";"):
            marks.append(tuple(float(v) for v in t.split(",")[:3]))
    a = np.frombuffer(data.encode("latin-1"), dtype=np.uint8).astype(np.int32) - 48
    a = a[: nx * ny * nz].reshape(ny, nz, nx)  # [y][z][x]
    mat = a // 4
    occ = (a % 4 + 0.5) / 4.0
    occ[mat == 0] = 0.0
    cols = [COL.get(n, (200, 0, 200)) for n in names]
    return dict(o=(x0, y0, z0), res=res, n=(nx, ny, nz), cols=cols, mat=mat, occ=occ, marks=marks)


def render(mat2, occ2, cols, scale, res):
    """mat2/occ2 are 2D [rows][cols] with row 0 at the TOP of the image."""
    h, w = occ2.shape
    px = int(res * scale)
    # smooth occupancy by bilinear upsampling so walls read as curves, not voxel blocks
    ys = (np.arange(h * px) + 0.5) / px - 0.5
    xs = (np.arange(w * px) + 0.5) / px - 0.5
    y0 = np.clip(np.floor(ys).astype(int), 0, h - 1)
    y1 = np.clip(y0 + 1, 0, h - 1)
    x0 = np.clip(np.floor(xs).astype(int), 0, w - 1)
    x1 = np.clip(x0 + 1, 0, w - 1)
    fy = np.clip(ys - np.floor(ys), 0, 1)[:, None]
    fx = np.clip(xs - np.floor(xs), 0, 1)[None, :]
    o = (occ2[y0][:, x0] * (1 - fy) * (1 - fx) + occ2[y1][:, x0] * fy * (1 - fx)
         + occ2[y0][:, x1] * (1 - fy) * fx + occ2[y1][:, x1] * fy * fx)
    near = mat2[np.clip(np.round(ys).astype(int), 0, h - 1)][:, np.clip(np.round(xs).astype(int), 0, w - 1)]
    pal = np.array(list(cols) + [(200, 0, 200)] * 72, dtype=np.float32)
    img = pal[near]
    air = np.array(COL["Air"], dtype=np.float32)
    solid = (o >= 0.5)[..., None]
    shade = (0.75 + 0.25 * np.clip(o, 0, 1))[..., None]
    img = np.where(solid, img * shade, air)
    # contour
    edge = np.zeros(o.shape, bool)
    s = o >= 0.5
    edge[1:, :] |= s[1:, :] != s[:-1, :]
    edge[:, 1:] |= s[:, 1:] != s[:, :-1]
    img[edge] = (235, 235, 235)
    # 4-stud grid
    img[:: px, :] = img[:: px, :] * 0.8
    img[:, :: px] = img[:, :: px] * 0.8
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("dump")
    ap.add_argument("--plan", type=float, action="append", default=[])
    ap.add_argument("--sx", type=float, action="append", default=[])
    ap.add_argument("--sz", type=float, action="append", default=[])
    ap.add_argument("--scale", type=float, default=4)
    ap.add_argument("-o", "--out", default="tools/meshlab/out/voxelslice.png")
    a = ap.parse_args()
    d = load(a.dump)
    (x0, y0, z0), res = d["o"], d["res"]
    nx, ny, nz = d["n"]
    panels = []

    def idx(v, o, n):
        return int(np.clip((v - o) // res, 0, n - 1))

    for Y in a.plan:
        j = idx(Y, y0, ny)
        m2, o2 = d["mat"][j][::-1], d["occ"][j][::-1]  # rows = z (top = +z)
        img = render(m2, o2, d["cols"], a.scale, res)
        dr = ImageDraw.Draw(img)
        for (mx, my, mz) in d["marks"]:
            if abs(my - Y) < 10:
                u = (mx - x0) * a.scale
                v = (z0 + nz * res - mz) * a.scale
                dr.ellipse([u - 3, v - 3, u + 3, v + 3], fill=(255, 220, 60))
        dr.text((4, 4), f"plan y={Y:.0f}  x {x0:.0f}..{x0 + nx * res:.0f} (right)  z up", fill=(255, 255, 255))
        panels.append(img)
    for X in a.sx:
        i = idx(X, x0, nx)
        m2, o2 = d["mat"][:, :, i][::-1], d["occ"][:, :, i][::-1]  # rows = y (top = up), cols = z
        img = render(m2, o2, d["cols"], a.scale, res)
        dr = ImageDraw.Draw(img)
        for (mx, my, mz) in d["marks"]:
            if abs(mx - X) < 6:
                u = (mz - z0) * a.scale
                v = (y0 + ny * res - my) * a.scale
                dr.ellipse([u - 3, v - 3, u + 3, v + 3], fill=(255, 220, 60))
        dr.text((4, 4), f"section x={X:.0f}  z {z0:.0f}..{z0 + nz * res:.0f} (right)", fill=(255, 255, 255))
        panels.append(img)
    for Z in a.sz:
        k = idx(Z, z0, nz)
        m2, o2 = d["mat"][:, k, :][::-1], d["occ"][:, k, :][::-1]
        img = render(m2, o2, d["cols"], a.scale, res)
        dr = ImageDraw.Draw(img)
        for (mx, my, mz) in d["marks"]:
            if abs(mz - Z) < 6:
                u = (mx - x0) * a.scale
                v = (y0 + ny * res - my) * a.scale
                dr.ellipse([u - 3, v - 3, u + 3, v + 3], fill=(255, 220, 60))
        dr.text((4, 4), f"section z={Z:.0f}  x {x0:.0f}..{x0 + nx * res:.0f} (right)", fill=(255, 255, 255))
        panels.append(img)
    if not panels:
        raise SystemExit("ask for at least one --plan/--sx/--sz")
    W = sum(p.width for p in panels) + 8 * (len(panels) - 1)
    H = max(p.height for p in panels)
    sheet = Image.new("RGB", (W, H), (0, 0, 0))
    x = 0
    for p in panels:
        sheet.paste(p, (x, 0))
        x += p.width + 8
    import os
    os.makedirs(os.path.dirname(a.out) or ".", exist_ok=True)
    sheet.save(a.out)
    print(a.out, sheet.size)


if __name__ == "__main__":
    main()
