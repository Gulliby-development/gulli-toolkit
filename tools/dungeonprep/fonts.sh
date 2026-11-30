#!/bin/sh
# The Dungeon Journal's display font: Alegreya SC Bold and ExtraBold (SIL OFL 1.1, no Reserved
# Font Name, so a subset may keep the name), cut like the skin's fonts (tools/skin/fonts.sh) into
# Gulli-DungeonPrep/Art/Fonts with the licence beside them. Needs fonttools. Run from the
# repository root.
set -e
SRC=https://raw.githubusercontent.com/google/fonts/main/ofl/alegreyasc
OUT=Gulli-DungeonPrep/Art/Fonts
TMP=$(mktemp -d)
mkdir -p "$OUT"
for f in AlegreyaSC-Bold.ttf AlegreyaSC-ExtraBold.ttf OFL.txt; do curl -sSfL -o "$TMP/$f" "$SRC/$f"; done
RANGES="U+0020-007E,U+00A0-00FF,U+0100-017F,U+0400-045F,U+0490-0491,U+2010-2027,U+2030-203A,U+20AC,U+2116,U+2122"
for f in AlegreyaSC-Bold AlegreyaSC-ExtraBold; do
  pyftsubset "$TMP/$f.ttf" --unicodes="$RANGES" --layout-features='kern,liga' --hinting \
    --desubroutinize --output-file="$OUT/$f.ttf"
done
cp "$TMP/OFL.txt" "$OUT/OFL.txt"
rm -rf "$TMP"
ls -l "$OUT"
