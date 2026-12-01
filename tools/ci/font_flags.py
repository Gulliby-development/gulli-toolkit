#!/usr/bin/env python3
"""Fails on a font flag the game refuses in S.Text or S.SetFont.

S.Text(parent, size, color, flags, face) and S.SetFont(region, size, flags, face) take the face
("body", "bold", "title") after the flags; a face in the flags place raises in the game
(bad argument #3 to 'SetFont'), which stopped Mob Finder's list from drawing at all.
Usage: python3 tools/ci/font_flags.py [files...] (default: every Gulli-*/**/*.lua)
"""
import glob
import re
import sys

OK = {"OUTLINE", "THICKOUTLINE", "MONOCHROME", "FILTER", "FIXEDHEIGHT", "NEVERCULL", "SLUG"}
ARG = r'[^,()]+'
CALLS = [re.compile(r'S\.Text\(' + ARG + ',' + ARG + ',' + ARG + r',\s*"([^"]*)"'),
         re.compile(r'S\.SetFont\(' + ARG + ',' + ARG + r',\s*"([^"]*)"')]


def main(files):
    bad = 0
    for path in files:
        with open(path, encoding="utf-8") as fh:
            for n, line in enumerate(fh, 1):
                for call in CALLS:
                    for m in call.finditer(line.split("--")[0]):
                        flags = [f for f in re.split(r"[,\s]+", m.group(1)) if f]
                        wrong = [f for f in flags if f not in OK]
                        if wrong:
                            bad += 1
                            print(f"{path}:{n}: font flag {', '.join(wrong)} (a face goes after the flags)")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:] or sorted(glob.glob("Gulli-*/**/*.lua", recursive=True))))
