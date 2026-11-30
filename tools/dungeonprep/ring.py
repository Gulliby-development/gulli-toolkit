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
from PIL import Image, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import maps  # noqa: E402

def edges(im):
    g = np.asarray(im.convert("L").filter(ImageFilter.GaussianBlur(1.5)), np.float32)
    gx, gy = np.gradient(g)
    e = np.hypot(gx, gy)
    return (e - e.mean()) / (e.std() + 1e-6)


def shift(out, ref):
    """the dx, dy that lines `out` up with `ref` (both the kept part, same size)"""
    a, b = edges(ref.resize((ref.width // 2, ref.height // 2))), edges(out.resize((out.width // 2, out.height // 2)))
    best = (-1e9, 0, 0)
    m = 8
    core = a[m:-m, m:-m]
    for dx in range(-m, m + 1):
        for dy in range(-m, m + 1):
            c = float((b[m + dy:b.shape[0] - m + dy, m + dx:b.shape[1] - m + dx] * core).mean())
            if c > best[0]:
                best = (c, dx * 2, dy * 2)
    return best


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


def locate(out, ref):
    """where Codex put the drawing: its scale s against the input and its top left x, y in `out`.
    Codex may draw the middle a little smaller or larger and shifted; found at a quarter of the
    size by a normalised correlation of the edges over scales 0.80..1.20"""
    q = 4
    a = edges(out.resize((out.width // q, out.height // q), Image.LANCZOS))
    A = np.fft.rfft2(a)
    best = (-1e9, 1.0, 0, 0)
    for s in np.arange(0.80, 1.2001, 0.01):
        tw, th = round(ref.width * s / q), round(ref.height * s / q)
        b = edges(ref.resize((tw, th), Image.LANCZOS))
        b = (b - b.mean()) / (b.std() + 1e-6)
        pad = np.zeros_like(a)
        pad[:th, :tw] = b
        c = np.fft.irfft2(A * np.conj(np.fft.rfft2(pad)), a.shape)[: a.shape[0] - th, : a.shape[1] - tw] / (tw * th)
        y, x = np.unravel_index(np.argmax(c), c.shape)
        if c[y, x] > best[0]:
            best = (float(c[y, x]), float(s), int(x) * q, int(y) * q)
    return best


def put(img, ox, oy):
    """img laid at ox, oy on an OUT canvas; where it does not reach, the answer is mirrored on,
    so a moved answer never leaves a flat stripe at the picture's edge"""
    a = np.asarray(img)
    m = max(OUT)
    a = np.pad(a, ((m, m), (m, m), (0, 0)), mode="symmetric")
    x0, y0 = m - ox, m - oy
    return Image.fromarray(a[y0:y0 + OUT[1], x0:x0 + OUT[0]])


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
        if c < 0.6:
            # Codex moved or resized the middle: scale and move its answer back onto the input
            m, s, fx, fy = locate(out, ref)
            big = out.resize((round(OUT[0] / s), round(OUT[1] / s)), Image.LANCZOS)
            out = put(big, round(x - fx / s), round(y - fy / s))
            c, dx, dy = shift(out.crop((x, y, x + w, y + h)), ref)
            print("%s: scale %.2f, at %d, %d (%.3f)" % (src.stem, s, fx, fy, m))
        moved = put(out, -dx, -dy)
        moved.save(maps.SRC / "ring" / (src.stem + ".jpg"), quality=92)
        print("%s: match %.3f, shift %d, %d" % (src.stem, c, dx, dy))


if __name__ == "__main__":
    if len(sys.argv) != 3 or sys.argv[1] not in ("inputs", "take"):
        sys.exit(__doc__)
    {"inputs": inputs, "take": take}[sys.argv[1]](pathlib.Path(sys.argv[2]))
