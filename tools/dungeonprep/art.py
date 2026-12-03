"""Draws the Dungeon Journal map's own pictures in Gulli-DungeonPrep/Art/:
StairsDown.tga and StairsUp.tga, the round icon of the way to another floor (stone stairs on
dark stone with a gold arrow). The icon box crops 8% of each edge and rounds the rest, so the
picture fills the whole square. Me.tga is the player's arrow on the map: a gold arrowhead
pointing up (north) with a dark casing on a clear ground, turned by the player's facing. Also writes tools/preview/.cache/art/ for the window previews.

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


def main():
    OUT.mkdir(exist_ok=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    for name, down in (("StairsDown", True), ("StairsUp", False)):
        img = picture(down)
        img.save(OUT / (name + ".tga"), format="TGA", rle=False)
        img.save(PREVIEW / (name + ".png"))
        print((OUT / (name + ".tga")).relative_to(ROOT))
    img = me()
    img.save(OUT / "Me.tga", format="TGA", rle=False)
    img.save(PREVIEW / "Me.png")
    print((OUT / "Me.tga").relative_to(ROOT))


if __name__ == "__main__":
    main()
