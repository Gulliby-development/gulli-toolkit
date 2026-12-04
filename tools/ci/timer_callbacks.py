#!/usr/bin/env python3
"""Fails on a game global passed as is as the callback of C_Timer.After, NewTimer or NewTicker.

WoW Forever refuses some of the game's own functions as a timer callback
("bad argument #2 to '?' (Usage: C_Timer.After(seconds, callback))"): the Level-up screenshot
tweak passed Screenshot straight to the timer and raised an error on every level up (#746).
A callback is always a Lua function of ours: an inline function, a local or a field of a table
of ours (ns., S., J., ...). A bare name starting with a capital letter is a game global.
Usage: python3 tools/ci/timer_callbacks.py [files...] (default: every Gulli-*/**/*.lua)
"""
import glob
import re
import sys

CALL = re.compile(r"C_Timer\.(?:After|NewTimer|NewTicker)\(\s*[^,()]+(?:\([^()]*\))?[^,()]*,\s*([A-Za-z_][A-Za-z0-9_]*)\s*[,)]")


def main(files):
    bad = 0
    for path in files:
        with open(path, encoding="utf-8", errors="replace") as f:
            for n, line in enumerate(f, 1):
                code = line.split("--", 1)[0]
                for m in CALL.finditer(code):
                    name = m.group(1)
                    if name[0].isupper():
                        print("%s:%d: %s passed as a timer callback; wrap it: function() %s() end" % (path, n, name, name))
                        bad += 1
    if bad:
        print("%d game global(s) passed as a timer callback" % bad)
        return 1
    return 0


if __name__ == "__main__":
    args = sys.argv[1:] or sorted(glob.glob("Gulli-*/**/*.lua", recursive=True))
    sys.exit(main(args))
