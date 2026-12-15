"""Cut the Moonveil package's creature models into moving body parts.

Each creature in Creatures/NN-Name.glb is built from separate closed shapes (a thigh, a shin, a paw,
each toe, each petal), grouped into one mesh per colour. This sorts every shape into a body part
(head, legs, arms, tail, wings...) by where it sits, and writes a new GLB with one node per
(body part, colour), named "<Part>__<Colour>". Nothing is reshaped, resized or recoloured.

It also writes <Name>.rig.json: for every body part the joint it turns about and its parent part,
in the GLB's own coordinates (+Y up, +Z the creature's front), plus each node's bounding-box centre
so Studio can line the new parts up with the installed creature exactly.

Run:  python -I split_creatures.py <Creatures folder> <output folder>
"""
import json
import struct
import sys

import numpy as np

CT = {5126: ("f", 4), 5123: ("H", 2), 5125: ("I", 4), 5121: ("B", 1)}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}


def load(path):
    b = open(path, "rb").read()
    jl = struct.unpack("<I", b[12:16])[0]
    J = json.loads(b[20 : 20 + jl])
    off = 20 + jl
    bl = struct.unpack("<I", b[off : off + 4])[0]
    return J, b[off + 8 : off + 8 + bl]


def acc(J, B, i):
    a = J["accessors"][i]
    v = J["bufferViews"][a["bufferView"]]
    t, sz = CT[a["componentType"]]
    n = NC[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    assert v.get("byteStride", sz * n) == sz * n
    return np.frombuffer(B, dtype=np.dtype(t).newbyteorder("<"), count=a["count"] * n, offset=o).reshape(a["count"], n)


def shapes(pos, idx):
    """Split a triangle list into connected shapes (vertices welded by position)."""
    key = {}
    vid = np.empty(len(pos), dtype=np.int64)
    for i, p in enumerate(np.round(pos, 4)):
        vid[i] = key.setdefault(tuple(p), len(key))
    parent = list(range(len(key)))

    def find(x):
        while parent[x] != x:
            parent[x] = parent[parent[x]]
            x = parent[x]
        return x

    tris = idx.reshape(-1, 3)
    for a, b, c in vid[tris]:
        ra = find(a)
        parent[find(b)] = ra
        parent[find(c)] = ra
    root = np.array([find(vid[t[0]]) for t in tris])
    out = []
    for r in np.unique(root):
        t = tris[root == r]
        p = pos[t.ravel()]
        lo, hi = p.min(0), p.max(0)
        out.append({"tris": t, "lo": lo, "hi": hi, "c": (lo + hi) / 2, "size": hi - lo})
    return out


def drop(lst, item):
    lst[:] = [x for x in lst if x is not item]


def side(x):
    return "L" if x > 0 else "R"


def chain_legs(items, seeds, name):
    """Give each leg shape to the leg whose shapes it touches first, growing outward from the hips.

    seeds: {leg name: [shape]}; items: the other leg shapes. Shapes are taken in order of distance
    from the body's middle line, so a shin joins the thigh it hangs from, a paw the shin above it."""
    legs = {k: list(v) for k, v in seeds.items()}
    rest = sorted(items, key=lambda s: abs(s["c"][0]) + 0.3 * (2.5 - s["c"][1]))

    def gap(s, m):
        d = np.maximum(0, np.maximum(s["lo"] - m["hi"], m["lo"] - s["hi"]))
        return float(np.linalg.norm(d))

    for s in rest:
        best, bk = 1e9, None
        for k, members in legs.items():
            if (k[-1] == "L") != (s["c"][0] > 0):
                continue
            for m in members:
                g = gap(s, m)
                if g < best:
                    best, bk = g, k
        legs[bk].append(s)
    return {k: v for k, v in legs.items()}


# ---------------------------------------------------------------- body plans
# Each returns {part: [shapes]} and {part: (pivot xyz, parent part)}.


def bbox(parts):
    lo = np.min([s["lo"] for s in parts], 0)
    hi = np.max([s["hi"] for s in parts], 0)
    return lo, hi


def petalwolf(all_shapes):
    groups = {"Body": []}
    hips, legbits = {}, []
    for s in all_shapes:
        x, y, z = s["c"]
        if z > 1.45 and y > 1.25 and abs(x) < 1.0 and y < 2.9:
            groups.setdefault("Head", []).append(s)
        elif z < -1.75 and y > 1.6:
            groups.setdefault("Tail", []).append(s)
        elif y < 2.05 and abs(x) > 0.4 and s["size"][1] < 2.0:
            # the hips: the highest leg shape at each corner
            legbits.append(s)
        else:
            groups["Body"].append(s)
    for corner in ("FL", "FR", "BL", "BR"):
        fz = corner[0] == "F"
        lx = corner[1] == "L"
        cand = [s for s in legbits if (s["c"][2] > 0) == fz and (s["c"][0] > 0) == lx]
        top = max(cand, key=lambda s: s["c"][1])
        hips["Leg" + corner] = [top]
        drop(legbits, top)
    legs = chain_legs(legbits, hips, "Leg")
    groups.update(legs)
    joints = {}
    for k, v in groups.items():
        lo, hi = bbox(v)
        c = (lo + hi) / 2
        if k.startswith("Leg"):
            top = max(v, key=lambda s: s["c"][1])
            joints[k] = ([top["c"][0], top["hi"][1] - 0.25, top["c"][2]], "Body")
        elif k == "Head":
            joints[k] = ([0.0, lo[1] + 0.35, lo[2] + 0.2], "Body")
        elif k == "Tail":
            joints[k] = ([c[0] * 0.3, c[1], hi[2]], "Body")
    return groups, joints


def rootwarden(all_shapes):
    groups = {"Body": []}
    for s in all_shapes:
        x, y, z = s["c"]
        ax = abs(x)
        if ax < 1.0 and y > 3.3 and z > 0.9 and y < 5.6:
            groups.setdefault("Head", []).append(s)
        elif y > 4.3:
            groups["Body"].append(s)  # the shoulder garden rides on the body
        elif ax > 1.75 or (ax > 1.35 and y > 1.9):
            groups.setdefault("Arm" + side(x), []).append(s)
        elif y < 2.05 and ax > 0.3:
            groups.setdefault("Leg" + side(x), []).append(s)
        else:
            groups["Body"].append(s)
    joints = {}
    for k, v in groups.items():
        lo, hi = bbox(v)
        c = (lo + hi) / 2
        if k.startswith("Leg"):
            joints[k] = ([c[0], hi[1] - 0.2, c[2]], "Body")
        elif k.startswith("Arm"):
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * (abs(c[0]) - 0.5), hi[1] - 0.6, c[2] - 0.2], "Body")
        elif k == "Head":
            joints[k] = ([0.0, lo[1] + 0.3, lo[2]], "Body")
    return groups, joints


def mantis(all_shapes):
    groups = {"Body": []}
    legbits = []
    for s in all_shapes:
        x, y, z = s["c"]
        ax = abs(x)
        if y > 3.9 and ax < 1.7:
            groups.setdefault("Head", []).append(s)
        elif ax > 0.45 and y > 2.25 and z > 0.4:
            groups.setdefault("Scythe" + side(x), []).append(s)
        elif ax > 0.6 and y < 2.6:
            legbits.append(s)
        else:
            groups["Body"].append(s)
    # hips: the three innermost leg shapes a side, front to back
    seeds = {}
    for sd in ("L", "R"):
        mine = [s for s in legbits if (s["c"][0] > 0) == (sd == "L")]
        inner = sorted(mine, key=lambda s: abs(s["c"][0]))[:3]
        for i, s in enumerate(sorted(inner, key=lambda s: -s["c"][2])):
            seeds["Leg%d%s" % (i + 1, sd)] = [s]
            drop(legbits, s)
    groups.update(chain_legs(legbits, seeds, "Leg"))
    joints = {}
    for k, v in groups.items():
        lo, hi = bbox(v)
        c = (lo + hi) / 2
        if k.startswith("Leg"):
            hip = min(v, key=lambda s: abs(s["c"][0]))
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * (abs(hip["lo"][0]) if abs(hip["lo"][0]) < abs(hip["hi"][0]) else abs(hip["hi"][0])), hip["c"][1], hip["c"][2]], "Body")
        elif k.startswith("Scythe"):
            sh = min(v, key=lambda s: abs(s["c"][0]))
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * 0.4, sh["c"][1], sh["c"][2] - 0.2], "Body")
        elif k == "Head":
            joints[k] = ([0.0, lo[1] + 0.1, c[2] - 0.2], "Body")
    return groups, joints


def tidepin(all_shapes):
    groups = {"Body": []}
    legbits = []
    for s in all_shapes:
        x, y, z = s["c"]
        ax = abs(x)
        if (z < -1.35 and ax < 0.95 and y > 1.05) or y > 1.95 and not (ax > 1.4 and y < 2.0):
            y_ = y
            seg = "Tail1" if y_ < 2.0 else ("Tail2" if y_ < 3.8 else "Tail3")
            groups.setdefault(seg, []).append(s)
        elif ax > 0.9 and z >= 1.3:
            groups.setdefault("Claw" + side(x), []).append(s)
        elif ax > 1.05 and y < 2.0:
            legbits.append(s)
        else:
            groups["Body"].append(s)
    seeds = {}
    for sd in ("L", "R"):
        mine = [s for s in legbits if (s["c"][0] > 0) == (sd == "L")]
        inner = sorted(mine, key=lambda s: abs(s["c"][0]))[:4]
        for i, s in enumerate(sorted(inner, key=lambda s: -s["c"][2])):
            seeds["Leg%d%s" % (i + 1, sd)] = [s]
            drop(legbits, s)
    groups.update(chain_legs(legbits, seeds, "Leg"))
    joints = {}
    for k, v in groups.items():
        lo, hi = bbox(v)
        c = (lo + hi) / 2
        if k.startswith("Leg"):
            hip = min(v, key=lambda s: abs(s["c"][0]))
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * min(abs(hip["lo"][0]), abs(hip["hi"][0])), hip["c"][1], hip["c"][2]], "Body")
        elif k.startswith("Claw"):
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * 1.0, c[1], lo[2]], "Body")
        elif k == "Tail1":
            joints[k] = ([0.0, 1.2, -1.3], "Body")
        elif k == "Tail2":
            low = min(v, key=lambda s: s["c"][1])
            joints[k] = ([low["c"][0], low["lo"][1], low["c"][2]], "Tail1")
        elif k == "Tail3":
            # the arc over the back: hinged at its rear end, where it meets the rising part
            back = min(v, key=lambda s: s["c"][2])
            joints[k] = ([back["c"][0], back["c"][1], back["lo"][2]], "Tail2")
    return groups, joints


def shardbat(all_shapes):
    groups = {"Body": []}
    for s in all_shapes:
        x, y, z = s["c"]
        ax = abs(x)
        if ax > 1.0 or (ax > 0.95 and y < -0.3):
            groups.setdefault("Wing" + side(x), []).append(s)
        elif ax <= 1.0 and (y > 0.25 or z > 0.9) and y > -0.2:
            groups.setdefault("Head", []).append(s)
        else:
            groups["Body"].append(s)
    joints = {}
    for k, v in groups.items():
        lo, hi = bbox(v)
        c = (lo + hi) / 2
        if k.startswith("Wing"):
            sx = 1 if k.endswith("L") else -1
            joints[k] = ([sx * 0.7, 0.5, 0.0], "Body")
        elif k == "Head":
            joints[k] = ([0.0, 0.2, 0.2], "Body")
    return groups, joints


PLANS = {
    "01-Petalwolf": ("Petalwolf", petalwolf),
    "05-Rootwarden": ("Rootwarden", rootwarden),
    "04-CamelliaMantis": ("CamelliaMantis", mantis),
    "16-Tidepin": ("Tidepin", tidepin),
    "09-Shardbat": ("Shardbat", shardbat),
}


def write_glb(path, nodes):
    """nodes: list of (name, material dict, positions Nx3, normals Nx3, indices Mx3)."""
    blob = bytearray()
    views, accs, meshes, gnodes, mats = [], [], [], [], []

    def add(arr, target, comp, typ, minmax=False):
        while len(blob) % 4:
            blob.append(0)
        data = arr.astype("<f4" if comp == 5126 else "<u4").tobytes()
        views.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(data), "target": target})
        blob.extend(data)
        a = {"bufferView": len(views) - 1, "componentType": comp, "count": len(arr), "type": typ}
        if minmax:
            a["min"] = arr.min(0).tolist()
            a["max"] = arr.max(0).tolist()
        accs.append(a)
        return len(accs) - 1

    for name, mat, pos, nrm, idx in nodes:
        mats.append(dict(mat))
        p = add(pos, 34962, 5126, "VEC3", True)
        n = add(nrm, 34962, 5126, "VEC3")
        i = add(idx.reshape(-1), 34963, 5125, "SCALAR")
        meshes.append({"name": "M_" + name, "primitives": [{"attributes": {"POSITION": p, "NORMAL": n}, "indices": i, "material": len(mats) - 1}]})
        gnodes.append({"name": name, "mesh": len(meshes) - 1})
    J = {
        "asset": {"version": "2.0", "generator": "Nimbara creature splitter"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(gnodes)))}],
        "nodes": gnodes,
        "meshes": meshes,
        "materials": mats,
        "bufferViews": views,
        "accessors": accs,
        "buffers": [{"byteLength": len(blob)}],
    }
    js = json.dumps(J, separators=(",", ":")).encode()
    while len(js) % 4:
        js += b" "
    while len(blob) % 4:
        blob.append(0)
    out = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(blob))
    out += struct.pack("<II", len(js), 0x4E4F534A) + js
    out += struct.pack("<II", len(blob), 0x004E4942) + bytes(blob)
    open(path, "wb").write(out)


def main(src, dst):
    for stem, (kind, plan) in PLANS.items():
        J, B = load("%s/%s.glb" % (src, stem))
        everything = []
        matcentre = {}
        for m in J["meshes"]:
            for pr in m["primitives"]:
                mat = J["materials"][pr["material"]]
                pos = acc(J, B, pr["attributes"]["POSITION"])
                nrm = acc(J, B, pr["attributes"]["NORMAL"])
                idx = acc(J, B, pr["indices"]).ravel()
                lo, hi = pos[idx].min(0), pos[idx].max(0)
                matcentre[mat["name"]] = ((lo + hi) / 2).tolist()
                for s in shapes(pos, idx):
                    s["mat"] = mat
                    s["pos"], s["nrm"] = pos, nrm
                    everything.append(s)
        groups, joints = plan(everything)
        nodes, info = [], {}
        for part, members in groups.items():
            bymat = {}
            for s in members:
                bymat.setdefault(s["mat"]["name"], []).append(s)
            for mname, ss in bymat.items():
                tris = np.concatenate([s["tris"] for s in ss])
                used, inv = np.unique(tris.ravel(), return_inverse=True)
                pos, nrm = ss[0]["pos"][used], ss[0]["nrm"][used]
                name = "%s__%s" % (part, mname)
                nodes.append((name, ss[0]["mat"], pos, nrm, inv.reshape(-1, 3)))
                lo, hi = pos.min(0), pos.max(0)
                info[name] = ((lo + hi) / 2).tolist()
        write_glb("%s/%s_Rig.glb" % (dst, kind), nodes)
        rig = {
            "kind": kind,
            "parts": {k: len(v) for k, v in groups.items()},
            "joints": {k: {"pivot": [float(x) for x in v[0]], "parent": v[1]} for k, v in joints.items()},
            "nodes": info,
            "materials": matcentre,
        }
        json.dump(rig, open("%s/%s.rig.json" % (dst, kind), "w"), indent=1)
        print(kind, {k: len(v) for k, v in groups.items()}, "nodes", len(nodes))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
