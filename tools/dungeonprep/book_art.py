"""Draws the book cover of the Dungeon Journal's own window (Book.lua) into
Gulli-DungeonPrep/Art: the leather around the 832 x 624 window, drawn twice the size.

  CoverH.tga  2048 x 256   the band over the window, then the band under it
  CoverV.tga   256 x 2048  the band left of the window, then the band right of it
  Spine.tga     64 x 8     the fold between the two pages (dark in the middle)
  Shade.tga      8 x 64    a dark veil that grows downward (under a picture's name)
  Ribbon.tga   128 x 64    a cloth bookmark, pale so Book.lua tints it: 24 px caps, the middle stretches
  RibbonTrim.tga 128 x 64  its gold thread hem, laid over it untinted
  FrameBoss.tga  256 x 512 the carved frame around a boss's model (the whole texture, stretched)
  FramePlate.tga 256 x 256 the gilded frame of a picture, in nine parts: 64 px corners
  Stud.tga        64 x 64  the brass button that closes the book
  Clasp.tga      256 x 128 the book's clasp, on the cover's right edge
  Flourish.tga   256 x 32  a gold line with a knot of branches, under a heading
  Paper.tga      256 x 256 the pages: a dim brown parchment, opaque
The last six are cut from the paintings in tools/dungeonprep/book/ornaments/ (magenta or black
grounds, see PROMPTS.md) and are skipped while a painting is missing.

The numbers in GEOMETRY are the ones Book.lua places the bands with; change both together.
The bookmark's cloth comes from tools/dungeonprep/book/ribbons/ribbon-1.png when it is there
(a painted pale silk, see PROMPTS.md), else its ribs are drawn here.
With a painted cover (tools/dungeonprep/book/cover.png or .jpg, the whole cover with the
window's place in its middle) the leather comes from that picture and only the edge, the
shadow and the page well are drawn here; without one the leather is drawn too.

Needs Pillow and numpy. Run from the repository root: python3 tools/dungeonprep/book_art.py
It also writes PNG copies for tools/preview into tools/preview/.cache/art/gulli-dungeonprep.
"""
import pathlib
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Gulli-DungeonPrep" / "Art"
PREVIEW = ROOT / "tools" / "preview" / ".cache" / "art" / "gulli-dungeonprep"
PAINTED = ROOT / "tools" / "dungeonprep" / "book"

# In window units; the art is K times that.
K = 2
GEOMETRY = dict(win_w=832, win_h=624, left=44, right=44, top=40, bottom=36, shadow=14)
G = GEOMETRY
FULL_W = G["shadow"] * 2 + G["left"] + G["win_w"] + G["right"]      # 948
FULL_H = G["shadow"] * 2 + G["top"] + G["win_h"] + G["bottom"]      # 728
RADIUS = 12


def s(v):
    return int(round(v * K))


def noise(size, scale, seed):
    """Soft noise in 0..1: random values on a coarse grid, scaled up smoothly."""
    rng = np.random.default_rng(seed)
    w, h = size
    small = rng.random((max(2, h // scale + 2), max(2, w // scale + 2))).astype(np.float32)
    img = Image.fromarray((small * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(img, dtype=np.float32) / 255


def leather(size):
    """Dark brown leather: big soft blotches, a grain, pores and creases, lit from the top left."""
    w, h = size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    n = (noise(size, 220, 1) * 0.50 + noise(size, 70, 2) * 0.26 + noise(size, 22, 3) * 0.14
         + noise(size, 7, 4) * 0.07 + noise(size, 3, 5) * 0.03)
    n = (n - n.min()) / (n.max() - n.min())
    # a relief from the grain, lit from the top left
    grain = noise(size, 5, 6) * 0.6 + noise(size, 2, 7) * 0.4
    gy, gx = np.gradient(grain)
    relief = np.clip((-(gx + gy)) * 6.0, -1, 1)
    # creases: thin dark veins where a mid noise crosses its middle
    vein = np.abs(noise(size, 46, 8) - 0.5)
    crease = np.clip(1 - vein / 0.018, 0, 1) * 0.55
    light = 1.0 - ((xx / w - 0.30) ** 2 * 0.55 + (yy / h - 0.22) ** 2 * 0.75)
    v = (0.52 + n * 0.48) * light
    lo = np.array([0x1c, 0x10, 0x09], dtype=np.float32)
    hi = np.array([0x6a, 0x45, 0x27], dtype=np.float32)
    rgb = lo + (hi - lo) * np.clip(v, 0, 1)[..., None]
    rgb *= (1 + relief * 0.16)[..., None]
    rgb *= (1 - crease * 0.35)[..., None]
    return Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8), "RGB")


def rounded(size, box, radius, fill=255):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, fill=fill)
    return m


def shade(img, mask, color, strength):
    """Lays `color` over img where mask is light."""
    over = Image.new("RGB", img.size, color)
    m = mask.point(lambda p: int(p * strength))
    return Image.composite(over, img, m)


def bevel(img, mask, depth, up=(255, 226, 170), down=(0, 0, 0), a_up=0.34, a_down=0.6):
    """A raised edge on the shape `mask`: light along its top left, dark along its bottom right."""
    blur = mask.filter(ImageFilter.GaussianBlur(depth))
    lit = ImageChops.subtract(mask, ImageChops.offset(blur, depth, depth))
    dark = ImageChops.subtract(mask, ImageChops.offset(blur, -depth, -depth))
    img = shade(img, lit, up, a_up)
    return shade(img, dark, down, a_down)


def stitches(img, box, radius, dash, gap, width):
    """A dashed seam along a rounded rectangle, each stitch with a small shadow."""
    x0, y0, x1, y1 = box
    pts = []
    step = 1.0
    r = radius

    def arc(cx, cy, a0, a1):
        n = max(2, int(abs(a1 - a0) * r / step))
        for i in range(n):
            a = a0 + (a1 - a0) * i / n
            pts.append((cx + r * np.cos(a), cy + r * np.sin(a)))

    def line(ax, ay, bx, by):
        n = max(2, int(np.hypot(bx - ax, by - ay) / step))
        for i in range(n):
            pts.append((ax + (bx - ax) * i / n, ay + (by - ay) * i / n))

    line(x0 + r, y0, x1 - r, y0); arc(x1 - r, y0 + r, -np.pi / 2, 0)
    line(x1, y0 + r, x1, y1 - r); arc(x1 - r, y1 - r, 0, np.pi / 2)
    line(x1 - r, y1, x0 + r, y1); arc(x0 + r, y1 - r, np.pi / 2, np.pi)
    line(x0, y1 - r, x0, y0 + r); arc(x0 + r, y0 + r, np.pi, np.pi * 1.5)
    period = dash + gap
    layer = Image.new("L", img.size, 0)
    hole = Image.new("L", img.size, 0)
    d, dh = ImageDraw.Draw(layer), ImageDraw.Draw(hole)
    for i in range(0, len(pts) - dash, period):
        a, b = pts[i], pts[i + dash - 1]
        d.line([a, b], fill=255, width=width)
        for p in (a, b):
            dh.ellipse([p[0] - width, p[1] - width, p[0] + width, p[1] + width], fill=255)
    img = shade(img, hole.filter(ImageFilter.GaussianBlur(1)), (0, 0, 0), 0.55)
    img = shade(img, ImageChops.offset(layer, 1, 2).filter(ImageFilter.GaussianBlur(1)), (0, 0, 0), 0.6)
    img = shade(img, layer, (0xc9, 0xa2, 0x5c), 0.92)
    top = ImageChops.subtract(layer, ImageChops.offset(layer, 0, 1))
    return shade(img, top, (255, 236, 190), 0.5)


def groove(img, box, radius, width):
    """A blind-tooled line pressed into the leather: dark, with a light lower lip."""
    m = Image.new("L", img.size, 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=radius, outline=255, width=width)
    img = shade(img, ImageChops.offset(m, 1, 1), (255, 220, 160), 0.22)
    return shade(img, m, (0, 0, 0), 0.5)


def fitting(img, corner, size):
    """A brass corner piece with a rivet. corner: (x, y, dx, dy) with dx, dy = 1 or -1 inward."""
    x, y, dx, dy = corner
    m = Image.new("L", img.size, 0)
    d = ImageDraw.Draw(m)
    a = size
    # a triangle with a scalloped inner edge
    pts = [(x, y), (x + dx * a, y), (x + dx * a * 0.78, y + dy * a * 0.22), (x + dx * a * 0.50, y + dy * a * 0.50),
           (x + dx * a * 0.22, y + dy * a * 0.78), (x, y + dy * a)]
    d.polygon(pts, fill=255)
    for cx, cy in ((0.78, 0.22), (0.22, 0.78)):
        rr = a * 0.10
        d.ellipse([x + dx * a * cx - rr, y + dy * a * cy - rr, x + dx * a * cx + rr, y + dy * a * cy + rr], fill=255)
    # the brass: a soft diagonal sheen
    w, h = img.size
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    t = ((xx - x) * dx + (yy - y) * dy) / (a * 1.2)
    sheen = 0.5 + 0.5 * np.cos(np.clip(t, 0, 1) * np.pi * 2.2)
    lo, hi = np.array([0x6b, 0x4c, 0x1c], np.float32), np.array([0xe8, 0xc6, 0x72], np.float32)
    brass = lo + (hi - lo) * (0.25 + 0.75 * sheen)[..., None]
    brass += (noise(img.size, 3, 31)[..., None] - 0.5) * 18
    brass = Image.fromarray(np.clip(brass, 0, 255).astype(np.uint8), "RGB")
    # its shadow on the leather, then the metal with a raised edge
    img = shade(img, ImageChops.offset(m, s(1.5), s(2)).filter(ImageFilter.GaussianBlur(s(2))), (0, 0, 0), 0.7)
    img = Image.composite(brass, img, m)
    img = bevel(img, m, s(1), up=(255, 244, 200), a_up=0.7, a_down=0.55)
    # an engraved line along the inner edge
    eng = Image.new("L", img.size, 0)
    ImageDraw.Draw(eng).line([(x + dx * a * 0.62, y + dy * a * 0.10), (x + dx * a * 0.10, y + dy * a * 0.62)],
                             fill=255, width=max(1, s(0.75)))
    img = shade(img, ImageChops.offset(eng, 1, 1), (255, 240, 190), 0.4)
    img = shade(img, eng, (60, 38, 10), 0.75)
    # the rivet
    rx, ry, rr = x + dx * a * 0.27, y + dy * a * 0.27, a * 0.085
    riv = Image.new("L", img.size, 0)
    ImageDraw.Draw(riv).ellipse([rx - rr, ry - rr, rx + rr, ry + rr], fill=255)
    img = shade(img, ImageChops.offset(riv, 1, 2).filter(ImageFilter.GaussianBlur(1.5)), (0, 0, 0), 0.7)
    img = shade(img, riv, (0xf2, 0xd8, 0x8a), 1)
    img = bevel(img, riv, max(1, s(0.75)), up=(255, 255, 230), a_up=0.9, a_down=0.7)
    return img


def cover():
    size = (s(FULL_W), s(FULL_H))
    sh = G["shadow"]
    outer = (s(sh), s(sh), s(FULL_W - sh) - 1, s(FULL_H - sh) - 1)
    wx0, wy0 = sh + G["left"], sh + G["top"]
    win = (s(wx0), s(wy0), s(wx0 + G["win_w"]) - 1, s(wy0 + G["win_h"]) - 1)
    painted = None
    for name in ("cover.png", "cover.jpg"):
        if (PAINTED / name).exists():
            painted = Image.open(PAINTED / name).convert("RGB")
            # toned down to the look's dark brown
            painted = ImageEnhance.Brightness(ImageEnhance.Color(painted).enhance(0.72)).enhance(0.70)
    mask = rounded(size, outer, s(RADIUS))
    if painted:
        inner = (outer[2] - outer[0] + 1, outer[3] - outer[1] + 1)
        img = Image.new("RGB", size, (0x2a, 0x19, 0x0e))
        img.paste(painted.resize(inner, Image.LANCZOS), (outer[0], outer[1]))
    else:
        img = leather(size)
        # the board's edge: darker toward the rim, a raised lip all around
        rim = ImageChops.subtract(mask, rounded(size, (outer[0] + s(5), outer[1] + s(5), outer[2] - s(5), outer[3] - s(5)), s(RADIUS - 4)))
        img = shade(img, rim.filter(ImageFilter.GaussianBlur(s(1.5))), (0x12, 0x09, 0x04), 0.55)
        img = bevel(img, mask, s(1.5), a_up=0.42, a_down=0.75)
        img = stitches(img, (outer[0] + s(9), outer[1] + s(9), outer[2] - s(9), outer[3] - s(9)), s(RADIUS - 5), s(6), s(4.5), max(2, s(1.25)))
        # two tooled lines around the pages
        img = groove(img, (win[0] - s(13), win[1] - s(13), win[2] + s(13), win[3] + s(13)), s(9), max(1, s(0.75)))
        img = groove(img, (win[0] - s(9), win[1] - s(9), win[2] + s(9), win[3] + s(9)), s(7), max(1, s(0.5)))
        f = s(40)
        for c in ((outer[0], outer[1], 1, 1), (outer[2], outer[1], -1, 1), (outer[0], outer[3], 1, -1), (outer[2], outer[3], -1, -1)):
            img = fitting(img, c, f)
    # the well the pages lie in: a shadow around the window, and the pages' edges under it
    well = rounded(size, (win[0] - s(4), win[1] - s(3), win[2] + s(4), win[3] + s(7)), s(8))
    img = shade(img, well.filter(ImageFilter.GaussianBlur(s(4))), (0, 0, 0), 0.8)
    d = ImageDraw.Draw(img)
    for i, c in enumerate(((0xb9, 0xa5, 0x7c), (0x8f, 0x7d, 0x5a), (0x6e, 0x5f, 0x43))):
        y = win[3] + 1 + s(0.5) + i * s(1.5)
        d.rounded_rectangle([win[0] + s(2 + i), y, win[2] - s(2 + i), y + max(1, s(1)) - 1], radius=1, fill=c)
    # the shadow the book throws, in the margin
    alpha = Image.new("L", size, 0)
    alpha.paste(ImageChops.offset(mask, 0, s(4)).filter(ImageFilter.GaussianBlur(s(5))).point(lambda p: int(p * 0.62)))
    alpha = ImageChops.lighter(alpha, mask)
    shadow = Image.new("RGB", size, (0, 0, 0))
    img = Image.composite(img, shadow, mask)
    out = img.convert("RGBA")
    out.putalpha(alpha)
    return out, win


RIBBON = (128, 64)   # twice the size: a bookmark is 32 units high, its caps 12 wide
RIBBON_CAP = 24


def ribbon():
    """The cloth bookmark and its hem. The cloth is pale and grey so a tint gives it its colour;
    a shadow around it is black, which a tint leaves black."""
    w, h = RIBBON
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    src = PAINTED / "ribbons" / "ribbon-1.png"
    if src.exists():
        # a third of the painting's size, so its ribs stay a few pixels apart
        pic = Image.open(src).convert("L")
        pw, ph = pic.size
        x0, y0 = pw // 2 - w * 3 // 2, ph // 2 - h * 3 // 2
        pic = pic.crop((x0, y0, x0 + w * 3, y0 + h * 3)).resize((w, h), Image.LANCZOS)
        lum = np.asarray(pic, dtype=np.float32) / 255
        lum = (lum - lum.mean()) / (lum.std() + 1e-6) * 0.07 + 0.86
    else:
        lum = 0.86 + 0.05 * np.sin(yy * 2 * np.pi / 3.0) + (noise(RIBBON, 2, 41) - 0.5) * 0.06
        lum += (noise(RIBBON, 9, 42) - 0.5) * 0.05
    # silk: a sheen under the top edge, darker toward the foot where it goes into the book
    t = yy / (h - 1)
    lum *= 0.80 + 0.26 * np.exp(-((t - 0.26) / 0.20) ** 2)
    lum *= 1 - 0.50 * np.clip((t - 0.72) / 0.28, 0, 1) ** 1.5
    # the shape: 2 px of room for the shadow, round top corners, a square foot
    m = 2
    shape = Image.new("L", (w * 4, h * 4), 0)
    ImageDraw.Draw(shape).rounded_rectangle([m * 4, m * 4, (w - m) * 4 - 1, (h + 12) * 4], radius=7 * 4, fill=255)
    shape = shape.resize((w, h), Image.LANCZOS)
    sa = np.asarray(shape, dtype=np.float32) / 255
    # the edges turn away from the light
    edge = np.asarray(shape.filter(ImageFilter.GaussianBlur(2.2)), dtype=np.float32) / 255
    lum *= 0.62 + 0.38 * np.clip(edge * 1.25, 0, 1)
    # the hem: a fold 5 px in, dark with a light lip
    fold = Image.new("L", (w * 4, h * 4), 0)
    ImageDraw.Draw(fold).rounded_rectangle([(m + 5) * 4, (m + 5) * 4, (w - m - 5) * 4 - 1, (h + 12) * 4],
                                           radius=4 * 4, outline=255, width=4)
    fold = fold.resize((w, h), Image.LANCZOS)
    fa = np.asarray(fold, dtype=np.float32) / 255
    lip = np.asarray(ImageChops.offset(fold, 1, 1), dtype=np.float32) / 255
    lum = lum * (1 - fa * 0.30) * (1 + lip * (1 - fa) * 0.10)
    grey = np.clip(lum, 0, 1)
    shadow = np.asarray(ImageChops.offset(shape, 1, 1).filter(ImageFilter.GaussianBlur(1.6)), dtype=np.float32) / 255
    alpha = np.maximum(sa, shadow * 0.55)
    rgb = grey * np.where(alpha > 0, sa / np.maximum(alpha, 1e-6), 0)
    out = np.dstack([rgb, rgb, rgb, alpha])
    cloth = Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")
    # the gold thread along the hem: the painted cord of ribbon-2.png, else stitches
    trim = None
    hem = PAINTED / "ribbons" / "ribbon-2.png"
    fade = np.clip(1 - (t - 0.60) / 0.30, 0, 1)
    if hem.exists():
        pic = np.asarray(Image.open(hem).convert("RGB"), dtype=np.float32) / 255
        top = pic[: pic.shape[0] // 2]
        mx, mn = top.max(axis=2), top.min(axis=2)
        sat = np.where(mx > 0.15, (mx - mn) / np.maximum(mx, 1e-6), 0)
        rows = sat.mean(axis=1)
        cy = int(np.argmax(np.convolve(rows, np.ones(9) / 9, mode="same")))
        thick, size = 9, 5                      # the cord's half height there, its height here
        k = (2 * thick) / size
        sw = int((w - 2 * (m + 5)) * k)
        sx = (pic.shape[1] - sw) // 2
        strip = Image.fromarray((pic[cy - thick:cy + thick, sx:sx + sw] * 255).astype(np.uint8), "RGB")
        strip = strip.resize((w - 2 * (m + 5), size), Image.LANCZOS)
        st = np.asarray(strip, dtype=np.float32) / 255
        smx, smn = st.max(axis=2), st.min(axis=2)
        sal = np.clip(((smx - smn) / np.maximum(smx, 1e-6) - 0.22) * 5, 0, 1)
        sal = np.maximum(sal, np.clip((0.55 - smx) * 3, 0, 1) * 0.6)   # its shadowed twists
        cord = np.dstack([np.clip(st * 1.12, 0, 1), sal])
        gold = np.zeros((h, w, 4), np.float32)
        y0 = m + 1
        gold[y0:y0 + size, m + 5:w - m - 5] = cord
        side = np.transpose(cord, (1, 0, 2))    # the same cord down both sides
        rows_n = min(side.shape[0], h - (m + 6))
        for x in (m + 1, w - m - 1 - size):
            gold[m + 6:m + 6 + rows_n, x:x + size] = side[:rows_n]
        gold[..., 3] *= fade * sa
        trim = Image.fromarray((np.clip(gold, 0, 1) * 255).astype(np.uint8), "RGBA")
    if trim is None:
        lay, low = Image.new("L", RIBBON, 0), Image.new("L", RIBBON, 0)
        d, dl = ImageDraw.Draw(lay), ImageDraw.Draw(low)
        a = m + 2.5

        def stitch(x0, y0, x1, y1):
            d.line([(x0, y0), (x1, y1)], fill=255, width=2)
            dl.line([(x0 + 1, y0 + 1), (x1 + 1, y1 + 1)], fill=255, width=2)

        y = 14
        while y < h - 10:
            stitch(a, y, a, y + 4)
            stitch(w - 1 - a, y, w - 1 - a, y + 4)
            y += 8
        x = 12
        while x < w - 14:
            stitch(x, a, x + 4, a)
            x += 8
        gold = np.zeros((h, w, 4), np.float32)
        la = np.asarray(lay, dtype=np.float32) / 255
        lo = np.asarray(low.filter(ImageFilter.GaussianBlur(0.6)), dtype=np.float32) / 255 * 0.55 * (1 - la)
        gold[..., 0], gold[..., 1], gold[..., 2] = 0.93 * (la > 0), 0.76 * (la > 0), 0.40 * (la > 0)
        gold[..., 3] = np.maximum(la, lo) * fade * sa
        trim = Image.fromarray((np.clip(gold, 0, 1) * 255).astype(np.uint8), "RGBA")
    return cloth, trim


ORNAMENTS = PAINTED / "ornaments"


def keyed(name):
    """A painting on a magenta ground as RGBA, cut to its shape, the pink rim cleaned."""
    f = ORNAMENTS / name
    if not f.exists():
        return None
    a = np.asarray(Image.open(f).convert("RGB"), dtype=np.float32) / 255
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    pink = np.minimum(r, b) - g
    alpha = 1 - np.clip((pink - 0.18) / 0.42, 0, 1)
    # a pixel's colour near the rim comes from the solid pixels beside it
    solid = (alpha > 0.97).astype(np.float32)
    rgb = a.copy()
    blur = lambda x: np.asarray(Image.fromarray((x * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(3)), dtype=np.float32) / 255
    den = np.maximum(blur(solid), 1e-3)
    for c in range(3):
        fill = blur(a[..., c] * solid) / den
        rgb[..., c] = np.where(solid > 0, a[..., c], np.clip(fill, 0, 1))
    alpha = np.where(blur(solid) < 0.02, 0, alpha)
    out = Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8), "RGBA")
    return out.crop(out.getchannel("A").point(lambda v: 255 if v > 24 else 0).getbbox())


def tone(img, bright=0.86, color=0.82):
    """Toned down to the look's dark brown, like the cover."""
    rgb = ImageEnhance.Brightness(ImageEnhance.Color(img.convert("RGB")).enhance(color)).enhance(bright)
    rgb.putalpha(img.getchannel("A"))
    return rgb


def canvas(img, size, box=None):
    """img resized into `box` of a clear canvas of `size` (the whole canvas when no box)."""
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    box = box or (0, 0, size[0], size[1])
    out.alpha_composite(img.resize((box[2] - box[0], box[3] - box[1]), Image.LANCZOS), (box[0], box[1]))
    return out


def ornaments():
    made = {}
    boss = keyed("frame-boss.png")
    if boss:
        made["FrameBoss"] = canvas(tone(boss), (256, 512))
    plate = keyed("frame-plate.png")
    if plate:
        # nine parts: the corners as painted, the sides from the plain moulding between them
        plate = tone(plate)
        w, h = plate.size
        c = int(h * 0.20)
        out = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
        q = 64
        for sx, dx in ((0, 0), (w - c, 256 - q)):
            for sy, dy in ((0, 0), (h - c, 256 - q)):
                out.alpha_composite(plate.crop((sx, sy, sx + c, sy + c)).resize((q, q), Image.LANCZOS), (dx, dy))
        mid = (w // 2 - c, h // 2 - c)
        for sy, dy in ((0, 0), (h - c, 256 - q)):
            out.alpha_composite(plate.crop((mid[0], sy, mid[0] + 2 * c, sy + c)).resize((128, q), Image.LANCZOS), (q, dy))
        for sx, dx in ((0, 0), (w - c, 256 - q)):
            out.alpha_composite(plate.crop((sx, mid[1], sx + c, mid[1] + 2 * c)).resize((q, 128), Image.LANCZOS), (dx, q))
        made["FramePlate"] = out
    stud = keyed("stud.png")
    if stud:
        made["Stud"] = canvas(tone(stud, 0.95, 0.9), (64, 64))
    clasp = keyed("clasp.png")
    if clasp:
        w, h = clasp.size
        hh = int(round(256 * h / w))
        made["Clasp"] = canvas(tone(clasp), (256, 128), (0, (128 - hh) // 2, 256, (128 - hh) // 2 + hh))
    f = ORNAMENTS / "flourish.png"
    if f.exists():
        a = np.asarray(Image.open(f).convert("RGB"), dtype=np.float32) / 255
        lum = a.max(axis=2)
        ys, xs = np.where(lum > 0.12)
        x0, x1, y0, y1 = xs.min(), xs.max() + 1, ys.min() - 4, ys.max() + 5
        cut, al = a[y0:y1, x0:x1], np.clip(lum[y0:y1, x0:x1] * 1.6, 0, 1)
        rgb = np.clip(cut / np.maximum(al[..., None], 1e-3), 0, 1)
        img = Image.fromarray((np.dstack([rgb, al]) * 255).astype(np.uint8), "RGBA")
        hh = min(32, int(round(256 * img.size[1] / img.size[0])) * 2)   # twice as tall: a thin line
        made["Flourish"] = canvas(img, (256, 32), (0, (32 - hh) // 2, 256, (32 - hh) // 2 + hh))
    f = ORNAMENTS / "paper.png"
    if f.exists():
        pic = Image.open(f).convert("RGB")
        w, h = pic.size
        pic = pic.crop(((w - h) // 2, 0, (w - h) // 2 + h, h)).resize((256, 256), Image.LANCZOS)
        a = np.asarray(pic, dtype=np.float32) / 255
        # dark aged pages: only the parchment's soft unevenness on a dim brown, and nothing
        # see-through (the game showed a faint overlay at full strength, far too bright)
        pic = pic.filter(ImageFilter.GaussianBlur(1.2))
        a = np.asarray(pic, dtype=np.float32) / 255
        lum = a.mean(axis=2)
        dev = np.clip((lum - lum.mean()) / (lum.std() + 1e-6), -2.2, 2.2)
        base = np.array([0.158, 0.118, 0.078], dtype=np.float32)
        rgb = np.clip(base[None, None, :] * (1 + 0.13 * dev[..., None]), 0, 1)
        made["Paper"] = Image.fromarray((np.dstack([rgb, np.ones_like(lum)]) * 255).astype(np.uint8), "RGBA")
    for name, img in made.items():
        save(img, name)


def save(img, name):
    OUT.mkdir(parents=True, exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    img.save(OUT / (name + ".tga"), format="TGA", rle=False)
    img.save(PREVIEW / (name.lower() + ".png"))
    print((OUT / (name + ".tga")).relative_to(ROOT), img.size)


def main():
    full, win = cover()
    w, h = full.size
    top, bottom = win[1], h - (win[3] + 1)
    side_l, side_r = win[0], w - (win[2] + 1)
    assert top + bottom <= 256 and side_l + side_r <= 256, (top, bottom, side_l, side_r)
    hz = Image.new("RGBA", (2048, 256), (0, 0, 0, 0))
    hz.paste(full.crop((0, 0, w, top)), (0, 0))
    hz.paste(full.crop((0, win[3] + 1, w, h)), (0, top))
    save(hz, "CoverH")
    vt = Image.new("RGBA", (256, 2048), (0, 0, 0, 0))
    vt.paste(full.crop((0, win[1], side_l, win[3] + 1)), (0, 0))
    vt.paste(full.crop((win[2] + 1, win[1], w, win[3] + 1)), (side_l, 0))
    save(vt, "CoverV")
    # the fold: black, most in the middle
    xs = np.linspace(-1, 1, 64)
    a = (np.clip(1 - np.abs(xs), 0, 1) ** 2.2 * 255).astype(np.uint8)
    spine = np.zeros((8, 64, 4), np.uint8)
    spine[..., 3] = a[None, :]
    save(Image.fromarray(spine, "RGBA"), "Spine")
    ys = np.linspace(0, 1, 64)
    veil = np.zeros((64, 8, 4), np.uint8)
    veil[..., 3] = ((ys ** 1.6) * 255).astype(np.uint8)[:, None]
    save(Image.fromarray(veil, "RGBA"), "Shade")
    cloth, trim = ribbon()
    save(cloth, "Ribbon")
    save(trim, "RibbonTrim")
    ornaments()
    if len(sys.argv) > 1:
        # the whole cover on a grey ground with the window's place left dark, to look at
        look = Image.new("RGBA", full.size, (58, 66, 60, 255))
        look.alpha_composite(full)
        ImageDraw.Draw(look).rounded_rectangle(win, radius=s(6), fill=(0x17, 0x12, 0x0e, 255))
        look.save(sys.argv[1])


if __name__ == "__main__":
    main()
