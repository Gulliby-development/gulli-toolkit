#!/usr/bin/env python3
"""Collects what set bonuses, enchants and armor kits give into tools/bislist/gear-bonuses.json.

The game's C_Item.GetItemStats tells only what each item gives alone, so the stat line of My BiS
List needs the plain stats of a set's bonuses and of an enchant from data. The source is the data
of the WoW Forever simulator wowsims/forever (MIT, its notice in wowsims-LICENSE.txt beside this
file): `assets/database/tooltips.json` (every set with its bonuses as { pieces, spell } and every
spell's text from the game's client) and `assets/database/db.json` (every enchant, armor kit and
scope by its effect id, the number an item link carries).

    python3 tools/bislist/gear_bonuses.py <assets/database of a wowsims/forever checkout> [out]

Only a set bonus that always works and gives a stat of the window is kept: attack power against
one kind of enemy, a chance on hit or a shorter cooldown never is. A text that starts like a stat
but is not read is printed, so a new wording shows; it is a row of RULES, with a case in
test_gear_bonuses.py. Every enchant is kept, also one that gives none of these stats, since the
addon must tell "gives nothing" from "not known". build_data.py writes the result into Data.lua
(D.setBonus, D.enchGives, D.enchEffect).
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "gear-bonuses.json")
FEWEST = (80, 150)  # sets with a counted bonus, enchants; fewer means the source changed its form

SPELLS = r"(?:damage and healing done by magical spells and effects|damage and healing done by your spells and effects)"
N = r"([\d.]+)"
# The stats of the result. Hit, crit, expertise and defense are percent and points here, never ratings.
# exp: percent off the enemy's dodge and parry; def: points of defense; hit, shit, rhit: every, spell, ranged hit; crit, scrit, rcrit: the same
# for crit; pcrit: weapon crit, melee and ranged alike (the client's A_MOD_WEAPON_CRIT_PERCENT,
# whose text says melee); map, rap, fap: melee, ranged, feral attack power, ap: melee and ranged;
# sp: damage and healing; sd: damage alone; heal: healing alone; school<n>: damage of a school.
# Text of a set bonus -> its stats.
RULES = [(re.compile("^" + p + r"\.?$", re.I), keys) for p, keys in (
    (r"Increase[sd] Defense (?:by |\+)" + N, ("def",)),
    (r"Improves your chance to hit by " + N + "%", ("hit",)),
    (r"Improves your chance to get a critical strike by " + N + "%", ("crit",)),
    # Spirit of Eskhandar: the part that always works
    (r"Improves your chance to get a critical strike by " + N + r"%\. This effect is doubled at Night", ("crit",)),
    (r"Improves your chance to get a critical strike with melee attacks by " + N + "%", ("pcrit",)),
    (r"Improves your chance to get a critical strike with spells by " + N + "%", ("scrit",)),
    (r"Reduces the chance for your (?:melee )?attacks to be dodged or parried by " + N + "%", ("exp",)),
    (r"\+" + N + " Attack Power", ("ap",)),
    (r"\+" + N + " Strength", ("str",)),
    (r"\+" + N + " Agility", ("agi",)),
    (r"\+" + N + " Intellect", ("int",)),
    (r"Increases " + SPELLS + " by up to " + N, ("sp",)),
    (r"Increases healing done by spells and effects by up to " + N, ("heal",)),
    (r"Increases healing done by up to " + N + " and damage done by up to " + N
     + " for all magical spells and effects", ("heal", "sd")),
    (r"Increases healing done by spells and effects by up to " + N
     + " and damage done by spells and effects by up to " + N, ("heal", "sd")),
    (r"Increases damage done by Holy spells and effects by up to " + N, ("school2",)),
    (r"Increases damage done by Fire spells and effects by up to " + N, ("school3",)),
    (r"Increases damage done by Nature spells and effects by up to " + N, ("school4",)),
    (r"Increases damage done by Frost spells and effects by up to " + N, ("school5",)),
    (r"Increases damage done by Shadow spells and effects by up to " + N, ("school6",)),
    (r"Increases damage done by Arcane spells and effects by up to " + N, ("school7",)),
)]
# Texts that start like a stat and are none the window shows, or that do not always work.
KNOWN = re.compile(r"Stamina|Spirit|Resistance|Armor\.|against|when fighting|damage done to|chance to block"
                   r"|Daggers|Swords|speed|duration|range |radius|cooldown|Shock spells|Starfire|Sunder Armor|Taunt"
                   r"|damage of (?:your )?[A-Z]|chain target|damage (?:caused|done) by your|damage on your|damage to your|damage from|Judgement|totems"
                   r"|your pet|amount healed|Slow effect|total damage", re.I)
STARTS = re.compile(r"^(?:\+\d|Improves your chance|Increase)")


def read_text(parts):
    """A bonus text with its numbers; None for one whose numbers the game computes."""
    if not isinstance(parts, list) or not all(isinstance(p, str) for p in parts):
        return None
    return "".join(parts).strip()


def stats_of(text):
    """A bonus text -> { stat: amount }, or None when it is no plain stat of the window."""
    for rule, keys in RULES:
        m = rule.match(text or "")
        if m:
            return {k: float(v) for k, v in zip(keys, m.groups())}
    return None


def number(v):
    return int(v) if v == int(v) else v


def collect(data):
    """The tooltip data -> ({ set id: { name, bonuses: [[pieces, { stat: amount }]] } }, texts not read)."""
    out, unread = {}, set()
    for sid, s in data["sets"].items():
        bonuses = []
        for pieces, spell in s.get("b") or []:
            text = read_text((data["spells"].get(str(spell)) or {}).get("d"))
            stats = stats_of(text)
            if stats:
                bonuses.append([int(pieces), {k: number(v) for k, v in stats.items()}])
            elif text and STARTS.match(text) and not KNOWN.search(text):
                unread.add(text)
        if bonuses:
            bonuses.sort(key=lambda b: (b[0], sorted(b[1].items())))
            out[str(int(sid))] = {"name": str(s["n"]), "bonuses": bonuses}
    return out, sorted(unread)


# An enchant's stats by their place in the simulator's list (sim/core/stats/stats.go).
STATS = {0: "str", 1: "agi", 3: "int", 4: "heal", 5: "sd", 6: "school7", 7: "school3", 8: "school5",
         9: "school2", 10: "school4", 11: "school6", 14: "map", 15: "rap", 16: "fap", 22: "def"}
# Ratings an enchant would carry: none does today, and a rating here would be read as a percent.
RATINGS = (17, 18, 21)
# What an enchant gives in percent, which that list leaves out (effect id -> stats), from the
# simulator's assets/enchants/descriptions.json.
PERCENT = {
    2523: {"rhit": 3},    # Biznicks 247x128 Accurascope
    2586: {"hit": 1},     # Falcon's Call
    2588: {"shit": 1},    # Presence of Sight
    2717: {"crit": 1},    # Might of the Scourge
    2721: {"scrit": 1},   # Power of the Scourge
    7664: {"crit": 1},    # Enchant Shield - Critical Strike
    8720: {"rcrit": 2},   # SAF-T Ultra Precision Scope
}
# Where that list contradicts the spell's own text in the client (effect id -> stats).
FIX = {2618: {"agi": 15}}  # Enchant 2H Weapon - Lesser Agility: "+15 Agility", the list says 9


def collect_enchants(rows):
    """The enchants of db.json -> { effect id: { names, spells, stats } }."""
    out = {}
    for r in rows:
        eid = int(r["effectId"])
        values = (r.get("unitStats") or {}).get("stats") or []
        if any(v for i, v in enumerate(values) if i in RATINGS):
            sys.exit("enchant %d (%s) has a hit, crit or expertise rating: teach the addon to read it" % (eid, r["name"]))
        stats = {STATS[i]: number(float(v)) for i, v in enumerate(values) if v and i in STATS}
        stats.update(PERCENT.get(eid, {}))
        stats.update(FIX.get(eid, {}))
        e = out.setdefault(str(eid), {"names": [], "spells": [], "stats": stats})
        if r["name"] not in e["names"]:
            e["names"].append(str(r["name"]))
        if r.get("spellId") and int(r["spellId"]) not in e["spells"]:
            e["spells"].append(int(r["spellId"]))
    return out


def dump(name, rows):
    return json.dumps(name) + ": {\n" + ",\n".join(
        "%s: %s" % (json.dumps(k), json.dumps(v, ensure_ascii=False, sort_keys=True))
        for k, v in sorted(rows.items(), key=lambda kv: int(kv[0]))) + "\n}"


def main():
    def load(name):
        with open(os.path.join(sys.argv[1], name), encoding="utf-8") as f:
            return json.load(f)
    sets, unread = collect(load("tooltips.json"))
    enchants = collect_enchants(load("db.json")["enchants"])
    if len(sets) < FEWEST[0] or len(enchants) < FEWEST[1]:
        sys.exit("only %d sets and %d enchants: the source changed, nothing written" % (len(sets), len(enchants)))
    dest = sys.argv[2] if len(sys.argv) > 2 else OUT
    with open(dest, "w", encoding="utf-8") as f:
        f.write("{\n" + dump("sets", sets) + ",\n" + dump("enchants", enchants) + "\n}\n")
    print("wrote", dest, len(sets), "sets,", len(enchants), "enchants")
    for t in unread:
        print("not read:", t)


if __name__ == "__main__":
    main()
