"""Cuts the ornate floor digits of the Dungeon Journal map (owner's request of 2026-12-01) out of
Codex's sheet tools/dungeonprep/digits/digits.png (0 to 4 on top, 5 to 9 below, on flat black;
prompt in tools/dungeonprep/digits/PROMPT.txt) into one atlas, Gulli-DungeonPrep/Art/Digits.tga:
ten cells of CELL_W x CELL_H side by side, each digit cut by its own box, scaled to the cell's
height and centred. The black turns clear: a pixel's alpha is its brightness (so the glow fades
out), its colour the colour it has at full alpha. Prints ns.DIGIT_W for Map.lua (each digit's
width as a share of its height). Writes tools/preview/.cache/art/ for the window previews too.

Needs Pillow and NumPy. Run from the repository root: python3 tools/dungeonprep/digits.py
"""
import pathlib

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[2]
SRC = ROOT / "tools" / "dungeonprep" / "digits" / "digits.png"
OUT = ROOT / "Gulli-DungeonPrep" / "Art" / "Digits.tga"
PREVIEW = ROOT / "tools" / "preview" / ".cache" / "art"
CELL_W, CELL_H, PAD = 200, 256, 10
THRESH = 28      # what counts as the digit when its box is found
ALPHA_K = 1.5    # how fast the dark bronze becomes solid


def runs(profile, min_gap):
    """the stretches where profile is set, joined over gaps shorter than min_gap"""
    out, start, gap = [], None, 0
    for i, on in enumerate(profile):
        if on:
            if start is None:
                start = i
            gap = 0
            end = i
        elif start is not None:
            gap += 1
            if gap >= min_gap:
                out.append((start, end + 1))
                start = None
    if start is not None:
        out.append((start, end + 1))
    return out


def boxes(rgb):
    lit = rgb.max(axis=2) > THRESH
    rows = runs(lit.any(axis=1), 30)
    rows = [r for r in rows if r[1] - r[0] > 100]
    assert len(rows) == 2, rows
    found = []
    for y0, y1 in rows:
        cols = [c for c in runs(lit[y0:y1].any(axis=0), 12) if c[1] - c[0] > 30]
        assert len(cols) == 5, cols
        for x0, x1 in cols:
            sub = lit[y0:y1, x0:x1].any(axis=1)
            ys = np.nonzero(sub)[0]
            found.append((x0, y0 + ys[0], x1, y0 + ys[-1] + 1))
    return found


def main():
    img = Image.open(SRC).convert("RGB")
    rgb = np.asarray(img, dtype=np.float32)
    found = boxes(rgb)
    h_max = max(b[3] - b[1] for b in found)
    atlas = Image.new("RGBA", (2048, CELL_H), (0, 0, 0, 0))
    widths = []
    for d, (x0, y0, x1, y1) in enumerate(found):
        part = rgb[max(0, y0 - PAD):y1 + PAD, max(0, x0 - PAD):x1 + PAD]
        a = np.clip(part.max(axis=2) / 255.0 * ALPHA_K, 0, 1)
        col = np.where(a[..., None] > 0, part / np.maximum(a[..., None], 1e-3), 0)
        col = np.clip(col, 0, 255)
        rgba = np.dstack([col, a * 255]).astype(np.uint8)
        piece = Image.fromarray(rgba, "RGBA")
        # one scale for all, so the digits keep their sizes against each other
        s = (CELL_H - 8) / (h_max + 2 * PAD)
        w, h = round(piece.width * s), round(piece.height * s)
        w = min(w, CELL_W)
        piece = piece.resize((w, h), Image.LANCZOS)
        atlas.paste(piece, (d * CELL_W + (CELL_W - w) // 2, (CELL_H - h) // 2))
        widths.append(w / CELL_H)
    OUT.parent.mkdir(exist_ok=True)
    atlas.save(OUT, format="TGA", rle=False)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    atlas.save(PREVIEW / "Digits.png")
    print(OUT.relative_to(ROOT))
    print("ns.DIGIT_W = { " + ", ".join("%.3f" % w for w in widths) + " }")


if __name__ == "__main__":
    main()
