#!/usr/bin/env python3
"""Draws Gulli-MyBisList/Art/Up.tga and Down.tga: a white arrow head, tinted in the game by the
|T tag, for the stats beside the page tabs (the game's fonts lack the arrow signs). Standard
library only. Run from the repository root:

    python3 tools/bislist/art.py
"""
import struct

SIZE, SS = 32, 4
# a wide, short triangle with its tip up, a little inset so it sits on the text line
TIP, BASE, HALF = 8.0, 24.0, 11.0


def inside(x, y):
    if y < TIP or y > BASE:
        return False
    half = HALF * (y - TIP) / (BASE - TIP)
    return abs(x - SIZE / 2) <= half


def pixels(up):
    out = []
    for py in range(SIZE):
        for px in range(SIZE):
            n = 0
            for sy in range(SS):
                for sx in range(SS):
                    y = py + (sy + 0.5) / SS
                    if not up:
                        y = SIZE - y
                    n += inside(px + (sx + 0.5) / SS, y)
            out.append((255, 255, 255, n * 255 // (SS * SS)))
    return out


def write_tga(path, px):
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    with open(path, "wb") as f:
        f.write(head + b"".join(bytes((b, g, r, a)) for r, g, b, a in px))


if __name__ == "__main__":
    write_tga("Gulli-MyBisList/Art/Up.tga", pixels(True))
    write_tga("Gulli-MyBisList/Art/Down.tga", pixels(False))
