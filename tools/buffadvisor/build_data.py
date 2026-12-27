#!/usr/bin/env python3
"""Writes Gulli-BuffAdvisor/Data.lua from the data of Forever Buff Advisor.

Forever Buff Advisor (Grimnix, MIT; the notice is ForeverBuffAdvisor-LICENSE.txt beside this
file) harvested WoW Forever's consumables in the game: what each gives, for how long and from
which level, its recipes, and a stat weight model per spec. Our snapshot of its three data
files is tools/buffadvisor/fba/; pass a newer checkout of the addon to refresh it:

    python3 tools/buffadvisor/build_data.py [ForeverBuffAdvisor folder]

The files are read as text, never run. Data.lua is one function, ns.DataLoad, so a module
that is never opened builds none of it.
"""
import os
import re
import shutil
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, os.path.join(ROOT, "tools", "questcleaner"))
import luadata  # noqa: E402
sys.path.insert(0, os.path.join(ROOT, "tools", "items"))
import check as items_check  # noqa: E402

SNAP = os.path.join(HERE, "fba")
OUT = os.path.join(ROOT, "Gulli-BuffAdvisor", "Data.lua")
FILES = ("Items.lua", "Recipes.lua", "Presets.lua")
SLOTS = ("flask", "elixir", "scroll", "familiar", "misc", "firewater", "drink", "food", "weapon", "camp", "potion",
         "blasted", "rune", "chili", "bomb")
# What Forever Buff Advisor 1.2.4 lacks, by hand from the WoW Forever guides (Method.gg, the
# Wowhead Forever consumables guide, the Fextralife wiki; explosives' skill from the client's
# ItemSparse as the ElliotWood/Forever sim reads it). A snapshot row with the same id wins.
#   zone: the flask's second stat works only in Hyjal and the Barrow Deeps (raid only); the
#     natural flasks' numbers are the game's tooltip (30 Stamina, 2%), not the wiki's older 60 / 5%
#   melee: helps only physical attacks      eng: the Engineering skill it asks for
#   damage: what one throw does on average  oil: goes on the main hand only
EXTRA = {
    274273: {"slot": "flask", "level": 55, "name": "Flask of Natural Accuracy", "dur": 7200, "new": True, "zone": True,
             "stats": {"STAMINA": 30, "HIT": 2}},
    274274: {"slot": "flask", "level": 55, "name": "Flask of Natural Aggression", "dur": 7200, "new": True, "zone": True,
             "stats": {"STAMINA": 30, "CRIT": 2}},
    274275: {"slot": "flask", "level": 55, "name": "Flask of Natural Precision", "dur": 7200, "new": True, "zone": True,
             "melee": True, "stats": {"STAMINA": 30, "EXPERTISE": 2}},
    274276: {"slot": "flask", "level": 55, "name": "Flask of Natural Swiftness", "dur": 7200, "new": True, "zone": True,
             "stats": {"STAMINA": 30, "HASTE": 2}},
    17708: {"slot": "elixir", "level": 28, "name": "Elixir of Frost Power", "dur": 3600, "group": "FROST_DAMAGE",
            "stats": {"FROST_DAMAGE": 15}},
    12451: {"slot": "elixir", "level": 55, "name": "Juju Power", "dur": 1800, "group": "STRENGTH", "stats": {"STRENGTH": 30}},
    12460: {"slot": "elixir", "level": 55, "name": "Juju Might", "dur": 600, "group": "ATTACK_POWER",
            "stats": {"ATTACK_POWER": 40}},
    8410: {"slot": "blasted", "level": 55, "name": "R.O.I.D.S.", "dur": 3600, "stats": {"STRENGTH": 25}},
    8411: {"slot": "blasted", "level": 55, "name": "Lung Juice Cocktail", "dur": 3600, "stats": {"STAMINA": 25}},
    8412: {"slot": "blasted", "level": 55, "name": "Ground Scorpok Assay", "dur": 3600, "stats": {"AGILITY": 25}},
    8423: {"slot": "blasted", "level": 55, "name": "Cerebral Cortex Compound", "dur": 3600, "stats": {"INTELLECT": 25}},
    8424: {"slot": "blasted", "level": 55, "name": "Gizzard Gum", "dur": 3600, "stats": {"SPIRIT": 25}},
    18284: {"slot": "drink", "level": 0, "name": "Kreeg's Stout Beatdown", "dur": 900, "stats": {"SPIRIT": 25, "INTELLECT": -5}},
    18269: {"slot": "drink", "level": 0, "name": "Gordok Green Grog", "dur": 900, "stats": {"STAMINA": 10}},
    12662: {"slot": "rune", "kind": "rune", "level": 0, "name": "Demonic Rune", "restores": {"mana": 1200}},
    20520: {"slot": "rune", "kind": "rune", "level": 0, "name": "Dark Rune", "restores": {"mana": 1200}},
    7676: {"slot": "rune", "kind": "rune", "level": 5, "name": "Thistle Tea", "restores": {"energy": 100}},
    11951: {"slot": "rune", "kind": "rune", "level": 0, "name": "Whipper Root Tuber", "restores": {"health": 800}},
    11952: {"slot": "rune", "kind": "rune", "level": 0, "name": "Night Dragon's Breath", "restores": {"health": 425, "mana": 425}},
    18262: {"slot": "weapon", "level": 50, "name": "Elemental Sharpening Stone", "dur": 1800, "fits": "melee",
            "stats": {"CRIT": 2}},
    # foods the snapshot lacks: the numbers are Wowhead's WoW Forever pages', the same as BUFF
    # in Gulli-Toolkit/Tweaks/Macros.lua (tests/shared/test.lua compares the two)
    13929: {"slot": "food", "level": 35, "name": "Hot Smoked Bass", "dur": 900, "xp": True, "stats": {"CRIT": 1}},
    250066: {"slot": "food", "level": 45, "name": "Soaring Pamplona", "dur": 900, "new": True, "xp": True,
             "stats": {"INTELLECT": 20}},
    250078: {"slot": "food", "level": 25, "name": "Giant Scrambled Eggs", "dur": 900, "new": True, "xp": True,
             "stats": {"STAMINA": 10}},
    12217: {"slot": "chili", "level": 25, "name": "Dragonbreath Chili", "dur": 600},
    10646: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "Goblin Sapper Charge", "eng": 205, "damage": 600},
    18641: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "Dense Dynamite", "eng": 250, "damage": 400},
    15993: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "Thorium Grenade", "eng": 260, "damage": 400},
    260814: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "SAF-T Clever Dynamite", "new": True, "damage": 400},
    260816: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "EZ-Thro Thorium Grenade", "new": True, "damage": 400},
    260817: {"slot": "bomb", "kind": "bomb", "level": 0, "name": "EZ-Thro Dark Bomb", "new": True, "damage": 450},
    18588: {"slot": "bomb", "kind": "bomb", "level": 30, "name": "Ez-Thro Dynamite II", "damage": 250},
}
# A potion against one creature type: the snapshot names the type ("Beasts"); vs is Wowhead's
# creature type id, the same as Dungeon Journal's D.ctype (1 Beast, 3 Demon, 4 Elemental). The
# numbers are the WoW Forever tooltips (Wowhead and wowf.io): 180 attack power against beasts or
# demons, 105 spell damage against elementals, 5 minutes, on the potions' cooldown. A new
# slaying item names its type here and, when the snapshot lacks them, its stats.
SLAY_TYPES = {"Beasts": 1, "Demons": 3, "Elementals": 4}
SLAY_STATS = {9224: {"ATTACK_POWER": 180}, 250955: {"ATTACK_POWER": 180}}
# Forever's hotfixes of 2026-12-11 and 12-14: elixirs of 30 minutes last an hour, Firewater 30
# minutes, and Firewater shares one place with Juju Might (one attack power buff).
ELIXIR_DUR = (1800, 3600)
FIREWATER = {"dur": 1800, "group": "ATTACK_POWER"}
# English profession name -> skill line, so the module can name it in the client's language.
PROFS = {"Alchemy": 171, "Blacksmithing": 164, "Cooking": 185, "Enchanting": 333, "Engineering": 202,
         "First Aid": 129, "Leatherworking": 165, "Tailoring": 197, "Inscription": 773}


def table_of(path, name):
    src = open(path, encoding="utf-8").read()
    m = re.search(r"ns\.%s\s*=\s*\{" % name, src)
    if not m:
        raise SystemExit("no ns.%s in %s" % (name, path))
    i, depth, in_str, start = m.end() - 1, 0, None, m.end() - 1
    while i < len(src):
        c = src[i]
        if in_str:
            if c == "\\":
                i += 1
            elif c == in_str:
                in_str = None
        elif c in "\"'":
            in_str = c
        elif c == "-" and src[i:i + 2] == "--":
            i = src.index("\n", i)
            continue
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
            if depth == 0:
                return src[start:i + 1]
        i += 1
    raise SystemExit("unclosed table in " + path)


def parse(text):
    """A Lua table constructor with named keys -> dict (positional values under 1..n)."""
    toks = list(luadata.tokens(text))
    i = 0

    def value():
        nonlocal i
        kind, v = toks[i]
        i += 1
        if kind == "num":
            return float(v) if ("." in v or "e" in v.lower()) else int(v)
        if kind == "str":
            return luadata._unquote(v)
        if kind == "name":
            if v in ("true", "false"):
                return v == "true"
            raise ValueError("expression %s is not data" % v)
        if v != "{":
            raise ValueError("unexpected %r" % v)
        t, n = {}, 0
        while toks[i][1] != "}":
            if toks[i][1] == "[":
                i += 1
                k = value()
                i += 2  # ] =
                t[k] = value()
            elif toks[i][0] == "name" and toks[i + 1][1] == "=":
                k = toks[i][1]
                i += 2
                t[k] = value()
            else:
                n += 1
                t[n] = value()
            if toks[i][1] in (",", ";"):
                i += 1
        i += 1
        return t

    return value()


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return ("%g" % v) if isinstance(v, float) else str(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(lua(x) for x in v) + "}"
    if isinstance(v, dict):
        parts = []
        for k in sorted(v, key=str):
            key = k if isinstance(k, str) and re.match(r"^[A-Za-z_]\w*$", k) else "[%s]" % lua(k)
            parts.append("%s=%s" % (key, lua(v[k])))
        return "{" + ",".join(parts) + "}"
    raise TypeError(v)


def seq(t):
    return [t[i] for i in sorted(k for k in t if isinstance(k, int))]


def items():
    raw = parse(table_of(os.path.join(SNAP, "Items.lua"), "items"))
    out = {}
    for iid, it in raw.items():
        slot = it["slot"]
        if slot not in SLOTS:
            raise SystemExit("unknown slot %s of item %s: add it to SLOTS and to the module" % (slot, iid))
        tags = seq(it.get("tags", {}))
        row = {"slot": slot, "level": it.get("level", 0), "name": it["name"]}
        for k in ("group", "kind", "school", "absorbs", "fits", "class", "family", "exclusive", "heals", "skill"):
            if it.get(k) is not None:
                row[k] = it[k]
        if it.get("duration"):
            row["dur"] = it["duration"]
        if it.get("stats"):
            row["stats"] = it["stats"]
        if it.get("restores"):
            row["restores"] = it["restores"]
        if it.get("layer") == "class":
            row["own"] = True
        if it.get("kind") == "slaying":
            if it.get("target") not in SLAY_TYPES:
                raise SystemExit("slaying item %s against %r: add the type to SLAY_TYPES" % (iid, it.get("target")))
            row["vs"] = SLAY_TYPES[it["target"]]
            if not row.get("stats"):
                if iid not in SLAY_STATS:
                    raise SystemExit("slaying item %s has no stats: add them to SLAY_STATS" % iid)
                row["stats"] = dict(SLAY_STATS[iid])
        if "new" in tags:
            row["new"] = True
        if "xp" in tags:
            row["xp"] = True
        if "stats_pct" in tags:
            row["pct"] = True
        out[iid] = row
    # the hotfixes change the snapshot's rows only: EXTRA is written as the game is now
    for row in out.values():
        if row["slot"] == "elixir" and row.get("dur") == ELIXIR_DUR[0]:
            row["dur"] = ELIXIR_DUR[1]
        if row["slot"] == "firewater":
            row.update(FIREWATER)
    for iid, row in EXTRA.items():
        if iid not in out:
            out[iid] = dict(row)
    # only what WoW Forever gives (tools/items/check.py): the snapshot and EXTRA may name an item
    # of closed content, such as the Zul'Gurub oils
    for iid in sorted(out):
        state, why = items_check.status(iid)
        if state not in items_check.GIVEN:
            print("left out %d %s: %s, %s" % (iid, out[iid]["name"], state, why))
            del out[iid]
    for row in out.values():
        if row["slot"] == "weapon" and row["name"].endswith(" Oil"):
            row["oil"] = True
    return out


def recipes(known):
    raw = parse(table_of(os.path.join(SNAP, "Recipes.lua"), "recipes"))
    out = {}
    for iid, r in raw.items():
        if iid not in known:
            continue
        prof = r.get("profession")
        row = {"r": [[x[1], x[2]] for x in seq(r.get("reagents", {}))]}
        if prof in PROFS:
            row["line"] = PROFS[prof]
        if prof and prof != "?":
            row["prof"] = prof
        if r.get("makes"):
            row["makes"] = r["makes"]
        if r.get("unconfirmed"):
            row["guess"] = True
        out[iid] = row
    return out


def weights():
    src = open(os.path.join(SNAP, "Presets.lua"), encoding="utf-8").read()
    src = re.sub(r'source\s*=\s*SOURCE(\s*\.\.\s*"[^"]*")?\s*,', "", src)
    path = os.path.join(SNAP, ".presets.tmp")
    open(path, "w", encoding="utf-8").write(src)
    try:
        raw = parse(table_of(path, "presets"))
    finally:
        os.remove(path)
    out = {}
    for cls, specs in raw.items():
        rows = []
        for s in seq(specs):
            row = {"key": s["key"], "name": s["name"], "w": s["weights"]}
            if s.get("spell"):
                row["spell"] = True
            if s.get("leveling"):
                row["start"] = True
            rows.append(row)
        if len(rows) != 3:
            raise SystemExit("%s has %d specs, the module expects the three talent tabs" % (cls, len(rows)))
        out[cls] = rows
    return out


def main():
    if len(sys.argv) > 1:
        src = sys.argv[1]
        for f in FILES:
            p = os.path.join(src, "Data", f)
            if os.path.exists(p):
                shutil.copy(p, os.path.join(SNAP, f))
    its = items()
    if len(its) < 300:
        raise SystemExit("only %d items: the snapshot looks broken" % len(its))
    rec = recipes(its)
    wts = weights()
    lines = [
        "-- GENERATED by tools/buffadvisor/build_data.py from the data of Forever Buff Advisor",
        "-- (Copyright (c) 2026 Grimnix, MIT; see tools/buffadvisor/ForeverBuffAdvisor-LICENSE.txt).",
        "-- Never edit it by hand. One function, so nothing is built before the module is used.",
        "local _, ns = ...",
        "function ns.DataLoad()",
        "local D = {}",
        "D.items = {",
    ]
    for iid in sorted(its):
        lines.append("[%d]=%s," % (iid, lua(its[iid])))
    lines.append("}")
    lines.append("D.recipes = {")
    for iid in sorted(rec):
        lines.append("[%d]=%s," % (iid, lua(rec[iid])))
    lines.append("}")
    lines.append("D.weights = {")
    for cls in sorted(wts):
        lines.append("%s={" % cls)
        for row in wts[cls]:
            lines.append(lua(row) + ",")
        lines.append("},")
    lines.append("}")
    lines.append("return D")
    lines.append("end")
    open(OUT, "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print("items %d, recipes %d, classes %d -> %s" % (len(its), len(rec), len(wts), os.path.relpath(OUT, ROOT)))


if __name__ == "__main__":
    main()
