#!/usr/bin/env python3
"""The book of Buff Advisor's standalone window (Gulli-BuffAdvisor/Art): the same book as
Dungeon Journal's and My BiS List's, in a dark red leather (owner's pick of 2026-12-12). It uses
My BiS List's tool, so the three books keep one geometry: the cover's bands are dyed, the page,
the cloth, the flourish and the stud are copied, the fonts too.

    python3 tools/buffadvisor/book_art.py

Needs Pillow and numpy. Run it again after the journal's art changes.
"""
import importlib.util
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("bis_art", ROOT / "tools" / "bislist" / "book_art.py")
bis = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bis)

bis.OUT = ROOT / "Gulli-BuffAdvisor" / "Art"
bis.LEATHER = (0.50, 0.13, 0.12)  # dark red
COPIED = ["Paper", "PageShade", "Flourish", "Stud", "Ribbon", "RibbonTrim", "Button", "ButtonTrim"]


def main():
    bis.OUT.mkdir(exist_ok=True)
    for name in ("CoverH", "CoverV"):
        bis.save(bis.dyed(name), name)
    for name in COPIED:
        shutil.copyfile(bis.SRC / (name + ".tga"), bis.OUT / (name + ".tga"))
    (bis.OUT / "Fonts").mkdir(exist_ok=True)
    for name in bis.FONTS:
        shutil.copyfile(bis.SRC / "Fonts" / name, bis.OUT / "Fonts" / name)


if __name__ == "__main__":
    main()
