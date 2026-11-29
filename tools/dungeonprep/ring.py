"""The ring of surroundings Codex draws round each floor's picture (maps/ring/<KEY><floor>.jpg).

A card of the Map tab shows more than the floor when the player looks round, so the floor is laid
smaller in the texture (RING_K of its height, maps.py) and Codex draws the place on all round it:
`inputs <folder>` writes <KEY>-in.png, 1536 x 1024 (Codex's own size), the drawing without its torn
edge in the middle and the ring empty, placed so that the answer scaled to the texture's width and
cut to its height puts the drawing where maps.py lays it. `take <folder>` lines each answer
(<KEY>-out.png) up with the drawing (a shift of a few pixels, found from the part Codex kept) and
keeps it as maps/ring/<KEY>.jpg; maps.py lays the drawing itself back over its middle.

Run from the repository root: python3 tools/dungeonprep/ring.py inputs|take <folder>
"""
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import maps  # noqa: E402
from sides import shift  # noqa: E402

OUT = (1536, 1024)
F = maps.SIZE[0] / OUT[0]  # answer -> texture
OFF = (OUT[1] * F - maps.SIZE[1]) / 2  # texture rows cut off the scaled answer's top


def place():
    """the drawing's box in the answer: x, y, w, h"""
    s, x0, y0 = maps.geom(True)
    w = (maps.FRAME[0] - 2 * maps.CUT) * s
    h = (maps.FRAME[1] - 2 * maps.CUT) * s
    return x0 / F, (y0 + OFF) / F, w / F, h / F


def inputs(folder):
    folder.mkdir(parents=True, exist_ok=True)
    x, y, w, h = place()
    for src in sorted(maps.SRC.glob("*.jpg")):
        img = Image.open(src).convert("RGB")
        img = img.crop((maps.CUT, maps.CUT, maps.FRAME[0] - maps.CUT, maps.FRAME[1] - maps.CUT))
        canvas = Image.new("RGB", OUT, maps.SHEET)
        canvas.paste(img.resize((round(w), round(h)), Image.LANCZOS), (round(x), round(y)))
        canvas.save(folder / (src.stem + "-in.png"))
        print(folder / (src.stem + "-in.png"))


def take(folder):
    x, y, w, h = (round(v) for v in place())
    (maps.SRC / "ring").mkdir(exist_ok=True)
    for src in sorted(maps.SRC.glob("*.jpg")):
        path = folder / (src.stem + "-out.png")
        if not path.exists():
            continue
        out = Image.open(path).convert("RGB").resize(OUT, Image.LANCZOS)
        ref = Image.open(src).convert("RGB")
        ref = ref.crop((maps.CUT, maps.CUT, maps.FRAME[0] - maps.CUT, maps.FRAME[1] - maps.CUT)).resize((w, h), Image.LANCZOS)
        c, dx, dy = shift(out.crop((x, y, x + w, y + h)), ref)
        moved = Image.new("RGB", OUT, maps.SHEET)
        moved.paste(out, (-dx, -dy))
        moved.save(maps.SRC / "ring" / (src.stem + ".jpg"), quality=92)
        print("%s: match %.3f, shift %d, %d" % (src.stem, c, dx, dy))


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("inputs", "take"):
        sys.exit(__doc__)
    {"inputs": inputs, "take": take}[sys.argv[1]](pathlib.Path(sys.argv[2]))
