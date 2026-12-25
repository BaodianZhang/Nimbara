"""Glow budget for the Blender set pieces: the area of every glow chunk (drawn Neon in the game), split into small
pieces (lines, studs, stars) and big sheets (pools, mist, panes). Big Neon sheets are what wash a room out.

    python tools/moonveil2/glowstats.py [SetName ...]
"""
import os, re, sys, glob

D = {c: i for i, c in enumerate("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/")}
OFF = 131072
HERE = os.path.dirname(os.path.abspath(__file__))
MESHES = os.path.join(HERE, "..", "..", "src", "shared", "Meshes")


def d3(s, i):
    return D[s[i]] * 4096 + D[s[i + 1]] * 64 + D[s[i + 2]]


def load(path):
    txt = open(path, encoding="utf-8").read()
    v = re.search(r'\bv = "([^"]*)"', txt).group(1)
    t = re.search(r'\bt = "([^"]*)"', txt).group(1)
    P = [((d3(v, i) - OFF) / 100, (d3(v, i + 3) - OFF) / 100, (d3(v, i + 6) - OFF) / 100) for i in range(0, len(v), 11)]
    tris = [(d3(t, i), d3(t, i + 3), d3(t, i + 6)) for i in range(0, len(t), 9)]
    return P, tris


def area(P, tri):
    a, b, c = (P[k] for k in tri)
    u = (b[0] - a[0], b[1] - a[1], b[2] - a[2])
    w = (c[0] - a[0], c[1] - a[1], c[2] - a[2])
    x = (u[1] * w[2] - u[2] * w[1], u[2] * w[0] - u[0] * w[2], u[0] * w[1] - u[1] * w[0])
    return (x[0] ** 2 + x[1] ** 2 + x[2] ** 2) ** 0.5 / 2


def main(names):
    files = sorted(glob.glob(os.path.join(MESHES, "Set*_G*.luau")))
    for f in files:
        nm = os.path.basename(f)[:-5]
        if names and not any(nm.startswith(n) for n in names):
            continue
        P, tris = load(f)
        tot = big = 0.0
        upward = 0.0
        for tr in tris:
            if max(tr) >= len(P):
                continue
            ar = area(P, tr)
            tot += ar
            if ar > 1.5:
                big += ar
        print("%-24s area %7.0f sq studs   in big triangles %6.0f (%2.0f%%)   %6d tris" % (nm, tot, big, 100 * big / max(tot, 1e-6), len(tris)))


if __name__ == "__main__":
    main(sys.argv[1:])
