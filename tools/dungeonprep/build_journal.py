"""Builds Gulli-DungeonPrep/JournalData.lua from a Wowhead snapshot of the WoW Forever dungeons.

    python3 tools/dungeonprep/build_journal.py [tools/dungeonprep/wowhead-dungeons.json] [AllTheThings]

The snapshot is collected from Wowhead's WoW Forever pages on a player's computer (Wowhead
refuses scripted reads from servers) and kept next to this file, so the generator runs anywhere.
Its shape:

    {"dungeons": {"DM": {"bosses": [{"id", "name", "tag", "minLevel", "maxLevel", "displayId",
        "abilities": [[spell id, name]], "drops": [{"id", "quality", "class", "pct", "count",
        "outof"}]}], "rares": [...same...]}}}

Wowhead lists every elite with a blue zone drop as a boss, and every NPC's drops include the
world drops. So a boss is kept when Wowhead ranks it a boss (and it is not in NOT_BOSSES) or one
of its own drops comes at BOSS_PCT or more, and a drop is kept when it is in the dungeon's own
zone drops at MIN_PCT or more, from at least MIN_OUTOF kills, and is uncommon or better (a white
quest item says nothing about a boss).

Wowhead has no order of the bosses. AllTheThings (MIT) lists each instance's NPCs in the order a
group meets them, wing by wing (att.walk): with an AllTheThings checkout as the second argument
that order is read and kept in att-walk.json next to this file, which a run without it uses.
Bosses go in that order (a skull boss, level 9999, is written as level 0), then the rares in the
same order; where ATT knows the instance, an elite that is neither ranked a boss nor listed by ATT
is left out, and a ranked boss ATT does not list comes after the others, by level. D.walk names the dungeons whose bosses
all have a place in it. D.zone has what the ordinary mobs drop: Wowhead's zone drops that no boss
or rare has, and ATT's ZONE_DROPS (quality 0: the game says what they are).

WoW Forever's own dungeons came after Wowhead's zone pages were read: where the snapshot has no
boss of a dungeon, its bosses come from ATT alone (its order, the names in its comments, the
items listed under each boss as loot with no chance, quality 0: the game says what they are).
Wowhead gives no level for WoW Forever's own NPCs and neither does QuestieDB, so LEVELS holds the
levels read in the game (a level the snapshot has wins), RARES marks the rares ATT lists among
the bosses, NAMES renames an encounter the game shows under another name, SKIP drops an NPC that
is part of another one's encounter, and EXTRA adds a boss or rare neither source lists.
merge_npcs.py adds the NPC pages of bosses Wowhead files under another zone (read one by one)
to the snapshot, with their models and drop chances.
The snapshot is untrusted text: it is only read as JSON, never run.
"""
import json
import re
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "wowhead-dungeons.json")
WALK = os.path.join(HERE, "att-walk.json")
OUT = os.path.join(HERE, "..", "..", "Gulli-DungeonPrep", "JournalData.lua")
# Raid boss health from Warcraft Logs (a raid hides it from addons); wins over Wowhead's.
HEALTH_LOGS = os.path.join(HERE, "boss-health-logs.json")
# A boss's creature type (Wowhead's id: 1 Beast .. 15 Aberration) where the snapshot has none:
# read from Wowhead's WoW Forever zone and NPC pages; the weekly NPC read keeps `type` in the snapshot.
CREATURE_TYPES = os.path.join(HERE, "wowhead-creature-types.json")
# Raid boss loot only wowtbc.gg's loot table names yet (read in a browser, it refuses servers):
# dungeon -> npc -> item ids, all epic; joins AllTheThings' loot of the boss, without a chance.
WOWTBC = os.path.join(HERE, "wowtbc-raid-loot.json")
sys.path.insert(0, HERE)
import att  # noqa: E402
from build_data import ATT_FILES, DUNGEONS, RAIDS, WINGS, inst  # noqa: E402
sys.path.append(os.path.join(HERE, "..", "items"))
import check as items_check  # noqa: E402  (after build_data: it puts questcleaner's first on the path)

def as_int(v):
    try:
        return int(v)
    except (TypeError, ValueError):
        return 0


QUEST_CLASS = 12
MIN_QUALITY = 2       # uncommon
MIN_OUTOF = 10        # kills behind a chance
MIN_PCT = 1           # rarer drops are noise
BOSS_PCT = 5          # an elite with a drop this likely is a boss
SKULL = 9999          # Wowhead's level of a skull boss
BOSS_RANK = 3
COMMON_SPELLS = {1604, 5101, 13496, 15571}  # Dazed: every melee mob has it
COMMON_NAMES = {"dazed"}
# NPCs Wowhead ranks as bosses that are not fought there (story NPCs, items).
NOT_BOSSES = {
    242867,  # The Will of the Ashbringer
    15362,   # Malfurion Stormrage
    10162,   # Lord Victor Nefarius
    16387,   # Atiesh
}
# Levels of WoW Forever's own bosses, read in the game (another journal addon's boss list,
# screenshots of the owner, 2026-11-20). A new dungeon's bosses get theirs here.
LEVELS = {
    # The Hall of Thanes
    261306: 16, 261316: 16, 261311: 16, 261319: 16,
    # Ruins of Lordaeron
    250660: 17, 250483: 17, 256035: 19, 250631: 18, 256097: 19, 250657: 20, 255699: 19,
    # Excavation Site: Wetlands
    260322: 28, 260325: 29, 260326: 31,
    # City of Dalaran
    247126: 29, 245999: 30, 246003: 32, 246017: 31, 246008: 31, 246016: 30, 246020: 33,
    247032: 32, 246931: 30,
    # The Drowned City (told by the owner)
    258905: 37, 258924: 38, 260042: 38, 260202: 39, 263886: 38, 273738: 38, 264177: 38,
    264172: 38, 260468: 38, 260243: 40, 260274: 40,
    # Krol'dok Stronghold
    258966: 42, 258972: 43, 259281: 43, 258964: 44, 264773: 42, 262716: 41, 258968: 45,
    # Alcaz Prison
    255391: 50, 256236: 51, 255997: 50, 257016: 52, 255702: 53,
    # Blackmaw Hold
    247206: 57, 247198: 58, 269104: 55, 269111: 55, 250034: 55, 247195: 58, 247209: 59,
    247207: 59, 247231: 59, 247234: 60,
    # The Shaper's Terrace
    253201: 61, 261813: 61, 261812: 61, 262127: 61, 261974: 61, 262081: 62, 262297: 62,
    272561: 62, 253214: 61, 261809: 62,
    # Blackrock Depths: Princess Moira Bronzebeard, fought beside Thaurissan, whom Wowhead's
    # zone page does not rank a boss (her NPC page is merged by merge_npcs.py)
    8929: 58,
    # The raids: every boss is a raid boss, which the game shows as "??" (63, as in the classic
    # raids); Wowhead gives no level for them.
    249790: 63, 250076: 63, 263564: 63, 257638: 63, 250070: 63, 250075: 63, 250077: 63,
    249787: 63, 253861: 63, 250074: 63, 250078: 63,              # Hyjal Summit
    259904: 63, 259902: 63, 259907: 63, 259866: 63, 259867: 63,  # Barrow Deeps
    259905: 63, 259911: 63, 278397: 63, 259913: 63, 256409: 63,  # the raid bosses AllTheThings lacks (EXTRA)
    250081: 63, 250079: 63, 250080: 63, 250082: 63, 250083: 63, 250084: 63, 250085: 63,  # Hyjal's merged bosses
    10184: 63,                                                   # Onyxia's Lair
}
# Classic bosses and rares in the AllTheThings order that Wowhead's zone page does not rank
# (summoned, event or quest bosses): npc -> level. The rest of the ATT order (trash, quest
# NPCs) stays out; a boss of the order the journal misses gets its level here.
CLASSIC = {
    # Scholomance: the bosses of the Viewing Room ring before Gandling, and Darkreaver
    10505: 60, 11261: 60, 10507: 60, 10504: 60, 10502: 60, 14516: 62,
    12876: 28,                                  # Blackfathom Deeps: Baron Aquanis
    16059: 60, 9476: 60, 9039: 58,              # Blackrock Depths: Theldren, Doomgrip, Doom'rel
    # (High Justice Grimstone only talks: no boss, owner 2026-12-01)
    10264: 60,                                  # Blackrock Spire: Solakar Flamewreath
    14349: 57, 14326: 59, 14321: 59, 14323: 59, 14322: 59, 11467: 59,  # Dire Maul
    599: 18, 596: 18,                           # Deadmines: Marisa du'Paige, Brainwashed Noble
    6231: 26,                                   # Gnomeregan: Techbot
    7057: 38,                                   # Uldaman: Digmaster Shovelphlange
    8443: 55, 5722: 53, 5719: 52, 5720: 51,     # Sunken Temple: Avatar of Hakkar, the dragons
    5712: 51, 5713: 51, 5714: 51, 5715: 52, 5716: 52, 5717: 52,  # its six trolls of the balcony
    11143: 60, 16102: 62,                       # Stratholme: Postmaster Malown, Sothos
}
LEVELS.update(CLASSIC)
RARES = {247032, 262716, 269111,       # Lyn the Ignored, Kroog, Gortek the Apprentice
         599, 596, 6231, 7057, 11467}   # Marisa du'Paige, Brainwashed Noble, Techbot, Digmaster, Tsu'zee
NAMES = {253214: "Izha'Rel and Tor'Rel",  # ATT: Ravasaur Hunters
         249790: "Bandalar", 250077: "Kathris the Haunted", 259905: "Ravus and Darlissa",  # Wowhead: "Bandalar, Summit Guardian", "Kathris"
         263564: "Time-Lost Battalion",   # ATT: its Controller
         14322: "Stomper Kreeg", 16102: "Jarien and Sothos", 9039: "The Seven"}
SKIP = {262688}                         # the second Ravasaur Hunter of that encounter
# Bosses and rares the game shows that neither Wowhead's zone page nor ATT lists:
# dungeon -> [(npc, name, rare)], placed after the others.
TROLL_LOOT = [10783, 10784, 10785, 10786, 10787, 10788]
EXTRA = {
    "KROLDOK": [(262716, "Kroog", True)],
    # Ravus and Darlissa, Del'lynar and Sonya stand behind the Watchers' door of Barrow Deeps:
    # AllTheThings lacked them until 2026-12-30, so they stay here for a walk without them, with
    # their models from the snapshot (merge_raids.py, merge_npcs.py) and loot from wowtbc.gg's too.
    # Umbrinoth, the hidden ninth (found 2026-12-16): a pit lord behind a door that Sonya opens
    # once a resurrection spell is cast on her corpse; his model from Wowhead (2026-12-17).
    "BARROW": [(259905, "Ravus and Darlissa", False), (259911, "Del'lynar Songwood", False),
               (278397, "Sonya Darkhallow", False), (259913, "Umbrinoth", False)],
    "BLACKMAW": [(269111, "Gortek the Apprentice", True)],
    # The trolls of the balcony: one loot table for all six (the Atal'ai greens), no source lists them.
    "ST": [(npc, name, False, TROLL_LOOT) for npc, name in (
        (5713, "Gasher"), (5715, "Hukku"), (5714, "Loro"), (5717, "Mijan"), (5712, "Zolo"), (5716, "Zul'Lor"))],
}
# A boss AllTheThings names by another npc id than the journal: ATT's id -> ours (Sonya Darkhallow).
ATT_SAME = {259912: 278397}
# The abilities of an EXTRA boss whose Wowhead page lists none yet: npc -> [[spell id, name]].
# Umbrinoth's are the spells Wowhead's news of 2026-12-16 names with their ids (Icy Veins agrees).
HAND_ABILITIES = {
    259913: [[1295687, "Infernal Slash"], [1296016, "Marks of the Legion"], [1295704, "Mark of Doom"],
             [1295767, "Mark of Chaos"], [1295984, "Nether Tear"], [1295719, "Rain of Chaos"],
             [1289125, "Berserk"]],
}
# Bosses fought as one that the list shows as one entry (owner, 2026-12-01): dungeon ->
# [(main npc, the other npc)]. The entry has both names and both loot tables as one; D.also
# keeps the other npc, so its kill and its Real still count.
MERGE = {
    # Verek is Warder Stilgiss's hound: they guard the Vault's door together (owner's question of
    # 2026-12-02: Verek had no pin, since the map's one spot is both of them)
    "BRD": [(9041, 9042)],
    "ST": [(5721, 5720), (5722, 5719),   # Dreamscythe and Weaver, Hazzas and Morphaz
           # one fight: the Shade is called, the Spawns come, the Avatar is the boss (a third
           # value names the entry and keeps the main boss's level)
           (8443, 8440, "Avatar of Hakkar"), (8443, 5708, "Avatar of Hakkar")],
    # Hyjal Summit (Wowhead's WoW Forever NPC pages, 2026-12-11): Vaelorian leads the Time-Lost
    # Battalion, whose Controller holds part of its loot and whose second is Basaltus (ATT's fight
    # of 2026-12-30; he stood among the Council until then); Valdrus Blackthorne rides with the Wild
    # King and holds the tier 1 chest tokens; the Council of Thorns is four elders, Lady Starsong
    # among them (she shares Rootbinder's Boots with Elder Sendariel), and Mave Whisperwind (Wowhead's
    # zone page, 2026-12-22).
    "HYJAL": [(250081, 263564, "Time-Lost Battalion"), (250081, 250080, "Time-Lost Battalion"),
              (256409, 250079, "The Wild King"), (250082, 250084, "Council of Thorns"),
              (250082, 250083, "Council of Thorns"), (250082, 250085, "Council of Thorns")],
}
# A boss fought with a partner that has no page of its own in the snapshot (owner's report of
# 2026-12-04: Jarien died last, so her corpse held the loot, and the entry, named by Sothos only,
# never counted the kill): dungeon -> [(main npc, the partner, its level, its name)]. D.also
# keeps the partner like a MERGE's other npc, so its kill, its loot and its Real count.
PARTNERS = {
    "STRATL": [(16102, 16101, 62, "Jarien")],
}
# A boss without a model in the data borrows one until Wowhead's is read (owner, 2026-12-01: one
# troll's model for all of them): npc -> display id.
MODELS = {10184: 8570}   # Onyxia: the classic model, which Wowhead's snapshot has no page for
# Small bosses the list folds into one row with a strip of faces (owner, 2026-12-01):
# dungeon -> [(group key (a GROUP_<KEY> text of the addon), npc ids in the row's order, reals)].
# reals: -1 each boss gives its own Real, 1 the whole group gives one, 0 none.
GROUPS = {
    "BRD": [("LAW", [9031, 9029, 9027, 9028, 9032, 9030], 0)],   # no Real: Method lists the six at 0
    "SCHOLO": [("VIEWING", [10502, 10504, 10507, 10901, 11261, 10505], -1)],
    "ST": [("DEFENDERS", [5713, 5715, 5714, 5717, 5712, 5716], 0)],
}
# Groups whose bosses share one loot pool (owner, 2026-12-01; Wowhead shows the same set pieces
# and relics on Scholomance's six): an item at least two of them drop shows on every one, with
# the best chance seen; an item only one drops (its dungeon set piece) stays its own.
POOL = {"VIEWING"}
# Chests whose loot the journal shows apart, read from AllTheThings' o(<object>) by object id:
# dungeon -> ((key, object id),). The key names the chest in Locales.lua (CHEST_<KEY>, and
# CHEST_<KEY>_D how to open it). The Gordok Tribute of Dire Maul North comes after King Gordok
# when the other bosses of the wing stay alive.
CHESTS = {"DMN": (("GORDOK", 179564),)}
# A boss whose Wowhead page also lists world drops (owner, 2026-12-16: Onyxia's blue and green
# items fall from her as from any rare mob, they are not her loot): npc -> the items below epic
# that are really hers. Only epics and these show (D.only keeps the player's own loot notes out too).
OWN_LOOT = {
    10184: (17966, 17965),       # Onyxia: Onyxia Hide Backpack, Yellow Sack of Gems
}
OWN_QUALITY = 4
# One item with a copy per faction: item -> side. Only the player's side's shows (D.side).
SIDE_ITEMS = {18422: "H", 18423: "A"}   # Head of Onyxia
# Bosses off the way (owner, 2026-12-01): summoned for a quest, rarely killed on a normal run.
# npc -> (kind, detail): SET a Tier 0.5 summon (a Brazier of Beckoning, the Banner of Provocation),
# CLASS a class quest's boss (detail: the class), SMITH summoned from Blacksmithing Plans, QUEST
# another quest's summon. Their row says why (D.off); they count in no progress and no Real.
# Source: AllTheThings' notes on each (summoned with the brazier, the Divination Scryer, ...).
OFF_ROUTE = {
    16059: ("SET", ""),          # Theldren (Blackrock Depths, the Banner of Provocation)
    16080: ("SET", ""),          # Mor Grayhoof (Blackrock Spire)
    16042: ("SET", ""),          # Lord Valthalak (Blackrock Spire)
    16097: ("SET", ""),          # Isalien (Dire Maul East)
    16102: ("SET", ""),          # Jarien and Sothos (Stratholme)
    16118: ("SET", ""),          # Kormok (Scholomance)
    14516: ("CLASS", "PALADIN"), # Death Knight Darkreaver (Scholomance, the paladin's charger)
    14506: ("CLASS", "WARLOCK"), # Lord Hel'nurath (Dire Maul West, the warlock's dreadsteed)
    11120: ("SMITH", ""),        # Crimson Hammersmith (Stratholme)
    11121: ("SMITH", ""),        # Black Guard Swordsmith (Stratholme)
    12876: ("QUEST", ""),        # Baron Aquanis (Blackfathom Deeps, Amongst the Ruins, Horde)
}
# The order a group meets the bosses where AllTheThings' walk has it wrong, as the owner plays it
# (2026-12-01): dungeon -> npc ids, first met first; build_maps.py numbers the map's stops by it too.
ORDER = {
    # Withermaw, Impaan, Bonesnout, the Unbound Spirit, Bloodmane, the Behemoth, then Gortek and
    # Varrox Bleakhoof last, on the lowest floor
    "BLACKMAW": [247195, 247206, 247198, 247231, 247209, 247207, 269111, 247234],
    # Sunken Temple: the six trolls of the balcony first (they open the way), Atal'alarion in
    # the pit, Ogom and Jammal'an, the two dragon pairs that come into the pit when he dies,
    # then the Avatar's event and Eranikus
    "ST": [5713, 5715, 5714, 5717, 5712, 5716, 8580, 5711, 5710, 5721, 5722, 8443, 5709],
    # The raids' order comes from QUARTERS below; the bosses AllTheThings lacks come from EXTRA.
}
# The parts of a raid whose bosses stand in different places (owner, 2026-12-11): raid ->
# [(part key (a WING_<KEY> text of the addon), npc ids in the order a group meets them)]. The
# boss list shows a header per part, in this order, which is also the bosses' order.
# Hyjal Summit (Warcraft Tavern's WoW Forever guide, the owner's Warcraft Logs of the first
# clear, ForeverDungeonRoutes 1.7.0's rooms): Bandalar guards the Rootspire, three wings of three
# bosses branch off it in any order, their end opens the ramp beneath Bandalar to the Emerald
# Antechamber (Council, Nythus), and the Wild King waits on the Dreambound Pinnacle.
# The Barrow Deeps (ForeverDungeonRoutes 1.7.0's rooms and notes, Wowhead's NPC spots, the owner's
# Warcraft Logs): Chillhowl and Amethrax in the Shimmering Cavern, Well of Sorrow and Khalith
# (Silken Hollow) in the Fungi Forest, Elder Tangleclaw in the Blackmaw Den, and the last three
# in the Vor'danaar Prison behind the Brooch of the Wardens. Part names are the game's subzones.
QUARTERS = {
    "HYJAL": [("HY_ROOTSPIRE", [249790]),
              ("HY_UNDERGROVE", [250070, 250075, 250077]),
              ("HY_LABYRINTH", [250076, 250081, 257638]),
              ("HY_PEAKS", [249787, 253861, 250074]),
              ("HY_ANTECHAMBER", [250082, 250078]),
              ("HY_PINNACLE", [256409])],
    "BARROW": [("BD_SHIMMER", [259867, 259907]),
               ("BD_FUNGI", [259866, 259902]),
               ("BD_BLACKMAW", [259904]),
               ("BD_PRISON", [259911, 259905, 278397, 259913])],
}
for _raid, _parts in QUARTERS.items():
    ORDER[_raid] = [npc for _, npcs in _parts for npc in npcs]
QUARTER_OF = {raid: {npc: part for part, npcs in parts for npc in npcs} for raid, parts in QUARTERS.items()}


def by_order(key, rows, npc_of):
    """rows in ORDER[key], the ones it does not name after them as they were"""
    order = ORDER.get(key)
    if not order:
        return rows
    return sorted(rows, key=lambda r: (order.index(npc_of(r)) if npc_of(r) in order else len(order), rows.index(r)))


MAX_DROPS = 30        # per boss, best first
MAX_SPELLS = 6


def lua_str(s):
    s = str(s or "")
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", " ") + '"'


def pct_of(d):
    pct = d.get("pct")
    if pct is None and d.get("outof"):
        pct = 100.0 * max(d.get("count") or 0, 0) / d["outof"]   # -1: Wowhead gives no count
    return float(pct or 0)


def own_drop(d, own):
    """A drop that tells a boss from the mobs around it: its quest item or a zone drop."""
    if d.get("outof") is not None and d["outof"] < MIN_OUTOF:
        return False
    if pct_of(d) < MIN_PCT:
        return False
    if d.get("class") == QUEST_CLASS:
        return True
    return as_int(d.get("id")) in own and (d.get("quality") or 0) >= MIN_QUALITY


def keep_drop(d, own):
    """A drop the journal lists: no white quest items (every boss has the same ones)."""
    return own_drop(d, own) and (d.get("quality") or 0) >= MIN_QUALITY


def is_boss(b, own):
    if as_int(b.get("id")) in NOT_BOSSES:
        return False
    if b.get("classification") == BOSS_RANK:
        return True
    return any(own_drop(d, own) and pct_of(d) >= BOSS_PCT for d in b.get("drops") or [])


def spells_of(b):
    """The boss's abilities, one per name (Wowhead lists every rank), without the common ones."""
    out, names = [], set()
    for a in b.get("abilities") or []:
        sid = as_int(a[0] if isinstance(a, list) else a)
        name = str(a[1]).strip().lower() if isinstance(a, list) and len(a) > 1 else str(sid)
        if sid <= 0 or sid in COMMON_SPELLS or name in COMMON_NAMES or name in names:
            continue
        names.add(name)
        out.append(sid)
    return out[:MAX_SPELLS]


def read_walk(att_root):
    """Dungeon key -> att.walk of its AllTheThings file; saved to att-walk.json when read anew."""
    if att_root:
        folder = os.path.join(att_root, ".contrib", ".db", "forever", "dungeons & raids")
        walk = {}
        for key, name in sorted(ATT_FILES.items()):
            path = os.path.join(folder, name + ".lua")
            if os.path.exists(path):
                walk[key] = att.walk(path)
            else:
                print("no AllTheThings file for %s: %s" % (key, path))
        with open(WALK, "w", encoding="utf-8", newline="\n") as f:
            json.dump(walk, f, separators=(",", ":"), sort_keys=True)
            f.write("\n")
        return walk
    if os.path.exists(WALK):
        with open(WALK, encoding="utf-8") as f:
            return json.load(f)
    return {}


def level(v, npc=0):
    v = as_int(v)
    if v <= 0:
        return LEVELS.get(as_int(npc), 0)
    return 0 if v >= SKULL else v




def wowtbc_loot():
    """(loot, zone, quality) of the wowtbc.gg snapshot; only items WoW Forever gives."""
    try:
        with open(WOWTBC, encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        return {}, {}, {}
    loot, zone, quality = {}, {}, {}
    for key, bosses in (data.get("loot") or {}).items():
        for npc, ids in bosses.items():
            ids = [as_int(i) for i in ids if items_check.given(as_int(i))]
            loot.setdefault(key, {})[str(as_int(npc))] = ids
            quality.update((i, 4) for i in ids)
    for key, ids in (data.get("zone") or {}).items():
        ids = [as_int(i) for i in ids if items_check.given(as_int(i))]
        zone[key] = ids
        quality.update((i, 4) for i in ids)
    return loot, zone, quality


WT_LOOT, WT_ZONE, WT_QUALITY = wowtbc_loot()


def att_boss(npc, name, loot, rare):
    """A boss known only from ATT: its loot without a chance (quality 0: the game says)."""
    return {"id": npc, "name": NAMES.get(npc, name), "classification": BOSS_RANK, "rare": rare,
            "att": [{"id": i, "quality": WT_QUALITY.get(i, 0), "pct": 0} for i in loot]}


def boss_row(b, rare, own, wing="", att_items=()):
    if "att" in b:
        drops = b["att"][:MAX_DROPS]
    else:
        drops = sorted((d for d in b.get("drops") or [] if as_int(d.get("id")) > 0 and keep_drop(d, own)),
                       key=lambda d: (-(d.get("quality") or 0), -pct_of(d), as_int(d["id"])))[:MAX_DROPS]
    # What AllTheThings lists for the boss always shows: with Wowhead's chance when its page has
    # the item (also a rare one), else without a chance (quality 0: the game says what it is).
    got = {as_int(d["id"]) for d in drops}
    raw = {as_int(d.get("id")): d for d in b.get("drops") or []}
    extra = []
    for i in att_items:
        i = as_int(i)
        if i <= 0 or i in got:
            continue
        got.add(i)
        d = raw.get(i)
        if d is not None and (d.get("quality") or 0) < MIN_QUALITY:
            continue   # a white item: no boss lists one
        if d is not None and (d.get("outof") or 0) >= MIN_OUTOF:
            extra.append({"id": i, "quality": d.get("quality") or 0, "pct": pct_of(d)})
        else:
            extra.append({"id": i, "quality": (d.get("quality") or 0) if d else WT_QUALITY.get(i, 0), "pct": 0})
    hers = OWN_LOOT.get(as_int(b["id"]))
    if hers is not None:
        drops = [d for d in drops if (d.get("quality") or 0) >= OWN_QUALITY or as_int(d["id"]) in hers]
        extra = [d for d in extra if (d.get("quality") or 0) >= OWN_QUALITY or d["id"] in hers]
    if extra:
        drops = sorted(drops + extra, key=lambda d: (-(d.get("quality") or 0), -pct_of(d), as_int(d["id"])))
    loot = ",".join("{%d,%d,%s}" % (as_int(d["id"]), as_int(d.get("quality")),
                                    ("%.1f" % pct_of(d)).rstrip("0").rstrip("."))
                    for d in drops)
    spells = ",".join(str(s) for s in spells_of(b))
    return "{%d,%s,%s,%d,%d,%d,%d,{%s},{%s},%s}" % (
        as_int(b["id"]), lua_str(NAMES.get(as_int(b["id"]), b.get("name"))), lua_str(b.get("tag")),
        level(b.get("minLevel"), b["id"]), level(b.get("maxLevel"), b["id"]), as_int(b.get("displayId")) or MODELS.get(as_int(b["id"]), 0), 1 if rare else (2 if as_int(b["id"]) in OFF_ROUTE else 0), spells, loot, lua_str(wing))


def att_own_ids(w):
    """An instance's walk with the bosses under the ids the journal has them by (ATT_SAME)."""
    def own(npc):
        return ATT_SAME.get(as_int(npc), as_int(npc))
    return dict(w, order=[[own(npc), wing] for npc, wing in w.get("order") or []],
                names={str(own(k)): v for k, v in (w.get("names") or {}).items()},
                loot={str(own(k)): v for k, v in (w.get("loot") or {}).items()})


def build(snapshot, walk=None):
    walk = walk or {}
    known = [d[0] for d in DUNGEONS]
    data = snapshot.get("dungeons") or {}
    lines = [
        "-- Generated by tools/dungeonprep/build_journal.py from a Wowhead snapshot. Do not edit.",
        "local _, ns = ...",
        "local D = ns.Data",
        "-- D.boss[dungeon] = { { npc, name, tag, min level, max level, display id, rare (1),",
        "--   { ability spell ids }, { { item, quality, drop chance in percent } }, wing } }: the bosses",
        "--   in the order a group meets them, then the rares; rare (1) is 2 for a boss off the way (D.off).",
        "D.boss = {",
    ]
    missing, walked, zones, also, chests = [], [], [], [], []
    for key in known:
        # A wing of WINGS reads its instance's page and ATT file and keeps its own bosses.
        d = data.get(inst(key)) or {}
        own = {as_int(z.get("id")) for z in d.get("zoneDrops") or []}
        w = att_own_ids(walk.get(inst(key)) or {})
        place = {npc: (n, wing) for n, (npc, wing) in enumerate(w.get("order") or [])}
        bosses = [b for b in d.get("bosses") or [] if as_int(b.get("id")) > 0 and is_boss(b, own)
                  and as_int(b.get("id")) not in SKIP]
        # Where ATT knows the instance, an elite it does not list is an ordinary mob with a good
        # drop, not a boss: its drops go to the zone's.
        if place:
            bosses = [b for b in bosses if b.get("classification") == BOSS_RANK or as_int(b.get("id")) in place]
        # One boss can come twice under two ids (an old and a Forever copy): keep the one with loot.
        by_name = {}
        for b in bosses:
            name = b.get("name")
            if name not in by_name or len(b.get("drops") or []) > len(by_name[name].get("drops") or []):
                by_name[name] = b
        bosses = [b for b in bosses if by_name[b.get("name")] is b]
        def by_walk(b):
            n = place.get(as_int(b.get("id")), (len(place), ""))[0]
            return (n, as_int(b.get("minLevel")), as_int(b.get("maxLevel")))

        def wing_of(b):
            if key in QUARTER_OF:
                return QUARTER_OF[key].get(as_int(b.get("id")), "")
            return place.get(as_int(b.get("id")), (0, ""))[1]

        bosses.sort(key=by_walk)
        rares = sorted((b for b in d.get("rares") or []
                        if as_int(b.get("id")) > 0 and as_int(b.get("id")) not in NOT_BOSSES), key=by_walk)
        # The bosses of the ATT order the snapshot lacks (all of them for a dungeon Wowhead's
        # zone page had no NPC of); elsewhere only those the game showed with a level, so
        # trash in the order stays out.
        alone = not (bosses or rares)
        snap = {as_int(b.get("id")): b for b in (d.get("bosses") or []) + (d.get("rares") or [])}
        have = {as_int(b.get("id")) for b in bosses + rares}
        seen_names = {NAMES.get(as_int(b.get("id")), b.get("name")) for b in bosses + rares}
        names, att_loot = w.get("names") or {}, dict(w.get("loot") or {})
        for npc, ids in (WT_LOOT.get(key) or {}).items():
            att_loot[npc] = list(att_loot.get(npc) or []) + [i for i in ids if i not in (att_loot.get(npc) or [])]
        for npc, _ in w.get("order") or []:
            if npc in have or npc in SKIP or npc in NOT_BOSSES:
                continue
            if alone or npc in LEVELS:
                b = att_boss(npc, names.get(str(npc)) or str(npc), att_loot.get(str(npc)) or [], npc in RARES)
                # Wowhead knows it, though not as a boss: its model, abilities and chances.
                if npc in snap:
                    w_b = dict(snap[npc], rare=npc in RARES)
                    if any(keep_drop(x, own) for x in w_b.get("drops") or []):
                        b = w_b
                    else:
                        # its items were seen in too few kills for a chance, but their quality is known
                        q = {as_int(x.get("id")): as_int(x.get("quality")) for x in w_b.get("drops") or []}
                        b = dict(w_b, att=[dict(x, quality=x["quality"] or q.get(x["id"], 0)) for x in b["att"]])
                # a boss ATT came to know after we named its abilities by hand (Umbrinoth)
                if not b.get("abilities") and npc in HAND_ABILITIES:
                    b["abilities"] = HAND_ABILITIES[npc]
                if b["name"] in seen_names:
                    continue
                seen_names.add(b["name"])
                (rares if npc in RARES else bosses).append(b)
                have.add(npc)
        for row in EXTRA.get(key) or []:
            npc, name, rare = row[:3]
            if npc not in have:
                b = att_boss(npc, name, [], rare)
                # its model from its Wowhead page, merged into the snapshot (merge_npcs.py)
                if npc in snap:
                    b["displayId"] = snap[npc].get("displayId")
                if npc in HAND_ABILITIES:
                    b["abilities"] = HAND_ABILITIES[npc]
                # loot named by hand: uncommon gear, no chance known
                zq = {as_int(z.get("id")): as_int(z.get("quality")) for z in d.get("zoneDrops") or []}
                b["att"] = [{"id": i, "quality": zq.get(i) or MIN_QUALITY, "pct": 0} for i in (row[3] if len(row) > 3 else [])]
                b["hand"] = True
                (rares if rare else bosses).append(b)
        # Two bosses shown as one entry: both names, the loot of both, the levels of both.
        for main, other, *named in MERGE.get(key) or []:
            a = next((b for b in bosses if as_int(b.get("id")) == main), None)
            o = next((b for b in bosses if as_int(b.get("id")) == other), None)
            if not (a and o):
                print("%s: cannot merge %d and %d" % (key, main, other))
                continue
            lv = [level(x.get("minLevel"), x["id"]) for x in (a, o)] + [level(x.get("maxLevel"), x["id"]) for x in (a, o)]
            best = {}
            for x in (a.get("drops") or []) + (o.get("drops") or []):
                i = as_int(x.get("id"))
                if i not in best or pct_of(x) > pct_of(best[i]):
                    best[i] = x
            m = dict(a, name="%s and %s" % (NAMES.get(main, a.get("name")), NAMES.get(other, o.get("name"))),
                     minLevel=min(v for v in lv if v > 0), maxLevel=max(lv), drops=list(best.values()))
            if named:
                m.update(name=named[0], minLevel=a.get("minLevel"), maxLevel=a.get("maxLevel"),
                         abilities=(a.get("abilities") or []) + (o.get("abilities") or []))
            if "att" in a or "att" in o:
                m["att"] = (a.get("att") or []) + [x for x in o.get("att") or [] if x not in (a.get("att") or [])]
            if named and "att" in m:  # the chances Wowhead has for either of them
                m["att"] = [dict(x, quality=best[as_int(x["id"])].get("quality") or x["quality"], pct=pct_of(best[as_int(x["id"])]))
                            if as_int(x["id"]) in best else x for x in m["att"]]
                # an item Wowhead names white is no boss loot (the Essence of Hakkar)
                m["att"] = [x for x in m["att"] if not 0 < (x.get("quality") or 0) < MIN_QUALITY]
            att_loot[str(main)] = (att_loot.get(str(main)) or []) + (att_loot.get(str(other)) or [])
            also.append((key, main, other, max(level(o.get("minLevel"), other), level(o.get("maxLevel"), other)),
                         NAMES.get(other, o.get("name"))))
            bosses = [m if b is a else b for b in bosses if b is not o]
        for main, other, lv, name in PARTNERS.get(key) or []:
            if not any(as_int(b.get("id")) == main for b in bosses):
                print("%s: no boss %d for the partner %d" % (key, main, other))
                continue
            also.append((key, main, other, lv, name))
        for g, ids, _reals in GROUPS.get(key) or []:
            if g not in POOL:
                continue
            members = [b for b in bosses if as_int(b.get("id")) in ids]
            seen, best = {}, {}
            for b in members:
                for x in b.get("drops") or []:
                    i = as_int(x.get("id"))
                    if i > 0 and keep_drop(x, own):
                        seen[i] = seen.get(i, 0) + 1
                        if i not in best or pct_of(x) > pct_of(best[i]):
                            best[i] = x
            pool = [best[i] for i in best if seen[i] > 1]
            for b in members:
                # its own chance of a pool item counts when the journal keeps it, else the best one
                own_kept = [x for x in b.get("drops") or [] if as_int(x.get("id")) not in best or keep_drop(x, own)]
                has = {as_int(x.get("id")) for x in own_kept}
                b["drops"] = own_kept + [x for x in pool if as_int(x["id"]) not in has]
        bosses.sort(key=by_walk)
        rares.sort(key=by_walk)
        bosses = by_order(key, bosses, lambda b: as_int(b.get("id")))
        rares = by_order(key, rares, lambda b: as_int(b.get("id")))
        every = bosses + rares  # the whole instance's, for the zone drops
        if key in WINGS:
            bosses = [b for b in bosses if wing_of(b) in ("", WINGS[key][1])]
            rares = [b for b in rares if wing_of(b) in ("", WINGS[key][1])]
        def att_of(b):
            items = list(att_loot.get(str(as_int(b.get("id")))) or [])
            # A raid boss is killed too seldom for a chance yet: every item of the raid's own
            # that its page lists shows, without a chance until MIN_OUTOF kills.
            if key in RAIDS:
                items += [as_int(d.get("id")) for d in b.get("drops") or [] if as_int(d.get("id")) in own]
            return items
        rows = [boss_row(b, False, own, wing_of(b), att_of(b)) for b in bosses]
        rows += [boss_row(b, True, own, wing_of(b), att_of(b)) for b in rares]
        if not rows:
            missing.append(key)
            continue
        if bosses and all(as_int(b.get("id")) in place or as_int(b.get("id")) in (ORDER.get(key) or ()) for b in bosses):
            walked.append(key)
        elif place:
            print("%s: not in the AllTheThings order: %s" % (key, ", ".join(
                str(b.get("name")) for b in bosses
                if as_int(b.get("id")) not in place and as_int(b.get("id")) not in (ORDER.get(key) or ()))))
        # What the ordinary mobs drop: zone drops no boss or rare has.
        listed = set()
        for b in every:
            listed.update(as_int(x.get("id")) for x in b.get("drops") or [] if keep_drop(x, own))
            listed.update(as_int(x.get("id")) for x in b.get("att") or [])
            listed.update(as_int(i) for i in att_loot.get(str(as_int(b.get("id")))) or [])
            if key in RAIDS:   # a raid boss's own drops, also those seen in too few kills
                listed.update(as_int(x.get("id")) for x in b.get("drops") or [])
        # A chest's loot is no mobs' drop, in any wing of its instance.
        quality = {as_int(z.get("id")): as_int(z.get("quality")) for z in d.get("zoneDrops") or []}
        got_chests = []
        for ckey, chest_list in CHESTS.items():
            if inst(ckey) != inst(key):
                continue
            for name, obj in chest_list:
                items = (w.get("chests") or {}).get(str(obj)) or []
                listed.update(items)
                if ckey != key:
                    continue
                if not items:
                    print("%s: no AllTheThings loot for the chest %s (%d)" % (key, name, obj))
                    continue
                got_chests.append("{%s,%d,{%s}}" % (lua_str(name), obj, ",".join(
                    "{%d,%d}" % (i, quality.get(i, 0)) for i in items)))
        if got_chests:
            chests.append("%s = {%s}," % (key, ",".join(got_chests)))
        named = {as_int(b.get("id")) for b in every if not b.get("hand")}
        zone, got = [], set()
        for z in d.get("zoneDrops") or []:
            zid = as_int(z.get("id"))
            if (zid > 0 and zid not in listed and zid not in got and as_int(z.get("npcId")) not in named
                    and (z.get("quality") or 0) >= MIN_QUALITY and z.get("class") != QUEST_CLASS):
                got.add(zid)
                zone.append((zid, as_int(z.get("quality"))))
        for zid in list(w.get("zone") or []) + (WT_ZONE.get(key) or []):
            if zid not in listed and zid not in got:
                got.add(zid)
                zone.append((zid, WT_QUALITY.get(zid, 0)))
        if zone:
            zones.append("%s = {%s}," % (key, ",".join("{%d,%d}" % z for z in zone)))
        lines.append("%s = {" % key)
        lines.extend(r + "," for r in rows)
        lines.append("},")
    lines.append("}")
    lines.append("-- The dungeons whose bosses are all in the order a group meets them.")
    lines.append("D.walk = {%s}" % ",".join("%s=true" % k for k in walked))
    lines.append("-- D.also[npc of a merged entry] = { { the other npc, its level, its name } }.")
    lines.append("D.also = {")
    mains = []
    for _, main, _o, _l, _n in also:
        if main not in mains:
            mains.append(main)
    for main in mains:
        lines.append("[%d] = {%s}," % (main, ",".join(
            "{%d,%d,%s}" % (other, lv, lua_str(name)) for _, m, other, lv, name in also if m == main)))
    lines.append("}")
    lines.append("-- D.group[dungeon] = { { key, { npc ids }, reals } }: small bosses shown as one row;")
    lines.append("--   reals -1 = each gives its Real, 1 = one for the group, 0 = none.")
    lines.append("D.group = {")
    for key in known:
        if GROUPS.get(key):
            lines.append("%s = {%s}," % (key, ",".join(
                "{%s,{%s},%d}" % (lua_str(g), ",".join(str(n) for n in ids), reals) for g, ids, reals in GROUPS[key])))
    lines.append("}")
    lines.append("-- D.off[npc] = { kind, detail }: a boss off the way (rare flag 2), summoned for a quest.")
    lines.append("D.off = {")
    for npc, (kind, detail) in sorted(OFF_ROUTE.items()):
        lines.append("[%d] = {%s,%s}," % (npc, lua_str(kind), lua_str(detail)))
    lines.append("}")
    lines.append("-- D.only[npc] = true: a boss whose loot is only what the table lists (its page has world drops too).")
    lines.append("D.only = {%s}" % ",".join("[%d]=true" % n for n in sorted(OWN_LOOT)))
    lines.append("-- D.side[item] = side: one item with a copy per faction; only the player's side's shows.")
    lines.append("D.side = {%s}" % ",".join("[%d]=%s" % (i, lua_str(v)) for i, v in sorted(SIDE_ITEMS.items())))
    lines.append("-- D.zone[dungeon] = { { item, quality } }: what the ordinary mobs drop; quality 0 = ask the game.")
    lines.append("D.zone = {")
    lines.extend(zones)
    lines.append("}")
    lines.append("-- D.chest[dungeon] = { { key, object id, { { item, quality } } } }: a chest's loot, shown apart")
    lines.append("--   (CHEST_<key> names it); quality 0 = ask the game.")
    lines.append("D.chest = {")
    lines.extend(chests)
    lines.append("}")
    lines.extend(health_lines(data, lines))
    lines.extend(type_lines(data, lines))
    unknown = sorted(set(data) - {inst(k) for k in known})
    return "\n".join(lines) + "\n", missing, unknown


def shown_npcs(lines):
    """Every npc of D.boss and D.also written above."""
    body = "\n".join(lines)
    start = body.index("D.boss = {")
    shown = {int(m.group(1)) for m in re.finditer(r"^\{(\d+),", body[start:body.index("\nD.walk", start)], re.M)}
    if "D.also = {" in body:
        at = body.index("D.also = {")
        shown |= {int(n) for n in re.findall(r"\{(\d+),\d+,\"", body[at:body.index("\n}", at)])}
    return shown


def type_lines(data, lines):
    """D.ctype[npc] = Wowhead's creature type id of each boss written above: the snapshot's `type`,
    else wowhead-creature-types.json. 10 (not specified) is left out, since the page shows nothing then."""
    shown = shown_npcs(lines)
    got = {}
    if os.path.exists(CREATURE_TYPES):
        with open(CREATURE_TYPES, encoding="utf-8") as f:
            for npc, t in (json.load(f).get("types") or {}).items():
                got[as_int(npc)] = as_int(t)
    for d in data.values():
        for b in (d.get("bosses") or []) + (d.get("rares") or []):
            if as_int(b.get("type")) > 0:
                got[as_int(b.get("id"))] = as_int(b.get("type"))
    out = ["-- D.ctype[npc] = the boss's creature type, Wowhead's id (1 Beast, 2 Dragonkin, 3 Demon, 4 Elemental,",
           "--   5 Giant, 6 Undead, 7 Humanoid, 8 Critter, 9 Mechanical, 11 Totem, 13 Gas Cloud, 15 Aberration).",
           "D.ctype = {"]
    out.extend("[%d] = %d," % (npc, got[npc]) for npc in sorted(got) if npc in shown and 0 < got[npc] != 10)
    out.append("}")
    return out


def health_lines(data, lines):
    """D.health[npc] = { health, source [, raid size, kills, note] } for the bosses written above:
    "w" Wowhead's Quick Facts health (the weekly NPC read keeps it in the snapshot), "l" the damage
    the boss took in a kill on Warcraft Logs (boss-health-logs.json), which wins, less `cut` percent
    when a hotfix lowered the boss's health after the logs were made (the sixth value names it)."""
    shown = set()
    body = "\n".join(lines)
    start = body.index("D.boss = {")
    for m in re.finditer(r"^\{(\d+),", body[start:body.index("\nD.walk", start)], re.M):
        shown.add(int(m.group(1)))
    got = {}
    for d in data.values():
        for b in (d.get("bosses") or []) + (d.get("rares") or []):
            npc, hp = as_int(b.get("id")), as_int(b.get("health"))
            if npc in shown and hp > 0:
                got[npc] = "{%d,%s}" % (hp, lua_str("w"))
    if os.path.exists(HEALTH_LOGS):
        with open(HEALTH_LOGS, encoding="utf-8") as f:
            logs = json.load(f).get("npcs") or {}
        for npc, row in logs.items():
            npc, hp, cut = as_int(npc), as_int(row.get("health")), as_int(row.get("cut"))
            if npc in shown and hp > 0:
                note = row.get("note")
                if 0 < cut < 100:
                    hp = int(round(hp * (100 - cut) / 100.0))
                tail = ("," + (lua_str(note) if note else "nil")) if (note or cut) else ""
                if 0 < cut < 100:
                    tail += ",%d" % cut
                got[npc] = "{%d,%s,%d,%d%s}" % (hp, lua_str("l"), as_int(row.get("size")), as_int(row.get("kills")), tail)
    out = ["-- D.health[npc] = { health, source, raid size, kills, note, cut }: \"w\" Wowhead's WoW Forever page,",
           "--   \"l\" the damage the boss took in a kill on Warcraft Logs (an estimate; HP_NOTE_<note>),",
           "--   less cut percent when a hotfix lowered the health after the logs (HP_CUT)."]
    out.append("D.health = {")
    out.extend("[%d] = %s," % (npc, got[npc]) for npc in sorted(got))
    out.append("}")
    return out


def main(src, att_root=None):
    with open(src, encoding="utf-8") as f:
        snapshot = json.load(f)
    text, missing, unknown = build(snapshot, read_walk(att_root))
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(text)
    if missing:
        print("no bosses for: " + ", ".join(missing))
    if unknown:
        print("not a DungeonPrep dungeon, skipped: " + ", ".join(unknown))
    print("wrote " + os.path.relpath(OUT))
    import boss_names  # noqa: E402  (the names in every language follow the entries just written)
    boss_names.build()


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else SRC, sys.argv[2] if len(sys.argv) > 2 else None)
