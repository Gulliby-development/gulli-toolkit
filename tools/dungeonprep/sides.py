"""Takes Codex's side extensions of the map pictures into tools/dungeonprep/maps/side/.

The card of the Map tab is wider than a floor's picture, so each floor gets its surroundings
drawn on further to the left and the right: Codex gets two thirds of the dark picture with the
third beside it empty (<KEY>-L-in.jpg, <KEY>-R-in.jpg) and fills that third. This keeps only the
new third, lined up with the picture (a shift of a few pixels is found from the part Codex kept),
as maps/side/<KEY>-L.jpg and -R.jpg; maps.py lays them beside the picture.

Run from the repository root: python3 tools/dungeonprep/sides.py <folder with the -out.png files>
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
FRAME = (1503, 1002)
CUT = 56
KEEP = 501  # the part of the frame each input left out
OVER = 40  # the side reaches this far over the picture, to blend the seam


def edges(im):
    g = np.asarray(im.convert("L").filter(ImageFilter.GaussianBlur(1.5)), np.float32)
    gx, gy = np.gradient(g)
    e = np.hypot(gx, gy)
    return (e - e.mean()) / (e.std() + 1e-6)


def shift(out, ref):
    """the dx, dy that lines `out` up with `ref` (both the kept part, same size)"""
    a, b = edges(ref.resize((ref.width // 2, ref.height // 2))), edges(out.resize((out.width // 2, out.height // 2)))
    best = (-1e9, 0, 0)
    m = 8
    core = a[m:-m, m:-m]
    for dx in range(-m, m + 1):
        for dy in range(-m, m + 1):
            c = float((b[m + dy:b.shape[0] - m + dy, m + dx:b.shape[1] - m + dx] * core).mean())
            if c > best[0]:
                best = (c, dx * 2, dy * 2)
    return best


def take(key, side, folder):
    path = folder / ("%s-%s-out.png" % (key, side))
    if not path.exists():
        return None
    out = Image.open(path).convert("RGB").resize(FRAME, Image.LANCZOS)
    pic = Image.open(SRC / (key + ".jpg")).convert("RGB")
    W, H = FRAME
    if side == "R":
        kept, ref = (0, 0, W - KEEP - CUT, H), pic.crop((KEEP, 0, W - CUT, H))
    else:
        kept, ref = (KEEP + CUT, 0, W, H), pic.crop((CUT, 0, W - KEEP, H))
    c, dx, dy = shift(out.crop(kept), ref)
    moved = Image.new("RGB", FRAME)
    moved.paste(out, (-dx, -dy))
    if side == "R":
        # out column x is frame column x + KEEP
        part = moved.crop((W - KEEP - CUT - OVER, 0, W, H))
    else:
        # out column x is frame column x - KEEP
        part = moved.crop((0, 0, KEEP + CUT + OVER, H))
    (SRC / "side").mkdir(exist_ok=True)
    part.save(SRC / "side" / ("%s-%s.jpg" % (key, side)), quality=92)
    return c, dx, dy


def main():
    folder = pathlib.Path(sys.argv[1])
    for p in sorted(SRC.glob("*.jpg")):
        for side in "LR":
            r = take(p.stem, side, folder)
            if r:
                print("%s-%s: match %.3f, shift %d, %d" % (p.stem, side, *r))


if __name__ == "__main__":
    main()
