#!/usr/bin/env python3
"""The book of My BiS List's standalone window (Gulli-MyBisList/Art): the same book as Dungeon
Journal's in a steel-blue leather (owner's pick of 2026-12-12). It reads Dungeon Journal's
finished art, so the two books keep one geometry (GEOMETRY of tools/dungeonprep/book_art.py,
ns.BOOK in both Book.lua files): the cover's bands are tinted, the page, the cloth, the
flourish, the stud and the plaque are copied, the fonts too, and the small marks of the list
(the medal of the first place, the pennant of the chosen slot) are drawn here.

    python3 tools/bislist/book_art.py

Needs Pillow and numpy, like the journal's tool. Run it again after the journal's art changes.
"""
import pathlib
import shutil

import numpy as np
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "Gulli-DungeonPrep" / "Art"
OUT = ROOT / "Gulli-MyBisList" / "Art"

LEATHER = (0.30, 0.50, 0.60)  # the steel blue the leather is dyed with
DYE = 0.62                    # how much of the leather's own colour gives way to it
COPIED = ["Paper", "PageShade", "Flourish", "Stud", "Plaque", "Ribbon", "RibbonTrim", "Button", "ButtonTrim"]
FONTS = ["AlegreyaSC-Bold.ttf", "AlegreyaSC-ExtraBold.ttf", "OFL.txt"]


def save(im, name):
    im.save(OUT / (name + ".tga"), orientation=1)


def dyed(name):
    """The leather in the dye's hue with its own light and dark; the brass goes pewter."""
    a = np.asarray(Image.open(SRC / (name + ".tga")).convert("RGBA")).astype(np.float32) / 255
    rgb, alpha = a[..., :3], a[..., 3:]
    lum = (rgb * np.array([0.299, 0.587, 0.114], np.float32)).sum(-1, keepdims=True)
    tint = np.array(LEATHER, np.float32)
    tint = tint / (tint * np.array([0.299, 0.587, 0.114], np.float32)).sum()
    out = rgb * (1 - DYE) + np.clip(lum * tint, 0, 1) * DYE
    return Image.fromarray((np.concatenate([np.clip(out, 0, 1), alpha], -1) * 255 + 0.5).astype(np.uint8), "RGBA")


def medal(size=64, ss=4):
    """A gold coin with a darker rim: the first place of a slot's list stands on it."""
    n = size * ss
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((2 * ss, 2 * ss, n - 2 * ss, n - 2 * ss), fill=(92, 62, 14, 255))
    d.ellipse((5 * ss, 5 * ss, n - 5 * ss, n - 5 * ss), fill=(226, 176, 52, 255))
    d.ellipse((9 * ss, 8 * ss, n - 13 * ss, n - 16 * ss), fill=(250, 220, 120, 255))
    d.ellipse((9 * ss, 10 * ss, n - 9 * ss, n - 8 * ss), fill=(232, 186, 66, 255))
    return im.resize((size, size), Image.LANCZOS)


def pennant(w=32, h=32, ss=4):
    """A white pennant with a notch at its left end, tinted in the game: the chosen slot's mark."""
    im = Image.new("RGBA", (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.polygon([(0, 4 * ss), (w * ss, 4 * ss), (w * ss, (h - 4) * ss), (0, (h - 4) * ss), (10 * ss, h * ss // 2)],
              fill=(255, 255, 255, 255))
    d.line([(0, 5 * ss), (w * ss, 5 * ss)], fill=(200, 200, 200, 255), width=ss)
    d.line([(0, (h - 5) * ss), (w * ss, (h - 5) * ss)], fill=(150, 150, 150, 255), width=ss)
    return im.resize((w, h), Image.LANCZOS)


def main():
    OUT.mkdir(exist_ok=True)
    for name in ("CoverH", "CoverV"):
        save(dyed(name), name)
    for name in COPIED:
        shutil.copyfile(SRC / (name + ".tga"), OUT / (name + ".tga"))
    (OUT / "Fonts").mkdir(exist_ok=True)
    for name in FONTS:
        shutil.copyfile(SRC / "Fonts" / name, OUT / "Fonts" / name)
    save(medal(), "Medal")
    save(pennant(), "Pennant")


if __name__ == "__main__":
    main()
