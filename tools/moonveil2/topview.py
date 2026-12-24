"""Top-down preview of a Studio heightmap dump (task 019), for when Studio's 3D view can't be captured.

Dump format (from the Luau raycast sampler, tools/moonveil2/README): first line = material names, then one
line per row, two characters per cell from A = 0-9A-Za-z+/: height index (height = idx * 0.75 - 12, relative
to the origin) and material index (1-based), or ".." for no hit. Optional marker lines start with "#":
"#x,z,label" in grid cells.

    python topview.py dump.txt out.png [cell_px=4]
"""
import sys

import numpy as np
from PIL import Image, ImageDraw

COLORS = {
    "Grass": (92, 140, 70), "LeafyGrass": (74, 122, 62), "Ground": (118, 96, 70), "Mud": (88, 70, 54),
    "Rock": (120, 120, 116), "Slate": (92, 98, 104), "Basalt": (60, 60, 66), "Water": (70, 120, 160),
    "Cobblestone": (150, 144, 132), "Sand": (196, 182, 140), "Limestone": (200, 196, 180),
    "Sandstone": (180, 140, 100), "WoodPlanks": (140, 100, 60), "Plastic": (230, 120, 200),
}


A = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz+/"


def main(src, out, px=4):
    lines = [ln for ln in open(src, encoding="utf-8").read().splitlines() if not ln.startswith("<") and ln.strip()]
    names = lines[0].split()
    w = 2
    if names and names[0] == "V3":
        # V3: three characters per cell (height, then a two-character name index); "#r,g,b" names are part colours
        names, w = names[1:], 3
    rows, marks = [], []
    for ln in lines[1:]:
        if ln.startswith("#"):
            x, z, label = ln[1:].split(",", 2)
            marks.append((float(x), float(z), label))
        elif ln.strip():
            rows.append([ln[j:j + w] for j in range(0, len(ln), w)])
    n, m = len(rows), max(len(r) for r in rows)
    h = np.full((n, m), np.nan)
    mat = np.zeros((n, m), dtype=int)
    for k, r in enumerate(rows):
        for i, c in enumerate(r):
            if c[0] != ".":
                idx = A.index(c[1]) + 1 if w == 2 else A.index(c[1]) * 64 + A.index(c[2]) + 1
                h[k, i], mat[k, i] = A.index(c[0]) * 0.75 - 12, idx
    gz, gx = np.gradient(np.nan_to_num(h, nan=np.nanmin(h) - 10))
    light = np.clip(0.75 + (-gx * 0.6 - gz * 0.6) / 2.0 * 0.5, 0.35, 1.25)
    lo, hi = np.nanmin(h), np.nanmax(h)
    img = np.zeros((n, m, 3))
    for k in range(n):
        for i in range(m):
            if np.isnan(h[k, i]):
                img[k, i] = (22, 26, 40)
                continue
            name = names[mat[k, i] - 1]
            if name.startswith("#"):
                base = np.array([float(v) for v in name[1:].split(",")])
            else:
                base = np.array(COLORS.get(name, (255, 0, 255)), float)
            tint = 0.85 + 0.3 * (h[k, i] - lo) / max(hi - lo, 1)
            img[k, i] = np.clip(base * light[k, i] * tint, 0, 255)
    im = Image.fromarray(img.astype(np.uint8)).resize((m * px, n * px), Image.NEAREST)
    d = ImageDraw.Draw(im)
    for x, z, label in marks:
        cx, cz = x * px, z * px
        d.ellipse([cx - 4, cz - 4, cx + 4, cz + 4], outline=(255, 240, 120), width=2)
        d.text((cx + 6, cz - 6), label, fill=(255, 240, 120))
    d.text((6, 6), f"height {lo:.1f} .. {hi:.1f}", fill=(230, 230, 230))
    im.save(out)


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 4)
