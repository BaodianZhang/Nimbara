"""Model catalog for Nimbara's Moonveil: every model (monsters, the boss, trees, bushes, props, ground cover)
in one place, so anyone (Claude, Codex, a person) can find how it is built, where it lives and how it looks now.

    python tools/models/catalog.py            # rewrite MODELS.md, catalog.json, previews/ and contact_sheet.jpg

What it reads:
  src/shared/Meshes/*.luau           the exported meshes (the game builds every model from these)
  tools/blender/*.py                 the Blender scripts that make them
  tools/moonveil2/*.luau             the Studio tools that place them on the island
  tools/models/island_counts.json    how many of each are placed on the island (exported from Studio)
  tools/moonveil2/revisions/**.png   preview renders; the newest per model is copied to previews/ as a jpg
What it writes (all in tools/models/): catalog.json, previews/<Model>.jpg, contact_sheet.jpg, and the generated
table in MODELS.md (between the AUTO markers; everything else in MODELS.md is hand-written and kept).
"""
import glob
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HERE = os.path.join(ROOT, "tools", "models")
MESHES = os.path.join(ROOT, "src", "shared", "Meshes")
REV = os.path.join(ROOT, "tools", "moonveil2", "revisions")
BL = "blender -b -P"

# ------------------------------------------------------------------------------------------------ creatures
# name, Blender script, mesh prefix, Studio template, preview folder, how to run it
CREATURES = [
    ("Petalwolf", "mob_wolf.py", "Wolf", "ServerStorage.MoonveilCast.Petalwolf", "wolf", "<outdir> render export src/shared/Meshes"),
    ("CamelliaMantis", "mob_mantis.py", "Mantis", "ServerStorage.MoonveilCast.CamelliaMantis", "mantis", "<outdir> render export src/shared/Meshes"),
    ("Rootwarden", "mob_warden.py", "Warden", "ServerStorage.MoonveilCast.Rootwarden", "warden", "<outdir> render export src/shared/Meshes"),
    ("Shardbat", "mob_bat.py", "Bat", "ServerStorage.MoonveilCast.Shardbat", "bat", "<outdir> render export src/shared/Meshes"),
    ("Tidepin", "mob_tidepin.py", "Tidepin", "ServerStorage.MoonveilCast.Tidepin", "tidepin", "<outdir> render export src/shared/Meshes"),
    ("BlushFox", "mob_friends.py", "Fox", "ServerStorage.MoonveilCast.BlushFox", "friends", "<outdir> render export src/shared/Meshes"),
    ("Gardenback", "mob_friends.py", "Garden", "ServerStorage.MoonveilCast.Gardenback", "friends", "<outdir> render export src/shared/Meshes"),
    ("MidnightDrake (asleep)", "mob_drake.py", "Drake", "ServerStorage.MoonveilCast.MidnightDrake", "drake", "<outdir> render export src/shared/Meshes"),
    ("MoonDrake (awake boss)", "mob_drakeboss.py", "DrakeB", "ServerStorage.MoonveilBoss.MoonDrake", "drakeboss",
     "<outdir> render export src/shared/Meshes tools/moonveil2/DrakeBossRig.luau"),
]
GROUP_TITLE = {"Creature": "Creatures", "Tree": "Trees", "Bush": "Bushes", "Prop": "Props", "Ground cover": "Ground cover"}


# ------------------------------------------------------------------------------------------------ helpers
def mesh_names():
    return sorted(os.path.splitext(f)[0] for f in os.listdir(MESHES) if f.endswith(".luau"))


def kb(name):
    return os.path.getsize(os.path.join(MESHES, name + ".luau")) // 1024


def newest(paths):
    paths = [p for p in paths if os.path.isfile(p)]
    return max(paths, key=os.path.getmtime) if paths else None


def preview_for(patterns):
    hits = []
    for pat in patterns:
        hits += glob.glob(os.path.join(REV, "**", pat), recursive=True)
    # finished renders first, then the newest of anything else
    fin = [h for h in hits if "_fin" in os.path.basename(h)]
    return newest(fin) or newest(hits)


LUAU = {os.path.basename(p): open(p, encoding="utf-8", errors="ignore").read() for p in glob.glob(os.path.join(ROOT, "tools", "moonveil2", "*.luau"))}


def placed_by(words):
    return [name for name, src in sorted(LUAU.items()) if any(('"%s' % w) in src for w in words)]


def family_of(mesh):
    """Prop/Tree/Bush mesh name -> (family, variant): PropTorii1 -> (PropTorii, 1), TreeSakura2_Leaf3 -> (TreeSakura, 2)."""
    m = re.match(r"^(Tree[A-Za-z]+?)(\d+)_", mesh) or re.match(r"^((?:Prop|Bush)[A-Za-z]+?)(\d+)(?:_|$)", mesh) or re.match(r"^((?:Prop|Bush)[A-Za-z]+)()$", mesh)
    return (m.group(1), m.group(2)) if m else (None, None)


# ------------------------------------------------------------------------------------------------ build
def build():
    names = mesh_names()
    counts = {}
    cpath = os.path.join(HERE, "island_counts.json")
    if os.path.exists(cpath):
        counts = json.load(open(cpath, encoding="utf-8"))
    os.makedirs(os.path.join(HERE, "previews"), exist_ok=True)
    entries = []

    # creatures: a mesh belongs to the longest prefix that matches it (DrakeB before Drake)
    prefixes = sorted({c[2] for c in CREATURES}, key=len, reverse=True)
    owned = {p: [] for p in prefixes}
    for n in names:
        for p in prefixes:
            if n.startswith(p) and (len(n) == len(p) or n[len(p)].isupper() or n[len(p)].isdigit()):
                owned[p].append(n)
                break
    for name, script, prefix, studio, folder, args in CREATURES:
        ms = owned[prefix]
        prev = newest(glob.glob(os.path.join(REV, folder, "*_side.png"))) or newest(glob.glob(os.path.join(REV, folder, "*.png")))
        view = "face" if folder=="bat" else "front"
        silk = os.path.join(REV, "silk", folder+"_"+view+".png")
        if os.path.isfile(silk) and (not prev or os.path.getmtime(silk)>=os.path.getmtime(prev)):
            prev = silk
        entries.append({
            "model": name, "group": "Creature", "script": "tools/blender/" + script,
            "build": "%s tools/blender/%s -- %s" % (BL, script, args), "meshes": ms,
            "kb": sum(kb(m) for m in ms), "studio": studio, "placed": None, "placedBy": [], "preview": prev,
        })

    # island models: trees, bushes, props (one entry per family; its variants listed)
    fams = {}
    for n in names:
        fam, var = family_of(n)
        if fam and fam.startswith(("Prop", "Tree", "Bush")):
            f = fams.setdefault(fam, {"variants": set(), "meshes": []})
            if var:
                f["variants"].add(var)
            f["meshes"].append(n)
    for fam, f in sorted(fams.items()):
        short = fam[4:]
        if fam.startswith("Tree"):
            group, script = "Tree", "moon_tree.py"
            build_cmd = "%s tools/blender/moon_tree.py -- <outdir> %s <seed> --export --tag rNN" % (BL, short)
        elif fam.startswith("Bush"):
            group, script = "Bush", "moon_bush.py"
            build_cmd = "%s tools/blender/moon_bush.py -- <outdir> %s <seed> --export --tag rNN" % (BL, short)
        else:
            group = "Ground cover" if short in ("GrassCarpet", "GrassPatch", "Clover", "PetalScatter") or short.startswith("Carpet") else "Prop"
            script = "moon_props.py"
            build_cmd = "%s tools/blender/moon_props.py -- <outdir> %s <variant> --export --tag rNN" % (BL, short)
        c = counts.get(fam, {})
        prev = preview_for(["%s*_fin*.png" % fam, "%s*.png" % fam])
        entries.append({
            "model": fam, "group": group, "script": "tools/blender/" + script, "build": build_cmd,
            "variants": sorted(f["variants"], key=lambda v: int(v) if v else 0), "meshes": f["meshes"],
            "kb": sum(kb(m) for m in f["meshes"]), "studio": "ForgeDress markers (Mesh = %s<n>) in workspace.MoonveilNew" % fam,
            "placed": c.get("count"), "placedBy": placed_by([fam, short]), "preview": prev,
        })

    # previews -> small jpgs in one folder
    try:
        from PIL import Image
    except ImportError:
        Image = None
    for e in entries:
        src = e["preview"]
        safe = re.sub(r"[^A-Za-z0-9]+", "", e["model"].split(" ")[0]) + ("Boss" if "boss" in e["model"] else "")
        e["previewFile"] = None
        if src and Image:
            im = Image.open(src).convert("RGB")
            im.thumbnail((720, 720))
            im.save(os.path.join(HERE, "previews", safe + ".jpg"), quality=82)
            e["previewFile"] = "previews/" + safe + ".jpg"
        e["preview"] = os.path.relpath(src, ROOT).replace("\\", "/") if src else None
    return entries


def table(entries):
    rows = []
    for group in ("Creature", "Tree", "Bush", "Prop", "Ground cover"):
        es = [e for e in entries if e["group"] == group]
        if not es:
            continue
        rows.append("\n### %s (%d)\n" % (GROUP_TITLE[group], len(es)))
        rows.append("| Model | Preview | Meshes | Size | On island | Placed by | Blender script |")
        rows.append("|---|---|---|---|---|---|---|")
        for e in es:
            pv = "[view](%s)" % e["previewFile"] if e.get("previewFile") else "-"
            var = " (variants %s)" % ", ".join(e["variants"]) if e.get("variants") else ""
            placed = str(e["placed"]) if e["placed"] is not None else ("template: `%s`" % e["studio"] if e["group"] == "Creature" else "0")
            by = ", ".join("`%s`" % p for p in e["placedBy"]) or "-"
            rows.append("| **%s**%s | %s | %d | %d KB | %s | %s | `%s` |" % (e["model"], var, pv, len(e["meshes"]), e["kb"], placed, by, os.path.basename(e["script"])))
    return "\n".join(rows)


def contact_sheet(entries):
    """every model's preview on one page: tools/models/contact_sheet.jpg"""
    try:
        from PIL import Image, ImageDraw, ImageFont
    except ImportError:
        return
    cell, cols, lab = 220, 8, 26
    rows = (len(entries) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * (cell + lab)), (24, 26, 40))
    d = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arialbd.ttf", 14)
    except OSError:
        font = ImageFont.load_default()
    for i, e in enumerate(entries):
        x, y = (i % cols) * cell, (i // cols) * (cell + lab)
        if e.get("previewFile"):
            im = Image.open(os.path.join(HERE, e["previewFile"]))
            im.thumbnail((cell - 8, cell - 8))
            sheet.paste(im, (x + (cell - im.width) // 2, y + 4 + (cell - 8 - im.height) // 2))
        name = e["model"].replace(" (awake boss)", " boss").replace(" (asleep)", " asleep")
        d.text((x + 6, y + cell + 4), name[:26], fill=(230, 236, 255), font=font)
    sheet.save(os.path.join(HERE, "contact_sheet.jpg"), quality=85)


def main():
    entries = build()
    with open(os.path.join(HERE, "catalog.json"), "w", encoding="utf-8") as f:
        json.dump(entries, f, indent=1)
    contact_sheet(entries)
    md_path = os.path.join(HERE, "MODELS.md")
    md = open(md_path, encoding="utf-8").read() if os.path.exists(md_path) else "<!-- AUTO:START -->\n<!-- AUTO:END -->\n"
    a, b = md.index("<!-- AUTO:START -->"), md.index("<!-- AUTO:END -->")
    total = sum(len(e["meshes"]) for e in entries)
    gen = "<!-- AUTO:START -->\n_Generated by `python tools/models/catalog.py`: %d models, %d mesh modules._\n%s\n" % (len(entries), total, table(entries))
    with open(md_path, "w", encoding="utf-8", newline="\n") as f:
        f.write(md[:a] + gen + md[b:])
    print("%d models, %d meshes, %d previews" % (len(entries), total, sum(1 for e in entries if e.get("previewFile"))))


if __name__ == "__main__":
    main()
