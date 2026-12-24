"""meshview: render a MeshForge dump from several views, so models can be judged without Studio (task 021).

    python meshview.py dump.json out.png [--alpha fins=0.68] [--views side,top,front,three,below] [--size 520]
                       [--recolor palette.json]

--recolor tries a palette without Studio: a JSON list of [[r,g,b], [r,g,b]] pairs (0-255, from -> to); every
vertex within 0.05 of a "from" colour (the nearest one) takes its "to" colour.

The dump is MeshForge:dump() JSON ({v, c, f, g}); it may also be a Studio tool-result file that contains
the JSON string somewhere inside (the first {...} with "v" is used). Shading: soft key light from the upper
front, cool fill, warm rim, smooth normals, vertex colours, a ground shadow disc, and translucency per group.
Each view gets a label; a grid behind shows scale (one cell = 0.1 model units).
"""
import json
import re
import sys

import numpy as np
from PIL import Image, ImageDraw


def load(path):
    raw = open(path, encoding="utf-8", errors="replace").read()
    raw = raw.strip()
    try:
        d = json.loads(raw)
        if isinstance(d, str):
            d = json.loads(d)
        if isinstance(d, list):  # tool-result wrapper
            for item in d:
                t = item.get("text", "") if isinstance(item, dict) else ""
                if '"v"' in t:
                    d = json.loads(t[t.index("{"):])
                    break
        if isinstance(d, dict) and "v" in d:
            return d
    except Exception:
        pass
    i = raw.index('{"')
    j = raw.rindex("}")
    s = raw[i:j + 1]
    s = s.replace('\\"', '"') if '\\"' in s else s
    return json.loads(s)


def raw_text(path):
    """The text a Studio tool-result file holds (it may be wrapped as [{"type":"text","text":...}])."""
    raw = open(path, encoding="utf-8", errors="replace").read().strip()
    try:
        d = json.loads(raw)
        if isinstance(d, list):
            return "".join(item.get("text", "") for item in d if isinstance(item, dict))
        if isinstance(d, str):
            return d
    except Exception:
        pass
    return raw


B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
B64I = {ch: i for i, ch in enumerate(B64)}


def unpack(text):
    """MeshForge:dumpPacked() -> {v, c, f, g} with floats (positions) and 0-1 colours."""
    i = text.index("MF1|")
    parts = text[i:].split("|")
    cx, cy, cz = (float(t) for t in parts[1].split(","))
    res = float(parts[2])
    runs = [r.split(":") for r in parts[3].split(",") if r]
    vs, fs = parts[4], parts[5].strip()
    fs = "".join(ch for ch in fs if ch in B64I)
    nv = len(vs) // 13
    a = np.frombuffer(vs[:nv * 13].encode(), dtype=np.uint8).reshape(nv, 13)
    lut = np.zeros(256, np.int64)
    for ch, k in B64I.items():
        lut[ord(ch)] = k
    d = lut[a]
    pos = np.stack([d[:, 3 * k] * 4096 + d[:, 3 * k + 1] * 64 + d[:, 3 * k + 2] - 131072 for k in range(3)], 1) * res
    pos += np.array([cx, cy, cz])
    col = d[:, 9:13] / 63.0
    nf = len(fs) // 3
    b = lut[np.frombuffer(fs[:nf * 3].encode(), dtype=np.uint8).reshape(nf, 3)]
    idx = b[:, 0] * 4096 + b[:, 1] * 64 + b[:, 2]
    g = [[name, int(cnt)] for name, cnt in runs]
    return {"v": pos.ravel().tolist(), "c": col.ravel().tolist(), "f": idx.tolist(), "g": g, "packed": True}


def load_any(src):
    """One dump file, or several pieces joined with '+' (a long dump read in chunks); JSON or packed."""
    paths = src.split("+")
    text = "".join(raw_text(p) for p in paths)
    if "MF1|" in text:
        return unpack(text)
    if len(paths) > 1:
        return json.loads(text[text.index("{"):text.rindex("}") + 1])
    return load(src)


def normals(V, F):
    N = np.zeros_like(V)
    a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    fn = np.cross(b - a, c - a)
    for k in range(3):
        np.add.at(N, F[:, k], fn)
    ln = np.linalg.norm(N, axis=1, keepdims=True)
    ln[ln == 0] = 1
    return N / ln


VIEWS = {
    # name: (yaw degrees, pitch degrees)
    "side": (0, 0),
    "three": (35, 22),
    "front": (90, 8),
    "top": (0, 89),
    "below": (20, -30),
    "back": (180, 15),
    "rear3": (215, 25),
}


def view_angles(view):
    """A named view, or 'y<yaw>p<pitch>' such as y30p20 (degrees; pitch can be negative: y30p-10)."""
    if view in VIEWS:
        return VIEWS[view]
    m = re.match(r"y(-?\d+)p(-?\d+)$", view)
    if m:
        return float(m.group(1)), float(m.group(2))
    raise ValueError("unknown view " + view)


def rot(yaw, pitch):
    y, p = np.radians(yaw), np.radians(pitch)
    Ry = np.array([[np.cos(y), 0, np.sin(y)], [0, 1, 0], [-np.sin(y), 0, np.cos(y)]])
    Rx = np.array([[1, 0, 0], [0, np.cos(p), -np.sin(p)], [0, np.sin(p), np.cos(p)]])
    return Rx @ Ry


def render(V, N, F, C, G, alpha, view, size, centre, scale, label, persp=0.0, ext=1.0, glow=()):
    W = H = size
    R = rot(*view_angles(view))
    v = (V - centre) @ R.T
    n = N @ R.T
    # camera looks down -Z (towards the model); screen x = v.x, y = -v.y
    if persp > 0:
        # perspective: the camera sits persp * extent in front of the centre
        dist = persp * ext
        k = dist / np.maximum(dist - v[:, 2], 1e-3)
        sx = W / 2 + v[:, 0] * scale * k
        sy = H / 2 - v[:, 1] * scale * k
        keep_front = (dist - v[:, 2]) > 0.05 * ext
    else:
        sx = W / 2 + v[:, 0] * scale
        sy = H / 2 - v[:, 1] * scale
        keep_front = np.ones(len(v), bool)
    z = v[:, 2]
    # background: soft dusk gradient + grid
    yy = np.linspace(0, 1, H)[:, None]
    bg = (np.array([0.10, 0.12, 0.18]) * (1 - yy) + np.array([0.20, 0.20, 0.27]) * yy)[:, None, :].repeat(W, 1)
    img = bg.copy()
    cell = 0.1 * scale
    gx = (np.arange(W) - W / 2) % cell < 1
    gy = (np.arange(H) - H / 2) % cell < 1
    img[:, gx] += 0.035
    img[gy, :] += 0.035
    zbuf = np.full((H, W), -np.inf)
    # lights in view space
    key = np.array([0.45, 0.75, 0.5]); key /= np.linalg.norm(key)
    fill = np.array([-0.6, 0.2, 0.4]); fill /= np.linalg.norm(fill)
    lcol_key = np.array([1.0, 0.96, 0.9])
    lcol_fill = np.array([0.45, 0.55, 0.75])
    rimc = np.array([1.0, 0.8, 0.6])

    def shade(nrm, col):
        nk = np.clip(nrm @ key, 0, 1)[..., None]
        nf = np.clip(nrm @ fill, 0, 1)[..., None]
        rim = (1 - np.abs(nrm[..., 2:3])) ** 3
        spec = np.clip(nrm @ ((key + np.array([0, 0, 1])) / np.linalg.norm(key + np.array([0, 0, 1]))), 0, 1)[..., None] ** 40
        out = col * (0.30 + 0.75 * nk * lcol_key + 0.35 * nf * lcol_fill) + rim * rimc * 0.18 + spec * 0.25
        return np.clip(out, 0, 1)

    groups = sorted(set(G))
    order = [g for g in groups if alpha.get(g, 1) >= 1] + [g for g in groups if alpha.get(g, 1) < 1]
    Gf = np.array([G[f[0]] for f in F])
    for g in order:
        a_g = alpha.get(g, 1.0)
        tris = F[Gf == g]
        for tri in tris:
            if not keep_front[tri].all():
                continue
            x = sx[tri]; y = sy[tri]
            x0, x1 = int(max(0, np.floor(x.min()))), int(min(W - 1, np.ceil(x.max())))
            y0, y1 = int(max(0, np.floor(y.min()))), int(min(H - 1, np.ceil(y.max())))
            if x0 > x1 or y0 > y1:
                continue
            den = (y[1] - y[2]) * (x[0] - x[2]) + (x[2] - x[1]) * (y[0] - y[2])
            if abs(den) < 1e-9:
                continue
            px, py = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
            w0 = ((y[1] - y[2]) * (px - x[2]) + (x[2] - x[1]) * (py - y[2])) / den
            w1 = ((y[2] - y[0]) * (px - x[2]) + (x[0] - x[2]) * (py - y[2])) / den
            w2 = 1 - w0 - w1
            m = (w0 >= -1e-6) & (w1 >= -1e-6) & (w2 >= -1e-6)
            if not m.any():
                continue
            zz = w0 * z[tri[0]] + w1 * z[tri[1]] + w2 * z[tri[2]]
            sub = zbuf[y0:y1 + 1, x0:x1 + 1]
            m &= zz > sub
            if not m.any():
                continue
            nn = w0[..., None] * n[tri[0]] + w1[..., None] * n[tri[1]] + w2[..., None] * n[tri[2]]
            nn /= np.linalg.norm(nn, axis=-1, keepdims=True) + 1e-9
            # two-sided: flip normals facing away
            flip = nn[..., 2] < 0
            nn[flip] *= -1
            cc = w0[..., None] * C[tri[0], :3] + w1[..., None] * C[tri[1], :3] + w2[..., None] * C[tri[2], :3]
            col = cc if g in glow else shade(nn, cc)
            region = img[y0:y1 + 1, x0:x1 + 1]
            if a_g >= 1:
                region[m] = col[m]
                sub[m] = zz[m]
            else:
                region[m] = region[m] * (1 - a_g) + col[m] * a_g
    im = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    d = ImageDraw.Draw(im)
    d.text((8, 6), label, fill=(230, 230, 240))
    return im


def main():
    args = sys.argv[1:]
    src, out = args[0], args[1]
    alpha = {}
    views = ["side", "three", "front", "top"]
    size = 520
    zoom = 1.0
    focus = None
    persp = 0.0
    glow = ("glow",)
    recolor = None
    i = 2
    while i < len(args):
        if args[i] == "--alpha":
            for kv in args[i + 1].split(","):
                k, v = kv.split("=")
                alpha[k] = float(v)
            i += 2
        elif args[i] == "--views":
            views = args[i + 1].split(",")
            i += 2
        elif args[i] == "--size":
            size = int(args[i + 1]); i += 2
        elif args[i] == "--zoom":
            zoom = float(args[i + 1]); i += 2
        elif args[i] == "--persp":
            persp = float(args[i + 1]); i += 2
        elif args[i] == "--recolor":
            recolor = json.load(open(args[i + 1], encoding="utf-8")); i += 2
        elif args[i] == "--glow":
            glow = tuple(args[i + 1].split(",")); i += 2
        elif args[i] == "--focus":  # x,y,z model point to centre on (for close-ups with --zoom)
            focus = np.array([float(t) for t in args[i + 1].split(",")]); i += 2
        else:
            i += 1
    d = load_any(src)
    V = np.array(d["v"], float).reshape(-1, 3)
    C = np.array(d["c"], float).reshape(-1, 4)
    if "s" in d and not d.get("packed"):  # compact format: thousandths and 0-255 colours, groups as runs
        V /= d["s"]
        C /= 255.0
    if recolor:
        src_c = np.array([a for a, _ in recolor], float) / 255.0
        dst_c = np.array([b for _, b in recolor], float) / 255.0
        dist = np.linalg.norm(C[:, None, :3] - src_c[None, :, :], axis=2)
        k = dist.argmin(1)
        hit = dist[np.arange(len(C)), k] < 0.05
        C[hit, :3] = dst_c[k[hit]]
    F = np.array(d["f"], int).reshape(-1, 3)
    G = d.get("g") or ["main"] * len(V)
    if G and isinstance(G[0], list):
        G = [name for name, count in G for _ in range(count)]
    N = normals(V, F)
    lo, hi = V.min(0), V.max(0)
    centre = (lo + hi) / 2 if focus is None else focus
    ext = np.linalg.norm(hi - lo)
    scale = size * 0.85 / ext * zoom
    if persp > 0:
        scale *= 1.0  # perspective enlarges the near half; keep the same base scale
    tiles = [render(V, N, F, C, G, alpha, vw, size, centre, scale, f"{vw}  tris {len(F)}  verts {len(V)}", persp, ext, glow) for vw in views]
    cols = min(len(tiles), 3)
    rows = (len(tiles) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * size, rows * size), (0, 0, 0))
    for k, t in enumerate(tiles):
        sheet.paste(t, ((k % cols) * size, (k // cols) * size))
    sheet.save(out)
    print(out, sheet.size, "tris", len(F))


if __name__ == "__main__":
    main()
