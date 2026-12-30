#!/usr/bin/env python3
"""Builds Gulli-MyBisList/Data.lua from the wowtbc.gg snapshot (tools/bislist/wowtbc.json).

The snapshot is the WoW Forever BiS lists of wowtbc.gg: for each of the 30 specs the lists by
level (20, 30, 40, 50) and the pre-raid ones (best and realistic), with the items they name.
fetch.py collects it again; this script only reads it.

    python3 tools/bislist/build_data.py [snapshot] [out] [questiedb]

With a QuestieDB checkout as the third argument, the ids of the set pieces the snapshot does not
name (the site lists a set's pieces by name, and knows only the items of its lists) are looked up
in the Forever item data and kept in tools/bislist/set-items.json for a run without it.
"""
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, "tools", "questcleaner"))
import luadata  # noqa: E402

TREASURY = os.path.join(ROOT, "Gulli-Treasury", "Data.lua")
SNAP = os.path.join(ROOT, "tools", "bislist", "wowtbc.json")
OUT = os.path.join(ROOT, "Gulli-MyBisList", "Data.lua")
SET_ITEMS = os.path.join(ROOT, "tools", "bislist", "set-items.json")
# WoW Forever's crafted tier 1 sets, which the site does not list (hand-made snapshot, see its _source).
CRAFTED = os.path.join(ROOT, "tools", "bislist", "crafted-sets.json")

# What set bonuses, enchants and armor kits give, from wowsims/forever (MIT, see gear_bonuses.py).
BONUSES = os.path.join(ROOT, "tools", "bislist", "gear-bonuses.json")

CLASS_ORDER = ["WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID"]
TANKS = {"feral tank", "protection"}
HEALERS = {"restoration", "holy", "discipline"}
# Our stage keys and the site's list names.
STAGES = [("L20", "20"), ("L30", "30"), ("L40", "40"), ("L50", "50"), ("PRE", "pre-raid"),
          ("REAL", "pre-raid-realistic"), ("T1", "t1")]
# The lists of level 60 (pre-raid, Realistic and the tier 1 raid list): one list per slot, with enchants.
TOP_LISTS = (("PRE", "pre-raid"), ("REAL", "pre-raid-realistic"), ("T1", "t1"))
SLOTS = ["head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
         "finger1", "finger2", "trinket1", "trinket2", "main", "off", "ranged"]
# The site's slot names of the pre-raid lists.
PRE_SLOT = {"finger 1": "finger1", "finger 2": "finger2", "trinket 1": "trinket1", "trinket 2": "trinket2",
            "weapon": "main", "off hand": "off"}
KEEP = 10  # items per slot (owner's decision of 2026-11-26; 5 before)
# Item slot codes in the data (the game's equip location, short).
ITEM_SLOT = {"head": "head", "neck": "neck", "shoulder": "shoulder", "back": "back", "chest": "chest",
             "wrist": "wrist", "hands": "hands", "waist": "waist", "legs": "legs", "feet": "feet",
             "finger": "finger", "trinket": "trinket", "two-hand": "2h", "main hand": "mh", "one-hand": "1h",
             "off hand": "oh", "held in off-hand": "held", "ranged": "ranged", "relic": "relic", "thrown": "ranged"}
QUALITY = {"uncommon": 2, "rare": 3, "epic": 4}

# The dungeons of Dungeon Journal, by the site's name.
DUNGEON = {
    "Ragefire Chasm": "RFC", "Wailing Caverns": "WC", "The Deadmines": "DM", "Shadowfang Keep": "SFK",
    "Ruins of Lordaeron / Shadowfang Keep": "SFK", "Blackfathom Deeps": "BFD", "The Stockade": "STOCKS",
    "Gnomeregan": "GNOMER", "Razorfen Kraul": "RFK", "Razorfen Downs": "RFD", "Uldaman": "ULDA",
    "Zul'Farrak": "ZF", "Maraudon": "MARA", "The Temple of Atal'Hakkar": "ST", "Blackrock Depths": "BRD",
    "Blackrock Spire": "BRS", "Blackrock Spire: Upper": "UBRS", "Blackrock Spire: Lower": "LBRS",
    "Dire Maul": "DIREMAUL", "Dire Maul: West": "DMW", "Dire Maul: East": "DME",
    "Dire Maul: North": "DMN", "Scholomance": "SCHOLO", "Stratholme": "STRAT",
    "Scarlet Monastery": "SM", "Scarlet Monastery: Cathedral": "SM", "Scarlet Monastery: Graveyard": "SM",
    "Scarlet Monastery: Library": "SM", "Scarlet Monastery: Armory": "SM", "Hall of Thanes": "THANES",
    "Ruins of Lordaeron": "LORDAERON", "Excavation Site: Wetlands": "EXCAVATION", "City of Dalaran": "DALARAN",
    "The Drowned City": "DROWNED", "Krol'dok Stronghold": "KROLDOK", "Alcaz Prison": "ALCAZ",
    "Blackmaw Hold": "BLACKMAW", "Shaper's Terrace": "SHAPERS",
}
_journal = None


def journal_dungeons():
    """English name -> Dungeon Journal key of every dungeon and raid of its generator (DUNGEONS in
    tools/dungeonprep/build_data.py), so a raid the journal adds (Hyjal Summit, Barrow Deeps) is a
    boss source here by itself. DUNGEON above wins where the site names a place otherwise."""
    global _journal
    if _journal is None:
        import re
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "dungeonprep", "build_data.py")
        _journal = {}
        for m in re.finditer(r'^\s*\("([A-Z0-9]+)",\s*\[[^\]]*\],\s*"([^"]+)"', open(path, encoding="utf-8").read(), re.M):
            _journal.setdefault(m.group(2), m.group(1))
    return _journal


def dungeon_key(kind):
    return DUNGEON.get(kind) or journal_dungeons().get(kind)


# Instances whose wings are Dungeon Journal's dungeons (WINGS in tools/dungeonprep/build_data.py):
# a drop of the whole instance goes to the wing of its boss, else keeps the instance's key.
WHOLE = {"BRS", "DIREMAUL", "STRAT"}
_wings = None


def journal_wings():
    """Boss name -> the Dungeon Journal key it stands in, for the bosses of WHOLE's wings."""
    global _wings
    if _wings is None:
        import re
        path = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "Gulli-DungeonPrep",
                            "JournalData.lua")
        _wings, key = {}, None
        for line in open(path, encoding="utf-8"):
            m = re.match(r"^(\w+) = \{$", line)
            if m:
                key = m.group(1)
            m = re.match(r'^\{\d+,"([^"]*)"', line)
            if m and key in ("LBRS", "UBRS", "DME", "DMW", "DMN", "STRATL", "STRATU"):
                _wings[m.group(1)] = key
        # names of the site that are no boss of the journal
        _wings.update({"Gordok Mastiff": "DMN", "Mizzle the Crafty": "DMN", "Gordok Tribute": "DMN",
                       "Balnazzar": "STRATL", "Sothon and Jarien's Heirlooms": "STRATL"})
    return _wings


ALLIANCE_REP = {"The League of Arathor", "Stormpike Guard", "Silverwing Sentinels", "Theramore Expeditionary Force"}
HORDE_REP = {"Warsong Outriders", "Frostwolf Clan", "The Defilers", "Darkspear Raiders"}
# PvP ranks in item names.
ALLIANCE_PVP = ("Knight-", "Marshal", "Lieutenant Commander", "Commander's", "Sergeant Major")
HORDE_PVP = ("Warlord", "Legionnaire", "General's", "Champion's", "Centurion", "Blood Guard", "Stone Guard")


# Item sets. The site names each set's pieces and the piece counts of its bonuses; the class, the
# tier and the pairs come from here, the bonus texts and the names from the game.
T0 = {"Battlegear of Valor": "WARRIOR", "Lightforge Armor": "PALADIN", "Beaststalker Armor": "HUNTER",
      "Shadowcraft Armor": "ROGUE", "Vestments of the Devout": "PRIEST", "The Elements": "SHAMAN",
      "Magister's Regalia": "MAGE", "Dreadmist Raiment": "WARLOCK", "Wildheart Raiment": "DRUID"}
# Tier 0.5 -> the tier 0 set it is made from.
T05 = {"Battlegear of Heroism": "Battlegear of Valor", "Soulforge Armor": "Lightforge Armor",
       "Beastmaster Armor": "Beaststalker Armor", "Darkmantle Armor": "Shadowcraft Armor",
       "Vestments of the Virtuous": "Vestments of the Devout", "The Five Thunders": "The Elements",
       "Sorcerer's Regalia": "Magister's Regalia", "Deathmist Raiment": "Dreadmist Raiment",
       "Feralheart Raiment": "Wildheart Raiment"}
# The quests of the tier 0.5 chain that give the pieces, in the chain's order.
SET_STEPS = ["An Earnest Proposition", "Just Compensation", "Anthion's Parting Words", "Saving the Best for Last"]
# PvP sets: the rank in front, then the word that names the class.
PVP_RANKS = {"Champion's": "H", "Warlord's": "H", "Lieutenant Commander's": "A", "Field Marshal's": "A"}
PVP_CLASS = {"Battlegear": "WARRIOR", "Threads": "WARLOCK", "Pursuit": "HUNTER", "Sanctuary": "DRUID",
             "Earthshaker": "SHAMAN", "Regalia": "MAGE", "Raiment": "PRIEST", "Vestments": "ROGUE",
             "Aegis": "PALADIN", "Investiture": "PRIEST", "Wildhide": "DRUID", "Vindication": "PALADIN",
             "Wartide": "SHAMAN", "Thunderfist": "SHAMAN"}
# Other sets of one class (Zul'Gurub, Ahn'Qiraj).
CLASS_SETS = {"Predator's Armor": "HUNTER", "Demoniac's Threads": "WARLOCK", "Illusionist's Attire": "MAGE",
              "Doomcaller's Malevolence": "WARLOCK"}
SET_KINDS = ["t0", "t05", "t1", "pvp", "class", "any"]
# The kinds the Sets tab shows (owner's decision of 2026-12-10: only tier 0, 0.5 and 1); the
# other sets stay out of the data until the owner asks for them again.
SHOWN_KINDS = {"t0", "t05", "t1"}
ARMOR_SUB = {1: "cloth", 2: "leather", 3: "mail", 4: "plate"}
ARMOR_RANK = {"": 0, "cloth": 1, "leather": 2, "mail": 3, "plate": 4}


def set_kind(name):
    """The kind of a set, its class and its faction: ("pvp", "MAGE", "H")."""
    if name in T0:
        return "t0", T0[name], None
    if name in T05:
        return "t05", T0[T05[name]], None
    for rank, side in PVP_RANKS.items():
        if name.startswith(rank + " "):
            cls = PVP_CLASS.get(name[len(rank) + 1:])
            if cls:
                return "pvp", cls, side
    if name in CLASS_SETS:
        return "class", CLASS_SETS[name], None
    return "any", None, None


def lookup_set_items(snap, root):
    """The ids of the set pieces the snapshot does not name, from the QuestieDB Forever items:
    name -> [id, armour type]. Of several items with one name, the one with the highest level."""
    sys.path.insert(0, os.path.join(ROOT, "tools", "questcleaner"))
    import questie
    items = questie.load_forever(root)[3]
    by_name = {}
    for iid, it in items.items():
        if it.get(1):
            by_name.setdefault(it[1], []).append(iid)
    known = {v[0] for v in snap["items"].values()}
    out = {}
    for s in snap.get("sets") or []:
        for piece in s[2]:
            ids = by_name.get(piece)
            if piece in known or not ids:
                continue
            best = max(ids, key=lambda i: (items[i].get(10) or 0, i))
            it = items[best]
            out[piece] = [best, ARMOR_SUB.get(it.get(13), "") if it.get(12) == 4 else ""]
    return out


def build_sets(snap, extra):
    """The sets for the window: one per name (the site keeps the Classic set beside the one WoW
    Forever changed; the newer id is Forever's), pieces as item ids. Returns the rows, the snapshot
    items among the pieces, the names of the other pieces and each tier 0.5 piece's chain step."""
    by_name = {}
    for iid, v in snap["items"].items():
        by_name.setdefault(v[0], []).append(int(iid))
    newest = {}
    for s in snap.get("sets") or []:
        if s[1] not in newest or s[0] > newest[s[1]][0]:
            newest[s[1]] = s
    ids_of = {}
    rows, listed, names, steps = [], set(), {}, {}
    for name, s in newest.items():
        kind, cls, side = set_kind(name)
        if kind not in SHOWN_KINDS:
            continue
        pieces, armor, sides = [], "", set()
        for piece in s[2]:
            found = sorted(by_name.get(piece) or [])
            if found:
                for iid in found[-1:]:
                    v = snap["items"][str(iid)]
                    pieces.append(iid)
                    listed.add(iid)
                    if ARMOR_RANK.get(v[2] or "", 0) > ARMOR_RANK[armor]:
                        armor = v[2]
                    if kind == "pvp":
                        # Only a PvP set is one side's. The site files the tier 0.5 quests as
                        # "Quest (Alliance)", yet both sides do them (Soulforge, Deathdealer's).
                        sides.add(faction(v[0], v[7] or "", v[8] or ""))
                    if kind == "t05" and v[7] in SET_STEPS:
                        steps[iid] = SET_STEPS.index(v[7]) + 1
            elif piece in extra:
                iid, sub = extra[piece]
                pieces.append(iid)
                names[iid] = piece
                if ARMOR_RANK.get(sub, 0) > ARMOR_RANK[armor]:
                    armor = sub
        if len(pieces) < 2:
            continue  # a set whose pieces nobody knows
        if side is None and len(sides) == 1:
            side = sides.pop()
        ids_of[name] = s[0]
        rows.append([s[0], name, kind, cls or False, armor, side or False, T05.get(name) or False, pieces, s[3]])
    # A tier 0.5 piece the snapshot does not list has no source quest there. Each step gives the
    # same slots to every class, so the piece takes the step of the listed pieces whose name ends
    # in the same word (Mantle, Bindings, ...).
    by_word = {}
    for iid, step in steps.items():
        by_word.setdefault(snap["items"][str(iid)][0].split()[-1], set()).add(step)
    for r in rows:
        if r[2] == "t05":
            for iid in r[7]:
                word_steps = by_word.get(names[iid].split()[-1]) if iid in names else None
                if iid not in steps and word_steps and len(word_steps) == 1:
                    steps[iid] = next(iter(word_steps))
    for r in rows:
        r[6] = ids_of.get(r[6]) or False
    rows.sort(key=lambda r: (SET_KINDS.index(r[2]), CLASS_ORDER.index(r[3]) if r[3] else 99, r[0]))
    return rows, listed, names, steps


def enchant_kind(name):
    """Who makes an enchant, from its English name: ench (an enchanter), kit (a leatherworker's
    armor kit), scope (an engineer), arcanum (a libram quest), else other."""
    if name.startswith("Enchant "):
        return "ench"
    if name.endswith("Armor Kit"):
        return "kit"
    if "Scope" in name:
        return "scope"
    if "Arcanum" in name:
        return "arcanum"
    return "other"


def spec_key(info):
    return info["class"].upper() + "_" + info["spec"].replace(" ", "").upper()


def role(spec):
    if spec in TANKS:
        return "tank"
    if spec in HEALERS:
        return "heal"
    return "dps"


def pvp_sides(path=TREASURY):
    """Item id -> A or H for the PvP gear one side's vendors sell, from Atlas Treasury's data (the
    name of a rare Premier piece says no side). A piece both sides sell is left out."""
    with open(path, encoding="utf-8") as f:
        m = re.search(r"\bpvp = (\{.*?^\} \})", f.read(), re.S | re.M)
    if not m:
        raise SystemExit("no pvp table in " + path)
    pvp, seen = luadata.parse(m.group(1)), {}
    for s in pvp["sets"].values():
        for piece in s[5].values():
            for iid in (piece[2], piece[3]):
                seen.setdefault(iid, set()).add(s[1])
    for w in pvp["weapons"].values():
        seen.setdefault(w[1], set()).add(w[2])
    for r in pvp["rewards"].values():
        seen.setdefault(r[3], set()).update(r[2])
    seen.pop(0, None)
    out = {iid: min(s) for iid, s in seen.items() if len(s) == 1}
    if len(out) < 300:
        raise SystemExit("only %d one-sided PvP items in %s" % (len(out), path))
    return out


def faction(name, source, kind):
    """A for Alliance, H for Horde, None for both."""
    if "Alliance" in kind:
        return "A"
    if "Horde" in kind:
        return "H"
    if kind == "Reputation":
        f = source.split(" - ")[0]
        if f in ALLIANCE_REP:
            return "A"
        if f in HORDE_REP:
            return "H"
    if kind == "Honor Vendor":
        if any(w in name for w in ALLIANCE_PVP):
            return "A"
        if any(w in name for w in HORDE_PVP):
            return "H"
    return None


# The tier 1 tokens by slot: { quest, the boss that drops the token, its raid, the quest's dungeon
# key }, read from the crafted sets snapshot (Method's WoW Forever tier 1 guide).
TOKENS = {}
# A tier 1 raid piece -> the token item its class's kind of token is (Warden, Sentinel, Harbinger),
# where the snapshot knows it: Dungeon Journal finds the boss that drops it in its loot.
TOKEN_ITEM = {}


def source(name, src, kind):
    """The kind of source and its two texts: ("boss", boss, dungeon key) and the like. A tier 1
    raid piece is ("token", quest, boss, dungeon key of the quest, raid)."""
    if kind == "Tier Token":
        quest, boss, raid, key = TOKENS[src]
        return ("token", quest, boss, key, raid)
    if kind == "Crafted":
        return ("craft", src, "")
    if kind == "Reputation":
        f, _, st = src.partition(" - ")
        return ("rep", f, st)
    if kind == "Honor Vendor":
        return ("pvp", "", "")
    if kind.startswith("Quest"):
        return ("quest", src, "")
    if kind == "Vendor":
        return ("vendor", "" if src.startswith("Multiple") else src, "")
    if "Undermine Real" in kind:
        return ("vendor", src, kind)
    if kind == "Fishing":
        return ("fish", "", "")
    if dungeon_key(kind):
        boss = "" if src.startswith("Multiple") or src in ("Trash drop", "Trash", "Unknown") else src
        key = dungeon_key(kind)
        # Dungeon Journal shows the wings of these as dungeons of their own: the boss names it.
        if key in WHOLE:
            key = journal_wings().get(boss, key)
        return ("boss", boss, key)
    if kind == "Dungeons":
        return ("boss", "", "")
    if "Rare Spawn" in kind:
        return ("rare", src, kind.split(" (")[0] if not kind.startswith("Rare Spawn") else "")
    if kind.startswith("World Boss"):
        return ("rare", src, "")
    if src == "World drop":
        return ("world", "", "")
    if kind == "":
        return ("unknown", "", "")
    if kind == "Comprehend Scroll":
        return ("other", src, "")
    # a zone's ordinary mobs ("Trash drop", Azshara) or a named mob there
    return ("zone", "" if src == "Trash drop" else src, kind)


def lua(v):
    if v is None:
        return "nil"
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, (int, float)):
        return str(v)
    if isinstance(v, str):
        return '"' + v.replace("\\", "\\\\").replace('"', '\\"') + '"'
    if isinstance(v, (list, tuple)):
        return "{" + ",".join(lua(x) for x in v) + "}"
    raise TypeError(v)


def split_pair(ids):
    """A level list names rings and trinkets once: ranks 1, 3, 5... for the first, 2, 4, 6... for the second."""
    return ids[0::2][:KEEP], ids[1::2][:KEEP]


def stage_lists(info, items):
    lists = {}
    pre = info["lists"].get("pre-raid", {})
    pre_main = pre.get("weapon", [None])[0]
    two_hand = pre_main is not None and items.get(str(pre_main), [None, None])[1] == "two-hand"
    for key, site in STAGES:
        src = info["lists"].get(site)
        if not src:
            continue
        out = {}
        if site in {v for _, v in TOP_LISTS}:
            for slot, ids in src.items():
                out[PRE_SLOT.get(slot, slot)] = ids[:KEEP]
        else:
            for slot, ids in src.items():
                if slot in ("finger", "trinket"):
                    out[slot + "1"], out[slot + "2"] = split_pair(ids)
                elif slot in ("neck", "head", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs",
                              "feet", "ranged"):
                    out[slot] = ids[:KEEP]
            # a spec that fights with a two-hander takes the two-hand list as its weapon
            if two_hand and src.get("two-hand"):
                out["main"] = src["two-hand"][:KEEP]
            else:
                if src.get("main-hand"):
                    out["main"] = src["main-hand"][:KEEP]
                if src.get("off-hand"):
                    out["off"] = src["off-hand"][:KEEP]
        lists[key] = {s: [i for i in out[s] if str(i) in items] for s in SLOTS if out.get(s)}
    return lists


def add_crafted(snap, crafted, rows, listed):
    """The tier 1 sets: their rows (kind t1; one the site lists by the same id gives way) with the
    raid piece of every place first and the crafted piece of a place after it (the set page shows
    them as two variants of that place), and their pieces as snapshot items with their source."""
    TOKENS.clear()
    TOKENS.update(crafted.get("tokens", {}))
    TOKEN_ITEM.clear()
    token_ids, groups = crafted.get("token_ids", {}), crafted.get("token_groups", {})
    ids = {int(k) for k in crafted.get("sets", {})}
    rows[:] = [r for r in rows if r[0] not in ids]
    for sid, s in sorted(crafted.get("sets", {}).items(), key=lambda kv: int(kv[0])):
        pieces = []
        crafted_by = {}
        for iid, name, slot, quality, ilvl, level in s["pieces"]:
            crafted_by.setdefault(slot, []).append(iid)
            listed.add(iid)
            snap["items"].setdefault(str(iid), [name, slot, s["armor"], {2: "uncommon", 3: "rare", 4: "epic"}[quality],
                                                ilvl, level, "boe", s["profession"], "Crafted"])
        raid = s.get("raid") or []
        for iid, name, slot, quality, ilvl, level in raid:
            pieces.append(iid)
            listed.add(iid)
            token = token_ids.get(slot, {}).get(groups.get(s["class"], ""))
            if token:
                TOKEN_ITEM[iid] = token
            row = snap["items"].setdefault(str(iid), [name, slot, s["armor"], {2: "uncommon", 3: "rare", 4: "epic"}[quality],
                                                      ilvl, level, "bop", slot if slot in TOKENS else "",
                                                      "Tier Token" if slot in TOKENS else ""])
            # The site names only the boss of the token (or nothing): the token's quest, boss and raid win.
            if slot in TOKENS and len(row) >= 9:
                row[7], row[8] = slot, "Tier Token"
            pieces.extend(crafted_by.pop(slot, []))
        for slot in list(crafted_by):
            pieces.extend(crafted_by.pop(slot))
        rows.append([int(sid), s["name"], "t1", s["class"], s["armor"], False, False, pieces,
                     s.get("counts") or crafted["counts"]])
    rows.sort(key=lambda r: (SET_KINDS.index(r[2]), CLASS_ORDER.index(r[3]) if r[3] else 99, r[0]))


# Enchants of the lists whose spell and name the bonus data has under another one: spell -> effect id
# (the arcanums of Blackrock Depths and the Burning Steppes share one name there; the spells' texts tell
# them apart: health, Strength, Stamina, Agility, Intellect, Spirit).
ENCH_EFFECT = {15389: 1503, 15397: 1506, 15400: 1507, 15402: 1508, 15404: 1509, 15406: 1510}


def stat_text(stats):
    return ",".join("%s=%s" % kv for kv in sorted(stats.items()))


def bonus_lines(bonuses, listed):
    """The Lua lines of what sets and enchants give. `listed`: spell -> English name of every enchant
    of the lists; one the data does not know is named here and the addon leaves its slot alone."""
    sets, enchants = bonuses.get("sets", {}), bonuses.get("enchants", {})
    by_spell, by_name = {}, {}
    for eid, e in enchants.items():
        for s in e["spells"]:
            by_spell.setdefault(s, set()).add(int(eid))
        for n in e["names"]:
            by_name.setdefault(n, set()).add(int(eid))
    effect = {}
    for spell, name in sorted(listed.items()):
        found = {ENCH_EFFECT[spell]} if spell in ENCH_EFFECT else by_spell.get(spell) or by_name.get(name) or set()
        if len(found) == 1 and str(min(found)) in enchants:
            effect[spell] = min(found)
        else:
            print("no stats known for the enchant %d %s" % (spell, name))
    rows = [sid + ":" + ";".join("%d %s" % (n, stat_text(st)) for n, st in s["bonuses"])
            for sid, s in sorted(sets.items(), key=lambda kv: int(kv[0]))]
    gives = [eid + ":" + stat_text(e["stats"]) for eid, e in sorted(enchants.items(), key=lambda kv: int(kv[0]))]
    return ["-- What set bonuses (set id: pieces, stats) and enchants (effect id: stats) give, from the data of",
            "-- wowsims/forever (https://github.com/wowsims/forever), MIT License, Copyright (c) 2022 wowsims team:",
            "-- its notice is in tools/bislist/wowsims-LICENSE.txt. Hit, crit, expertise and defense in percent and points.",
            "D.setBonus = " + lua("|".join(rows)),
            "D.enchGives = " + lua("|".join(gives)),
            "-- The enchants of the lists: spell -> effect id.",
            "D.enchEffect = {" + ",".join("[%d]=%d" % kv for kv in sorted(effect.items())) + "}", ""]


def build(snap, extra=None, crafted=None, bonuses=None):
    items = snap["items"]
    set_rows, set_listed, set_names, set_steps = build_sets(snap, extra or {})
    if crafted:
        add_crafted(snap, crafted, set_rows, set_listed)
    specs = []
    for slug, info in snap["specs"].items():
        specs.append((CLASS_ORDER.index(info["class"].upper()), slug, info))
    specs.sort(key=lambda x: (x[0], x[1]))

    used = set()
    srcs, src_index = [], {}
    out = ["-- Generated by tools/bislist/build_data.py from the wowtbc.gg snapshot "
           "(tools/bislist/wowtbc.json). Do not edit.",
           "-- The lists are the work of wowtbc.gg (https://wowtbc.gg/warcraftforever/).",
           "local _, ns = ...", "local D = {}", "ns.Data = D", "",
           "D.ver = " + lua(snap.get("fetched", "")),
           "D.stages = " + lua([k for k, _ in STAGES]),
           "D.slots = " + lua(SLOTS), "",
           "-- Specs: { key, class, role, site page, simulated }.",
           "D.specs = {"]
    for _, slug, info in specs:
        out.append("  " + lua([spec_key(info), info["class"].upper(), role(info["spec"]), slug,
                               bool(info.get("simmed"))]) + ",")
    out += ["}", "", "-- Lists: spec -> stage -> slot -> item ids, best first.", "D.lists = {"]
    for _, slug, info in specs:
        lists = stage_lists(info, items)
        out.append("  " + spec_key(info) + " = {")
        for key, _ in STAGES:
            if key not in lists:
                continue
            parts = []
            for s in SLOTS:
                if s in lists[key]:
                    used.update(lists[key][s])
                    parts.append(s + "=" + lua(lists[key][s]))
            out.append("    " + key + " = {" + ",".join(parts) + "},")
        out.append("  },")
    out += ["}", "", "-- Enchants of the pre-raid lists: spec -> stage -> slot -> { spell id, English name, kind }.",
            "D.ench = {"]
    ench_names = {}
    for _, slug, info in specs:
        parts = []
        for key, site in TOP_LISTS:
            e = info.get("enchants", {}).get(site) or {}
            if e:
                ench_names.update({v[0]: v[1] for v in e.values()})
                parts.append(key + "={" + ",".join(
                    PRE_SLOT.get(s, s) + "=" + lua([v[0], v[1], enchant_kind(v[1])]) for s, v in sorted(e.items())) + "}")
        if parts:
            out.append("  " + spec_key(info) + " = {" + ",".join(parts) + "},")
    out += ["}", ""]
    out += bonus_lines(bonuses or {}, ench_names)

    used.update(set_listed)
    out += ["-- Item sets: { id, English name, kind, class, armour, faction (A/H), the set it is made from,",
            "-- piece ids, the piece counts of its bonuses }. Kinds: " + ", ".join(k for k in SET_KINDS if k in SHOWN_KINDS) + ".",
            "D.sets = {"]
    out += ["  " + lua(r) + "," for r in set_rows]
    out += ["}", "", "-- The quests of the tier 0.5 chain that give pieces, and each piece's quest.",
            "D.setSteps = " + lua(SET_STEPS),
            "D.setStep = {" + ",".join("[%d]=%d" % kv for kv in sorted(set_steps.items())) + "}", "",
            "-- English names of the set pieces that are on no list.",
            "D.names = {" + ",".join("[%d]=%s" % (k, lua(v)) for k, v in sorted(set_names.items())) + "}", ""]

    # A class or dungeon set piece is for either side, whatever the site's source says.
    both = {iid for r in set_rows if r[2] != "pvp" for iid in r[7]}
    pvp = pvp_sides()
    rows = []
    for iid in sorted(used):
        v = items[str(iid)]
        name, slot, _type, rarity, ilvl, minlvl, _bind, src, kind = v
        s = source(name, src or "", kind or "")
        if s not in src_index:
            src_index[s] = len(srcs) + 1
            srcs.append(s)
        rows.append("[" + str(iid) + "]=" + lua([ITEM_SLOT.get(slot, slot), QUALITY.get(rarity, 2), ilvl or 0,
                                                minlvl or 0, src_index[s], None if iid in both else pvp.get(iid) or faction(name, src or "", kind or ""),
                                                name, _type or ""]))
    out += ["-- Sources: { kind, what, where } (boss + dungeon key, quest, rep + standing, craft + profession...;",
            "-- token + quest, boss, the quest's dungeon key, raid).",
            "D.src = {"]
    out += ["  " + lua(list(s)) + "," for s in srcs]
    names = {}
    for name, key in DUNGEON.items():
        if " / " not in name and ":" not in name and key not in names:
            names[key] = name
    for name, key in journal_dungeons().items():
        names.setdefault(key, name)
    names["SM"], names["BRS"], names["DIREMAUL"] = "Scarlet Monastery", "Blackrock Spire", "Dire Maul"
    names["STRAT"] = "Stratholme"
    names.update({"LBRS": "Lower Blackrock Spire", "UBRS": "Upper Blackrock Spire", "DME": "Dire Maul East",
                  "DMW": "Dire Maul West", "DMN": "Dire Maul North", "STRATL": "Stratholme Living",
                  "STRATU": "Stratholme Undead"})
    out += ["}", "", "-- Tier 1 raid pieces -> the token item their class gets for them (Dungeon Journal counts the",
            "-- boss that drops the token).",
            "D.token = {" + ",".join("[%d]=%d" % kv for kv in sorted(TOKEN_ITEM.items()) if kv[0] in used) + "}"]
    out += ["", "-- Dungeon Journal keys -> English name, for a client without Dungeon Journal.",
            "D.dungeons = {" + ",".join(k + "=" + lua(v) for k, v in sorted(names.items())) + "}"]
    out += ["", "-- Items: id -> { slot, quality, item level, required level, source, faction (A/H), English name, type }.",
            "D.item = {"]
    out += rows
    out[-len(rows):] = [r + "," for r in out[-len(rows):]]
    out += ["}", ""]
    return "\n".join(out)


def main():
    snap = sys.argv[1] if len(sys.argv) > 1 else SNAP
    dest = sys.argv[2] if len(sys.argv) > 2 else OUT
    with open(snap, encoding="utf-8") as f:
        data = json.load(f)
    if len(sys.argv) > 3:
        with open(SET_ITEMS, "w", encoding="utf-8") as f:
            json.dump(lookup_set_items(data, sys.argv[3]), f, ensure_ascii=False, indent=0, sort_keys=True)
            f.write("\n")
    extra = {}
    if os.path.exists(SET_ITEMS):
        with open(SET_ITEMS, encoding="utf-8") as f:
            extra = json.load(f)
    crafted = None
    if os.path.exists(CRAFTED):
        with open(CRAFTED, encoding="utf-8") as f:
            crafted = json.load(f)
    bonuses = None
    if os.path.exists(BONUSES):
        with open(BONUSES, encoding="utf-8") as f:
            bonuses = json.load(f)
    text = build(data, extra, crafted, bonuses)
    with open(dest, "w", encoding="utf-8") as f:
        f.write(text)
    print("wrote", dest, len(text) // 1024, "KB")


if __name__ == "__main__":
    main()
