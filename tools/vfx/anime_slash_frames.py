"""Anime slash frame generator: the reference recipe (Candletales VFX Graph breakdown, user video
2026-12-25), ported to plain math so it can be checked as pictures before it runs in Roblox.

Layers, each a ring in polar UV (u along the arc 0 = tail .. 1 = head, v across 0 = inner .. 1 = outer):
  1. mesh        : a ring arc, ARC degrees
  2. slide       : brush stroke B(u + offset), offset 1 -> 0 over the first half of the life
  3. erode       : a pixel dies when noise < erosion (+ more in the faded tail); erosion 0.3 -> 1
  4. edge        : only the leading edge of the stroke, drawn brighter than white (bloom)
  5. wind        : same ring a little bigger and see-through, stretched noise cuts it into streaks
The same math lives in src/client/AnimeSlash.luau (keep both in step).

usage: python anime_slash_frames.py <outdir> [frames]
writes main_XX.png, edge_XX.png, wind_XX.png and sheet.png (all composited over a dark floor).
"""
import math
import os
import sys

import numpy as np

N = 128
ARC = math.radians(250)
R0, R1 = 0.50, 0.98
FRAMES = 10


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def value_noise(x, y, seed):
    """cheap tileable-ish value noise (the Luau side uses math.noise; same character, not same values)"""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    xf, yf = x - xi, y - yi

    def h(a, b):
        v = np.sin(a * 127.1 + b * 311.7 + seed * 74.7) * 43758.5453
        return v - np.floor(v)

    u, w = xf * xf * (3 - 2 * xf), yf * yf * (3 - 2 * yf)
    return (h(xi, yi) * (1 - u) + h(xi + 1, yi) * u) * (1 - w) + (h(xi, yi + 1) * (1 - u) + h(xi + 1, yi + 1) * u) * w


def fbm(x, y, seed):
    return value_noise(x, y, seed) * 0.62 + value_noise(x * 2.1, y * 2.1, seed + 3) * 0.38


# polar coordinates of every pixel
ys, xs = np.mgrid[0:N, 0:N]
px = (xs + 0.5) / N * 2 - 1
pz = (ys + 0.5) / N * 2 - 1
r = np.sqrt(px * px + pz * pz)
theta = np.mod(np.arctan2(pz, px), 2 * math.pi)
U = theta / ARC  # >1 outside the arc
V = (r - R0) / (R1 - R0)
inside = (U <= 1) & (V >= 0) & (V <= 1)

# the jagged bite of the leading edge (a function of v), and the noise fields
jag = (fbm(V * 4.0, np.zeros_like(V) + 0.3, 11) - 0.5) * 0.07 - 0.05 * np.sin(V * math.pi) ** 2
NOISE = fbm(U * 5.0, V * 22.0, 5) * 0.8 + fbm(U * 30.0, V * 30.0, 2) * 0.2  # dry-brush streaks along the arc
WIND = fbm(U * 3.0, V * 26.0, 9)  # stretched across: streaks that follow the curve


def brush(u):
    """the stroke texture B(u', v): solid head with a bitten leading edge, a long gradient tail, and
    a crescent profile (thin at the tail, full width at the head; the outer side stays sharp)"""
    head = 0.9 + jag
    on = u <= head
    tail = smooth(0.0, 0.85, u)
    thick = 0.1 + 0.9 * np.clip(u, 0, 1) ** 0.85
    prof = smooth(1 - thick, 1 - thick + 0.18, V) * (1 - smooth(0.93, 1.0, V))
    return np.where(on, tail * prof, 0.0), head


def frame(t):
    offset = max(0.0, 0.75 * (1 - t / 0.2))
    u = U + offset
    b, head = brush(u)
    erosion = 0.3 + 0.7 * max(0.0, (t - 0.32) / 0.68) ** 1.15
    # the tail (low b) dies first; the soft step keeps the grain from aliasing
    alive = smooth(erosion - 0.04, erosion + 0.06, NOISE + b * 0.35 - 0.12)
    main = np.where(inside, b * alive, 0)
    # leading edge: a band just behind the bite
    e = smooth(head - 0.07, head - 0.015, u) * (u <= head)
    edge = np.where(inside, e * (b > 0.05) * smooth(erosion - 0.1, erosion + 0.02, NOISE + 0.2), 0)
    # wind: its own sweep a touch behind, streaks, gone faster
    uw = U + max(0.0, 0.8 * (1 - t / 0.28))
    bw, _ = brush(uw)
    ew = 0.0 + 0.95 * max(0.0, (t - 0.15) / 0.85) ** 0.9
    wind = np.where(inside, bw * smooth(ew, ew + 0.12, WIND) * 0.55, 0)
    shade = 0.5 + 0.5 * np.clip(0.55 * smooth(0.2, 1, V) + 0.45 * np.clip(u, 0, 1) ** 1.5, 0, 1)
    return main, edge, wind, shade


def composite(main, edge, wind, col=(94, 206, 217), edgec=(245, 255, 250)):
    from PIL import Image

    bg = np.zeros((N, N, 3)) + np.array([14, 18, 30])
    out = bg.copy()
    white = np.array([255, 255, 255])
    for layer, c, k in ((wind, col, 0.6), (main, None, 1.0), (edge, edgec, 1.6)):
        a = np.clip(layer * k, 0, 1)[..., None]
        cc = np.array(col) * (1 - 0.5 * a) + white * 0.5 * a if c is None else np.array(c)
        out = out * (1 - a) + cc * a
    # cheap bloom
    glow = np.clip(edge * 1.2 + main * 0.25, 0, 1)
    from PIL import ImageFilter

    g = Image.fromarray((glow * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(4))
    g = np.asarray(g, dtype=float)[..., None] / 255
    out = out + g * np.array(col) * 0.7
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def main():
    from PIL import Image

    out = sys.argv[1]
    n = int(sys.argv[2]) if len(sys.argv) > 2 else FRAMES
    os.makedirs(out, exist_ok=True)
    tiles = []
    for i in range(n):
        t = (i + 0.5) / n
        m, e, w, _ = frame(t)
        im = composite(m, e, w).resize((256, 256), Image.LANCZOS)
        im.save(os.path.join(out, f"frame_{i:02d}.png"))
        tiles.append(im)
    cols = 5
    rows = math.ceil(len(tiles) / cols)
    sheet = Image.new("RGB", (cols * 256, rows * 256))
    for i, im in enumerate(tiles):
        sheet.paste(im, ((i % cols) * 256, (i // cols) * 256))
    sheet.save(os.path.join(out, "sheet.png"))


if __name__ == "__main__":
    main()
