"""facet_check: finds Blender-made meshes that will look faceted ("blocky") in game.

The exporter (anime._write_chunk) shares a vertex between faces only where they meet under 30 degrees, so any
edge between two faces bent 30..80 degrees becomes a visible hard crease in Roblox: on a round form (a tail bead,
a leg tube) that is the faceted look. Sharp design edges (a blade, a crystal, a leaf card's two sides) are well
over 80 degrees and are not counted.

    python tools/blender/facet_check.py [prefix ...]      e.g. Mantis Wolf Tidepin   (default: every creature)

Prints, per mesh, the share of its edges that are visible creases, worst first.
"""
import os, re, sys, math

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MESHES = os.path.join(ROOT, "src", "shared", "Meshes")
B64D = {ch: i for i, ch in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")}
CAST = ["Mantis", "Wolf", "Warden", "Bat", "Tidepin", "Fox", "Garden", "Drake"]


def dn(s, i, w):
    v = 0
    for k in range(w):
        v = v * 64 + B64D[s[i + k]]
    return v


def load(path):
    txt = open(path, encoding="utf-8").read()
    get = lambda k: (re.search(r'\b%s = "([^"]*)"' % k, txt) or [None, ""])[1]
    v, t = get("v"), get("t")
    P = [tuple((dn(v, i + 3 * k, 3) - 131072) / 100 for k in range(3)) for i in range(0, len(v), 11)]
    F = [(dn(t, i, 3) - 1, dn(t, i + 3, 3) - 1, dn(t, i + 6, 3) - 1) for i in range(0, len(t), 9)]
    return P, F


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
    l = math.sqrt(a[0] ** 2 + a[1] ** 2 + a[2] ** 2)
    return (a[0] / l, a[1] / l, a[2] / l) if l > 1e-9 else None


def check(path):
    P, F = load(path)
    # vertices are split at creases by the exporter, so weld by position to find the real neighbours
    key = {}
    pid = [key.setdefault((round(p[0], 2), round(p[1], 2), round(p[2], 2)), len(key)) for p in P]
    edges = {}
    fn = []
    for fi, (a, b, c) in enumerate(F):
        n = norm(cross(sub(P[b], P[a]), sub(P[c], P[a])))
        fn.append(n)
        for u, w in ((a, b), (b, c), (c, a)):
            e = (min(pid[u], pid[w]), max(pid[u], pid[w]))
            edges.setdefault(e, []).append(fi)
    crease = total = 0
    for e, fs in edges.items():
        if len(fs) != 2 or not fn[fs[0]] or not fn[fs[1]]:
            continue
        d = max(-1.0, min(1.0, sum(fn[fs[0]][k] * fn[fs[1]][k] for k in range(3))))
        ang = math.degrees(math.acos(d))
        total += 1
        if 30 < ang < 80:
            crease += 1
    return crease, total


if __name__ == "__main__":
    prefixes = sys.argv[1:] or CAST
    rows = []
    for f in sorted(os.listdir(MESHES)):
        if f.endswith(".luau") and any(f.startswith(p) for p in prefixes) and "Glow" not in f:
            c, t = check(os.path.join(MESHES, f))
            if t:
                rows.append((c / t, c, t, f[:-5]))
    rows.sort(reverse=True)
    for share, c, t, name in rows:
        print("%5.1f%%  %6d of %6d edges creased  %s" % (share * 100, c, t, name))
