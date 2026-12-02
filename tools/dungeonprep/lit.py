"""The part of the spire each floor stands on, from the game's own maps (owner's pick of
2026-12-02, "as in the game"): the game draws a floor of Blackrock Spire as the whole spire in
dark with that floor's rooms light. Our drawings show the whole spire light on every floor, so
they all looked the same and empty. This writes maps/lit/<KEY><floor>.png (white = this floor's
part, 1503x1002) from the game's light maps; maps.py darkens the rest of the dungeon with it and
fits the camera's box to it.

    python3 tools/dungeonprep/lit.py <folder with the game's map tiles>

The folder holds <File><n>_<tile>.PNG, the twelve 256 px tiles of each game map, as
wow-ui-textures has them under WorldMap/<File>/ (classic branch). A new map of this kind gets
a row in LIT: our key -> (the game's file, our floor -> the game's map number).
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
FRAME = (1503, 1002)
LIT = {"LBRS": ("BlackrockSpire", {1: 4, 2: 3, 3: 2, 4: 1, 5: 5, 6: 6})}
LIGHT = 112      # a lit floor on the game's map is lighter than this; the dark spire is not
SMALL = 900      # pixels: a smaller light patch is a mark or a letter
TEXT_H = 26
SCROLL_Y = 0.095  # the title scroll's rows (maps.SCROLL_Y)      # a light patch this low and wide is a label of the game's map, not a room


def disk(r):
    y, x = np.ogrid[-r:r + 1, -r:r + 1]
    return x * x + y * y <= r * r


def game_map(folder, name, n):
    m = Image.new("RGB", (1024, 768))
    for t in range(12):
        tile = Image.open(folder / ("%s%d_%d.PNG" % (name, n, t + 1))).convert("RGB")
        m.paste(tile, ((t % 4) * 256, (t // 4) * 256))
    return m.crop((0, 0, 1002, 668)).resize(FRAME, Image.LANCZOS)


def lit(game, mask):
    o = np.asarray(game.convert("L").filter(ImageFilter.GaussianBlur(1.5)), np.float32)
    m = np.asarray(mask.convert("L")) > 127
    a = (o > LIGHT) & nd.binary_erosion(m, disk(6))
    a = nd.binary_opening(a, disk(3))
    lab, n = nd.label(a)
    keep = np.zeros(n + 1, bool)
    for i, sl in enumerate(nd.find_objects(lab), 1):
        h, w = sl[0].stop - sl[0].start, sl[1].stop - sl[1].start
        size = (lab[sl] == i).sum()
        keep[i] = size > SMALL and not (h <= TEXT_H and w > 2.5 * h)
    a = keep[lab]
    a = nd.binary_closing(a, disk(10))
    a = nd.binary_fill_holes(a)
    a = nd.binary_dilation(a, disk(4)) & m
    a[:round(FRAME[1] * SCROLL_Y), :] = False  # the game's title, not a room
    return Image.fromarray((a * 255).astype(np.uint8))


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    folder = pathlib.Path(sys.argv[1])
    (SRC / "lit").mkdir(exist_ok=True)
    for key, (name, floors) in LIT.items():
        for f, n in floors.items():
            mask = Image.open(SRC / "mask" / ("%s%d.png" % (key, f)))
            out = SRC / "lit" / ("%s%d.png" % (key, f))
            lit(game_map(folder, name, n), mask).save(out)
            print(out.relative_to(ROOT))


if __name__ == "__main__":
    main()
