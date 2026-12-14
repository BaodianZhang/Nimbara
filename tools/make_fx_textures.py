"""Draws Nimbara's combat effect textures from scratch (no outside art): flipbooks, slash and wind
streaks, rings, glows and manga-style ink shapes. All are white on transparent so the game can tint
them. Run: python tools/make_fx_textures.py  ->  writes assets/fx/*.png
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "fx")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)


def save(name, alpha, rgb=None):
    """alpha: float array 0..1 (H, W). rgb: optional float array (H, W, 3) 0..1, default white."""
    a = np.clip(alpha, 0, 1)
    h, w = a.shape
    if rgb is None:
        rgb = np.ones((h, w, 3))
    img = np.dstack([np.clip(rgb, 0, 1), a])
    Image.fromarray((img * 255).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
    print("wrote", name, w, "x", h)


def blur(arr, r):
    im = Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "L")
    return np.asarray(im.filter(ImageFilter.GaussianBlur(r))).astype(float) / 255


def value_noise(h, w, cell, seed_shift=0, tile=False):
    """smooth noise: random grid upscaled with bicubic resampling"""
    gh, gw = max(2, h // cell), max(2, w // cell)
    g = rng.random((gh, gw))
    if tile:
        g = np.concatenate([g, g[:, :1]], axis=1)
        g = np.concatenate([g, g[:1, :]], axis=0)
        im = Image.fromarray((g * 255).astype(np.uint8), "L").resize((w + w // gw, h + h // gh), Image.BICUBIC)
        return np.asarray(im).astype(float)[:h, :w] / 255
    im = Image.fromarray((g * 255).astype(np.uint8), "L").resize((w, h), Image.BICUBIC)
    return np.asarray(im).astype(float) / 255


def fbm(h, w, base_cell, octaves=4, tile=False):
    total, amp, norm = np.zeros((h, w)), 1.0, 0.0
    cell = base_cell
    for _ in range(octaves):
        total += amp * value_noise(h, w, max(2, cell), tile=tile)
        norm += amp
        amp *= 0.5
        cell //= 2
    return total / norm


def grid(h, w):
    y, x = np.mgrid[0:h, 0:w].astype(float)
    return x, y


# ------------------------------------------------------------------------------------------------
# 1. Slash streak: a long horizontal band, hot white core with fine speed hairlines, tileable left to
#    right so it can scroll along a curved Beam. Fades at top and bottom edges.
def slash_streak():
    w, h = 1024, 256
    x, y = grid(h, w)
    v = (y - h / 2) / (h / 2)  # -1..1 across the band
    core = np.exp(-(v / 0.12) ** 2)
    glow = np.exp(-(v / 0.45) ** 2) * 0.55
    # hairlines: thin horizontal lines of varying brightness, broken along their length
    lines = np.zeros((h, w))
    for _ in range(46):
        yy = rng.normal(0, 0.33)
        thick = rng.uniform(0.006, 0.02)
        bright = rng.uniform(0.25, 0.9)
        period = rng.integers(1, 4)
        phase = rng.uniform(0, 2 * math.pi)
        along = 0.5 + 0.5 * np.sin(x / w * 2 * math.pi * period + phase)
        along = np.clip((along - 0.25) * 1.6, 0, 1)
        lines += bright * np.exp(-((v - yy) / thick) ** 2) * along
    n = fbm(h, w, 128, tile=True)
    a = core + glow * (0.6 + 0.6 * n) + lines * 0.55
    a *= np.clip(1 - np.abs(v) ** 3, 0, 1)
    save("slash_streak", a)


# 2. Wind streak: soft, broken wisps for wind arcs and the Cyclone ribbons, tileable left to right.
def wind_streak():
    w, h = 512, 128
    x, y = grid(h, w)
    v = (y - h / 2) / (h / 2)
    a = np.zeros((h, w))
    for _ in range(14):
        yy = rng.normal(0, 0.35)
        thick = rng.uniform(0.04, 0.12)
        period = rng.integers(1, 3)
        phase = rng.uniform(0, 2 * math.pi)
        along = np.clip(np.sin(x / w * 2 * math.pi * period + phase) * 1.4, 0, 1) ** 1.5
        a += rng.uniform(0.3, 0.8) * np.exp(-((v - yy) / thick) ** 2) * along
    a *= 0.6 + 0.6 * fbm(h, w, 64, tile=True)
    a *= np.clip(1 - np.abs(v) ** 2, 0, 1)
    save("wind_streak", np.clip(a, 0, 1))


# 3. Smoke flipbook, 4x4: a puff that billows out, curls and thins over 16 frames.
def smoke_flipbook():
    cell, n = 256, 4
    big = cell * 2
    def norm(a):
        return (a - a.min()) / (a.max() - a.min())

    n1 = norm(fbm(big, big, 96, octaves=5))
    n2 = norm(fbm(big, big, 40, octaves=4))
    wx = fbm(big, big, 96, octaves=3)
    wy = fbm(big, big, 96, octaves=3)
    sheet = np.zeros((cell * n, cell * n))
    lit = np.zeros((cell * n, cell * n))
    for f in range(16):
        t = f / 15
        x, y = grid(cell, cell)
        cx, cy = cell / 2, cell / 2
        # domain warp: the cloud boils as the warp grows with time
        warp = 18 + 40 * t
        sx = (x + (wx[y.astype(int), x.astype(int)] - 0.5) * warp + t * 60).astype(int) % big
        sy = (y + (wy[y.astype(int), x.astype(int)] - 0.5) * warp - t * 30).astype(int) % big
        noise = n1[sy, sx] * 0.65 + n2[sy, sx] * 0.35
        r = np.hypot(x - cx, y - cy) / (cell / 2)
        radius = 0.78 + 0.18 * t
        falloff = np.clip(1 - (r / radius) ** 1.6, 0, 1)
        # threshold rises over time: the puff thins out from the edges and opens holes
        dens = np.clip((falloff * 0.85 + (noise - 0.5) * 1.5 - (0.2 + 0.4 * t)) * 2.2, 0, 1)
        dens *= (1 - t) ** 0.5
        # texture inside the body, and nothing may touch the frame's edge
        dens *= 0.7 + 0.3 * n2[sy, sx]
        dens *= np.clip((0.96 - r) / 0.2, 0, 1)
        # light from the upper left: compare density with a shifted copy for a lit rim
        shifted = np.roll(np.roll(dens, 6, axis=0), 6, axis=1)
        light = np.clip(0.82 + (dens - shifted) * 0.9, 0.6, 1.0)
        row, col = divmod(f, n)
        sheet[row * cell:(row + 1) * cell, col * cell:(col + 1) * cell] = dens
        lit[row * cell:(row + 1) * cell, col * cell:(col + 1) * cell] = light
    sheet = blur(sheet, 1.0)
    save("smoke_flipbook", sheet, np.dstack([lit, lit, lit * 1.02]))


# 4. Spark flipbook, 4x4: a hot point that flares into a star, crackles, and dies.
def spark_flipbook():
    cell, n = 128, 4
    sheet = np.zeros((cell * n, cell * n))
    for f in range(16):
        t = f / 15
        x, y = grid(cell, cell)
        dx, dy = x - cell / 2, y - cell / 2
        r = np.hypot(dx, dy) / (cell / 2)
        ang = np.arctan2(dy, dx)
        flare = math.sin(min(1, t * 2.2) * math.pi) if t < 0.45 else (1 - t) * 0.9
        rays = np.zeros_like(r)
        k = 4 + (f % 3)
        for i in range(k):
            a0 = i / k * 2 * math.pi + f * 0.37
            d = np.abs(np.angle(np.exp(1j * (ang - a0))))
            rays += np.exp(-(d / 0.05) ** 2) * np.clip(1 - r / (0.3 + 0.7 * flare), 0, 1)
        core = np.exp(-(r / (0.08 + 0.12 * flare)) ** 2)
        a = (core + rays * 0.85) * max(0.05, flare)
        row, col = divmod(f, n)
        sheet[row * cell:(row + 1) * cell, col * cell:(col + 1) * cell] = np.clip(a, 0, 1)
    save("spark_flipbook", sheet)


# 5. Energy aura ring: a swirling ring of streaks, in colour (cyan, violet, gold, rose) for the
#    charged-orb look; spun by the game.
def energy_ring():
    s = 512
    x, y = grid(s, s)
    dx, dy = x - s / 2, y - s / 2
    r = np.hypot(dx, dy) / (s / 2)
    ang = np.arctan2(dy, dx)
    a = np.zeros((s, s))
    hue = np.zeros((s, s))
    for i in range(22):
        start = rng.uniform(0, 2 * math.pi)
        length = rng.uniform(0.6, 1.6)
        rad = rng.uniform(0.55, 0.9)
        th = rng.uniform(0.01, 0.035)
        # arc swirls inward slightly along its length
        rel = np.mod(ang - start, 2 * math.pi)
        inside = rel < length
        u = np.where(inside, rel / length, 0)
        target = rad - 0.08 * u
        band = np.exp(-((r - target) / th) ** 2) * inside * np.sin(np.pi * u) ** 0.7
        a += band * rng.uniform(0.5, 1)
        hue = np.where(band > 0.2, i % 4, hue)
    palette = np.array([[0.55, 0.92, 1.0], [0.78, 0.6, 1.0], [1.0, 0.86, 0.5], [1.0, 0.62, 0.78]])
    rgb = palette[hue.astype(int)]
    # a white-hot thin inner rim ties it together
    a += np.exp(-((r - 0.5) / 0.012) ** 2) * 0.8
    rgb = np.where((np.exp(-((r - 0.5) / 0.012) ** 2) > 0.3)[..., None], 1.0, rgb)
    save("energy_ring", np.clip(a, 0, 1), rgb)


# 6. Shock ring: a crisp bright rim with a soft inner wash, for flat ground shockwaves.
def shock_ring():
    s = 512
    x, y = grid(s, s)
    r = np.hypot(x - s / 2, y - s / 2) / (s / 2)
    rim = np.exp(-((r - 0.9) / 0.025) ** 2)
    wash = np.clip((r - 0.45) / 0.45, 0, 1) ** 2 * (r < 0.92) * 0.35
    n = fbm(s, s, 64)
    a = rim * (0.75 + 0.35 * n) + wash * (0.6 + 0.8 * n)
    save("shock_ring", np.clip(a, 0, 1))


# 7. Core glow: a hard white centre in a soft halo.
def core_glow():
    s = 256
    x, y = grid(s, s)
    r = np.hypot(x - s / 2, y - s / 2) / (s / 2)
    a = np.exp(-(r / 0.12) ** 2) + 0.55 * np.exp(-(r / 0.45) ** 2) + 0.2 * np.exp(-(r / 0.85) ** 2)
    a *= np.clip(1 - r, 0, 1) ** 0.5
    save("core_glow", np.clip(a, 0, 1))


# 8. Glint: a four-pointed star with a long horizontal flare, for blade glints.
def glint_star():
    s = 256
    x, y = grid(s, s)
    dx, dy = (x - s / 2) / (s / 2), (y - s / 2) / (s / 2)
    r = np.hypot(dx, dy)
    h = np.exp(-(dy / 0.025) ** 2) * np.clip(1 - np.abs(dx), 0, 1) ** 1.5
    v = np.exp(-(dx / 0.03) ** 2) * np.clip(1 - np.abs(dy) * 1.3, 0, 1) ** 2
    d1 = np.exp(-(((dx - dy) / 1.414) / 0.02) ** 2) * np.clip(1 - r * 2.2, 0, 1)
    d2 = np.exp(-(((dx + dy) / 1.414) / 0.02) ** 2) * np.clip(1 - r * 2.2, 0, 1)
    core = np.exp(-(r / 0.07) ** 2)
    save("glint_star", np.clip(h + v * 0.8 + (d1 + d2) * 0.45 + core, 0, 1))


# 9. Light streak: a thin needle of light, bright head, long fading tail (impact streaks, sparks).
def light_streak():
    w, h = 512, 64
    x, y = grid(h, w)
    u = x / w
    v = (y - h / 2) / (h / 2)
    width = 0.08 + 0.3 * u ** 2
    a = np.exp(-(v / width) ** 2) * u ** 1.6 * np.clip((1 - u) / 0.04, 0, 1)
    save("light_streak", np.clip(a * 1.2, 0, 1))


# 10-12. Ink slashes: jagged dry-brush strokes, the shapes of a manga impact frame. A crescent
#        swept by a ragged brush: each bristle is its own line that starts and runs dry at its own
#        point and skips in places, the edges are bitten by noise, and splinters and spatter fly off.
def ink_slash(name, seed, bend, thick, flicks):
    local = np.random.default_rng(seed)
    W, H = 2048, 1024
    im = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(im)

    def path(t):
        px = W * (0.03 + 0.94 * t)
        py = H * (0.5 + bend * math.sin(math.pi * t) - bend * 0.5) + H * 0.12 * (t - 0.5)
        return px, py

    def prof(t):
        # loaded brush at the start, thinning to a dry point at the tail
        return math.sin(math.pi * min(1, t ** 0.75)) ** 0.55

    bristles = 70
    steps = 400
    for b in range(bristles):
        across = b / (bristles - 1) * 2 - 1  # -1..1 across the stroke
        edge = abs(across)
        # outer bristles start later and run dry sooner
        t0 = local.uniform(0, 0.08) + edge * 0.06
        t1 = 1 - local.uniform(0, 0.12) - edge ** 2 * local.uniform(0.1, 0.45)
        width = H * thick / bristles * 2.6 * local.uniform(0.7, 1.5)
        gap_seed = local.uniform(0, 100)
        gap_freq = local.uniform(8, 22)
        pts = []
        for k in range(steps):
            t = t0 + (t1 - t0) * k / (steps - 1)
            # dry gaps: where a wobbling wave dips, the bristle leaves no ink (more near the tail)
            dry = math.sin(t * gap_freq + gap_seed) * 0.5 + 0.5
            dry = dry * math.sin(t * gap_freq * 2.3 + gap_seed * 1.7) * 0.5 + 0.5
            if dry < 0.18 + 0.45 * max(0, t - 0.55) + 0.12 * edge:
                if len(pts) > 1:
                    d.line(pts, fill=255, width=max(1, int(width)))
                pts = []
                continue
            px, py = path(t)
            half = H * thick * prof(t)
            pts.append((px, py + across * half))
        if len(pts) > 1:
            d.line(pts, fill=255, width=max(1, int(width)))
    # splinters thrown off the stroke
    for _ in range(flicks):
        t = local.uniform(0.15, 0.97)
        px, py = path(t)
        side = 1 if local.random() < 0.5 else -1
        py += side * H * thick * prof(t) * 0.9
        ang = local.uniform(-0.35, 0.35) + (0 if local.random() < 0.7 else math.pi)
        ang += side * local.uniform(0.05, 0.3)
        length = local.uniform(80, 320)
        width = local.uniform(4, 12)
        pts = []
        for k in range(14):
            q = k / 13
            pts.append((px + math.cos(ang) * length * q, py + math.sin(ang) * length * q))
        for k in range(13):
            w = max(1, int(width * (1 - k / 13)))
            d.line([pts[k], pts[k + 1]], fill=255, width=w)
    # spatter: ink drops along the stroke edges
    for _ in range(flicks * 3):
        t = local.uniform(0.05, 0.98)
        px, py = path(t)
        py += local.choice([-1, 1]) * H * thick * prof(t) * local.uniform(1.05, 1.8)
        px += local.uniform(-30, 30)
        r = local.uniform(2, 9)
        d.ellipse([px - r, py - r, px + r, py + r], fill=255)
    a = np.asarray(im).astype(float) / 255
    # bite the edges: fine noise eats into the ink where it is thin
    bite = fbm(H, W, 24, octaves=3)
    soft = blur(a, 3.0)
    a = np.where(soft < 0.75, a * (bite > 0.38 + 0.25 * (0.75 - soft)), a)
    a = blur(a, 0.8)
    a = np.clip((a - 0.4) * 4, 0, 1)
    img = Image.fromarray((a * 255).astype(np.uint8), "L").resize((1024, 512), Image.LANCZOS)
    save(name, np.asarray(img).astype(float) / 255)


# 13. Focus lines: manga speed lines converging on the centre (impact frames, Gale Dash).
def focus_lines():
    s = 1024
    x, y = grid(s, s)
    dx, dy = x - s / 2, y - s / 2
    r = np.hypot(dx, dy) / (s / 2)
    ang = np.arctan2(dy, dx)
    a = np.zeros((s, s))
    for _ in range(140):
        a0 = rng.uniform(-math.pi, math.pi)
        w0 = rng.uniform(0.002, 0.012)
        start = rng.uniform(0.35, 0.8)
        d = np.abs(np.angle(np.exp(1j * (ang - a0))))
        # wedge: thin near the centre, wider at the edge
        width = w0 * (0.3 + r)
        a += np.exp(-(d / width) ** 2) * np.clip((r - start) / 0.25, 0, 1)
    save("focus_lines", np.clip(a, 0, 1))


# Smear edge: the texture for the mesh smear that follows a blade. u (x) runs along the cut and
# tiles; v (y) runs across the band, inner edge at the top (y=0), outer edge at the bottom.
# A soft streaked body rises toward a hot white leading edge, then a narrow dark rim so the cut
# still reads against bright sky and pale ground, then nothing.
def smear_edge():
    w, h = 512, 256
    x, y = grid(h, w)
    v = y / (h - 1)
    edge, rim0, rim1 = 0.80, 0.915, 0.975
    body = np.clip(v / edge, 0, 1) ** 1.6 * 0.55
    lines = np.zeros((h, w))
    for _ in range(34):
        yy = rng.uniform(0.15, 0.86)
        thick = rng.uniform(0.004, 0.014)
        bright = rng.uniform(0.3, 0.9)
        period = rng.integers(1, 4)
        phase = rng.uniform(0, 2 * math.pi)
        along = 0.5 + 0.5 * np.sin(x / w * 2 * math.pi * period + phase)
        along = np.clip((along - 0.2) * 1.5, 0, 1)
        lines += bright * np.exp(-((v - yy) / thick) ** 2) * along * (yy / edge)
    n = fbm(h, w, 64, tile=True)
    body = body * (0.75 + 0.5 * n) + lines * 0.4
    hot = np.exp(-((v - (edge + rim0) / 2) / 0.05) ** 2)
    a = np.where(v < rim0, np.maximum(body, hot), 0.0)
    rim = (v >= rim0) & (v < rim1)
    a = np.where(rim, 0.85, a)
    a = np.where(v >= rim1, np.clip(1 - (v - rim1) / (1 - rim1), 0, 1) * 0.5, a)
    rgb = np.ones((h, w, 3))
    dark = np.array([0.05, 0.06, 0.12])
    rgb[v >= rim0] = dark
    # a one-pixel soft step between white edge and rim
    a = blur(a, 1.2)
    save("smear_edge", a, rgb)


if __name__ == "__main__":
    import sys
    if len(sys.argv) > 1:
        # draw only the named textures, e.g. python tools/make_fx_textures.py smear_edge
        for name in sys.argv[1:]:
            globals()[name]()
        raise SystemExit
    slash_streak()
    wind_streak()
    smoke_flipbook()
    spark_flipbook()
    energy_ring()
    shock_ring()
    core_glow()
    glint_star()
    light_streak()
    ink_slash("ink_slash_a", 11, 0.32, 0.16, 18)
    ink_slash("ink_slash_b", 23, -0.22, 0.11, 26)
    ink_slash("ink_slash_c", 37, 0.12, 0.2, 14)
    focus_lines()
