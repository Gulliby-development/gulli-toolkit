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
ALIGN lays a drawing that came out shifted or scaled back onto the game's frame;
BANNER copies the name scroll of one floor onto another at its label spot (build_maps.LABELS).

Needs Pillow and NumPy. Run from the repository root: python3 tools/dungeonprep/maps.py; with --blp
it writes the release's BLP textures instead (blp.py), as the Release workflow does.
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
FULL_BLEND = 180  # the same for a floor drawn to its edges (outdoors), whose ring keeps the full light: a wide band, never a line

# marks to paint over: (x, y, radius, dx, dy), the parchment comes from (x + dx, y + dy)
FIX = {
    "SCHOLO1": [(684, 222, 15, 28, 0),  # a doorway from Kirtonos' room to the tall room on its left
                (932, 530, 62, 170, 0), (932, 650, 62, 170, 0), (864, 740, 48, 170, 0), (878, 700, 52, 170, 0), (855, 735, 45, 170, 0)],  # floor 3's rooms
    "SCHOLO4": [(673, 500, 32, -75, 0)],  # stairs the drawing put into the room right of Gandling
}
# a way the drawing left out (UBRS3: the bridge to Drakkisath's hall): (a piece of drawn corridor, the
# box it is laid along), copied into the drawing and its mask
BRIDGE = {
    "UBRS3": [((665, 346, 705, 368), (644, 445, 770, 467))],
    "SCHOLO1": [((702, 286, 714, 308), (657, 197, 681, 219))],  # the door from the tall hall to the room under Kirtonos
}
# a way the drawing left out where it runs at a slant (ZF1: from Zum'rah's graveyard over the dunes to the
# pyramid, the way every group walks): (a box of plain drawn floor, the way's points, its width); the floor
# is laid along the way with the drawing's own wall colour on both sides, and the rooms it joins stay as drawn
PASSAGE = {
    "ZF1": [((440, 140, 500, 200), [(512, 196), (560, 204), (640, 228)], 30)],
}
# a room the drawing got wrong, laid anew from the drawing's own floor and water: (the room's box, a box of
# plain drawn floor, the pool's box, a box of drawn water). A room is better redrawn by Codex (ZF1's
# Gahz'rilla pool was), so this stays for a quick fix only
ROOM = {}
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
    "ALCAZ1": ("RFC1", (66, 55, 896, 166), 1.6),
    "ALCAZ2": ("RFC1", (66, 55, 896, 166), 1.6),
    "DALARAN1": ("RFC1", (66, 55, 896, 166), 1.6),
    "DROWNED1": ("RFC1", (66, 55, 896, 166), 1.6),
    "DROWNED2": ("RFC1", (66, 55, 896, 166), 1.6),
    "EXCAVATION1": ("RFC1", (66, 55, 896, 166), 1.6),
    "KROLDOK1": ("RFC1", (66, 55, 896, 166), 1.6),
    "SHAPERS1": ("RFC1", (66, 55, 896, 166), 1.6),
    "ZF1": ("RFC1", (66, 55, 896, 166), 1.6),
    "UBRS1": ("RFC1", (66, 55, 896, 166), 0.9),
    "UBRS2": ("RFC1", (66, 55, 896, 166), 0.9),
    "UBRS3": ("RFC1", (66, 55, 896, 166), 1.6),
}
BANNER_SCALE = 0.65
# a drawing that came out shifted or scaled against the game's map of its floor, as measured by edge
# correlation with the game's own map art (2026-12-04): the drawing shows the game's point p at
# s * (p - c) + c + d, c the frame's middle, in frame pixels: (dx, dy, sx, sy). The picture is laid back
# onto the game's frame, so the arrow, which comes from the game's frame, lands on the drawn rooms
ALIGN = {
    "DM1": (-17, -10, 0.98, 0.98),
    "DM2": (-16, -10, 0.98, 0.9775),
    "WC1": (1, -11, 1.0, 0.98),
    "SFK2": (5, 7, 0.98, 0.98),
    "SFK3": (-3, -4, 1.015, 1.0),
    "GNOMER4": (3, -2, 0.98, 0.9825),
    "BFD2": (-4, -1, 1.01, 0.985),
}


def geom(ring):
    """scale, left and top of the drawing (inside its cut) in the picture"""
    if not ring:
        return SCALE, LEFT, EDGE
    s = SCALE * RING_K
    return s, (SIZE[0] - (FRAME[0] - 2 * CUT) * s) / 2, (SIZE[1] - (FRAME[1] - 2 * CUT) * s) / 2


def aligned(key, pic, to_pic=None):
    """pic laid back onto the game's frame by ALIGN; to_pic gives the picture pixels of a frame pixel
    (scale, x0, y0: picture = x0 + (frame - CUT) * scale), None for a picture in frame pixels"""
    if key not in ALIGN:
        return pic
    dx, dy, sx, sy = ALIGN[key]
    k, x0, y0 = to_pic or (1.0, CUT, CUT)
    cx, cy = x0 + ((FRAME[0] - 1) / 2 - CUT) * k, y0 + ((FRAME[1] - 1) / 2 - CUT) * k
    pad = 64
    a = np.asarray(pic)
    big = Image.fromarray(np.pad(a, ((pad, pad), (pad, pad)) + ((0, 0),) * (a.ndim - 2), mode="edge"))
    # output point q takes the picture's point s * (q - c) + c + d
    coeffs = (sx, 0, cx + pad - sx * cx + dx * k, 0, sy, cy + pad - sy * cy + dy * k)
    return big.transform(pic.size, Image.AFFINE, coeffs, Image.BICUBIC)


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





def lay_bridges(img, mask, bridges):
    for src, (x0, y0, x1, y1) in bridges:
        piece = img.crop(src)
        x = x0
        while x < x1:
            part = piece.crop((0, 0, min(piece.width, x1 - x), min(piece.height, y1 - y0)))
            img.paste(part, (x, y0))
            x += piece.width
        mask.paste(255, (x0, y0, x1, y1))


def tile(img, src, box):
    """`src` laid over `box`, every other copy mirrored, so no seam shows"""
    piece = img.crop(src)
    for j, y in enumerate(range(box[1], box[3], piece.height)):
        for i, x in enumerate(range(box[0], box[2], piece.width)):
            p = piece.transpose(Image.FLIP_LEFT_RIGHT) if i % 2 else piece
            p = p.transpose(Image.FLIP_TOP_BOTTOM) if j % 2 else p
            img.paste(p.crop((0, 0, min(p.width, box[2] - x), min(p.height, box[3] - y))), (x, y))


def lay_rooms(img, mask, rooms):
    for room, floor, pool, water in rooms:
        water_piece = img.crop(water)
        tile(img, floor, room)
        img.paste(water_piece.resize((pool[2] - pool[0], pool[3] - pool[1])), pool[:2])
        d = ImageDraw.Draw(img)
        for box, lip in ((room, 0), (pool, 4)):
            x0, y0, x1, y1 = box[0] - lip, box[1] - lip, box[2] + lip, box[3] + lip
            d.rectangle((x0, y0, x1, y1), outline=(66, 42, 20), width=4)
            d.rectangle((x0 + 3, y0 + 3, x1 - 3, y1 - 3), outline=(226, 176, 104), width=2)
        mask.paste(255, room)


def lay_passages(img, mask, passages):
    if not passages:
        return
    a = np.asarray(img, np.float32)
    room = np.asarray(mask.filter(ImageFilter.MinFilter(13)), np.float32) / 255
    wall = np.array([232, 196, 140], np.float32)
    for src, pts, w in passages:
        piece = img.crop(src)
        tile = Image.new("RGB", img.size)
        for x in range(0, img.width, piece.width):
            for y in range(0, img.height, piece.height):
                tile.paste(piece, (x, y))
        outer = Image.new("L", img.size, 0)
        ImageDraw.Draw(outer).line(pts, fill=255, width=w + 10, joint="curve")
        inner = Image.new("L", img.size, 0)
        ImageDraw.Draw(inner).line(pts, fill=255, width=w, joint="curve")
        o = np.asarray(outer.filter(ImageFilter.GaussianBlur(1)), np.float32)[..., None] / 255
        i = np.asarray(inner.filter(ImageFilter.GaussianBlur(1)), np.float32)[..., None] / 255
        o = o * (1 - room[..., None])
        a = a * (1 - o) + wall * o
        a = a * (1 - i) + np.asarray(tile, np.float32) * i
        mask.paste(255, mask=outer)
    img.paste(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)))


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
    # a mask that fills the frame is a floor drawn to its edges: the drawing and its full light
    # fade into the ring over a wide band, so no edge of the frame shows
    full = np.asarray(mask, np.float32).mean() / 255 > 0.9
    fade = np.clip(d / (FULL_BLEND if full else BLEND), 0, 1)
    if full:
        fade = fade * fade * (3 - 2 * fade)
    room.paste(pic, (x0, y0), Image.fromarray((fade * 255).astype(np.uint8)))
    cut = inner(hard(mask), s)
    if full:
        # the whole place is the dungeon: the ring keeps the drawing's full light, so no frame shows
        return room, Image.new("L", SIZE, 255)
    keep = Image.new("L", SIZE, 0)
    keep.paste(cut, (x0, y0))
    return room, keep


def compose(key):
    img = Image.open(SRC / (key + ".jpg")).convert("RGB")
    if img.size != FRAME:
        sys.exit("%s is %s, not %s" % (key, img.size, FRAME))
    paint_over(img, FIX.get(key, []))
    mask = Image.open(SRC / "mask" / (key + ".png")).convert("L")
    if mask.size != FRAME:
        sys.exit("mask of %s is %s, not %s" % (key, mask.size, FRAME))
    lay_bridges(img, mask, BRIDGE.get(key, []))
    lay_passages(img, mask, PASSAGE.get(key, []))
    lay_rooms(img, mask, ROOM.get(key, []))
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
        return banner(key, aligned(key, pic, geom(True)), True)
    lines = linework(img)
    lines = inner(Image.fromarray(np.clip(lines * 4, 0, 255).astype(np.uint8)))
    room = inner(img)
    keep = inner(hard(mask))
    x0, y0 = round(LEFT), EDGE
    sub = out[y0:y0 + room.height, x0:x0 + room.width, :]
    lit = sub + (np.asarray(lines, np.float32) / 4)[..., None] * np.array(LINE, np.float32)[None, None, :] / 255
    # the place round the dungeon as it is drawn, quieter: the sheet plus a share of the drawing's
    # difference to it, fading out toward the cut edge so no rectangle shows
    h, w = room.height, room.width
    yy, xx = np.mgrid[0:h, 0:w]
    edge = np.minimum.reduce([xx, w - 1 - xx, yy, h - 1 - yy]).astype(np.float32)
    fade = np.clip(edge / (LINE_FADE * SCALE), 0, 1)[..., None]
    base = np.asarray(Image.fromarray(np.clip(np.asarray(room, np.float32), 0, 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(40)), np.float32)
    lit = lit + (np.asarray(room, np.float32) - base) * SURROUND * fade + (base - sub) * SURROUND * 0.35 * fade
    m = np.asarray(keep, np.float32)[..., None] / 255
    inside = np.clip(np.asarray(room, np.float32) * INSIDE_GAIN, 0, 255)
    out[y0:y0 + room.height, x0:x0 + room.width, :] = inside * m + lit * (1 - m)
    pic = Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))
    return banner(key, aligned(key, pic, geom(False)), False)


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
    m = np.asarray(aligned(key, Image.open(SRC / "mask" / (key + ".png")).convert("L"))) > 150
    ys, xs = np.nonzero(m)
    return xs.min() / FRAME[0], ys.min() / FRAME[1], (xs.max() + 1) / FRAME[0], (ys.max() + 1) / FRAME[1]


def write(img, stem, blp_out):
    """One texture: Maps/<stem>.tga, or with --blp Maps/<stem>.blp (and no .tga of that name)."""
    if blp_out:
        import blp
        out = OUT / (stem + ".blp")
        blp.save_blp(img, out)
        (OUT / (stem + ".tga")).unlink(missing_ok=True)
    else:
        out = OUT / (stem + ".tga")
        img.save(out, format="TGA", rle=False)
    print(out.relative_to(ROOT))


def main():
    blp_out = "--blp" in sys.argv[1:]
    pictures = sorted(SRC.glob("*.jpg"))
    if not pictures:
        sys.exit("no maps in " + str(SRC))
    OUT.mkdir(exist_ok=True)
    for src in pictures:
        write(compose(src.stem), src.stem, blp_out)
    write(sheet_tile(), "Sheet", blp_out)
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
