"""tile revision renders into one labelled sheet: python sheet.py out.png img1 img2 ..."""
import sys
from PIL import Image, ImageDraw
out, files = sys.argv[1], sys.argv[2:]
ims = [Image.open(f).convert("RGB") for f in files]
w, h = 480, int(480 * ims[0].height / ims[0].width)
cols = min(3, len(ims)); rows = (len(ims) + cols - 1) // cols
S = Image.new("RGB", (w * cols, h * rows), (20, 20, 30))
d = ImageDraw.Draw(S)
for i, (im, f) in enumerate(zip(ims, files)):
    x, y = (i % cols) * w, (i // cols) * h
    S.paste(im.resize((w, h)), (x, y))
    d.text((x + 6, y + 6), f.replace("\\", "/").split("/")[-1], fill=(255, 255, 255))
S.save(out)
