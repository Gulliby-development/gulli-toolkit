#!/usr/bin/env python3
"""Draws Gulli-Combat/Art/Amount.ttf: Fira Sans Bold where only digits and round brackets can be seen.

    python3 tools/combat/amount_font.py      (needs fonttools)

In a fight the game hides the text of a combat log line from an addon, which may still show it. In this
font every other sign is empty and has no width, so of the whole line only its amount stands on a card.
Fira Sans is under the SIL Open Font License 1.1 (Gulli-Combat/Media/Fonts/OFL.txt), no reserved name.
"""
import os
from fontTools.ttLib import TTFont
from fontTools.ttLib.tables._g_l_y_f import Glyph

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "Gulli-Combat", "Media", "Fonts", "FiraSans-Bold.ttf")
OUT = os.path.join(ROOT, "Gulli-Combat", "Art", "Amount.ttf")
KEEP = set("0123456789()")

font = TTFont(SRC)
cmap = font.getBestCmap()
keep = {cmap[ord(c)] for c in KEEP}
glyf, hmtx = font["glyf"], font["hmtx"]
for name in font.getGlyphOrder():
    if name not in keep:
        glyf[name] = Glyph()
        hmtx[name] = (0, 0)
# a sign the font lacks falls to its first glyph, which is empty now too
for tag in ("GSUB", "GPOS", "GDEF", "kern"):
    if tag in font:
        del font[tag]
for rec in font["name"].names:
    if rec.nameID in (1, 3, 4, 6, 16):
        rec.string = "GulliAmount"
os.makedirs(os.path.dirname(OUT), exist_ok=True)
font.save(OUT)
print(OUT, os.path.getsize(OUT))
