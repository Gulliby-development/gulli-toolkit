#!/usr/bin/env python3
"""Writes tools/items/forever-items.json: which item ids WoW Forever has and gives.

    python3 tools/items/build_index.py <AllTheThings checkout> <QuestieDB checkout>

From AllTheThings' WoW Forever data (MIT):
- `client`: every item of the WoW Forever client's Item table (.config/.wago/Item.*.csv). An
  id outside it does not exist in the game at all.
- `live`: every item AllTheThings names in its live WoW Forever code (zones, dungeons, vendors,
  quests, crafted items, holidays...), so the game gives it today. `dead`: items it names only
  in its .nyi folder (never given, or during the beta only) or in code it keeps commented
  out (Zul'Gurub, Molten Core, the Season of Discovery recipes...):
  the client has them, the game does not give them yet.
The catalogs (the item db, the profession db) list everything the client has and say nothing
about what the game gives, so they are left out.
From QuestieDB's WoW Forever data (GPLv3, read through questie.load_forever):
- `questie`: the items some creature, object or item drops, a vendor sells or a quest gives.
  AllTheThings does not list every drop (Rumsey Rum Dark is fished from wreckage), so an item
  it does not name at all still counts as given when QuestieDB has a source for it.

The files are read as text, never run. tools/items/check.py reads the result.
"""
import csv
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "forever-items.json")
sys.path.insert(0, os.path.join(os.path.dirname(HERE), "questcleaner"))
import questie  # noqa: E402
# QuestieDB's item fields that say where an item comes from
SOURCES = ("npcDrops", "objectDrops", "itemDrops", "questRewards", "vendors")
CATALOG = ("00 - ", "profession db", ".config")
LONG = re.compile(r"--\[(=*)\[")
LINE = re.compile(r"--(?!\[=*\[)[^\n]*")
# i(123) and the item references of costs and providers: {"i", 123, n}, itemID = 123
ITEM = re.compile(r"\bi\(\s*(\d+)|\{\s*\"i\"\s*,\s*(\d+)|\bitemID\s*=\s*(\d+)")


def split(text):
    """(alive text, dead text) of an AllTheThings file: its code and its comments."""
    alive, dead, i = [], [], 0
    while True:
        m = LONG.search(text, i)
        if not m:
            alive.append(text[i:])
            break
        alive.append(text[i:m.start()])
        end = text.find("]" + m.group(1) + "]", m.end())
        if end < 0:
            dead.append(text[m.end():])
            break
        dead.append(text[m.end():end])
        i = end + len(m.group(1)) + 2
    code = "".join(alive)
    dead += LINE.findall(code)
    return LINE.sub("", code), "\n".join(dead)


def ids(text):
    return {int(a or b or c) for a, b, c in ITEM.findall(text)}


def ranges(nums):
    """Sorted ids as [first, last] pairs, so the snapshot stays small."""
    out = []
    for n in sorted(nums):
        if out and out[-1][1] == n - 1:
            out[-1][1] = n
        else:
            out.append([n, n])
    return out


def given_by_questie(root):
    _, _, _, items = questie.load_forever(root)
    keys = questie._field_keys(root)["item"]
    fields = [keys[k] for k in SOURCES]
    return {i for i, row in items.items() if any(row.get(f) for f in fields)}


def build(att, questiedb):
    root = os.path.join(att, ".contrib", ".db", "forever")
    client = set()
    for path in sorted(glob.glob(os.path.join(root, ".config", ".wago", "Item.*.csv"))):
        with open(path, encoding="utf-8") as f:
            client.update(int(row["ID"]) for row in csv.DictReader(f))
    if len(client) < 10000:
        raise SystemExit("only %d items in the client's Item table: wrong checkout?" % len(client))
    live, dead = set(), set()
    for dp, _, files in os.walk(root):
        if os.path.relpath(dp, root).startswith(CATALOG):
            continue
        for fn in files:
            if fn.endswith(".lua"):
                with open(os.path.join(dp, fn), encoding="utf-8", errors="replace") as f:
                    code, comments = split(f.read())
                # .nyi: what the game does not give ("Sold during the beta only")
                # and, in unsorted.lua, what nobody has placed yet: that says neither.
                if os.path.relpath(dp, root).split(os.sep)[0] == ".nyi":
                    if fn == "unsorted.lua":
                        continue
                    dead |= ids(code)
                else:
                    live |= ids(code)
                dead |= ids(comments)
    if len(live) < 5000:
        raise SystemExit("only %d live items in AllTheThings: wrong checkout?" % len(live))
    given = given_by_questie(questiedb) & client
    if len(given) < 5000:
        raise SystemExit("only %d items with a source in QuestieDB: wrong checkout?" % len(given))
    data = {"_": "Written by tools/items/build_index.py from AllTheThings' (MIT) and QuestieDB's (GPLv3) "
                 "WoW Forever data. Do not edit by hand.",
            "client": ranges(client), "live": ranges(live), "dead": ranges(dead - live),
            "questie": ranges(given - live - dead)}
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(data, f, separators=(",", ":"))
        f.write("\n")
    print("client %d, live %d, only commented out %d, only QuestieDB %d"
          % (len(client), len(live), len(dead - live), len(given - live - dead)))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    build(sys.argv[1], sys.argv[2])
