"""Lays ForeverDungeonRoutes' DR.MinimapArt pieces of one floor (the game's minimap pictures,
by file id) into the 1002x668 frame of its routes, rendered at 1503x1002."""
import re, sys, pathlib
from PIL import Image
S = 1.5
def pieces(minimaps, floor):
    art = minimaps[minimaps.index("DR.MinimapArt = {"):minimaps.index("DR.MinimapArtNorth")]
    m = re.search(r"\[%d\] = \{.*?\n\t\}," % floor, art, re.S)
    out = []
    for row in re.findall(r"\{ ([\d., -]+) \}", m.group(0)):
        v = [float(x) for x in row.split(",")]
        out.append((int(v[0]), v[1:5], v[5:13], int(v[13])))
    return out
def render(minimaps, floor, blpdir, dst):
    canvas = Image.new("RGBA", (1503, 1002), (0, 0, 0, 0))
    ps = pieces(minimaps, floor)
    ps = sorted(enumerate(ps), key=lambda t: (t[1][3], t[0]))
    for _, (fid, (x, y, w, h), tc, lvl) in ps:
        tex = Image.open(pathlib.Path(blpdir) / f"{fid}.blp").convert("RGBA")
        tw, th = tex.size
        ow, oh = max(1, round(w * S)), max(1, round(h * S))
        ulx, uly, llx, lly, urx, ury, lrx, lry = tc
        quad = (ulx * tw, uly * th, llx * tw, lly * th, lrx * tw, lry * th, urx * tw, ury * th)
        piece = tex.transform((ow, oh), Image.QUAD, quad, Image.BICUBIC)
        canvas.alpha_composite(piece, (round(x * S), round(y * S)))
    canvas.save(dst)
if __name__ == "__main__":
    mm = pathlib.Path(sys.argv[1]).read_text(encoding="utf-8")
    render(mm, int(sys.argv[2]), sys.argv[3], sys.argv[4])
