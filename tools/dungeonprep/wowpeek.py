"""Lower Blackrock Spire drawn from WowPeek's overview of the instance (owner's request of 2026-12-02):
the game's six maps of the spire show the whole spire on every floor, so the owner gave WowPeek's
overview, which shows the spire as five separate levels joined by the passages A to F, and asked for
those five levels as our floors, without darkening.

`inputs <folder>` cuts each level (PARTS, pixels of maps/wowpeek-lbrs.png) and lays it, scaled up, in
the middle of a flat sheet of Codex's size: <KEY><n>-in.png. Codex redraws each in our style (prompt
in tools/dungeonprep/maps/PROMPTS.md, "LBRS from WowPeek"), keeping the framing. `take <folder>` turns
each answer, <KEY><n>-out.png, into maps/<KEY><n>.jpg (the frame size) and maps/mask/<KEY><n>.png
(the level's light floors, inside its WowPeek outline grown a little).

`spot(part, x, y)` turns a point of the overview into 0..1 of a floor's frame: build_maps.OWN places
the bosses and the passages by the numbers and letters WowPeek prints (the numbers are Atlas',
the same as AtlasLoot's AtlasMapBossID).

Run from the repository root: python3 tools/dungeonprep/wowpeek.py inputs|take <KEY> <folder>
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageFilter
from scipy import ndimage as nd

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
FRAME = (1503, 1002)
OUT = (1536, 1024)   # Codex's size, the same framing as the input
FIT = (1100, 700)    # a level fills at most this much of the input
SHEET = (36, 26, 17)
# dungeon -> its overview and the parts of it that are our floors, in our floor order (the way a
# group walks): x0, y0, x1, y1 in the overview's pixels, and the boxes inside it that belong to
# another part. Lower Blackrock Spire is WowPeek's overview, the others Atlas' maps (laytya/Atlas,
# given by the owner on 2026-12-02), whose numbers are AtlasLoot's AtlasMapBossID too.
OVERVIEWS = {
    "LBRS": ("wowpeek-lbrs.png", [(148, 98, 450, 264), (453, 90, 567, 210), (453, 250, 567, 332),
                                  (333, 341, 574, 510), (148, 281, 367, 470)]),
    "SCHOLO": ("atlas-scholo.png", [(25, 45, 272, 445, [(218, 253, 272, 445)]), (282, 55, 440, 138),
                                    (172, 258, 350, 472, [(172, 258, 240, 292)]), (350, 255, 488, 460)]),
    "ST": ("atlas-st.png", [(128, 5, 502, 345, [(128, 252, 215, 345)]), (30, 188, 215, 475, [(128, 188, 215, 250)])]),
    "UBRS": ("atlas-ubrs.png", [(5, 8, 192, 218), (8, 222, 142, 442), (205, 15, 502, 218), (145, 228, 502, 505)]),
    "BRD": ("atlas-brd.png", [(22, 8, 482, 505, [(22, 470, 120, 505), (380, 330, 482, 505)])]),
}
LIGHT = 60       # the overview's floors are lighter than its background (WowPeek's, by luminance)
ATLAS_LIGHT = 50  # Atlas' floors, by their brightest channel (its lava is red, its stone green or blue)
GROW = 26        # frame pixels round the level's outline that still count as the level
FLOOR = 50       # the drawing's floors are lighter than this
# boxes of a drawing (frame pixels) where its own light floor is the level, since the drawing put rooms
# there that the overview's outline misses (BRD1: the palace and the Grim Guzzler's lava hall at the top)
FREE = {"BRD1": [(740, 10, 1170, 150), (940, 160, 1070, 345)]}


def scale(key, part):
    x0, y0, x1, y1 = OVERVIEWS[key][1][part - 1][:4]
    w, h = x1 - x0, y1 - y0
    s = min(FIT[0] / w, FIT[1] / h)
    return s, (OUT[0] - round(w * s)) // 2, (OUT[1] - round(h * s)) // 2


def blanks(key, part):
    """the boxes of a part's box that belong to a neighbouring part, relative to the part's box"""
    p = OVERVIEWS[key][1][part - 1]
    return [(x0 - p[0], y0 - p[1], x1 - p[0], y1 - p[1]) for x0, y0, x1, y1 in (p[4] if len(p) > 4 else [])]


def spot(key, part, x, y):
    """a point of the overview -> 0..1 of the floor's frame"""
    s, ox, oy = scale(key, part)
    x0, y0 = OVERVIEWS[key][1][part - 1][:2]
    return round((ox + (x - x0) * s) / OUT[0], 4), round((oy + (y - y0) * s) / OUT[1], 4)


def inputs(key, folder):
    folder.mkdir(parents=True, exist_ok=True)
    im = Image.open(SRC / OVERVIEWS[key][0]).convert("RGB")
    for n, part in enumerate(OVERVIEWS[key][1], 1):
        box = part[:4]
        s, ox, oy = scale(key, n)
        c = im.crop(box)
        # a neighbouring part that reaches into this one's box is left out
        for e in blanks(key, n):
            c.paste(SHEET, e)
        c = c.resize((round(c.width * s), round(c.height * s)), Image.LANCZOS)
        cv = Image.new("RGB", OUT, SHEET)
        cv.paste(c, (ox, oy))
        cv.save(folder / ("%s%d-in.png" % (key, n)))


def outline(key, n, grow=GROW):
    """the level's shape in the overview, in frame pixels, grown by `grow`"""
    s, ox, oy = scale(key, n)
    src = Image.open(SRC / OVERVIEWS[key][0]).convert("RGB").crop(OVERVIEWS[key][1][n - 1][:4])
    if key == "BRD":
        # its background glows orange at the bottom right: luminance there
        im, light = np.asarray(src.convert("L"), np.float32), 58
    elif OVERVIEWS[key][0].startswith("atlas-"):
        im, light = np.asarray(src, np.float32).max(axis=2), ATLAS_LIGHT
    else:
        im, light = np.asarray(src.convert("L"), np.float32), LIGHT
    for x0, y0, x1, y1 in blanks(key, n):
        im[y0:y1, x0:x1] = 0
    m = nd.binary_closing(im > light, iterations=3)
    lab, k = nd.label(m)
    sizes = nd.sum(m, lab, range(1, k + 1))
    m = np.isin(lab, [i + 1 for i, v in enumerate(sizes) if v > 120])
    big = Image.new("L", OUT, 0)
    big.paste(Image.fromarray((m * 255).astype(np.uint8)).resize((round(m.shape[1] * s), round(m.shape[0] * s))), (ox, oy))
    big = big.resize(FRAME, Image.NEAREST)
    return nd.binary_dilation(np.asarray(big) > 127, iterations=grow)


def take(key, folder):
    KEY = key
    for n in range(1, len(OVERVIEWS[key][1]) + 1):
        out = Image.open(folder / ("%s%d-out.png" % (KEY, n))).convert("RGB").resize(FRAME, Image.LANCZOS)
        out.save(SRC / ("%s%d.jpg" % (KEY, n)), quality=92)
        g = np.asarray(out.convert("L").filter(ImageFilter.GaussianBlur(2)), np.float32)
        # the light floors near the level, and the level's own shape (its dark corridors)
        m = ((g > FLOOR) & outline(key, n)) | outline(key, n, 3)
        for x0, y0, x1, y1 in FREE.get("%s%d" % (KEY, n), []):
            m[y0:y1, x0:x1] |= g[y0:y1, x0:x1] > FLOOR
        m = nd.binary_opening(m, iterations=2)
        m = nd.binary_closing(m, iterations=12)
        m = nd.binary_fill_holes(m)
        lab, k = nd.label(m)
        sizes = nd.sum(m, lab, range(1, k + 1))
        m = np.isin(lab, [i + 1 for i, v in enumerate(sizes) if v > 5000])
        Image.fromarray((m * 255).astype(np.uint8)).save(SRC / "mask" / ("%s%d.png" % (KEY, n)))
        print("%s%d" % (KEY, n))


if __name__ == "__main__":
    if len(sys.argv) < 4 or sys.argv[1] not in ("inputs", "take") or sys.argv[2] not in OVERVIEWS:
        sys.exit(__doc__)
    {"inputs": inputs, "take": take}[sys.argv[1]](sys.argv[2], pathlib.Path(sys.argv[3]))
