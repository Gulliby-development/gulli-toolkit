#!/usr/bin/env python3
"""The faction att.py reads from AllTheThings' quests, on a small file of its own."""
import os
import tempfile

import att

LUA = """
q(1, { races = ALLIANCE_ONLY, }),
q(2, { races = { TAUREN, SKYBORNE_HORDE }, }),
q(3, { races = { NIGHTELF, SKYBORNE_ALLIANCE }, }),
q(4, { races = exclude(TAUREN, HORDE_ONLY), lvl = 60, }),
q(5, { lvl = 60, }),
q(6, { races = { HUMAN, ORC }, }),
"""

with tempfile.TemporaryDirectory() as folder:
    path = os.path.join(folder, "zone.lua")
    with open(path, "w", encoding="utf-8") as f:
        f.write(LUA)
    got = att.quests(path)
want = {1: "A", 2: "H", 3: "A", 4: "H", 5: "", 6: ""}
assert got == want, (got, want)
print("ok")
