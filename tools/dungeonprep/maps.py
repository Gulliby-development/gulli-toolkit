"""Turns the drawn dungeon maps in tools/dungeonprep/maps/<KEY><floor>.jpg into the addon's
Gulli-DungeonPrep/Maps/<KEY><floor>.tga: the whole map, 1024 wide, on top of a 1024 x 1024
canvas (the game wants powers of two; the window shows only the top MAP_V of it), 24-bit
uncompressed. A map has the frame of the game's own map of that floor (1503 x 1002), so the
route points of MapData.lua (0..1 of that frame) land on it.

Needs Pillow. Run from the repository root: python3 tools/dungeonprep/maps.py
"""
import pathlib
import sys

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "maps"
OUT = ROOT / "Gulli-DungeonPrep" / "Maps"
SIDE = 1024
FRAME = (1503, 1002)


def convert(src, out):
    img = Image.open(src).convert("RGB")
    h = round(SIDE * FRAME[1] / FRAME[0])
    canvas = Image.new("RGB", (SIDE, SIDE), (0, 0, 0))
    canvas.paste(img.resize((SIDE, h), Image.LANCZOS), (0, 0))
    canvas.save(out, format="TGA", rle=False)
    return h


def main():
    pictures = sorted(SRC.glob("*.jpg"))
    if not pictures:
        sys.exit("no maps in " + str(SRC))
    OUT.mkdir(exist_ok=True)
    for src in pictures:
        out = OUT / (src.stem + ".tga")
        h = convert(src, out)
        print(out.relative_to(ROOT), "used height", h, "of", SIDE)


if __name__ == "__main__":
    main()
