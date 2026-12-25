"""Contact sheet, two forms (2 columns, each image scaled to 480 wide):

    python sheet.py out.png a.png b.png ...          the images given, in order
    python sheet.py <dir> <prefix> [out.png] [size]  a model's <prefix>_front/side/back/face.png renders in <dir>
                                                     (out defaults to <dir>/sheet.png)
"""
import sys, os
from PIL import Image

if sys.argv[1].lower().endswith(".png"):
    out, files = sys.argv[1], sys.argv[2:]
    w = 480
else:
    d, prefix = sys.argv[1], sys.argv[2]
    out = sys.argv[3] if len(sys.argv) > 3 else os.path.join(d, "sheet.png")
    w = int(sys.argv[4]) if len(sys.argv) > 4 else 480
    order = ["front", "side", "back", "face", "top"]
    found = [f[len(prefix) + 1:-4] for f in os.listdir(d) if f.startswith(prefix + "_") and f.endswith(".png")]
    found.sort(key=lambda v: (order.index(v) if v in order else 99, v))
    files = [os.path.join(d, f"{prefix}_{v}.png") for v in found]
ims = [Image.open(f).convert("RGB") for f in files]
ims = [im.resize((w, int(im.height * w / im.width))) for im in ims]
h = max(im.height for im in ims)
cols = 2
rows = (len(ims) + cols - 1) // cols
sheet = Image.new("RGB", (w * cols, h * rows), (20, 20, 30))
for i, im in enumerate(ims):
    sheet.paste(im, ((i % cols) * w, (i // cols) * h))
sheet.save(out)
print(out)
