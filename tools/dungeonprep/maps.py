"""Turns the drawn dungeon maps in tools/dungeonprep/maps/<KEY><floor>.jpg into the addon's
Gulli-DungeonPrep/Maps/<KEY><floor>.tga, 2048 x 1024, 24-bit uncompressed.

A drawing has the frame of the game's own map of that floor (1503 x 1002), so the route points
of MapData.lua (0..1 of that frame) land on it. Its torn edge and gold corners are cut away
(CUT pixels each side), the rest is scaled to the picture's height less EDGE and laid in the
middle of new parchment, so the window can fill a card of
any width from 1.5:1 to 2:1 with no frame showing. ART (printed, and the same numbers as
MAP_ART in UI.lua) is where the frame's 0..1 lands in the picture's 0..1.

The drawings are light lines on dark parchment (owner's request of 2026-11-28) and fill their
whole sheet: the sketches of the place around the dungeon are washed into the sheet (30% of their
contrast left, outside a mask of the dungeon), so the eye goes to the route. The parchment
around a drawing is quilted from parts of it (EMPTY) kept in maps/parchment/<KEY><floor>.jpg.
The frame, its gold corners and the curled corner of the sheet keep their full light; only the
sketches are washed. maps/mask/<KEY><floor>.png is the dungeon's mask (white): it is laid in whole,
past the soft edge, so a room at the edge of the sheet (the pool of floor 2) never fades.

FIX lists marks of a drawing to paint over (a spot and where to copy the parchment from);
BANNER copies the name scroll of one floor onto another at its label spot (build_maps.LABELS).

Needs Pillow. Run from the repository root: python3 tools/dungeonprep/maps.py
"""
import pathlib
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_maps import LABELS  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
OUT = ROOT / "Gulli-DungeonPrep" / "Maps"
FRAME = (1503, 1002)
SIZE = (2048, 1024)
CUT = 56
EDGE = 28
FEATHER = 56
SCALE = (SIZE[1] - 2 * EDGE) / (FRAME[1] - 2 * CUT)
LEFT = (SIZE[0] - (FRAME[0] - 2 * CUT) * SCALE) / 2

# empty parchment of each plain drawing (frame pixels), the stuff the new edges are quilted from
EMPTY = {
    "DM1": [(60, 560, 240, 800), (1120, 640, 1400, 880), (260, 820, 560, 940)],
    "DM2": [(50, 170, 380, 420), (320, 840, 520, 950)],
}
# marks to paint over: (x, y, radius, dx, dy), the parchment comes from (x + dx, y + dy)
FIX = {}
# the name scroll of a floor without one: (drawing it comes from, its box in frame pixels)
BANNER = {
    "DM2": ("DM1", (508, 30, 1068, 132)),
}
BANNER_SCALE = 0.65


def frame_to_pic(fx, fy):
    """frame 0..1 -> picture pixels"""
    return LEFT + (fx * FRAME[0] - CUT) * SCALE, EDGE + (fy * FRAME[1] - CUT) * SCALE


def art():
    x0, y0 = frame_to_pic(0, 0)
    x1, y1 = frame_to_pic(1, 1)
    return x0 / SIZE[0], x1 / SIZE[0], y0 / SIZE[1], y1 / SIZE[1]


def soft_mask(w, h, feather):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rectangle((feather, feather, w - feather - 1, h - feather - 1), fill=255)
    return m.filter(ImageFilter.GaussianBlur(feather / 2))


def quilt(img, boxes, seed):
    rnd = random.Random(seed)
    patches = []
    for box in boxes:
        part = img.crop(box).resize((round((box[2] - box[0]) * SCALE), round((box[3] - box[1]) * SCALE)), Image.LANCZOS)
        patches.append(part)
    mean = Image.new("RGB", (1, 1))
    mean.paste(patches[0].resize((1, 1), Image.BOX))
    base = Image.new("RGB", SIZE, mean.getpixel((0, 0)))
    step, size = 66, 110
    for y in range(-size // 2, SIZE[1], step):
        for x in range(-size // 2, SIZE[0], step):
            p = rnd.choice(patches)
            if p.width < size or p.height < size:
                sys.exit("an EMPTY box is smaller than a patch")
            px, py = rnd.randrange(0, p.width - size + 1), rnd.randrange(0, p.height - size + 1)
            tile = p.crop((px, py, px + size, py + size))
            if rnd.random() < 0.5:
                tile = tile.transpose(Image.FLIP_LEFT_RIGHT)
            if rnd.random() < 0.5:
                tile = tile.transpose(Image.FLIP_TOP_BOTTOM)
            base.paste(tile, (x + rnd.randrange(-20, 20), y + rnd.randrange(-20, 20)), soft_mask(size, size, 30))
    return base


def vignette(img):
    w, h = img.size
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rectangle((60, 50, w - 61, h - 51), fill=255)
    m = m.filter(ImageFilter.GaussianBlur(70))
    dark = Image.new("RGB", (w, h), (40, 27, 16))
    return Image.composite(img, Image.blend(img, dark, 0.45), m)


def paint_over(img, fixes):
    for x, y, r, dx, dy in fixes:
        box = (x + dx - r, y + dy - r, x + dx + r, y + dy + r)
        patch = img.crop(box)
        m = Image.new("L", (2 * r, 2 * r), 0)
        ImageDraw.Draw(m).ellipse((4, 4, 2 * r - 5, 2 * r - 5), fill=255)
        img.paste(patch, (x - r, y - r), m.filter(ImageFilter.GaussianBlur(3)))


def compose(key):
    img = Image.open(SRC / (key + ".jpg")).convert("RGB")
    if img.size != FRAME:
        sys.exit("%s is %s, not %s" % (key, img.size, FRAME))
    paint_over(img, FIX.get(key, []))
    plain = Image.open(SRC / "parchment" / (key + ".jpg")).convert("RGB")
    pic = vignette(quilt(plain, EMPTY[key], key))
    inner = img.crop((CUT, CUT, FRAME[0] - CUT, FRAME[1] - CUT))
    inner = inner.resize((round(inner.width * SCALE), round(inner.height * SCALE)), Image.LANCZOS)
    keep = soft_mask(inner.width, inner.height, FEATHER)
    dungeon = SRC / "mask" / (key + ".png")
    if dungeon.exists():
        # the dungeon stays whole up to the cut, also where it reaches the edge (the pool of floor 2)
        m = Image.open(dungeon).convert("L").crop((CUT, CUT, FRAME[0] - CUT, FRAME[1] - CUT))
        keep = ImageChops.lighter(keep, m.resize(inner.size, Image.LANCZOS))
    pic.paste(inner, (round(LEFT), EDGE), keep)
    if key in BANNER:
        src_key, box = BANNER[key]
        src = Image.open(SRC / (src_key + ".jpg")).convert("RGB").crop(box)
        src = src.resize((round(src.width * SCALE * BANNER_SCALE), round(src.height * SCALE * BANNER_SCALE)), Image.LANCZOS)
        fx, fy = LABELS[key[:-1]][int(key[-1]) - 1][:2]
        cx, cy = frame_to_pic(fx, fy)
        pic.paste(src, (round(cx - src.width / 2), round(cy - src.height / 2)), soft_mask(src.width, src.height, 10))
    return pic


def main():
    pictures = sorted(SRC.glob("*.jpg"))
    if not pictures:
        sys.exit("no maps in " + str(SRC))
    OUT.mkdir(exist_ok=True)
    for src in pictures:
        out = OUT / (src.stem + ".tga")
        compose(src.stem).save(out, format="TGA", rle=False)
        print(out.relative_to(ROOT))
    print("ART (MAP_ART in UI.lua): { %.4f, %.4f, %.4f, %.4f }" % art())


if __name__ == "__main__":
    main()
