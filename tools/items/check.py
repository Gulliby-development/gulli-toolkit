#!/usr/bin/env python3
"""Does WoW Forever give this item? The one check before any item id goes into an addon.

    python3 tools/items/check.py 20748 13445      # look items up
    python3 tools/items/check.py                  # check every hand-made item list (CI)

An item is:
- `live`     AllTheThings names it in its live WoW Forever code: the game gives it.
- `questie`  AllTheThings does not name it, but QuestieDB's WoW Forever data has a source for it
             (a drop, a vendor, a quest reward): the game gives it.
- `dead`     the client has it, but the game does not give it: AllTheThings keeps it only in
             commented-out code (Zul'Gurub, Molten Core, closed content), or Atlas Treasury's
             data says every recipe that makes it is not in WoW Forever (Data.gone).
- `unlisted` the client has it and no source names one: nobody knows where it comes from.
- `missing`  the client does not have it at all: a wrong id.

Only `live` and `questie` may go into a list that offers, recommends, buys or uses items. An
`unlisted` item that is fine (checked in the game or on Wowhead's WoW Forever page) goes into
ALLOW with where it comes from. The data comes from tools/items/forever-items.json (written by
build_index.py in the daily game data job) and Gulli-Treasury/Data.lua.

A new hand-made list of item ids gets a row in LISTS. A list that only keeps items (never
offers them, such as QuestCleaner's PERMANENT) is not checked.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
INDEX = os.path.join(HERE, "forever-items.json")
TREASURY = os.path.join(ROOT, "Gulli-Treasury", "Data.lua")
sys.path.insert(0, os.path.join(ROOT, "tools", "questcleaner"))
import luadata  # noqa: E402

GIVEN = ("live", "questie")
# Items no source names that are fine, with where they come from.
ALLOW = {}
for _ids, _why in (
    ((5349, 1113, 1114, 1487, 8075, 8076, 5350, 2288, 2136, 3772, 8077, 8078, 8079),
     "mage food and water, conjured by the mage's own spells"),
    ((5514, 5513, 8007, 8008), "mana gems, conjured by the mage's own spells"),
    ((5512, 19004, 19005, 5511, 19006, 19007, 5509, 19008, 19009, 5510, 19010, 19011, 9421, 19012, 19013),
     "healthstones, made by the warlock's own spells"),
    ((5232, 16892, 16893, 16895, 16896), "soulstones, made by the warlock's own spells"),
    ((281371,), "Elemental Attractor, a WoW Forever item for Motes of Unstable Magic (seen in the game)"),
    ((275730,), "Arcane Censer, the Alliance's WoW Forever twin of the Elemental Attractor (seen in the game)"),
    ((13517,), "Recipe: Alchemist's Stone, sold by Dala Fairmaw (Wowhead's WoW Forever pages, Icy Veins' guide)"),
    ((284585, 284586), "Coin Pouch, the reward of a Craftsman's Writ (seen in the game, like 284584)"),
):
    for _id in _ids:
        ALLOW[_id] = _why
# Raid boss loot that only wowtbc.gg's loot table names yet (Dungeon Journal's snapshot of it).
try:
    with open(os.path.join(ROOT, "tools", "dungeonprep", "wowtbc-raid-loot.json"), encoding="utf-8") as _f:
        _wt = json.load(_f)
    for _key, _bosses in (_wt.get("loot") or {}).items():
        for _npc, _ids in _bosses.items():
            for _id in _ids:
                ALLOW.setdefault(_id, "%s loot of %s on wowtbc.gg (read %s)" % (
                    _key, (_wt.get("names") or {}).get(_npc, _npc), _wt.get("read")))
    for _key, _ids in (_wt.get("zone") or {}).items():
        for _id in _ids:
            ALLOW.setdefault(_id, "%s trash loot on wowtbc.gg (read %s)" % (_key, _wt.get("read")))
except (OSError, ValueError):
    pass
# Hand-made lists of item ids: (file, where the table starts, how to read its ids).
#   all          every number of the table (a plain list of item ids)
#   nth:N        the N-th number of each innermost {...} (1 the first)
#   over:N       every number above N (rows that mix ids with small counts)
#   first        the first number of each row of the table (rows that hold tables of their own)
#   keys         the [N] = keys
#   values       the = N values
#   field:NAME   the numbers after NAME = (a number or a {...} list)
#   rows         the [N]={... name="..."} rows of a generated item table
LISTS = [
    ("Gulli-BuffAdvisor/Data.lua", r"D\.items\s*=", "rows"),
    ("Gulli-BuffAdvisor/Core.lua", r"ns\.PRICE_AS\s*=", "values"),
    ("Gulli-Reminders/Core.lua", r"ns\.FOOD\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.POISONS\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.SHARP\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.WEIGHT\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.WIZARD_OIL\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.MANA_OIL\s*=", "all"),
    ("Gulli-Reminders/Core.lua", r"ns\.CLASS_ITEMS\s*=", "field:items"),
    ("Gulli-Reminders/Core.lua", r"ns\.SWAPS\s*=", "field:item"),
    ("Gulli-Reminders/Core.lua", r"ns\.SWAPS\s*=", "field:items"),
    ("Gulli-Reminders/Core.lua", r"ns\.ATTRACTORS\s*=", "all"),
    ("Gulli-Restock/Core.lua", r"ns\.PRESETS\s*=", "nth:2"),
    ("Gulli-Restock/Core.lua", r"ns\.BEST\s*=", "nth:1"),
    ("Gulli-Toolkit/Ready.lua", r"ns\.READY_CLASS_ITEMS\s*=", "nth:2"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local FOOD\s*=", "nth:1"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local DRINK\s*=", "nth:1"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local BANDAGE\s*=", "nth:1"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local HEALTH\s*=", "nth:1"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local MANA\s*=", "nth:1"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local CONJURED\s*=", "keys"),
    ("Gulli-Toolkit/Tweaks/Macros.lua", r"local BUFF\s*=", "first"),
    ("Gulli-Fishing/Core.lua", r"ns\.LURES\s*=", "nth:1"),
    ("Gulli-Gathering/Nodes.lua", r"ns\.NODES\s*=", "nth:2"),
    ("Gulli-Gathering/Yields.lua", r"ns\.YIELDS\s*=", "over:100"),
    ("Gulli-Gathering/Yields.lua", r"ns\.SCARCE\s*=", "keys"),
    ("Gulli-SimpleMacros/Data.lua", r"ns\.ITEMS\s*=", "nth:1"),
    ("Gulli-CraftProfit/Scan.lua", r"ns\.TOOL_ITEMS\s*=", "nth:1"),
    ("Gulli-CraftProfit/Scan.lua", r"ns\.STATIONS\s*=", "nth:1"),
    ("Gulli-MyBisList/Core.lua", r"ns\.ENCH_ITEM\s*=", "values"),
    ("Gulli-CraftsmansWrit/Core.lua", r"ns\.POUCH\s*=", "values"),
]

_index = None
_gone_made = None


def _ranges(pairs):
    out = set()
    for a, b in pairs:
        out.update(range(a, b + 1))
    return out


def index():
    global _index
    if _index is None:
        with open(INDEX, encoding="utf-8") as f:
            raw = json.load(f)
        _index = {k: _ranges(raw[k]) for k in ("client", "live", "dead", "questie")}
    return _index


def gone_made():
    """Item -> the recipe spells that make it, for the items that only recipes Atlas Treasury
    marks as not in WoW Forever make."""
    global _gone_made
    if _gone_made is None:
        with open(TREASURY, encoding="utf-8") as f:
            src = re.sub(r"--[^\n]*", "", f.read())
        data = luadata.parse(src[src.index("ns.Data =") + len("ns.Data ="):].strip())
        gone = set((data.get("gone") or {}).get("s", {}))
        made = {}
        for rows in data["recipes"].values():
            for row in rows.values():
                spell, item = row[1], row[2]
                if item:
                    made.setdefault(item, set()).add(spell)
        _gone_made = {i: s for i, s in made.items() if s <= gone}
    return _gone_made


def status(item):
    """(state, why) of an item id: see the module's notes."""
    ix = index()
    if item in ALLOW:
        return "live", ALLOW[item]
    if item in ix["live"]:
        return "live", "AllTheThings lists it"
    if item in gone_made():
        spells = ", ".join(str(s) for s in sorted(gone_made()[item]))
        return "dead", "Atlas Treasury: every recipe that makes it is not in WoW Forever (%s)" % spells
    if item in ix["dead"]:
        return "dead", "AllTheThings keeps it only commented out or as never given (not in WoW Forever yet)"
    if item in ix["questie"]:
        return "questie", "QuestieDB has a source for it"
    if item in ix["client"]:
        return "unlisted", "the client has it, no source says where it comes from"
    return "missing", "not in the WoW Forever client"


def given(item):
    return status(item)[0] in GIVEN


def _body(src, start):
    m = re.search(start, src)
    if not m:
        raise SystemExit("no table %s" % start)
    i = src.index("{", m.end())
    depth, j = 0, i
    while j < len(src):
        c = src[j]
        if c == "-" and src.startswith("--", j):
            j = src.find("\n", j)
            if j < 0:
                break
            continue
        if c == '"':
            j = src.index('"', j + 1)
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return src[i:j + 1]
        j += 1
    raise SystemExit("unclosed table %s" % start)


def ids_of(path, start, how):
    with open(os.path.join(ROOT, path), encoding="utf-8") as f:
        body = re.sub(r"--[^\n]*", "", _body(f.read(), start))
    if how == "all":
        return [int(x) for x in re.findall(r"\b\d+\b", body[1:-1])]
    if how.startswith("over:"):
        return [int(x) for x in re.findall(r"(?<![\w.])\d+\b(?!\.)", body) if int(x) > int(how[5:])]
    if how.startswith("nth:"):
        n = int(how[4:])
        out = []
        for inner in re.findall(r"\{([^{}]*)\}", body):
            nums = re.findall(r"(?<![\w.])(nil|\d+)\b", inner)
            if len(nums) >= n and nums[n - 1] != "nil":
                out.append(int(nums[n - 1]))
        return out
    if how == "first":
        out, depth, row = [], 0, None
        for tok in re.finditer(r"[{}]|\b\d+\b", body):
            t = tok.group(0)
            if t == "{":
                depth += 1
                row = depth == 2 and []
            elif t == "}":
                depth -= 1
            elif depth == 2 and row == []:
                row = None
                out.append(int(t))
        return out
    if how == "keys":
        return [int(x) for x in re.findall(r"\[(\d+)\]\s*=", body)]
    if how == "values":
        return [int(x) for x in re.findall(r"=\s*(\d+)", body)]
    if how.startswith("field:"):
        name, out = how[6:], []
        for m in re.finditer(r"\b%s\s*=\s*(\{[^{}]*\}|\d+)" % re.escape(name), body):
            out += [int(x) for x in re.findall(r"\b\d+\b", m.group(1))]
        return out
    if how == "rows":
        return [int(x) for x in re.findall(r"\[(\d+)\]=\{[^\n]*?name=", body)]
    raise SystemExit("unknown way to read %s" % how)


def check_lists():
    bad = []
    for path, start, how in LISTS:
        found = ids_of(path, start, how)
        if not found:
            bad.append("%s %s: no item ids read (%s)" % (path, start, how))
        for item in found:
            state, why = status(item)
            if state not in GIVEN:
                bad.append("%s %s: %d is %s: %s" % (path, start, item, state, why))
    return bad


def main(args):
    if args:
        for a in args:
            state, why = status(int(a))
            print("%s %s: %s" % (a, state, why))
        return 0
    bad = check_lists()
    for line in bad:
        print(line)
    if bad:
        print("\nWoW Forever does not give these items (tools/items/check.py). Take them out of the list, "
              "or put an unlisted item that is fine into ALLOW with where it comes from.")
        return 1
    print("every item of %d lists is given in WoW Forever" % len(LISTS))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
