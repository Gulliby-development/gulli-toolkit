#!/usr/bin/env python3
"""Fails on a module that reads or writes another module's saved variables (audit C2).

A module reads another one only through that module's public global (GulliChores.Chars(),
GulliCraftProfit.Learned(), GulliRestock.ListIds(), GulliXP.Session(), GulliFarmTrack.Goal(), ...),
each call in a pcall: the saves are that module's own layout and change with its versions.
Gulli-<Name>/ may name only Gulli<Name>DB and Gulli<Name>CharDB; Skin.lua belongs to the
toolkit. A read that was looked at and is fine goes into ALLOW with the reason.
Usage: python3 tools/ci/other_saves.py [files...] (default: every Gulli-*/**/*.lua)
"""
import glob
import os
import re
import sys

SAVES = re.compile(r"\bGulli([A-Z][A-Za-z]*?)(?:Char)?DB\b")
ALLOW = {
    # S.AccountChars: the careful fallback for a Chores older than GulliChores.Chars()
    ("Skin.lua", "Chores"),
}


def owner(path):
    folder = path.split(os.sep)[0]
    if os.path.basename(path) == "Skin.lua":
        return "Toolkit"
    return folder[len("Gulli-"):]


def main(files):
    bad = 0
    for path in files:
        mine = owner(path)
        with open(path, encoding="utf-8", errors="replace") as f:
            for n, line in enumerate(f, 1):
                code = line.split("--", 1)[0]
                for m in SAVES.finditer(code):
                    other = m.group(1)
                    if other == mine or (os.path.basename(path), other) in ALLOW:
                        continue
                    print("%s:%d: %s is another module's saves; read it through Gulli%s's public global"
                          % (path, n, m.group(0), other))
                    bad += 1
    if bad:
        print("%d read(s) of another module's saved variables" % bad)
        return 1
    return 0


if __name__ == "__main__":
    files = sys.argv[1:] or sorted(glob.glob("Gulli-*/**/*.lua", recursive=True))
    sys.exit(main(files))
