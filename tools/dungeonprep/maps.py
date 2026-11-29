"""Turns the drawn dungeon maps in tools/dungeonprep/maps/<KEY><floor>.jpg into the addon's
Gulli-DungeonPrep/Maps/<KEY><floor>.tga, 2048 x 1024, 24-bit uncompressed.

A drawing has the frame of the game's own map of that floor (1503 x 1002), so the route points
of MapData.lua (0..1 of that frame) land on it. Its torn edge and gold corners are cut away
(CUT pixels each side), the rest is scaled to the picture's height less EDGE and laid in the
middle of new parchment, so the window can fill a card of
any width from 1.5:1 to 2:1 with no frame showing. ART (printed, and the same numbers as
MAP_ART in Map.lua) is where the frame's 0..1 lands in the picture's 0..1. EXTENT (printed, the
same numbers as ns.MAP_EXTENT in Map.lua) is the mask's box per floor, which the whole-floor view
shows whole.

The drawings are light lines on dark parchment (owner's request of 2026-11-28). The picture is
one flat dark sheet with a fine grain (SHEET); maps/mask/<KEY><floor>.png, the dungeon's mask
(white, with the name scroll), is laid on it whole with a hard edge (owner's pick of 2026-11-28,
"no soap": no soft edge, no vignette). Around it the sketches of the place keep only their light
lines (a positive high-pass of the drawing's light, LINE_RADIUS), at LINE_K of their strength,
less where the lines are dense (a big sketch such as the ship), and fading to nothing near the cut
edge (LINE_FADE pixels), so the eye goes to the dungeon and the route.

FIX lists marks of a drawing to paint over (a spot and where to copy the parchment from);
BANNER copies the name scroll of one floor onto another at its label spot (build_maps.LABELS).

Needs Pillow and NumPy. Run from the repository root: python3 tools/dungeonprep/maps.py
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_maps import LABELS  # noqa: E402

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
OUT = ROOT / "Gulli-DungeonPrep" / "Maps"
FRAME = (1503, 1002)
SIZE = (2048, 1024)
CUT = 56
EDGE = 28
SHEET = (38, 27, 17)  # the flat sheet around the dungeon
GRAIN = 5
LINE = (232, 214, 173)  # the colour of the sketches' lines
LINE_K = 0.0  # no sketches round the dungeon (owner, 2026-11-29: they looked like grey clutter)
LINE_RADIUS = 7
LINE_FADE = 70
DENSE_RADIUS = 36  # lines this close together are a big sketch, drawn fainter
DENSE_AT = 9.0
INSIDE_GAIN = 1.08
SURROUND = 0.5  # the drawing round the dungeon (forest, sketches) at this share of its contrast to the sheet
SCALE = (SIZE[1] - 2 * EDGE) / (FRAME[1] - 2 * CUT)
LEFT = (SIZE[0] - (FRAME[0] - 2 * CUT) * SCALE) / 2
# a floor with its ring (maps/ring/<KEY><floor>.jpg, see ring.py) is laid this much smaller, in the
# middle, and the ring Codex drew round it fills the rest of the texture
RING_K = 0.75
RING_OUT = (1536, 1024)  # Codex's answer
BLEND = 40  # texture pixels where the drawing fades into the ring

# marks to paint over: (x, y, radius, dx, dy), the parchment comes from (x + dx, y + dy)
FIX = {}
# the name scroll of a floor without one: (drawing it comes from, its box in frame pixels[, how much
# wider it is drawn, for long floor names])
BANNER = {
    "DM2": ("DM1", (508, 30, 1068, 132)),
    "THANES1": ("RFC1", (66, 55, 896, 166), 1.6),
    "LORDAERON1": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW1": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW2": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW3": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW4": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW5": ("RFC1", (66, 55, 896, 166), 1.6),
    "BLACKMAW6": ("RFC1", (66, 55, 896, 166), 1.6),
}
BANNER_SCALE = 0.65


def geom(ring):
    """scale, left and top of the drawing (inside its cut) in the picture"""
    if not ring:
        return SCALE, LEFT, EDGE
    s = SCALE * RING_K
    return s, (SIZE[0] - (FRAME[0] - 2 * CUT) * s) / 2, (SIZE[1] - (FRAME[1] - 2 * CUT) * s) / 2


def has_ring(key):
    return (SRC / "ring" / (key + ".jpg")).exists()


def frame_to_pic(fx, fy, ring=False):
    """frame 0..1 -> picture pixels"""
    s, x0, y0 = geom(ring)
    return x0 + (fx * FRAME[0] - CUT) * s, y0 + (fy * FRAME[1] - CUT) * s


def art(ring=False):
    x0, y0 = frame_to_pic(0, 0, ring)
    x1, y1 = frame_to_pic(1, 1, ring)
    return x0 / SIZE[0], x1 / SIZE[0], y0 / SIZE[1], y1 / SIZE[1]





def paint_over(img, fixes):
    for x, y, r, dx, dy in fixes:
        box = (x + dx - r, y + dy - r, x + dx + r, y + dy + r)
        patch = img.crop(box)
        m = Image.new("L", (2 * r, 2 * r), 0)
        ImageDraw.Draw(m).ellipse((4, 4, 2 * r - 5, 2 * r - 5), fill=255)
        img.paste(patch, (x - r, y - r), m.filter(ImageFilter.GaussianBlur(3)))


def sheet(seed):
    rnd = np.random.default_rng(seed)
    noise = rnd.normal(0, GRAIN * 8, (SIZE[1], SIZE[0])) + 128
    noise = Image.fromarray(np.clip(noise, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    grain = (np.asarray(noise, np.float32) - 128) * 0.35
    return np.array(SHEET, np.float32)[None, None, :] + grain[..., None]


def sheet_tile(seed=7, size=256):
    """the plain sheet as a tile that repeats without a seam (the map's room round the picture)"""
    rnd = np.random.default_rng(seed)
    noise = rnd.normal(0, GRAIN * 8, (size, size)) + 128
    pad = 8
    wrapped = np.pad(noise, pad, mode="wrap")
    blur = Image.fromarray(np.clip(wrapped, 0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.7))
    grain = (np.asarray(blur, np.float32)[pad:-pad, pad:-pad] - 128) * 0.35
    rgb = np.array(SHEET, np.float32)[None, None, :] + grain[..., None]
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def linework(img):
    """the sketches' light lines, 0.. (frame pixels): a positive high-pass of the light"""
    lum = np.asarray(img.convert("L"), np.float32)
    blur = np.asarray(img.convert("L").filter(ImageFilter.GaussianBlur(LINE_RADIUS)), np.float32)
    hp = np.clip(lum - blur, 0, None)
    dense = np.asarray(Image.fromarray(np.clip(hp * 8, 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(DENSE_RADIUS)), np.float32) / 8
    weight = np.clip(1.25 - dense / DENSE_AT, 0.35, 1.0)
    h, w = hp.shape
    yy, xx = np.mgrid[0:h, 0:w]
    d = np.minimum.reduce([xx - CUT, w - 1 - CUT - xx, yy - CUT, h - 1 - CUT - yy]).astype(np.float32)
    fade = np.clip(d / LINE_FADE, 0, 1)
    return hp * weight * fade * LINE_K


def hard(mask):
    return mask.point(lambda v: 255 if v > 150 else 0).filter(ImageFilter.MinFilter(7)).filter(ImageFilter.GaussianBlur(0.8))


def inner(img, scale=SCALE):
    """frame pixels inside the cut -> picture pixels"""
    img = img.crop((CUT, CUT, FRAME[0] - CUT, FRAME[1] - CUT))
    return img.resize((round(img.width * scale), round(img.height * scale)), Image.LANCZOS)


def ringed(key, img, mask):
    """the whole picture of a floor with its ring: the ring as Codex drew it, the drawing itself
    back over its middle, fading into the ring at its edge; and the dungeon's mask in place"""
    s, x0, y0 = geom(True)
    x0, y0 = round(x0), round(y0)
    ring = Image.open(SRC / "ring" / (key + ".jpg")).convert("RGB").resize(RING_OUT, Image.LANCZOS)
    h = round(RING_OUT[1] * SIZE[0] / RING_OUT[0])
    ring = ring.resize((SIZE[0], h), Image.LANCZOS)
    top = (h - SIZE[1]) // 2
    room = ring.crop((0, top, SIZE[0], top + SIZE[1]))
    pic = inner(img, s)
    w, hh = pic.size
    yy, xx = np.mgrid[0:hh, 0:w]
    d = np.minimum.reduce([xx, w - 1 - xx, yy, hh - 1 - yy]).astype(np.float32)
    alpha = Image.fromarray((np.clip(d / BLEND, 0, 1) * 255).astype(np.uint8))
    room.paste(pic, (x0, y0), alpha)
    keep = Image.new("L", SIZE, 0)
    keep.paste(inner(hard(mask), s), (x0, y0))
    return room, keep


# frame pixels a side extension adds on each side: enough to reach the picture's own edges
WIDE = int(np.ceil(LEFT / SCALE)) + 2


def widen(img, key, fill):
    """the frame with its side extensions (maps/side/<KEY>-L.jpg, -R.jpg, see sides.py) on
    either side, WIDE frame pixels each; `fill` where a side is missing. None without sides."""
    sides = [SRC / "side" / ("%s-%s.jpg" % (key, s)) for s in "LR"]
    if not any(p.exists() for p in sides):
        return None
    W, H = FRAME
    wide = Image.new(img.mode, (W + 2 * WIDE, H), fill)
    wide.paste(img, (WIDE, 0))
    if img.mode != "RGB":
        return wide
    for p, side in zip(sides, "LR"):
        if not p.exists():
            continue
        part = Image.open(p).convert("RGB")
        ramp = np.ones((H, part.width), np.float32)
        r = np.linspace(0, 1, 40, dtype=np.float32)
        if side == "R":
            ramp[:, :40] = r  # it starts OVER (40) pixels over the picture, to blend the seam
            at = WIDE + W - CUT - 40
        else:
            ramp[:, -40:] = r[::-1]
            at = WIDE + CUT + 40 - part.width
        alpha = Image.fromarray((ramp * 255).astype(np.uint8))
        wide.paste(part, (at, 0), alpha)
    return wide


def inner_wide(img):
    """a widened frame -> picture pixels, the part that lies in the picture"""
    W, H = FRAME
    img = img.crop((CUT, CUT, W + 2 * WIDE - CUT, H - CUT))
    return img.resize((round(img.width * SCALE), round(img.height * SCALE)), Image.LANCZOS)


def compose(key):
    img = Image.open(SRC / (key + ".jpg")).convert("RGB")
    if img.size != FRAME:
        sys.exit("%s is %s, not %s" % (key, img.size, FRAME))
    paint_over(img, FIX.get(key, []))
    mask = Image.open(SRC / "mask" / (key + ".png")).convert("L")
    if mask.size != FRAME:
        sys.exit("mask of %s is %s, not %s" % (key, mask.size, FRAME))
    out = sheet(sum(map(ord, key)))
    ring = has_ring(key)
    if ring:
        room, keep = ringed(key, img, mask)
        sub = out
        base = np.asarray(room.filter(ImageFilter.GaussianBlur(40)), np.float32)
        lit = sub + (np.asarray(room, np.float32) - base) * SURROUND + (base - sub) * SURROUND * 0.35
        m = np.asarray(keep, np.float32)[..., None] / 255
        inside = np.clip(np.asarray(room, np.float32) * INSIDE_GAIN, 0, 255)
        pic = Image.fromarray(np.clip(inside * m + lit * (1 - m), 0, 255).astype(np.uint8))
        return banner(key, pic, True)
    lines = linework(img)
    lines = inner(Image.fromarray(np.clip(lines * 4, 0, 255).astype(np.uint8)))
    room = inner(img)
    keep = inner(hard(mask))
    x0, y0 = round(LEFT), EDGE
    wide = widen(img, key, SHEET)
    if wide is not None:
        # the picture with its surroundings drawn on to the left and the right
        room = inner_wide(wide)
        keep = inner_wide(widen(hard(mask), key, 0))
        lines = Image.new("L", room.size, 0)
        x0 = round(LEFT - WIDE * SCALE)
        cut = max(0, -x0)
        room, keep, lines = (im.crop((cut, 0, min(im.width, cut + SIZE[0]), im.height)) for im in (room, keep, lines))
        x0 = max(0, x0)
    sub = out[y0:y0 + room.height, x0:x0 + room.width, :]
    lit = sub + (np.asarray(lines, np.float32) / 4)[..., None] * np.array(LINE, np.float32)[None, None, :] / 255
    # the place round the dungeon as it is drawn, quieter: the sheet plus a share of the drawing's
    # difference to it, fading out toward the cut edge so no rectangle shows
    h, w = room.height, room.width
    yy, xx = np.mgrid[0:h, 0:w]
    edge = (np.minimum.reduce([xx, w - 1 - xx, yy, h - 1 - yy]) if wide is None
            else np.minimum(yy, h - 1 - yy)).astype(np.float32)
    fade = np.clip(edge / (LINE_FADE * SCALE), 0, 1)[..., None]
    base = np.asarray(Image.fromarray(np.clip(np.asarray(room, np.float32), 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(40)), np.float32)
    lit = lit + (np.asarray(room, np.float32) - base) * SURROUND * fade + (base - sub) * SURROUND * 0.35 * fade
    m = np.asarray(keep, np.float32)[..., None] / 255
    inside = np.clip(np.asarray(room, np.float32) * INSIDE_GAIN, 0, 255)
    out[y0:y0 + room.height, x0:x0 + room.width, :] = inside * m + lit * (1 - m)
    pic = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    return banner(key, pic, False)


def banner(key, pic, ring):
    if key in BANNER:
        s = geom(ring)[0]
        src_key, box, wide = (BANNER[key] + (1,))[:3]
        src = Image.open(SRC / (src_key + ".jpg")).convert("RGB").crop(box)
        alpha = hard(Image.open(SRC / "mask" / (src_key + ".png")).convert("L")).crop(box)
        size = (round(src.width * s * BANNER_SCALE * wide), round(src.height * s * BANNER_SCALE))
        src, alpha = src.resize(size, Image.LANCZOS), alpha.resize(size, Image.LANCZOS)
        fx, fy = LABELS[key[:-1]][int(key[-1]) - 1][:2]
        cx, cy = frame_to_pic(fx, fy, ring)
        pic.paste(src, (round(cx - src.width / 2), round(cy - src.height / 2)), alpha)
    return pic


def extent(key):
    """the dungeon's drawn part (its mask) as frame 0..1: x0, y0, x1, y1"""
    m = np.asarray(Image.open(SRC / "mask" / (key + ".png")).convert("L")) > 150
    ys, xs = np.nonzero(m)
    return xs.min() / FRAME[0], ys.min() / FRAME[1], (xs.max() + 1) / FRAME[0], (ys.max() + 1) / FRAME[1]


def main():
    pictures = sorted(SRC.glob("*.jpg"))
    if not pictures:
        sys.exit("no maps in " + str(SRC))
    OUT.mkdir(exist_ok=True)
    for src in pictures:
        out = OUT / (src.stem + ".tga")
        compose(src.stem).save(out, format="TGA", rle=False)
        print(out.relative_to(ROOT))
    sheet_tile().save(OUT / "Sheet.tga", format="TGA", rle=False)
    print((OUT / "Sheet.tga").relative_to(ROOT))
    rings = {src.stem for src in pictures if has_ring(src.stem)}
    if rings and len(rings) < len(pictures):
        print("WARNING: only some floors have a ring: " + ", ".join(sorted(rings)))
    print("ART (MAP_ART in Map.lua): { %.4f, %.4f, %.4f, %.4f }" % art(bool(rings)))
    keys = {}
    for src in pictures:
        keys.setdefault(src.stem[:-1], []).append(src.stem)
    print("EXTENT (ns.MAP_EXTENT in Map.lua):")
    for k, floors in keys.items():
        print("    %s = { %s }," % (k, ", ".join("{ %.4f, %.4f, %.4f, %.4f }" % extent(f) for f in sorted(floors))))


if __name__ == "__main__":
    main()
