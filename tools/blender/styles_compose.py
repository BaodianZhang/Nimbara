"""Tile the 20 move-concept panels from styles_sheet.py into labelled sheets.

  python styles_compose.py <panel_dir> <out_png> [cols] [first] [count]
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont

# name, inspired by (the feel, not the look), what it does in play
NOTES = [
    ("Tidal Crescent", "flowing-water sword forms (anime breathing styles, ukiyo-e waves)", "3-hit wave combo, pushes enemies back"),
    ("Thunderclap Dash", "lightning quick-draw dashes", "teleport-dash through a line, burns everything on it"),
    ("Blazing Wheel", "flame sword forms", "overhead wheel of fire, big single hit"),
    ("Petal Storm", "flower-blade spins", "spinning petals pull in nearby enemies"),
    ("Moon Cross", "crescent X finishers", "two crossing cuts, the crossing point crits"),
    ("Pillar Slam", "staff smashes (Wukong-like heavy stance)", "ground slam, stone ring launches enemies"),
    ("Cloud Clones", "clone strikes (monkey-king clone feel)", "3 clones each strike a different target"),
    ("Gale Vortex", "wind spin attacks (Genshin anemo-style)", "tornado spin, gathers enemies and lifts them"),
    ("Rune Burst", "elemental burst (Genshin ultimates)", "rune circle + light pillar, area nuke"),
    ("Rising Dragon", "dragon uppercuts", "launcher: knocks the target into the air"),
    ("Hairline Iaido", "single-frame quick draws", "one line, cuts open a beat later"),
    ("Shadow Rift", "void tears", "space rips, damage over time inside"),
    ("Frost Bloom", "ice flowers", "plunge freezes a ring of enemies"),
    ("Wind Volley", "flying sword waves", "ranged: 3 crescents fly forward"),
    ("Meteor Plunge", "falling strikes", "air attack: dive into a crater shockwave"),
    ("Thousand Cuts", "flurry finishers", "freeze-frame, then every cut lands at once"),
    ("Sun Halo", "holy halo ultimates", "halo charge-up, rays heal allies"),
    ("Ink Sweep", "sumi-e brush combat", "ink stroke that marks enemies for bonus damage"),
    ("Lightning Pierce", "thrust lances", "long piercing thrust through a line"),
    ("Starfall", "star rain ultimates", "stars rain on marked spots, dodge-able by enemies"),
]


def font(sz, bold=False):
    for f in (("C:/Windows/Fonts/segoeuib.ttf" if bold else "C:/Windows/Fonts/segoeui.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, sz)
    return ImageFont.load_default()


def main():
    src, out = sys.argv[1], sys.argv[2]
    cols = int(sys.argv[3]) if len(sys.argv) > 3 else 4
    first = int(sys.argv[4]) if len(sys.argv) > 4 else 0
    count = int(sys.argv[5]) if len(sys.argv) > 5 else 20
    idx = list(range(first, min(20, first + count)))
    tw, th = 560, 350
    lab = 74
    rows = (len(idx) + cols - 1) // cols
    head = 70
    sheet = Image.new("RGB", (cols * tw, head + rows * (th + lab)), (10, 11, 18))
    d = ImageDraw.Draw(sheet)
    d.text((18, 14), "Nimbara: 20 move concepts (not in the game; pick the ones you want)", font=font(30, True), fill=(235, 232, 250))
    for k, i in enumerate(idx):
        im = Image.open(os.path.join(src, f"{i:02d}.png")).convert("RGB").resize((tw, th), Image.LANCZOS)
        x, y = (k % cols) * tw, head + (k // cols) * (th + lab)
        sheet.paste(im, (x, y))
        name, insp, play = NOTES[i]
        d.text((x + 12, y + th + 4), f"{i + 1}. {name}", font=font(24, True), fill=(240, 236, 255))
        d.text((x + 12, y + th + 34), play, font=font(16), fill=(190, 196, 220))
        d.text((x + 12, y + th + 53), "feel: " + insp, font=font(13), fill=(130, 136, 165))
    sheet.save(out, quality=92)
    print("saved", out, sheet.size)


if __name__ == "__main__":
    main()
