#!/usr/bin/env python3
"""Fails on a walk over every frame (EnumerateFrames) in a file that is not listed below.

EnumerateFrames visits every frame of the UI, tens of thousands with a big interface, and stops
the game while it runs. Crates walked them on every Esc and froze the game menu (#1222). A walk
runs once per session or per visit and keeps what it found; a new one is listed here with when
it runs, after a look that nothing the player does often starts it.
Usage: python3 tools/ci/frame_walks.py [files...] (default: every Gulli-*/**/*.lua)
"""
import glob
import re
import sys

ALLOWED = {
    "Gulli-BagSpace/Bank.lua": "the bank window, once per bank visit",
    "Gulli-CraftProfit/BarUI.lua": "the cast bars of other addons, once a session",
    "Gulli-Crates/Strip.lua": "a bag addon's window, once after the bags opened, then followed by its hooks",
    "Gulli-GroupBuffs/UI.lua": "other addons' unit frames, only in a group, twice after the group or the world changed",
}

CALL = re.compile(r"\bEnumerateFrames\s*\(")


def main(files):
    bad = 0
    for path in files:
        key = path.replace("\\", "/")
        if key in ALLOWED:
            continue
        with open(path, encoding="utf-8", errors="replace") as f:
            for n, line in enumerate(f, 1):
                if CALL.search(line.split("--", 1)[0]):
                    print("%s:%d: a walk over every frame; walk once and keep the result, then list the file in tools/ci/frame_walks.py" % (path, n))
                    bad += 1
    if bad:
        print("%d walk(s) over every frame outside the allowed files" % bad)
        return 1
    return 0


if __name__ == "__main__":
    args = sys.argv[1:] or sorted(glob.glob("Gulli-*/**/*.lua", recursive=True))
    sys.exit(main(args))
