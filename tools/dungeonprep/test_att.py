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

# A fight of several bosses under a header of the file: each is in the order with the fight's
# loot, a wing's header is no boss, and a boss's own chest keeps its loot his.
WALK = """
local COUNCIL = createHeader({
	readable = "Council",
	npcfill = true,
});
local WING = createHeader({ readable = "Wing", });
instanceroot(1, {
	groups = {
		n(10, {	-- First <The One>
			i(100),	-- Sword
		}),
		n(COUNCIL, {
			crs = {
				21,	-- Elder <Druid>
				22,	-- Lady
			},
			groups = {
				i(200),	-- Ring
				i(201),	-- Cloak
			},
		}),
		n(WING, {
			n(30, {	-- Last
				provider = { "o", 5 },	-- Cache
				groups = { i(300), },
			}),
		}),
		n(ZONE_DROPS, { i(400), }),
	},
});
"""
with tempfile.TemporaryDirectory() as folder:
    path = os.path.join(folder, "raid.lua")
    with open(path, "w", encoding="utf-8") as f:
        f.write(WALK)
    w = att.walk(path)
assert [n for n, _ in w["order"]] == [10, 21, 22, 30], w["order"]
assert w["loot"] == {"10": [100], "21": [200, 201], "22": [200, 201], "30": [300]}, w["loot"]
assert w["names"] == {"10": "First", "21": "Elder", "22": "Lady", "30": "Last"}, w["names"]
assert w["zone"] == [400], w["zone"]
print("ok")
