#!/usr/bin/env python3
"""Draws the marks of Gulli-Gathering into Gulli-Gathering/Art: what a node gives the skill as a shape,
so it never shows by colour alone (Always: two chevrons, Often: one, Rare: a dash), and Arrow, the way to
the next stop; Loop, Lock and Off are the marks of the bar on the world map. GroundDot, GroundRing and GroundBeam are
drawn on the ground (GroundDots.lua): a dot with a dark rim, a ring that glows a little, a column of light that fades
upward. Halo is the light round a mark of something that stands there now, Star a glint over it, Circle the circle of
directions round the player's feet, Empty nothing at all (a mask that hides the minimap, LiveMap.lua). White on clear,
tinted by the addon. Standard library only. Run from the repository root:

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


# the bar on the world map: the marks leave room for the round icon they stand in
WAY = [(0.27, 0.36), (0.55, 0.25), (0.75, 0.45), (0.66, 0.71), (0.37, 0.72)]


def loop(x, y):
    """A closed way with its stops."""
    line = strokes([a + b for a, b in zip(WAY, WAY[1:] + WAY[:1])], 0.055)
    return line(x, y) or any((x - a) ** 2 + (y - b) ** 2 <= 0.082 ** 2 for a, b in WAY)


def lock(x, y):
    """A closed padlock with its keyhole."""
    if (x - 0.5) ** 2 + (y - 0.6) ** 2 <= 0.05 ** 2 or (abs(x - 0.5) <= 0.022 and 0.6 <= y <= 0.7):
        return False
    if 0.27 <= x <= 0.73 and 0.45 <= y <= 0.78:
        return True
    r = ((x - 0.5) ** 2 + (y - 0.37) ** 2) ** 0.5
    return (0.1 <= r <= 0.17 and y <= 0.37) or (0.1 <= abs(x - 0.5) <= 0.17 and 0.37 <= y <= 0.46)


SHAPES = {
    "Always": (32, strokes(chevron(0.22) + chevron(0.54), 0.15)),
    "Often": (32, strokes(chevron(0.38), 0.16)),
    "Rare": (32, strokes([(0.22, 0.5, 0.78, 0.5)], 0.17)),
    "Arrow": (64, arrow),
    "Loop": (64, loop),
    "Lock": (64, lock),
}


def smooth(a, b, v):
    t = max(0.0, min(1.0, (v - a) / (b - a)))
    return t * t * (3 - 2 * t)


def ground_dot(x, y):
    r = ((x - 0.5) ** 2 + (y - 0.5) ** 2) ** 0.5
    white = 1 - smooth(0.33, 0.37, r)
    return round(255 * white), (1 - smooth(0.45, 0.49, r)) * (0.75 + 0.25 * white)


def ground_ring(x, y):
    r = ((x - 0.5) ** 2 + (y - 0.5) ** 2) ** 0.5
    line = 1 - smooth(0.022, 0.034, abs(r - 0.42))
    glow = 0.42 * max(0.0, 1 - abs(r - 0.42) / 0.075) ** 2
    return 255, max(line, glow)


def spot(x, y):
    """A place at the minimap: a thin ring with a dark rim, nothing in the middle, where the game's own dot shows."""
    r = ((x - 0.5) ** 2 + (y - 0.5) ** 2) ** 0.5
    white = 1 - smooth(0.035, 0.055, abs(r - 0.42))
    return round(255 * white), max(white, 0.7 * (1 - smooth(0.06, 0.08, abs(r - 0.42))))


def off(x, y):
    """What is switched off: a slash with a dark rim, laid over its icon."""
    d = near(x, y, 0.14, 0.86, 0.86, 0.14)
    white = 1 - smooth(0.035, 0.055, d)
    return round(255 * white), max(white, 0.85 * (1 - smooth(0.08, 0.1, d)))


def ground_beam(x, y):
    """The foot of the column is at the bottom of the picture."""
    side = abs(x - 0.5) * 2
    core = 1 - smooth(0.05, 0.22, side)
    return 255, y ** 1.4 * max(0.9 * core, 0.35 * max(0.0, 1 - side) ** 2)


def halo(x, y):
    """Light round a mark; the middle stays free, so what is inside shows."""
    r = ((x - 0.5) ** 2 + (y - 0.5) ** 2) ** 0.5
    return 255, smooth(0.25, 0.31, r) * max(0.0, 1 - max(0.0, r - 0.31) / 0.18) ** 1.6


def star(x, y):
    """A glint with four points."""
    a, b = abs(x - 0.5) * 2, abs(y - 0.5) * 2
    points = max(0.0, 1 - (a ** 0.55 + b ** 0.55))
    core = max(0.0, 1 - ((a * a + b * b) ** 0.5) / 0.3) ** 2
    return 255, min(1.0, 1.9 * points + 0.7 * core)


def circle(x, y):
    """A circle on the ground seen from behind: flat, its line as thin all the way round, a dark rim."""
    wide, high = 256, 80
    px, py = (x - 0.5) * wide, (y - 0.5) * high
    a, b = wide / 2 - 4, high / 2 - 4
    grade = ((px / a) ** 2 + (py / b) ** 2) ** 0.5
    slope = ((px / a ** 2) ** 2 + (py / b ** 2) ** 2) ** 0.5 / max(grade, 1e-6)
    away = abs(grade - 1) / max(slope, 1e-6)
    line = 1 - smooth(0.7, 1.7, away)
    return round(255 * line), max(line, 0.45 * (1 - smooth(1.7, 3.4, away)))


GROUND = {
    "Halo": (64, 64, halo),
    "Star": (64, 64, star),
    "Circle": (256, 80, circle),
    "Empty": (8, 8, lambda x, y: (0, 0.0)),
    "GroundDot": (64, 64, ground_dot),
    "GroundRing": (128, 128, ground_ring),
    "Spot": (64, 64, spot),
    "Off": (64, 64, off),
    "GroundBeam": (32, 256, ground_beam),
}


def paint(width, height, shade):
    out = []
    for py in range(height):
        for px in range(width):
            grey, alpha = shade((px + 0.5) / width, (py + 0.5) / height)
            out.append((grey, grey, grey, round(alpha * 255)))
    return out


def draw(size, inside):
    out = []
    for py in range(size):
        for px in range(size):
            hit = sum(inside((px + (sx + 0.5) / SS) / size, (py + (sy + 0.5) / SS) / size)
                      for sy in range(SS) for sx in range(SS))
            out.append((255, 255, 255, round(hit / (SS * SS) * 255)))
    return out


def write_tga(path, size, px, height=None):
    head = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, size, height or size, 32, 0x28)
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
    for name, (width, height, shade) in GROUND.items():
        write_tga("Gulli-Gathering/Art/%s.tga" % name, width, paint(width, height, shade), height)
