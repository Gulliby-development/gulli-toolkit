"""Draws the Dungeon Journal map's own pictures in Gulli-DungeonPrep/Art/:
StairsDown.tga and StairsUp.tga, the round icon of the way to another floor (stone stairs on
dark stone with a gold arrow). The icon box crops 8% of each edge and rounds the rest, so the
picture fills the whole square. Plaque.tga is the square under a floor's number on the map: dark
leather in a bevelled gold frame with a stud in each corner, on a soft shadow.
Vignette.tga darkens the edges and corners of our own banners in the contents list's small
tiles, as the game's loading screens are darkened there (owner, 2026-12-12).
Me.tga is the player's arrow on the map: a gold arrowhead pointing up (north) with a dark casing on
a clear ground, turned by the player's facing.
Also writes tools/preview/.cache/art/ for the window previews.

Needs Pillow. Run from the repository root: python3 tools/dungeonprep/art.py
"""
import pathlib

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Gulli-DungeonPrep" / "Art"
PREVIEW = ROOT / "tools" / "preview" / ".cache" / "art"
SIZE, SS = 64, 8
BIG = SIZE * SS
DARK = (38, 26, 16)
LIGHT = (84, 60, 36)
TREAD = (242, 224, 182)
RISER = (156, 118, 72)
EDGE = (60, 40, 22)
GOLD = (246, 196, 82)
GOLD_EDGE = (70, 40, 10)


def background():
    img = Image.new("RGB", (BIG, BIG), DARK)
    glow = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(glow).ellipse((BIG * 0.05, BIG * 0.0, BIG * 0.95, BIG * 0.9), fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(BIG * 0.12))
    return Image.composite(Image.new("RGB", (BIG, BIG), LIGHT), img, glow)


def stairs(img):
    """A staircase rising to the right, as one light stone shape with a zigzag top."""
    d = ImageDraw.Draw(img)
    n, x0, x1, y0, y1 = 4, BIG * 0.08, BIG * 0.94, BIG * 0.90, BIG * 0.36
    w, h = (x1 - x0) / n, (y0 - y1) / n
    pts = [(x0, y0)]
    for i in range(n):
        pts += [(x0 + i * w, y0 - (i + 1) * h), (x0 + (i + 1) * w, y0 - (i + 1) * h)]
    pts += [(x1, y0)]
    d.polygon(pts, fill=RISER)
    for i in range(n):  # the treads, lit from above
        y = y0 - (i + 1) * h
        d.rectangle((x0 + i * w, y, x0 + (i + 1) * w, y + h * 0.32), fill=TREAD)
    d.line(pts + [pts[0]], fill=EDGE, width=SS * 2, joint="curve")


def arrow(img, down):
    """A bold gold arrow over the stairs, along them: down the stairs or up them."""
    d = ImageDraw.Draw(img)
    # the stairs rise to the right; down is drawn mirrored, so the arrow always runs from the
    # lower left to the upper right here and is turned around for the way down
    (ax, ay), (bx, by) = (BIG * 0.26, BIG * 0.52), (BIG * 0.68, BIG * 0.16)
    if down:
        (ax, ay), (bx, by) = (BIG * 0.32, BIG * 0.16), (BIG * 0.74, BIG * 0.52)
    dx, dy = bx - ax, by - ay
    ln = (dx * dx + dy * dy) ** 0.5
    ux, uy = dx / ln, dy / ln
    nx, ny = -uy, ux
    shaft, head, hl = BIG * 0.06, BIG * 0.15, BIG * 0.18
    hx, hy = bx - ux * hl, by - uy * hl
    pts = [(ax + nx * shaft, ay + ny * shaft), (hx + nx * shaft, hy + ny * shaft),
           (hx + nx * head, hy + ny * head), (bx, by), (hx - nx * head, hy - ny * head),
           (hx - nx * shaft, hy - ny * shaft), (ax - nx * shaft, ay - ny * shaft)]
    d.polygon(pts, fill=GOLD)
    d.line(pts + [pts[0]], fill=GOLD_EDGE, width=SS * 2, joint="curve")


def picture(down):
    img = background()
    stairs(img)
    if down:  # the stairs go down to the right
        img = img.transpose(Image.FLIP_LEFT_RIGHT)
    arrow(img, down)
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def me():
    """The player's arrow: a gold arrowhead with a notch, pointing up, cased in dark brown."""
    img = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    c = BIG / 2
    pts = [(c, BIG * 0.08), (BIG * 0.80, BIG * 0.88), (c, BIG * 0.68), (BIG * 0.20, BIG * 0.88)]
    d.polygon(pts, fill=GOLD_EDGE + (255,))
    d.line(pts + [pts[0]], fill=GOLD_EDGE + (255,), width=SS * 7, joint="curve")
    inner = [(c, BIG * 0.17), (BIG * 0.71, BIG * 0.80), (c, BIG * 0.62), (BIG * 0.29, BIG * 0.80)]
    d.polygon(inner, fill=GOLD + (255,))
    # the lit half, so the arrow reads as a raised shape at any turn
    d.polygon([(c, BIG * 0.17), (c, BIG * 0.62), (BIG * 0.29, BIG * 0.80)], fill=(255, 232, 160, 255))
    return img.resize((SIZE, SIZE), Image.LANCZOS)


def rounded(size, box, r, fill=255):
    m = Image.new("L", (size, size), 0)
    ImageDraw.Draw(m).rounded_rectangle(box, radius=r, fill=fill)
    return m


def plaque():
    """The square a floor's number stands on: leather in a bevelled gold frame, studs at the corners."""
    n = 128 * SS // 2
    img = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    m = n * 0.07
    # the soft shadow under it, so it lifts off any drawing
    sh = rounded(n, (m, m + n * 0.02, n - m, n - m + n * 0.02), n * 0.08).filter(ImageFilter.GaussianBlur(n * 0.03))
    img = Image.composite(Image.new("RGBA", (n, n), (0, 0, 0, 200)), img, sh)
    # the gold frame, lit from the upper left
    ramp = Image.new("L", (n, n))
    ramp.putdata([min(255, (x + y) * 255 // (2 * n)) for y in range(n) for x in range(n)])
    lit = Image.merge("RGB", [ramp.point(lambda v, a=a, b=b: int(a + (b - a) * v / 255)) for a, b in
                              zip((255, 226, 140), (150, 96, 30))])
    frame = rounded(n, (m, m, n - m, n - m), n * 0.08)
    img.paste(lit, (0, 0), frame)
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((m, m, n - m, n - m), radius=n * 0.08, outline=GOLD_EDGE + (255,), width=SS * 2)
    # the leather, darker at the edges
    i = n * 0.17
    inner = rounded(n, (i, i, n - i, n - i), n * 0.06)
    glow = Image.new("L", (n, n), 0)
    ImageDraw.Draw(glow).ellipse((n * 0.2, n * 0.15, n * 0.8, n * 0.75), fill=255)
    glow = glow.filter(ImageFilter.GaussianBlur(n * 0.1))
    leather = Image.composite(Image.new("RGB", (n, n), (78, 50, 28)), Image.new("RGB", (n, n), (30, 19, 11)), glow)
    img.paste(leather, (0, 0), inner)
    # the frame's inner bevel: dark at the top left, light at the bottom right
    d.rounded_rectangle((i, i, n - i, n - i), radius=n * 0.06, outline=GOLD_EDGE + (255,), width=SS * 3)
    j = i + n * 0.035
    d.rounded_rectangle((j, j, n - j, n - j), radius=n * 0.04, outline=(196, 150, 70, 150), width=SS)
    # a stud in each corner of the frame
    c, r = (m + i) / 2, n * 0.035
    for x in (c, n - c):
        for y in (c, n - c):
            d.ellipse((x - r, y - r, x + r, y + r), fill=GOLD_EDGE + (255,))
            d.ellipse((x - r * 0.7, y - r * 0.75, x + r * 0.55, y + r * 0.5), fill=(255, 238, 180, 255))
    return img.resize((128, 128), Image.LANCZOS)


def vignette():
    w, h = 256, 128
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            dx = (x + 0.5 - w / 2) / (w / 2)
            dy = (y + 0.5 - h / 2) / (h / 2)
            r = (dx * dx * 0.8 + dy * dy * 0.7) ** 0.5
            t = max(0.0, min(1.0, (r - 0.25) / 0.8))
            px[x, y] = (0, 0, 0, int(round(245 * t ** 1.4)))
    return img


def main():
    OUT.mkdir(exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    for name, down in (("StairsDown", True), ("StairsUp", False)):
        img = picture(down)
        img.save(OUT / (name + ".tga"), format="TGA", rle=False)
        img.save(PREVIEW / (name + ".png"))
        print((OUT / (name + ".tga")).relative_to(ROOT))
    img = plaque()
    img.save(OUT / "Plaque.tga", format="TGA", rle=False)
    img.save(PREVIEW / "Plaque.png")
    print((OUT / "Plaque.tga").relative_to(ROOT))
    img = vignette()
    img.save(OUT / "Vignette.tga", format="TGA", rle=False)
    img.save(PREVIEW / "Vignette.png")
    print((OUT / "Vignette.tga").relative_to(ROOT))
    img = me()
    img.save(OUT / "Me.tga", format="TGA", rle=False)
    img.save(PREVIEW / "Me.png")
    print((OUT / "Me.tga").relative_to(ROOT))


if __name__ == "__main__":
    main()
