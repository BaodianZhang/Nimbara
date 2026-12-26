"""Per-bone bounding boxes of a CastDump (plain Python): python cast_bbox.py out/cast_<Name>"""
import sys, os
pre = sys.argv[1]
rows = []
i = 1
while os.path.exists("%s_%d.txt" % (pre, i)):
    rows += [l.strip() for l in open("%s_%d.txt" % (pre, i)) if l.strip()]
    i += 1
J, P, V = {"Root": (0, 0, 0)}, [], {}
for l in rows:
    a = l.split(",")
    if a[0] == "J": J[a[1]] = tuple(float(x) for x in a[2:5])
    elif a[0] == "P": P.append((a[1], a[2], a[3], [float(x) for x in a[4:16]], [float(x) for x in a[16:19]], a[19:22]))
    elif a[0] == "V": V[a[1]] = [tuple(float(q) for q in s.split()) for s in ",".join(a[2:]).split(";")]
box = {}
gmin = 1e9
for (name, bone, key, c, sc, col) in P:
    if key not in V: continue
    x, y, z, r00, r01, r02, r10, r11, r12, r20, r21, r22 = c
    j = J.get(bone, (0, 0, 0))
    for (vx, vy, vz) in V[key]:
        vx, vy, vz = vx * sc[0], vy * sc[1], vz * sc[2]
        p = (x + r00 * vx + r01 * vy + r02 * vz, y + r10 * vx + r11 * vy + r12 * vz, z + r20 * vx + r21 * vy + r22 * vz)
        gmin = min(gmin, p[1] + j[1])
        g = name.split("_")[0]
        b = box.setdefault((bone, g), [list(p), list(p)])
        for k in range(3):
            b[0][k] = min(b[0][k], p[k]); b[1][k] = max(b[1][k], p[k])
for (bone, g), (lo, hi) in sorted(box.items()):
    print("%-10s %-10s joint %s lo %s hi %s" % (bone, g, tuple(round(v, 2) for v in J.get(bone, (0, 0, 0))), tuple(round(v, 2) for v in lo), tuple(round(v, 2) for v in hi)))
print("lowest point rel Root y", round(gmin, 2))
cols = sorted(set((p[0].split("_")[1] if "_" in p[0] else p[0], "%02x%02x%02x" % tuple(int(float(c) * 255) for c in p[5])) for p in P))
print(cols)
