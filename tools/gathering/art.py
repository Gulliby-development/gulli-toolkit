#!/usr/bin/env python3
"""Draws the marks of Gulli-Gathering into Gulli-Gathering/Art: what a node gives the skill as a shape,
so it never shows by colour alone (Always: two chevrons, Often: one, Rare: a dash), and Arrow, the way to
the next stop. White on clear, tinted by the addon. Also writes tools/preview/gathering-<name>.png for
the window previews. Standard library only. Run from the repository root:

    python3 tools/gathering/art.py
"""
import struct
import zlib

SS = 4


def near(px, py, ax, ay, bx, by):
    """How far a point is from the line between two points."""
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return ((px - ax - t * dx) ** 2 + (py - ay - t * dy) ** 2) ** 0.5


def strokes(lines, width):
    return lambda x, y: any(near(x, y, *line) <= width / 2 for line in lines)


def chevron(y):
    return [(0.2, y + 0.24, 0.5, y - 0.04), (0.5, y - 0.04, 0.8, y + 0.24)]


def arrow(x, y):
    """A slim arrowhead with a notch, its point up."""
    def side(ax, ay, bx, by):
        return (bx - ax) * (y - ay) - (by - ay) * (x - ax)
    top, left, right, notch = (0.5, 0.06), (0.16, 0.92), (0.84, 0.92), (0.5, 0.72)
    def tri(a, b, c):
        s = [side(*a, *b), side(*b, *c), side(*c, *a)]
        return all(v >= 0 for v in s) or all(v <= 0 for v in s)
    return tri(top, left, notch) or tri(top, notch, right)


SHAPES = {
    "Always": (32, strokes(chevron(0.22) + chevron(0.54), 0.15)),
    "Often": (32, strokes(chevron(0.38), 0.16)),
    "Rare": (32, strokes([(0.22, 0.5, 0.78, 0.5)], 0.17)),
    "Arrow": (64, arrow),
}


def draw(size, inside):
    out = []
    for py in range(size):
        for px in range(size):
            hit = sum(inside((px + (sx + 0.5) / SS) / size, (py + (sy + 0.5) / SS) / size)
                      for sy in range(SS) for sx in range(SS))
            out.append((255, 255, 255, round(hit / (SS * SS) * 255)))
    return out


def write_tga(path, size, px):
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, size, 32, 0x28)
    with open(path, "wb") as f:
        f.write(head + b"".join(bytes((b, g, r, a)) for r, g, b, a in px))


def write_png(path, size, px):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
    raw = b"".join(b"\x00" + b"".join(bytes(p) for p in px[y * size:(y + 1) * size]) for y in range(size))
    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    for name, (size, inside) in SHAPES.items():
        px = draw(size, inside)
        write_tga("Gulli-Gathering/Art/%s.tga" % name, size, px)
        write_png("tools/preview/gathering-%s.png" % name.lower(), size, px)
