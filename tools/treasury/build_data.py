"""Builds Gulli-Treasury/Data.lua: every profession recipe of WoW Forever with where it comes from
and the slot of what it makes, what each reputation gives at each standing, the rare and epic
gear that drops anywhere in the world, and what the Undermine Trader sells for Reals.

    python3 tools/treasury/build_data.py <AllTheThings checkout>

Inputs, all read as text and never run:

- Gulli-CraftProfit/Book.lua and Data.lua (written by tools/craftprofit/build_data.py, so run that
  first): the recipes WoW Forever gives with their skill levels and reagents, the trainer prices
  (`train`), the pattern sources (`src`) and where their vendors stand (`npc`);
- tools/craftprofit/wowhead-professions.json: the English recipe names (an enchant's slot is in its
  name) and the source codes of a recipe CraftProfit has no pattern source for;
- AllTheThings' WoW Forever data (MIT, https://github.com/ATTWoWAddon/AllTheThings,
  .contrib/.db/forever and .contrib/.db/shared/constants): the reputation a vendor item or a quest
  asks for (`minReputation`, `bubbleDownClassicRep`), its cost in a currency, the vendor and where
  it stands, and the client's Item table (.config/.wago/Item.*.csv) for an item's class and slot;
- the battleground files of the same data (pvp/battlegrounds): what each side's supply officer
  sells is a reward of that side's faction of the battleground. ATT names no standing there, so
  it comes from the client's ItemSearchName table (.config/.wago, MinReputation: Neutral is 3),
  else from tools/treasury/wowhead-officers.json (the vendor's own condition on Wowhead's WoW
  Forever page of the officer, read by the weekly Wowhead run through officers.py: WoW Forever
  keeps most of these standings on the vendor, not on the item), else it is 0: the data does not
  tell. Never the classic game's standings: WoW Forever changed some;
- the world drops file of the same data (world drops/world drops.lua): every weapon and piece of
  armour it lists that is rare or epic. The quality and the levels come from the client's
  ItemSearchName table, which has no jewelry or relics: those are in tools/treasury/world-items.json
  (taken once from the classic item table, which agrees with the client's on every world drop both
  have). An item neither has is left out and named when the generator runs. ATT's note
  "(does not currently load)" beside an item (most of the classic world epics) is about ATT's own
  item cache on the beta, not about the game: those items drop and sell at the auction, so they
  stay in, and only the note is cut from the name;
- the Undermine Trader's file of the same data (expansion features/undermine trader.lua): the
  currency (Tarnished Undermine Real), every item a vendor there sells for it (`tur(cost, i(id))`)
  and where that vendor stands. An item's quality, levels and classes come from the client's
  ItemSearchName table, else from ATT's export of the client's items (.config/exports/ItemDB.lua,
  which has the rings, trinkets and relics the table lacks); a relic with no class there takes
  the class of its kind (RELIC_CLASS);
- the Darkmoon Faire's file of the same data (holidays/darkmoon faire.lua): the four decks and
  their cards with the trinket each deck gives, what the vendors sell for Darkmoon Prize Tickets
  (the price) and for gold, and the goods the faire's folk take, each with the reputation its
  quest closes at (`maxReputation`). How many tickets a hand-in gives is not in that data: it is
  FAIR_TICKETS by tier, from the WoW Forever guides of Method and Warcraft Tavern, which agree.
  The faire stands at two sites (FAIR_SITES), so each row has its NPC at both.

Out comes ns.Data:

- slots: the slot keys, in window order; a row names its slot by its index there;
- lines: the professions (skill lines), in window order;
- recipes[skill line] = rows { spell, made item or 0, count, learn, yellow, grey, slot, kind, ref,
  reagent, n, ... }. kind is one of KINDS below; ref is the trainer's price in copper (trainer) or
  the pattern item (0 when there is none);
- pat[pattern item] = { "Vendor|side", ... }: who sells a pattern (side A, H or AH);
- factions = { { id, English name, side, group }, ... } in window order (group forever, classic
  or city);
- rep[faction id] = rows { item, standing 4..8, cost, currency id, npc key, kind, slot,
  skill line, recipe spell, required level, and for a quest's reward the quest (minus it: repeatable) and, when others give it too,
  { standing, quest, ... } of those }, lowest standing first and the items with standing 0
  (the data does not tell it) last. kind is one of ITEM_KINDS; the skill line and the spell are 0
  unless the item is a pattern of a recipe above; the level is 0 when the data has none;
- npc[key] = { name, map, x, y, side }: where a vendor stands. key is ATT's npc id, or the name for
  a CraftProfit vendor; map is a uiMapID, or minus an area id for a CraftProfit vendor;
- names[item] = English name of a reputation item or a world drop;
- fx[recipe spell] = the key of what an enchant gives (EFFECTS below), for its picture;
- vend[item] = true: a reagent of a recipe above that trade vendors sell without a limit (Craft
  Profit's `vend`), so its price is the vendor's, not the auction's;
- world = rows { item, quality 3 or 4, slot, item class, item subclass, item level, required
  level, tier 0 set or nothing }: the world drops, the highest level first. The class and
  subclass are the client's (2 a weapon, 4 armour), so the game itself names the type in the
  player's language. The tier 0 pieces that bind when equipped (belt, bracers, gloves; T0_SETS,
  from My BiS List's wowtbc.gg snapshot, which knows WoW Forever's binding) join them with the
  index of their set in t0.sets;
- t0 = { sets = { { English name, class id } }, drops = { [item] = { { area id, boss name or
  "" for the dungeon's ordinary enemies } } } }: where ATT's dungeon files (T0_DUNGEONS) have the
  tier 0 pieces drop;
- rdrop = { areas = { [area id] = English name }, drops = { [pattern item] = { { area id, boss
  name or "" } } } }: the patterns that drop in a WoW Forever raid (Dungeon Journal's loot
  snapshots, RAID_LOOT and RAID_WALK) and that no other source names; their recipes are drops;
- real = { cur = the currency's id, rows = { { item, cost, slot, item class, item subclass,
  quality, item level, required level, class mask, npc key }, ... } }: what is sold for Reals, in
  slot order and the dearest first. The class mask is the client's AllowableClass (bit class id
  - 1; 0: every class).

- pvp = { honor = the honor currency, rank = the rank of the weapons, marks = { the marks of honor:
  Alterac Valley, Arathi Basin, Warsong Gulch, Darkspear Islands }, seals = { { slot, seal item,
  rank, honor } }, sets = { { side, class id, rare set's English name, epic set's, { { slot,
  rare item, epic item, honor, mark item, marks } } } }, weapons = { { item, side, slot, item
  class, subclass, honor, mark item, marks, item level } }, rewards = { { rank, side, item, kind
  letter, honor, mark item, marks, copper } }, vendors = { A|H = { armor, weapon, acc, mount =
  npc key } } }: WoW Forever's Premier PvP gear (pvp/premier gear.lua). A rare piece asks for no
  rank; the seal of its slot (PVP_SEAL_RANK) turns it into the epic piece. ATT gives costs only on
  the Alliance half, so the Horde's come from it by slot or weapon inventory type, and the
  generator stops when two pieces of one slot differ. The rank rewards that are no set piece are
  PVP_REWARDS (the Forever PvP guides and ATT's vendor files), the vendors PVP_VENDORS.
  fair       { cur, faction, maps (the two sites' uiMapIDs), tiers (the reputation each tier of
             hand-ins closes at), rows = { { item, part (an index of FAIR_PARTS: deck, ticket,
             gold, turnin), cost in tickets, slot index, class, subclass, quality, item level,
             required level, npc at the first site, npc at the second, and by name: deck, cards,
             cap, quest, n, tier, give, ql, mats } } }: what the Darkmoon Faire gives.

A new faction needs nothing here when ATT lists it with a FACTION_ constant; one ATT names by a
bare id gets its name in NAMES. A new battleground needs nothing either when its file names its
two factions with their sides; its supply officers join OFFICERS in officers.py, so the weekly
Wowhead run reads their standings. A new slot gets its key in SLOTS (and its SLOT_<KEY> text in the
addon), a new kind of reputation item its letter in ITEM_KINDS, a new effect of an enchant its
words in EFFECTS (and its picture in the addon's ns.FX_ICON).
"""
import collections
import csv
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
OUT = os.path.join(ROOT, "Gulli-Treasury", "Data.lua")
BOOK = os.path.join(ROOT, "Gulli-CraftProfit", "Book.lua")
CP_DATA = os.path.join(ROOT, "Gulli-CraftProfit", "Data.lua")
WOWHEAD = os.path.join(HERE, "..", "craftprofit", "wowhead-professions.json")

LINES = (171, 164, 333, 202, 165, 197, 185, 129, 186)
SLOTS = ("head", "neck", "shoulder", "back", "chest", "wrist", "hands", "waist", "legs", "feet",
         "finger", "trinket", "weapon", "twohand", "offhand", "ranged", "ammo", "bag", "shirt",
         "use", "mat", "misc")
# Item.csv InventoryType -> slot key
INV = {1: "head", 2: "neck", 3: "shoulder", 4: "shirt", 5: "chest", 20: "chest", 6: "waist", 7: "legs",
       8: "feet", 9: "wrist", 10: "hands", 11: "finger", 12: "trinket", 16: "back", 13: "weapon",
       21: "weapon", 22: "weapon", 17: "twohand", 14: "offhand", 23: "offhand", 15: "ranged",
       25: "ranged", 26: "ranged", 28: "ranged", 18: "bag", 27: "bag", 24: "ammo", 19: "misc"}
# item class -> slot key, for what is not worn
CLASS_SLOT = {0: "use", 1: "bag", 5: "mat", 6: "ammo", 7: "mat", 11: "bag"}
# "Enchant <what> - ..." -> slot key
ENCHANT = (("2H Weapon", "twohand"), ("Two-Handed", "twohand"), ("Weapon", "weapon"), ("Chest", "chest"),
           ("Bracer", "wrist"), ("Gloves", "hands"), ("Boots", "feet"), ("Cloak", "back"),
           ("Shield", "offhand"), ("Off-Hand", "offhand"), ("Off Hand", "offhand"), ("Necklace", "neck"),
           ("Ring", "finger"), ("Helm", "head"), ("Shoulder", "shoulder"), ("Legs", "legs"), ("Belt", "waist"))
# "Enchant <what> - <effect>": words of the effect -> its key (the addon's ns.FX_ICON has a
# picture per key, since the game shows every enchant with the same one). The first match wins,
# so the longer words stand before the shorter ones; an effect no row knows has no key.
EFFECTS = (("winter", "frost"), ("fire resist", "fire_res"), ("frost resist", "frost_res"),
           ("nature resist", "nature_res"), ("shadow resist", "shadow_res"), ("resist", "resist"),
           ("fire power", "fire"), ("frost power", "frost"), ("shadow power", "shadow"), ("holy power", "holy"),
           ("arcane power", "arcane"), ("natural power", "nature"), ("healing", "healing"),
           ("spell power", "spell"), ("spellpower", "spell"), ("spellblast", "spell"), ("sorcerer", "spell"),
           ("mana", "mana"), ("wisdom", "mana"), ("agility", "agility"), ("stamina", "stamina"),
           ("strength", "strength"), ("intellect", "intellect"), ("spirit", "spirit"), ("stats", "stats"),
           ("crusader", "crusader"), ("fiery", "fiery"), ("icy", "icy"), ("lifesteal", "lifesteal"),
           ("unholy", "unholy"), ("slay", "slay"), ("critical", "crit"), ("speed", "speed"), ("haste", "haste"),
           ("skinning", "skinning"), ("mining", "mining"), ("herbalism", "herbalism"), ("fishing", "fishing"),
           ("riding", "riding"), ("threat", "threat"), ("stealth", "stealth"), ("subtlety", "subtlety"),
           ("dodge", "dodge"), ("absorption", "absorb"), ("deflect", "deflect"), ("block", "block"),
           ("defense", "armor"), ("protection", "armor"), ("striking", "strike"), ("impact", "strike"))
KINDS = {"starter": 1, "trainer": 2, "vendor": 3, "rep": 4, "quest": 5, "drop": 6, "other": 7}
# what a reputation item is: recipe, mount, pet, toy, gear, bag, other
ITEM_KINDS = ("r", "m", "p", "t", "g", "b", "o")
WH_DROP, WH_QUEST, WH_VENDOR, WH_TRAINER, WH_FISHED = 2, 4, 5, 6, 16
STANDING = {"NEUTRAL": 4, "FRIENDLY": 5, "HONORED": 6, "REVERED": 7, "EXALTED": 8}
# Factions ATT names by a bare id, and names its comments lack.
NAMES = {2586: "Azeroth Commerce Authority", 2587: "Durotar Supply and Logistics"}
FOREVER = {2586, 2587}
CITY = {72, 47, 69, 54, 76, 81, 68, 530, 509, 510, 889, 890, 729, 730}
# Faction ids from 2700 are WoW Forever's own.
FOREVER_FROM = 2700
# The standings the battleground supply officers ask, from Wowhead's WoW Forever pages (officers.py).
OFFICERS_FILE = os.path.join(HERE, "wowhead-officers.json")
# Dungeon Journal's loot snapshot of the WoW Forever raids (tools/dungeonprep/merge_raids.py, from
# Wowhead's zone and NPC pages): a pattern that drops there and that no other source names is a
# drop of that raid, and a raid that is open is no closed content, whatever ATT keeps commented out
# (Formula: Enchant Weapon - Spell Power was Molten Core's and drops in the Barrow Deeps now).
RAID_LOOT = os.path.join(HERE, "..", "dungeonprep", "wowhead-dungeons.json")
RAID_WALK = os.path.join(HERE, "..", "dungeonprep", "att-walk.json")  # AllTheThings' lists
RAID_KEYS = ("HYJAL", "BARROW", "ONYXIA")
# World drops: the quality a row needs, and what the client's table lacks (jewelry, relics).
WORLD_QUALITY = 3
# ATT's own note after an item's name; it says nothing about the game, so it is only cut away
ATT_NOTE = re.compile(r"\s*\((?:does )?not currently load[^)]*\)\s*$", re.I)
WORLD_ITEMS = os.path.join(HERE, "world-items.json")
# Tier 0 (Dungeon Set 1): its pieces that bind when equipped (belt, bracers, gloves) join the world
# drops, since they sell at the auction like them. The sets and their pieces are My BiS List's
# snapshot of wowtbc.gg (its WoW Forever binding, "boe" or "bop"); where they drop is ATT's.
BISLIST = os.path.join(HERE, "..", "bislist")
T0_SETS = {"Battlegear of Valor": 1, "Lightforge Armor": 2, "Beaststalker Armor": 3, "Shadowcraft Armor": 4,
           "Vestments of the Devout": 5, "The Elements": 7, "Magister's Regalia": 8, "Dreadmist Raiment": 9,
           "Wildheart Raiment": 11}
T0_SLOTS = ("wrist", "hands", "waist")
# ATT's dungeon files -> the instance's area id (its name in the client's language comes from it)
T0_DUNGEONS = {"blackrock spire.lua": 1583, "stratholme.lua": 2017, "scholomance.lua": 2057,
               "blackrock depths.lua": 1584, "dire maul.lua": 2557}
# What is sold for Tarnished Undermine Reals: ATT's file, and the class of a relic by its
# subclass (libram, idol, totem) when the client's tables name none.
REAL_FILE = os.path.join("expansion features", "undermine trader.lua")
RELIC_CLASS = {7: 2, 8: 11, 9: 7}
# Class masks a hotfix changed after the client build the tables come from (bit class id - 1).
# Magician's Cord: mage, priest and warlock (WoW Forever hotfixes of 2026-12-01,
# news.blizzard.com/en-us/article/24315281). A row leaves once the client's table says the same.
CLASS_HOTFIX = {272393: 128 | 16 | 256}
LATER = re.compile(r"\[[A-Z]+\+\]")          # "[CATA+]": a name of a later game
NOTE = re.compile(r"\s*\[[^\]]*\]\s*$")     # "[Currently Sold for Gold ...]" after an item's name
SIDE = {2586: "A", 2587: "H", 72: "A", 47: "A", 69: "A", 54: "A", 509: "A", 890: "A", 730: "A",
        76: "H", 81: "H", 68: "H", 530: "H", 510: "H", 889: "H", 729: "H"}

TOKEN = re.compile(r'--\[(=*)\[.*?\]\1\]|--[^\n]*|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|'
                   r'\[(=*)\[.*?\]\2\]|[A-Za-z_][A-Za-z_0-9.]*|-?\d+\.?\d*|\.\.|[(){}=,;\[\]]', re.S)
OPENERS = {"function", "if", "do"}


def tokens(text):
    out = []
    for m in TOKEN.finditer(text):
        t = m.group(0)
        if not t.startswith("--"):
            out.append(t)
    return out


class Parser:
    """A reader of the part of Lua the ATT data files use: calls, tables, names, numbers."""

    def __init__(self, toks):
        self.t, self.i = toks, 0

    def peek(self, k=0):
        return self.t[self.i + k] if self.i + k < len(self.t) else None

    def skip_function(self):
        depth = 0
        while self.i < len(self.t):
            t = self.t[self.i]
            self.i += 1
            if t in OPENERS:
                depth += 1
            elif t == "end":
                depth -= 1
                if depth == 0:
                    return

    def value(self):
        t = self.peek()
        if t is None:
            return None
        if t == "{":
            return self.table()
        if t == "function":
            self.skip_function()
            return None
        self.i += 1
        if t[0] in "\"'":
            v = t[1:-1]
        elif re.match(r"-?\d", t):
            v = float(t) if "." in t else int(t)
        elif t == "(":
            v = self.value()
            if self.peek() == ")":
                self.i += 1
        elif re.match(r"[A-Za-z_]", t):
            v = t
            if self.peek() == "(":
                self.i += 1
                args = []
                while self.peek() not in (")", None):
                    if self.peek() in (",", ";"):
                        self.i += 1
                        continue
                    args.append(self.value())
                self.i += 1
                v = {"fn": t, "args": args}
        else:
            v = None
        # a.b[c], x .. y: the rest of the expression is not needed
        while self.peek() in ("..", "["):
            if self.peek() == "[":
                while self.peek() not in ("]", None):
                    self.i += 1
                self.i += 1
            else:
                self.i += 1
                self.value()
        return v

    def table(self):
        self.i += 1
        out = {"_": []}
        while self.peek() not in ("}", None):
            t = self.peek()
            if t in (",", ";"):
                self.i += 1
            elif t == "[":
                self.i += 1
                key = self.value()
                while self.peek() not in ("=", None):
                    self.i += 1
                self.i += 1
                out[key] = self.value()
            elif re.match(r"[A-Za-z_]", t) and self.peek(1) == "=":
                self.i += 2
                out[t] = self.value()
            else:
                before = self.i
                out["_"].append(self.value())
                if self.i == before:
                    self.i += 1
        self.i += 1
        return out


def roots(text):
    """Every root(...) call of a file, parsed."""
    toks = tokens(text)
    out = []
    for i, t in enumerate(toks):
        if t in ("root", "maproot", "battleground") and i + 1 < len(toks) and toks[i + 1] == "(":
            if i and toks[i - 1] in ("function", "."):
                continue
            p = Parser(toks)
            p.i = i
            out.append(p.value())
    return out


COMMENT_ITEM = re.compile(r"\bi\((\d+)[^\n]*?--\s*([^\n]+)")
COMMENT_NPC = re.compile(r"\bn\((\d+),\s*\{\s*--\s*([^\n]+)")
COMMENT_GIVER = re.compile(r"\bqg = (\d+),[ \t]*--[ \t]*([^\n]+)")   # who gives a quest
COMMENT_FACTION = re.compile(r"\bfaction\((\d+),\s*\{\s*--\s*([^\n]+)")
TAG = re.compile(r"\s*\(([A-Z ]+!?)\)\s*$")


def comment_names(text, items, npcs, tags, faction_names):
    for m in COMMENT_ITEM.finditer(text):
        name = m.group(2).strip()
        t = TAG.search(name)
        while t:
            tags.setdefault(int(m.group(1)), t.group(1))
            name = name[:t.start()]
            t = TAG.search(name)
        items.setdefault(int(m.group(1)), NOTE.sub("", ATT_NOTE.sub("", name)).strip())
    for m in list(COMMENT_NPC.finditer(text)) + list(COMMENT_GIVER.finditer(text)):
        # "Jorek Ironside <...> [CATA+] / Jekyll Flandring <...>": the name a later game gave goes
        parts = m.group(2).split(" / ")
        names = [re.sub(r"\s*[<\[].*$", "", n).strip() for n in parts if not LATER.search(n)]
        names += [re.sub(r"\s*[<\[].*$", "", n).strip() for n in parts]
        npcs.setdefault(int(m.group(1)), next((n for n in names if n), ""))
    for m in COMMENT_FACTION.finditer(text):
        faction_names.setdefault(int(m.group(1)), TAG.sub("", m.group(2)).strip())


def constants(att):
    """FACTION_X = id and MAP.X = uiMapID, from ATT's constant files."""
    out = {}
    path = os.path.join(att, ".contrib", ".db", "shared", "constants", "factionIDs.lua")
    with open(path, encoding="utf-8") as f:
        for m in re.finditer(r"^([A-Z_0-9]+)\s*=\s*(\d+);", f.read(), re.M):
            out[m.group(1)] = int(m.group(2))
    maps = {}
    path = os.path.join(att, ".contrib", ".db", "forever", ".config", "constants", "maps.lua")
    with open(path, encoding="utf-8") as f:
        for m in re.finditer(r"^\s*([A-Z_0-9]+)\s*=\s*(\d+)[;,]", f.read(), re.M):
            maps.setdefault(m.group(1), int(m.group(2)))
    cur = {}
    path = os.path.join(att, ".contrib", ".db", "forever", ".config", "constants", "currencies.lua")
    with open(path, encoding="utf-8") as f:
        for m in re.finditer(r"^([A-Z_0-9]+)\s*=\s*(\d+);", f.read(), re.M):
            cur[m.group(1)] = int(m.group(2))
    return out, maps, cur


def side_of(value):
    s = json.dumps(value) if not isinstance(value, str) else value
    if "ALLIANCE" in s:
        return "A"
    if "HORDE" in s:
        return "H"
    return ""


class Walk:
    def __init__(self, factions, maps, currencies):
        self.factions, self.maps, self.cur = factions, maps, currencies
        self.rows = {}   # faction -> item -> row
        self.npcs = {}   # npc id -> (map, x, y, side)
        self.gives = {}    # (faction, item) -> the quests that give it: { (standing, quest id) }
        self.givers = {}   # a quest giver's npc id -> the same
        self.subs = {}   # a supply officer -> the one who sells the same outside the battleground
        self.arena = False   # is the file read now a battleground's
        self.sides = {}      # in a battleground's file: side -> its faction there

    def num(self, v, table):
        if isinstance(v, (int, float)):
            return int(v)
        if isinstance(v, str):
            return table.get(v.split(".")[-1])
        return None

    def props(self, node, ctx):
        """The context under a node with these fields."""
        ctx = dict(ctx)
        rep = node.get("minReputation")
        if isinstance(rep, dict) and len(rep["_"]) >= 2:
            f = self.num(rep["_"][0], self.factions)
            raw = rep["_"][1]
            s = STANDING.get(raw) if isinstance(raw, str) else None
            if f and s:
                ctx["faction"], ctx["standing"] = f, s
        if "races" in node:
            ctx["side"] = side_of(node["races"])
        c = node.get("coord")
        if isinstance(c, dict) and len(c["_"]) >= 3:
            m = self.num(c["_"][2], self.maps)
            if m:
                ctx["coord"] = (m, c["_"][0], c["_"][1])
        cost = node.get("cost")
        if isinstance(cost, dict):
            ctx["cost"] = None
            for e in cost["_"]:
                if isinstance(e, dict) and len(e["_"]) >= 3 and e["_"][0] == "c":
                    cid = self.num(e["_"][1], self.cur)
                    if cid:
                        ctx["cost"] = (cid, int(e["_"][2]))
        return ctx

    def children(self, node, ctx):
        for key in ("groups", "g"):
            if key in node:
                self.walk(node[key], ctx)
        for v in node["_"]:
            self.walk(v, ctx)

    def walk(self, v, ctx):
        if isinstance(v, dict) and "fn" in v:
            self.call(v, ctx)
        elif isinstance(v, dict):
            self.children(v, self.props(v, ctx))

    def call(self, v, ctx):
        fn, args = v["fn"], v["args"]
        if fn == "bubbleDownClassicRep" and len(args) >= 2 and isinstance(args[1], dict):
            f = self.num(args[0], self.factions)
            for k, tier in enumerate(args[1]["_"]):
                if f and k < 5:
                    c = dict(ctx)
                    c["faction"], c["standing"] = f, 4 + k
                    self.walk(tier, c)
            return
        first = args[0] if args else None
        table = next((a for a in args[1:] if isinstance(a, dict) and "fn" not in a), None)
        if fn == "faction" and self.arena and table is not None and "races" in table:
            f = self.num(first, self.factions)
            if f and side_of(table["races"]):
                self.sides[side_of(table["races"])] = f
        if fn in ("bubbleDown", "bubbleDownSelf", "sharedData", "sharedDataSelf") and isinstance(first, dict):
            ctx = self.props(first, ctx)
            for a in args[1:]:
                self.walk(a, ctx)
            return
        if table is not None:
            ctx = self.props(table, ctx)
        if fn == "n" and first == "VENDORS":
            ctx = dict(ctx)
            ctx["vendors"] = True
        elif fn == "n" and isinstance(first, int):
            ctx = dict(ctx)
            ctx["npc"] = first
            if ctx.get("coord") and table is not None and "coord" in table:
                self.npcs.setdefault(first, ctx["coord"] + (ctx.get("side", ""),))
            # a battleground's supply officer sells for his side's faction; the standing of an
            # item is not here (0) unless the item itself names one
            f = ctx.get("vendors") and self.sides.get(ctx.get("side"))
            if f and not ctx.get("faction"):
                ctx["faction"], ctx["standing"] = f, 0
            f = FACTION_VENDORS.get(first)
            if f and not ctx.get("faction"):
                ctx["faction"], ctx["standing"] = f, 0
            sym = table.get("sym") if table is not None else None
            for e in (sym["_"] if isinstance(sym, dict) else ()):
                part = e.get("_") if isinstance(e, dict) else None
                if part and part[:2] == ["sub", "common_vendor"] and len(part) > 2:
                    self.subs.setdefault(part[2], first)
        elif fn == "q" and isinstance(first, int):
            ctx = dict(ctx)
            ctx["quest"] = -first if table is not None and table.get("repeatable") else first
            # a quest's cost is what it asks for, not the price of its reward
            ctx["cost"] = None
            # who gives it: the one to go to for a reward no vendor sells (self.givers)
            giver = table.get("qg") if table is not None else None
            ctx["giver"] = giver if isinstance(giver, int) else QUEST_GIVERS.get(first, 0)
            if ctx["giver"] and isinstance(table.get("coord"), dict) and ctx.get("coord"):
                self.givers[ctx["giver"]] = self.givers.get(ctx["giver"]) or ctx["coord"] + (ctx.get("side", ""),)
        elif fn == "i" and isinstance(first, int) and ctx.get("faction"):
            row = self.rows.setdefault(ctx["faction"], {})
            cost = ctx.get("cost") or (0, 0)
            new = [first, ctx["standing"], cost[1], cost[0], ctx.get("npc") or 0, ctx.get("side", ""),
                   ctx.get("giver") or 0, ctx.get("quest") or 0]
            if ctx.get("quest") and ctx["standing"]:
                self.gives.setdefault((ctx["faction"], first), set()).add((ctx["standing"], ctx["quest"]))
            old = row.get(first)
            # the lowest standing wins (a known one over 0); at the same one, the entry with a price,
            # then the one a vendor sells (a quest reward the vendor also sells names no vendor)
            a, b = new[1] or 99, (old[1] or 99) if old else 0
            if not old or a < b or (a == b and ((new[2] and not old[2]) or
                                               (new[4] and not old[4] and new[2] == old[2]))):
                row[first] = new
        for a in args:
            self.walk(a, ctx)


def read_att(att):
    factions, maps, cur = constants(att)
    walk = Walk(factions, maps, cur)
    items, npcs, tags, faction_names = {}, {}, {}, {}
    base = os.path.join(att, ".contrib", ".db", "forever")
    for path in sorted(glob.glob(os.path.join(base, "**", "*.lua"), recursive=True)):
        rel = os.path.relpath(path, base)
        if rel.startswith(".") or rel.startswith("00"):
            continue
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
        comment_names(text, items, npcs, tags, faction_names)
        arena = "battleground(" in text
        if "minReputation" not in text and "bubbleDownClassicRep" not in text and not arena:
            continue
        walk.arena, walk.sides = arena, {}
        # a battleground's file names its factions after its vendors: the first pass finds them
        for _ in range(2 if arena else 1):
            for r in roots(text):
                walk.walk(r, {})
    for const, fid in factions.items():
        if const.startswith("FACTION_"):
            pretty = const[8:].replace("FOREVER_", "").replace("_", " ").title().replace(" Of ", " of ")
            faction_names.setdefault(fid, pretty)
    return walk, items, npcs, tags, faction_names


def item_table(att):
    """item id -> (class, subclass, inventory type), from the client's Item table."""
    out = {}
    pattern = os.path.join(att, ".contrib", ".db", "forever", ".config", ".wago", "Item.*.csv")
    for path in sorted(glob.glob(pattern)):
        with open(path, encoding="utf-8") as f:
            for row in csv.DictReader(f):
                out[int(row["ID"])] = (int(row["ClassID"]), int(row["SubclassID"]), int(row["InventoryType"]))
    return out


def search_table(att):
    """item id -> (faction or 0, standing 4..8 or 0, required level, quality, item level, class
    mask or 0), from the client's ItemSearchName."""
    out = {}
    pattern = os.path.join(att, ".contrib", ".db", "forever", ".config", ".wago", "ItemSearchName.*.csv")
    for path in sorted(glob.glob(pattern)):
        with open(path, encoding="utf-8") as f:
            for row in csv.DictReader(f):
                rank = int(row["MinReputation"])
                out[int(row["ID"])] = (int(row["MinFactionID"]), rank + 1 if rank > 3 else 0,
                                       int(row["RequiredLevel"]), int(row["OverallQualityID"]),
                                       int(row["ItemLevel"]), max(0, int(row["AllowableClass"])))
    return out


def standing_of(item, fid, standing, search, officers):
    """The standing and required level of a faction's item: ATT's, the client's, the vendor's on Wowhead."""
    s = search.get(item)
    sold = officers.get(str(fid), {}).get(str(item))
    level = (s[2] if s else 0) or (sold[1] if sold else 0)
    if not standing and s and s[1] and s[0] in (0, fid):
        standing = s[1]
    if not standing and sold:
        standing = sold[0]
    return standing, level


def world_drops(att, table, search):
    """The rare and epic gear of ATT's world drops file: rows of ns.Data.world, the gear whose
    quality no table names."""
    path = os.path.join(att, ".contrib", ".db", "forever", "world drops", "world drops.lua")
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    with open(WORLD_ITEMS, encoding="utf-8") as f:
        extra = json.load(f)["items"]
    rows, unknown = [], []
    for item in dict.fromkeys(int(x) for x in re.findall(r"\bi\((\d+)", text)):
        c = table.get(item)
        if not c or c[0] not in (2, 4) or c[2] not in INV:
            continue
        s = search.get(item)
        quality, ilvl, level = (s[3], s[4], s[2]) if s else extra.get(str(item)) or (None, 0, 0)
        if quality is None:
            unknown.append(item)
        elif quality >= WORLD_QUALITY:
            rows.append([item, quality, SLOTS.index(INV[c[2]]) + 1, c[0], c[1], ilvl, level])
    rows.sort(key=lambda r: (-r[6], -r[5], r[0]))
    return rows, unknown


def att_drops(att, items):
    """item -> [(area id, boss name or "")] for the items in ATT's dungeon files: under a boss
    (n(<id>) or e(<id>) with its name in the comment) or under the dungeon's zone drops ("")."""
    out = {}
    folder = os.path.join(att, ".contrib", ".db", "forever", "dungeons & raids")
    for fname, area in T0_DUNGEONS.items():
        path = os.path.join(folder, fname)
        if not os.path.exists(path):
            continue
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
        for n, line in enumerate(lines):
            m = re.search(r"\bi\((\d+)", line)
            if not m or int(m.group(1)) not in items:
                continue
            depth, boss = len(line) - len(line.lstrip("\t")), None
            for k in range(n - 1, -1, -1):
                lk = lines[k]
                dk = len(lk) - len(lk.lstrip("\t"))
                if not lk.strip() or dk >= depth:
                    continue
                depth = dk
                if re.search(r"\bn\(ZONE_DROPS", lk):
                    boss = ""
                    break
                b = re.search(r"\b[ne]\(\d+,\s*\{\s*--\s*(.+?)\s*$", lk)
                if b:
                    boss = re.sub(r"\s*<[^>]*>", "", b.group(1))
                    break
            if boss is not None:
                spot = (area, boss)
                lst = out.setdefault(int(m.group(1)), [])
                if spot not in lst:
                    lst.append(spot)
    return out


def tier0(att, table, search):
    """The tier 0 pieces that bind when equipped: world rows with their set's index as an eighth
    value, the sets ({ English name, class id }), where each piece drops, and their names."""
    with open(os.path.join(BISLIST, "wowtbc.json"), encoding="utf-8") as f:
        snap = json.load(f)
    with open(os.path.join(BISLIST, "set-items.json"), encoding="utf-8") as f:
        set_items = json.load(f)
    by_name = {v[0]: int(k) for k, v in snap["items"].items()}
    sets, rows, names, seen = [], [], {}, set()
    for s in snap["sets"]:
        if s[1] not in T0_SETS or s[1] in seen:
            continue
        seen.add(s[1])
        sets.append((s[1], T0_SETS[s[1]]))
        for piece in s[2]:
            item = by_name.get(piece)
            if item is None and isinstance(set_items.get(piece), list):
                item = int(set_items[piece][0])
            info = snap["items"].get(str(item)) if item else None
            c, q = table.get(item), search.get(item)
            if not item or not c or not q or INV.get(c[2]) not in T0_SLOTS or (info and info[6] != "boe"):
                continue
            rows.append([item, q[3], SLOTS.index(INV[c[2]]) + 1, c[0], c[1], q[4], q[2], len(sets)])
            names[item] = piece
    drops = att_drops(att, set(names))
    return rows, sets, drops, names


def item_db(att, wanted):
    """item id -> (quality, item level, required level, class mask) for the wanted items, from ATT's
    export of the client's items (it has the jewelry and relics ItemSearchName lacks)."""
    out = {}
    path = os.path.join(att, ".contrib", ".db", "forever", ".config", "exports", "ItemDB.lua")
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.match(r"\[(\d+)\]=\{(.*)\},?\s*$", line)
            if not m or int(m.group(1)) not in wanted:
                continue
            body = m.group(2)

            def field(key):
                v = re.search(r"\b%s=(\d+)" % key, body)
                return int(v.group(1)) if v else 0
            classes = re.search(r"\bclasses=\{([\d,\s]*)\}", body)
            mask = sum(1 << (int(c) - 1) for c in re.findall(r"\d+", classes.group(1))) if classes else 0
            out[int(m.group(1))] = (field("q"), field("iLvl"), field("lvl"), mask)
    return out


# A faction whose quartermaster ATT does not list yet: faction -> (name, uiMapID, x, y, side). Its
# items are the ones the client's item export ties to it (`minReputation`), so only the place is
# by hand (The Watchers: Method's WoW Forever guide, /way #1452 52.89 40.38).
# A vendor ATT lists with no reputation on his items who sells for a faction (npc -> faction):
# his items join that faction with standing 0 unless one names a standing (a pattern then
# counts as Neutral, see NEUTRAL). Aisarra Nightmeadow,
# the Guardians of Hyjal's pattern vendor (Method's guide of 2026-12-09; ATT has no standings).
FACTION_VENDORS = {264797: 2765}
# Single items a vendor of other goods too sells for a faction, with no reputation in ATT
# (item -> npc): faction and standing are the client's. Kania's two formulas for the Cenarion Circle.
FACTION_ITEMS = {20732: 15419, 20733: 15419}
# A faction's ware whose standing neither the client's item nor ATT names, only players' guides:
# item -> (faction, standing, npc, name). Dala Fairmaw's recipe for the Barkskin Burrow, Exalted
# (icy-veins.com/wow-forever/barkskin-burrow-reputation-guide, dving.net, read 2026-12-29).
FACTION_GUIDES = {13517: (2747, 8, 256629, "Recipe: Alchemist's Stone")}
# Who gives a quest whose giver ATT does not name yet (quest -> npc): the tabard quests of the
# Darkspear Islands, by QuestieDB's Forever corrections (foreverNPCFixes.lua, 2026-12-28).
QUEST_GIVERS = {98916: 275276, 98917: 275273}   # Nizook Boof, Brelinda McFarry
NEUTRAL = 4
# The goblins of Gadgetzan and Everlook stand in ATT with their goods, but no reputation on them.
QUARTERMASTERS = {
    2819: ("Nelanna Keeneye", 1452, 52.9, 40.4, ""),
    369: ("Rettrick", 1446, 51.6, 28.6, ""),
    577: ("Zippie Fizzbolt", 1452, 61.4, 38.4, ""),
}
REP_AMOUNT = {3000: 5, 9000: 6, 21000: 7, 42000: 8}


def rep_items(att, fids=None):
    """faction -> item -> (standing, required level, English name), from ATT's export of the
    client's items, for the factions asked for (every faction without `fids`)."""
    out = {}
    path = os.path.join(att, ".contrib", ".db", "forever", ".config", "exports", "ItemDB.lua")
    if not os.path.exists(path):
        return out
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            m = re.match(r"\[(\d+)\]=\{(.*)\},?\s*$", line)
            rep = m and re.search(r"\bminReputation=\{(\d+),(\d+)\}", m.group(2))
            if not rep or (fids is not None and int(rep.group(1)) not in fids):
                continue
            level = re.search(r"\blvl=(\d+)", m.group(2))
            name = re.search(r'\bname="((?:\\.|[^"\\])*)"', m.group(2))
            out.setdefault(int(rep.group(1)), {})[int(m.group(1))] = (
                REP_AMOUNT.get(int(rep.group(2)), 0), int(level.group(1)) if level else 0,
                name.group(1).replace('\\"', '"') if name else "")
    return out


def item_names(att, ids):
    """item -> its English name in ATT's export of the client's items."""
    out = {}
    path = os.path.join(att, ".contrib", ".db", "forever", ".config", "exports", "ItemDB.lua")
    if os.path.exists(path):
        with open(path, encoding="utf-8", errors="replace") as f:
            for line in f:
                m = re.match(r"\[(\d+)\]=\{(.*)\},?\s*$", line)
                name = m and int(m.group(1)) in ids and re.search(r'\bname="((?:\\.|[^"\\])*)"', m.group(2))
                if name:
                    out[int(m.group(1))] = name.group(1).replace('\\"', '"')
    return out


def reals(att, table, search, maps, slot_of):
    """What is sold for Tarnished Undermine Reals: the currency, the rows of ns.Data.real, where
    the vendors stand, the vendors' names and the items no table knows."""
    path = os.path.join(att, ".contrib", ".db", "forever", REAL_FILE)
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    m = re.search(r"\bTARNISHED_UNDERMINE_REAL\s*=\s*(\d+)", text)
    if not m:
        return 0, [], {}, []
    cur = int(m.group(1))
    sold, spots, npc = [], {}, None
    for line in text.splitlines():
        if re.search(r"\bq\(\d+", line):
            npc = None      # a quest's place is not a vendor's
        m = re.search(r"\bn\((\d+),\s*\{", line)
        if m:
            npc = int(m.group(1))
        m = re.search(r"\bcoord\s*=\s*\{\s*([\d.]+),\s*([\d.]+),\s*MAP\.([A-Z_0-9]+)", line)
        if m and npc and npc not in spots and m.group(3) in maps:
            spots[npc] = (maps[m.group(3)], float(m.group(1)), float(m.group(2)), "")
        m = re.search(r"\btur\((\d+),\s*i\((\d+)[),]", line)   # i(id) or i(id, { ... })
        if m and npc:
            sold.append((int(m.group(2)), int(m.group(1)), npc))
    db = item_db(att, {item for item, _, _ in sold})
    rows, unknown = [], []
    for item, cost, npc in dict.fromkeys(sold):
        c, s, d = table.get(item), search.get(item), db.get(item)
        if not c or not (s or d):
            unknown.append(item)
            continue
        quality, ilvl, level, mask = (s[3], s[4], s[2], s[5]) if s else d
        if not mask and c[0] == 4:
            cls = RELIC_CLASS.get(c[1])
            mask = (1 << (cls - 1)) if cls else 0
        mask = CLASS_HOTFIX.get(item, mask)
        rows.append([item, cost, SLOTS.index(slot_of(item, table)) + 1, c[0], c[1], quality, ilvl, level, mask,
                     npc])
    rows.sort(key=lambda r: (r[2], -r[1], r[0]))
    return cur, rows, spots, unknown


# The Darkmoon Faire (owner's request of 2026-12-09): ATT's holiday file gives the vendors, the
# deck quests and the turn-in quests with the reputation each closes at. What ATT does not say is
# by hand: the tickets a turn-in gives by its tier (Method's and Warcraft Tavern's WoW Forever
# guides agree: 1, 4, 8, 12, 20) and who takes the decks (the deck quests name no NPC).
FAIR_FILE = os.path.join("holidays", "darkmoon faire.lua")
FAIR_CUR, FAIR_FACTION = 515, 909
FAIR_SITES = ("ELWYNN_FOREST", "MULGORE")
FAIR_TICKETS = {1: 1, 2: 4, 3: 8, 4: 12, 5: 20}
FAIR_DECK_NPC = (14847, "Professor Thaddeus Paleo")
FAIR_REP_BASE = {"NEUTRAL": 0, "FRIENDLY": 3000, "HONORED": 9000, "REVERED": 21000, "EXALTED": 42000}
FAIR_PARTS = ("deck", "ticket", "gold", "turnin")
FAIR_NPC_BASE = (9100000, 9200000)   # npc keys of the two sites: Elwynn Forest, Mulgore
FAIR_TAG = re.compile(r"\s*\((?:[A-Z ]+!|Not Really)\)\s*")


def faire(att, table, search, maps, slot_of):
    """The Darkmoon Faire: the rows of ns.Data.fair (what the decks give, what is sold for prize
    tickets and for gold, the turn-ins that give tickets), the reputation each tier closes at,
    where everybody stands at both sites, and the English names."""
    path = os.path.join(att, ".contrib", ".db", "forever", FAIR_FILE)
    if not os.path.exists(path):
        return None
    with open(path, encoding="utf-8", errors="replace") as f:
        text = f.read()
    caps = {}
    for m in re.finditer(r"local (\w+_MAX_REPUTATION) = \{ \d+, (\w+)(?: \+ (\d+))? \}", text):
        caps[m.group(1)] = FAIR_REP_BASE.get(m.group(2), 0) + int(m.group(3) or 0)
    names, npc_names, spots = {}, {FAIR_DECK_NPC[0]: FAIR_DECK_NPC[1]}, {}

    def clean(s):
        # a cost's comment may lead with its count ("-- 3x Embossed Leather Boots")
        return re.sub(r"^\d+x\s+", "", FAIR_TAG.sub("", s).strip())

    def place(npc, line):
        m = re.search(r"\{\s*([\d.]+),\s*([\d.]+),\s*MAP\.([A-Z_0-9]+)", line)
        if m and npc and m.group(3) in FAIR_SITES and m.group(3) in maps:
            site = FAIR_SITES.index(m.group(3))
            spots.setdefault(FAIR_NPC_BASE[site] + npc, (maps[m.group(3)], float(m.group(1)), float(m.group(2))))

    section, quests, sold, decks = None, [], [], {}
    q = npc = last = deck = None
    for line in text.splitlines():
        if re.search(r"\bn\((QUESTS|REWARDS|VENDORS)\b", line):
            section, q, npc, last = re.search(r"\bn\((\w+)", line).group(1), None, None, None
            continue
        if re.search(r"\bcategory\(", line):
            section, q, npc, last = "DECKS", None, None, None
            continue
        m = re.search(r'\{\s*"i",\s*(\d+),\s*(\d+)\s*\}[^\n]*?--\s*(.+)$', line)
        if m:
            names.setdefault(int(m.group(1)), clean(m.group(3)))
        m = re.search(r"\bi\((\d+)[^\n]*?--\s*(.+)$", line)
        if m:
            names.setdefault(int(m.group(1)), clean(m.group(2)))
        if section == "QUESTS":
            m = re.search(r"\bq\((\d+),\s*\{\s*--\s*(.+)$", line)
            if m:
                q = {"id": int(m.group(1)), "name": m.group(2).strip(), "coords": [], "npc": 0, "lvl": 1,
                     "cap": None, "cost": None, "cur": False, "item": 0, "qs": 0}
                quests.append(q)
                continue
            if not q:
                continue
            m = re.search(r"\bqg\s*=\s*(\d+),\s*--\s*(.+)$", line)
            if m:
                q["npc"] = int(m.group(1))
                npc_names[q["npc"]] = re.sub(r"\s*<[^>]*>\s*$", "", m.group(2).strip())
            m = re.search(r"\bqs\s*=\s*(\d+)", line)
            if m:
                q["qs"] = int(m.group(1))
            if re.search(r"MAP\.[A-Z_]+\s*\}", line):
                q["coords"].append(line)
            m = re.search(r"\bmaxReputation\s*=\s*(\w+)", line)
            if m:
                q["cap"] = caps.get(m.group(1))
            m = re.search(r'\bcost\s*=\s*\{\s*\{\s*"i",\s*(\d+),\s*(\d+)', line)
            if m:
                q["cost"] = (int(m.group(1)), int(m.group(2)))
            m = re.search(r"\blvl\s*=\s*(\d+)", line)
            if m:
                q["lvl"] = int(m.group(1))
            if re.search(r"\bcurrency\(%d\)" % FAIR_CUR, line):
                q["cur"] = True
            m = re.search(r"\bi\((\d+)", line)
            if m and not q["item"]:
                q["item"] = int(m.group(1))
        elif section == "VENDORS":
            m = re.search(r"\bn\((\d+),\s*\{\s*--\s*(.+)$", line)
            if m:
                npc, last = int(m.group(1)), None
                npc_names[npc] = re.sub(r"\s*<[^>]*>\s*$", "", m.group(2).strip())
                continue
            place(npc, line)
            m = re.search(r"\bi\((\d+)", line)
            if m and npc:
                last = [int(m.group(1)), 0, npc]
                sold.append(last)
                continue
            m = re.match(r"\s*(\d+),\s*--\s*(.+)$", line)      # an item of a `sym` list
            if m and npc:
                names.setdefault(int(m.group(1)), clean(m.group(2)))
                sold.append([int(m.group(1)), 0, npc])
                continue
            m = re.search(r'\bcost\s*=\s*\{\s*\{\s*"c",\s*%d,\s*(\d+)' % FAIR_CUR, line)
            if m and last:
                last[1] = int(m.group(1))
        elif section == "DECKS":
            m = re.search(r"\bi\((\d+),\s*\{", line)
            if m:
                deck = decks.setdefault(int(m.group(1)), [])
                continue
            m = re.search(r'\{\s*"i",\s*(\d+),\s*1\s*\}', line)
            if m and deck is not None:
                deck.append(int(m.group(1)))
    rows = []
    wanted = set()

    def keys(npc):
        return [FAIR_NPC_BASE[i] + npc if (FAIR_NPC_BASE[i] + npc) in spots else 0 for i in (0, 1)]

    for q in quests:
        if q["name"].startswith("More ") or "Not Really" in q["name"]:
            continue
        tier = re.search(r"\[Tier (\d)\]", q["name"])
        giver = q["npc"] or (FAIR_DECK_NPC[0] if q["qs"] in decks else 0)
        for line in q["coords"]:
            place(giver, line)
        if q["cur"] and q["cost"] and tier and q["cap"]:
            t = int(tier.group(1))
            rows.append([q["cost"][0], "turnin", 0, keys(giver),
                         "n=%d,tier=%d,cap=%d,give=%d,quest=%d,ql=%d" % (q["cost"][1], t, q["cap"], FAIR_TICKETS[t],
                                                                        q["id"], q["lvl"])])
        elif q["qs"] in decks and q["item"]:
            rows.append([q["item"], "deck", 0, keys(giver),
                         "deck=%d,cap=%d,quest=%d,cards={%s}" % (q["qs"], q["cap"] or 0, q["id"],
                                                                ",".join(str(c) for c in decks[q["qs"]]))])
        elif q["cost"] and q["item"] and giver:
            rows.append([q["item"], "gold", 0, keys(giver),
                         "quest=%d,ql=%d,mats={{%d,%d}}" % (q["id"], q["lvl"], q["cost"][0], q["cost"][1])])
    for item, cost, npc in sold:
        rows.append([item, "ticket" if cost else "gold", cost, keys(npc), ""])
    wanted = {r[0] for r in rows}
    db = item_db(att, wanted)
    out, seen = [], set()
    for item, part, cost, npcs, extra in rows:
        if (item, part) in seen:
            continue
        seen.add((item, part))
        c, s, d = table.get(item, (15, 0, 0)), search.get(item), db.get(item)
        quality, ilvl, level = (s[3], s[4], s[2]) if s else (d[0], d[1], d[2]) if d else (1, 0, 0)
        out.append([item, FAIR_PARTS.index(part) + 1, cost, SLOTS.index(slot_of(item, table)) + 1, c[0], c[1],
                    quality, ilvl, level, npcs[0], npcs[1], extra])

    def order(r):
        tier = re.search(r"tier=(\d)", r[11])
        return (r[1], int(tier.group(1)) if tier else 0, -r[2], r[9], r[3], r[0])
    out.sort(key=order)
    for rows_ in decks.values():
        wanted.update(rows_)
    wanted.update(decks)
    tiers = [caps[k] for k in ("TIER_ONE_MAX_REPUTATION", "TIER_TWO_MAX_REPUTATION", "TIER_THREE_MAX_REPUTATION",
                               "TIER_FOUR_MAX_REPUTATION", "TIER_FIVE_MAX_REPUTATION") if k in caps]
    places = {}
    for key, (m, x, y) in spots.items():
        places[key] = (npc_names.get(key % 100000, ""), m, x, y, "")
    extra_names = set()
    for r in out:
        extra_names.update(int(v) for v in re.findall(r"mats=\{\{(\d+)", r[11]))
    return {"rows": out, "tiers": tiers, "places": places,
            "names": {i: n for i, n in names.items() if i in wanted or i in extra_names},
            "maps": [maps.get(k, 0) for k in FAIR_SITES]}


PVP_FILE = os.path.join("pvp", "premier gear.lua")
PVP_HONOR = 1792
# the marks of honor, in the window's order: Alterac Valley, Arathi Basin, Warsong Gulch, Darkspear Islands
PVP_MARKS = (20560, 20559, 20558, 274895)
PVP_CLASSES = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 3, "ROGUE": 4, "PRIEST": 5, "SHAMAN": 7, "MAGE": 8,
               "WARLOCK": 9, "DRUID": 11}
# the rank a Premier Emboldened seal asks for, by the slot it upgrades (the Forever PvP guides)
PVP_SEAL_RANK = {"wrist": 8, "waist": 8, "feet": 9, "hands": 10, "shoulder": 12, "legs": 12, "head": 13,
                 "chest": 13}
PVP_WEAPON_RANK = 14
# the rewards of a rank that are no set piece: (rank, side, item, kind letter); the cape and the
# insignia of the premier file join them with their costs
PVP_REWARDS = (
    (1, "A", 272694, "o"), (1, "H", 272449, "o"),            # Private's / Scout's Tabard
    (2, "A", 274445, "o"), (2, "H", 274444, "o"),            # Greater Insignia
    (5, "AH", 18839, "o"), (5, "AH", 18841, "o"),            # Combat Healing / Mana Potion
    (6, "A", 272695, "o"), (6, "H", 272450, "o"),            # Knight's Colors / Stone Guard's Herald
    (7, "A", 18606, "o"), (7, "H", 18607, "o"),              # Battle Standard
    (11, "A", 18243, "m"), (11, "A", 18244, "m"), (11, "A", 18241, "m"), (11, "A", 18242, "m"),
    (11, "H", 18247, "m"), (11, "H", 18246, "m"), (11, "H", 18245, "m"), (11, "H", 18248, "m"),
)
PVP_CAPES = {272699: 3, 272698: 3, 272589: 3, 272578: 3, 274969: 4, 274968: 4}
# who sells what, by side: armour and seals, weapons, the rank's accessories, mounts. ATT says only
# "within the Hall of Legends" / "the Champion's Hall", so they all stand at the hall's door.
PVP_VENDORS = {
    "A": {"armor": (12777, "Captain Dirgehammer"), "weapon": (12782, "Captain O'Neal"),
          "acc": (12781, "Master Sergeant Biggins"), "mount": (12783, "Lieutenant Karter"),
          "map": "STORMWIND_CITY", "x": 75.2, "y": 67.6},
    "H": {"armor": (12792, "Lady Palanseer"), "weapon": (14581, "Sergeant Thunderhorn"),
          "acc": (12793, "Brave Stonehide"), "mount": (12796, "Raider Bork"),
          "map": "ORGRIMMAR", "x": 40.6, "y": 69.5},
}


def pvp(att, table, search, maps):
    """The Premier PvP gear of WoW Forever (pvp/premier gear.lua): each side's sets as pairs of a
    rare piece (honor and marks, no rank) and the epic piece a rank's seal makes of it, the
    weapons, the seals, and the rewards of the ranks. ATT gives the costs only on the Alliance
    half: the Horde's are taken from it by slot (armour) or inventory type (weapons)."""
    path = os.path.join(att, ".contrib", ".db", "forever", PVP_FILE)
    with open(path, encoding="utf-8", errors="replace") as f:
        lines = f.read().splitlines()
    side, part, cls, kind, last, depth = None, None, 0, None, None, -1
    items, sets = {}, []
    for line in lines:
        if "FACTION_HEADER_ALLIANCE" in line:
            side, part = "A", None
        elif "FACTION_HEADER_HORDE" in line:
            side, part = "H", None
        indent = len(line) - len(line.lstrip("\t"))
        m = re.search(r"\bcl\(([A-Z]+)", line)
        if m:
            part, cls, depth = "class", PVP_CLASSES[m.group(1)], indent
            continue
        if re.search(r"\bn\(WEAPONS", line):
            part, depth = "weapon", indent
            continue
        # a part ends where the line that closes it stands as deep as the line that opened it
        if part and indent == depth and line.strip().startswith("}"):
            part = None
            continue
        m = re.search(r"--\s*(Epic|Rare) set:\s*(.+?)\s*$", line)
        if m:
            kind = m.group(1).lower()
            if kind == "epic":
                sets.append({"side": side, "class": cls, "epic": m.group(2), "rare": "", "e": {}, "r": {}})
            else:
                sets[-1]["rare"] = m.group(2)
            continue
        m = re.search(r"\bi\((\d+)", line)
        if m and side:
            item = int(m.group(1))
            name = re.search(r"--\s*(.+?)\s*$", line)
            items[item] = {"side": side, "part": part, "cost": [], "name": name.group(1) if name else ""}
            last = item
            if part == "class":
                c = table.get(item)
                slot = INV.get(c[2]) if c else None
                if slot:
                    sets[-1]["e" if kind == "epic" else "r"][slot] = item
            continue
        m = re.search(r'\{\s*"(i|c)",\s*(\d+),\s*(\d+)\s*\}', line)
        if m and last:
            items[last]["cost"].append((m.group(1), int(m.group(2)), int(m.group(3))))

    def split(cost):
        honor = sum(n for k, i, n in cost if k == "c" and i == PVP_HONOR)
        mark = [(i, n) for k, i, n in cost if k == "i" and i in PVP_MARKS]
        return honor, mark[0][0] if mark else 0, mark[0][1] if mark else 0

    # costs by slot (armour) and inventory type (weapons), from the side that has them
    by_slot, by_inv, bad = {}, {}, []
    for s in sets:
        for slot, item in s["r"].items():
            cost = split(items[item]["cost"])
            if cost[0]:
                if by_slot.get(slot, cost) != cost:
                    bad.append(item)
                by_slot.setdefault(slot, cost)
    for item, it in items.items():
        c = table.get(item)
        if it["part"] == "weapon" and c and it["cost"]:
            cost = split(it["cost"])
            if by_inv.get(c[2], cost) != cost:
                bad.append(item)
            by_inv.setdefault(c[2], cost)
    out_sets = []
    for s in sets:
        pieces = []
        for slot in SLOTS:
            rare, epic = s["r"].get(slot), s["e"].get(slot)
            if not rare and not epic:
                continue
            honor, mark, n = split(items[rare]["cost"]) if rare and items[rare]["cost"] else by_slot.get(
                slot, (0, 0, 0))
            pieces.append((SLOTS.index(slot) + 1, rare or 0, epic or 0, honor, mark, n))
        out_sets.append((s["side"], s["class"], s["rare"], s["epic"], pieces))
    weapons, seals, rewards, names = [], [], [], {}
    for item, it in items.items():
        c, q = table.get(item), search.get(item)
        names[item] = it["name"]
        if it["part"] == "weapon" and c:
            honor, mark, n = split(it["cost"]) if it["cost"] else by_inv.get(c[2], (0, 0, 0))
            weapons.append((item, it["side"], SLOTS.index(slot_of(item, table)) + 1, c[0], c[1], honor, mark, n,
                            q[4] if q else 0))
        elif it["part"] is None and "Emboldened" in it["name"]:
            slot = INV.get(c[2]) if c else None
            word = re.search(r"Emboldened (\w+) Seal", it["name"])
            slot = slot or {"Belt": "waist", "Chest": "chest", "Feet": "feet", "Hands": "hands",
                            "Head": "head", "Legs": "legs", "Shoulder": "shoulder", "Wrist": "wrist"}.get(
                word.group(1) if word else "")
            if slot in PVP_SEAL_RANK:
                seals.append((SLOTS.index(slot) + 1, item, PVP_SEAL_RANK[slot], split(it["cost"])[0]))
        elif it["part"] is None and item in PVP_CAPES:
            cost = it["cost"] or next((x["cost"] for i, x in items.items()
                                       if i in PVP_CAPES and PVP_CAPES[i] == PVP_CAPES[item] and x["cost"]), [])
            honor, mark, n = split(cost)
            rewards.append((PVP_CAPES[item], it["side"], item, "g", honor, mark, n, 0))
    for rank, sd, item, kind in PVP_REWARDS:
        honor, copper = 0, 0
        if rank == 2:
            honor, copper = 5250, 15000
        elif rank == 11:
            copper = 1000000
        rewards.append((rank, sd, item, kind, honor, 0, 0, copper))
    rewards.sort(key=lambda r: (r[0], r[1], r[2]))
    seals.sort()
    weapons.sort(key=lambda w: (w[1], w[2], w[3], w[4], w[0]))
    vendors = {}
    for sd, v in PVP_VENDORS.items():
        vendors[sd] = {k: v[k][0] for k in ("armor", "weapon", "acc", "mount")}
    spots = {}
    for sd, v in PVP_VENDORS.items():
        for k in ("armor", "weapon", "acc", "mount"):
            npc, name = v[k]
            spots[npc] = (name, maps.get(v["map"], 0), v["x"], v["y"], sd)
    return {"sets": out_sets, "weapons": weapons, "seals": seals, "rewards": rewards, "vendors": vendors,
            "rank": PVP_WEAPON_RANK}, spots, names, bad


def slot_of(item, table):
    c = table.get(item)
    if not c:
        return "misc"
    if c[2] in INV:
        return INV[c[2]]
    return CLASS_SLOT.get(c[0], "misc")


def enchant_slot(name):
    m = re.match(r"Enchant (.+?) - ", name or "")
    if m:
        for word, slot in ENCHANT:
            if word in m.group(1):
                return slot
    return "misc"


def enchant_effect(name):
    """The key of what an enchant gives, from its English name; None for anything else."""
    m = re.match(r"Enchant .+? - (.+)$", name or "")
    if m:
        effect = m.group(1).lower()
        for word, key in EFFECTS:
            if word in effect:
                return key
    return None


def read_book():
    out = {}
    line = None
    with open(BOOK, encoding="utf-8") as f:
        for raw in f:
            m = re.match(r"\[(\d+)\]=\{$", raw.strip())
            if m:
                line = int(m.group(1))
                out[line] = []
            elif raw.startswith("{") and line:
                out[line].append([int(x) for x in raw.strip().strip("{},").split(",")])
    return out


def read_craftprofit():
    """train, src, npc and vend of CraftProfit's Data.lua."""
    train, src, npc, vend = {}, {}, {}, set()
    part = None
    with open(CP_DATA, encoding="utf-8") as f:
        for raw in f:
            m = re.match(r"\}, (\w+) = \{", raw)
            if m:
                part = m.group(1)
                continue
            if part == "train":
                m = re.match(r"\[(\d+)\]=(\d+),", raw)
                if m:
                    train[int(m.group(1))] = int(m.group(2))
            elif part == "src":
                m = re.match(r'\[(\d+)\]=\{"(\w)",(\d+)(.*)\},', raw)
                if m:
                    src[int(m.group(1))] = (m.group(2), int(m.group(3)), re.findall(r'"([^"]+)"', m.group(4)))
            elif part == "npc":
                m = re.match(r'\["(.+)"\]=\{(\d+),([\d.]+),([\d.]+)\},', raw)
                if m:
                    npc[m.group(1)] = (int(m.group(2)), float(m.group(3)), float(m.group(4)))
            elif part == "vend":
                m = re.match(r"\[(\d+)\]=true,", raw)
                if m:
                    vend.add(int(m.group(1)))
    return train, src, npc, vend


def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v):
    return "%g" % v


# Content WoW Forever does not have yet. AllTheThings keeps it in its files but comments it
# out: a whole file (a raid or a world event that is not open), or a block whose note says
# so ("not in Forever yet", "isn't in Blackrock Depths yet", "Commented out due to MC").
# A block that is only "until confirmed" says nothing for sure, so its items stay shown
# (owner's decision of 2026-12-06). A block that holds an NPC a sure block names as absent
# is sure too (Lokhtos' shop). An id that any live code of ATT names is never gone.
GONE_CATALOG = ("00 - ", "profession db", "crafted items", ".config")
GONE_SURE = re.compile(r"not in forever|isn't in .* yet|is not in .* yet|commented out due to", re.I)
GONE_LONG = re.compile(r"--\[(=*)\[")
GONE_ID = re.compile(r"\b(i|r|recipe|spell)\(\s*(\d+)")
GONE_NPC = re.compile(r"\bn\(\s*(\d+)|\bqg\s*=\s*(\d+)")
GONE_LINE = re.compile(r"--(?!\[=*\[)[^\n]*")
GONE_CLOSED, GONE_NPC_KIND, GONE_SOD, GONE_HIDDEN = 1, 2, 3, 4
# Recipes the client lists that nothing in WoW Forever teaches: Wowhead's page says "Recipe
# Hidden Until Known" and names no pattern, AllTheThings keeps it under its unknown recipes.
# Hidden like the gone content, also in Craft Profit (owner, 2026-12-12).
NOT_GIVEN = {1217189: "Enchant Bracer - Spell Power"}
# Where AllTheThings names a recipe spell r(...) outside its catalogs: the profession modules list
# what the trainers teach by rank; in a dungeon or zone file the call it stands in says how: a
# quest q(...) teaches it (Gloom'rel's Smelt Dark Iron), an NPC n(...) teaches it (Zap Farflinger's
# Dimensional Ripper - Everlook), an object or item o(...)/i(...) is found or drops (the Journal
# of Jandice Barov teaches Felcloth Bag). Only for a recipe no other source names.
PLACE_DIRS = ("professions", "dungeons & raids", "zones")
PLACE_CALL = {"q": "quest", "n": "trainer", "o": "drop", "i": "drop"}
# Season of Discovery items; WoW Forever's own items come after them (as in Craft Profit's
# generator). A recipe whose pattern is such an item and that no source gives in WoW Forever
# (Wowhead says "unconfirmed in Forever") is hidden with the others (owner, 2026-12-12).
SOD_ITEMS = range(200000, 245000)


def raid_loot():
    """(places, areas): pattern item -> [(area id, boss name or "" for the raid's ordinary
    enemies)], area id -> the raid's English name. What AllTheThings lists for a raid's ordinary
    enemies joins Wowhead's (they share their patterns between the raids); its lists do not tell a
    pattern from other loot, so places holds other items too: ask it only for a pattern."""
    with open(RAID_LOOT, encoding="utf-8") as f:
        dungeons = json.load(f)["dungeons"]
    with open(RAID_WALK, encoding="utf-8") as f:
        walk = json.load(f)
    places, areas = {}, {}
    for key in RAID_KEYS:
        d = dungeons.get(key)
        if not d:
            continue
        area = d["zone"]
        areas[area] = d.get("zoneName") or key
        found = [(z, "") for z in d.get("zoneDrops", [])]
        for b in d.get("bosses", []) + d.get("rares", []):
            found += [(it, b["name"]) for it in b.get("drops", [])]
        for it, boss in found:
            if it.get("class") == 9:
                spots = places.setdefault(it["id"], [])
                if (area, boss) not in spots:
                    spots.append((area, boss))
        for item in (walk.get(key) or {}).get("zone", []):
            spots = places.setdefault(item, [])
            if (area, "") not in spots:
                spots.append((area, ""))
    return places, areas


def att_alive(text):
    """(alive, dead blocks): the text of an AllTheThings file without its comments, and the
    commented-out blocks."""
    parts, dead, i = [], [], 0
    while True:
        m = GONE_LONG.search(text, i)
        if not m:
            parts.append(text[i:])
            break
        parts.append(text[i:m.start()])
        end = text.find("]" + m.group(1) + "]", m.end())
        if end < 0:
            dead.append(text[m.end():])
            break
        dead.append(text[m.end():end])
        i = end + len(m.group(1)) + 2
    return GONE_LINE.sub("", "".join(parts)), dead


def enclosing(text, pos):
    """The name of the innermost call that holds text[pos] ("q" for q(...)), or ""."""
    depth = 0
    for i in range(pos - 1, -1, -1):
        c = text[i]
        if c in ")}":
            depth += 1
        elif c in "({":
            if depth:
                depth -= 1
            elif c == "(":
                m = re.search(r"([A-Za-z_]\w*)\s*$", text[:i])
                return m.group(1) if m else ""
    return ""


def recipe_places(att):
    """Recipe spell -> "trainer", "quest" or "drop" by where AllTheThings names it (PLACE_DIRS)."""
    root = os.path.join(att, ".contrib", ".db", "forever")
    out = {}
    for folder in PLACE_DIRS:
        for dp, _, files in sorted(os.walk(os.path.join(root, folder))):
            for fn in sorted(files):
                if not fn.endswith(".lua"):
                    continue
                with open(os.path.join(dp, fn), encoding="utf-8", errors="replace") as f:
                    alive, _ = att_alive(f.read())
                for m in re.finditer(r"\br\(\s*(\d+)", alive):
                    kind = "trainer" if folder == "professions" else PLACE_CALL.get(enclosing(alive, m.start()))
                    if kind:
                        out.setdefault(int(m.group(1)), kind)
    return out


def load_tool(name, *path):
    """Another tool of ours as a module."""
    import importlib.util
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, "..", *path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def cp_generator():
    """Craft Profit's generator as a module (its ATT pattern pairs and trainer lists)."""
    return load_tool("cp_build_data", "craftprofit", "build_data.py")


def gone_content(att):
    """(items, spells): id -> 1 closed content, 2 an NPC that is not in the game yet."""
    root = os.path.join(att, ".contrib", ".db", "forever")
    live = {"i": set(), "r": set()}
    blocks = []  # (whole file, note, text)
    for dp, _, files in os.walk(root):
        rel = os.path.relpath(dp, root)
        if rel.startswith(GONE_CATALOG):
            continue
        for fn in files:
            if not fn.endswith(".lua"):
                continue
            with open(os.path.join(dp, fn), encoding="utf-8", errors="replace") as f:
                text = f.read()
            alive, dead = att_alive(text)
            ids = GONE_ID.findall(alive)
            for k, v in ids:
                live["r" if k in ("r", "recipe", "spell") else "i"].add(int(v))
            whole = not ids and bool(dead)
            for d in dead:
                blocks.append((whole, d.split("\n", 1)[0], d))
    absent = set()
    for whole, note, d in blocks:
        if not whole and re.search(r"(?:isn't|is not) in .* yet", note):
            absent.update(int(a or b) for a, b in GONE_NPC.findall(d))
    items, spells = {}, {}
    for whole, note, d in blocks:
        if whole or GONE_SURE.search(note):
            kind = GONE_NPC_KIND if re.search(r"(?:isn't|is not) in .* yet", note) else GONE_CLOSED
        elif any(int(a or b) in absent for a, b in GONE_NPC.findall(d)):
            kind = GONE_NPC_KIND
        else:
            continue
        for k, v in GONE_ID.findall(d):
            v = int(v)
            if k in ("r", "recipe", "spell"):
                if v not in live["r"]:
                    spells.setdefault(v, kind)
            elif v not in live["i"]:
                items.setdefault(v, kind)
    return items, spells


def build(att):
    book = read_book()
    train, src, cp_npc, cp_vend = read_craftprofit()
    with open(WOWHEAD, encoding="utf-8") as f:
        wh = {r["spell"]: r for s in json.load(f)["skills"].values() for r in s["recipes"]}
    walk, att_items, att_npcs, tags, faction_names = read_att(att)
    table = item_table(att)
    search = search_table(att)
    with open(OFFICERS_FILE, encoding="utf-8") as f:
        officers = json.load(f)["factions"]
    faction_names.update(NAMES)

    # a faction ATT has no vendor for yet: its items from the client's item export
    hand_level = {}
    for fid, found in rep_items(att, set(QUARTERMASTERS)).items():
        who = QUARTERMASTERS[fid]
        rows = walk.rows.setdefault(fid, {})
        for item, (standing, level, name) in found.items():
            hand_level[item] = level
            if item not in rows:
                rows[item] = [item, standing, 0, 0, who[0], who[4]]
                if name:
                    att_items.setdefault(item, name)

    for fid, found in rep_items(att).items():
        for item in sorted(set(found) & set(FACTION_ITEMS)):
            standing, level, name = found[item]
            hand_level[item] = level
            walk.rows.setdefault(fid, {}).setdefault(item, [item, standing, 0, 0, FACTION_ITEMS[item], ""])
            att_items.setdefault(item, name)

    for item, (fid, standing, npc, name) in FACTION_GUIDES.items():
        row = walk.rows.setdefault(fid, {}).setdefault(item, [item, standing, 0, 0, npc, ""])
        row[1] = row[1] or standing  # ATT may list the item one day and still name no standing
        att_items.setdefault(item, name)

    # What a battleground's supply officer asks a standing for on Wowhead's page and ATT does not
    # list under him: the rations, bandages and potions. He is who sells the faction's other goods.
    supplies = {(int(fid), int(item)): v for fid, found in officers.items() for item, v in found.items()
                if v[0] and int(item) not in walk.rows.get(int(fid), {})}
    given = load_tool("items_check", "items", "check.py").given
    db_names = item_names(att, {item for _, item in supplies})
    for (fid, item), (standing, level) in sorted(supplies.items()):
        rows = walk.rows.get(fid)
        if not rows or item not in db_names or not given(item):
            continue
        # the shared goods come under the officer of each side, so the seller names the side too
        npc, side = collections.Counter((r[4], r[5]) for r in rows.values() if r[4]).most_common(1)[0][0]
        rows[item] = [item, standing, 0, 0, npc, side]
        hand_level[item] = level
        att_items.setdefault(item, db_names[item])

    # a pattern's reputation: pattern item -> (faction, standing)
    rep_of = {}
    for fid, rows in walk.rows.items():
        for item, row in rows.items():
            old = rep_of.get(item)
            if not old or (row[1] or 99) < (old[1] or 99):
                rep_of[item] = (fid, row[1])

    recipes, pat, by_pattern, npcs, fx = {}, {}, {}, {}, {}
    cp = cp_generator()
    # a pattern AllTheThings pairs with its recipe, for a recipe no other source gives one
    # (Plans: Officer's Wristguard, sold for the trade camp's currency)
    att_pattern = {}
    for item, spell in sorted(cp.att_teaches(att).items()):
        att_pattern.setdefault(spell, item)
    places = recipe_places(att)
    taught = cp.TRAINER_HAND | cp.TRAINER_TOO
    raid_places, raid_areas = raid_loot()
    rdrop = {}
    for line in LINES:
        rows = []
        for b in book.get(line, []):
            spell, item, count, learn, yellow, grey, free, has_pattern = b[:8]
            w = wh.get(spell) or {}
            s = src.get(spell)
            pattern = (s[1] if s else 0) or (w.get("pattern") or 0) or att_pattern.get(spell, 0)
            if not has_pattern and pattern in rep_of:
                has_pattern = True  # its pattern is a faction's ware
            if free:
                kind, ref = "starter", 0
            elif not has_pattern:
                # A trainer only when something says so (a price or Wowhead's trainer source):
                # a recipe nobody knows a source for is "other", never a trainer's.
                codes = w.get("source") or []
                cost = train.get(spell) or w.get("trainingcost") or 0
                if cost or WH_TRAINER in codes or spell in taught or places.get(spell) == "trainer":
                    kind, ref = "trainer", cost
                elif WH_QUEST in codes or places.get(spell) == "quest":
                    kind, ref = "quest", 0
                elif WH_DROP in codes or WH_FISHED in codes or places.get(spell) == "drop":
                    kind, ref = "drop", 0
                else:
                    # the pattern stays its ref, so a closed one hides it (Greater Dreamless Sleep)
                    kind, ref = "other", pattern
            else:
                # the pattern's own sources too (Plans: Frostguard drops from Foreman Marcrid)
                codes = (w.get("source") or []) + ((w.get("patternSource") or {}).get("source") or [])
                ref = pattern
                if spell in cp.TRAINER_TOO:
                    # a trainer teaches it besides the pattern the specialists make
                    kind, ref = "trainer", train.get(spell, 0)
                elif pattern in rep_of:
                    kind = "rep"
                elif s and s[0] == "v":
                    kind = "vendor"
                    pat[pattern] = s[2]
                    for who in s[2]:
                        name = who.rsplit("|", 1)[0]
                        if name in cp_npc:
                            npcs[name] = (name, -cp_npc[name][0]) + cp_npc[name][1:] + (who.rsplit("|", 1)[1],)
                elif (s and s[0] == "q") or WH_QUEST in codes:
                    kind = "quest"
                elif (s and s[0] == "d") or WH_DROP in codes:
                    kind = "drop"
                elif WH_VENDOR in codes:
                    kind = "vendor"
                else:
                    kind = "other"
                # a raid's drop that no other source names ("r" in Craft Profit's data): where
                if kind == "other" and places.get(spell) in ("quest", "drop"):
                    kind = places[spell]
                if kind == "other" and pattern in raid_places:
                    kind = "drop"
                    rdrop[pattern] = raid_places[pattern]
                # a drop whose droppers the Forever data now names (the Legashi of Hyjal Summit):
                # the raid's ordinary enemies still say where; a boss's list is left out, since a
                # raid boss's page also lists world drops (Onyxia's)
                elif kind == "drop" and pattern in raid_places:
                    trash = [p for p in raid_places[pattern] if not p[1]]
                    if trash:
                        rdrop[pattern] = trash
                if pattern:
                    by_pattern[pattern] = (line, spell)
            slot = slot_of(item, table) if item else enchant_slot(w.get("name"))
            if not item and enchant_effect(w.get("name")):
                fx[spell] = enchant_effect(w.get("name"))
            rows.append([spell, item, count, learn, yellow, grey, SLOTS.index(slot) + 1, KINDS[kind], ref] + b[8:])
        recipes[line] = rows

    rep, names = {}, {}
    for fid, rows in walk.rows.items():
        out = []
        for item, (_, standing, cost, cur, npc, side, *giver) in rows.items():
            standing, level = standing_of(item, fid, standing, search, officers)
            level = level or hand_level.get(item, 0)
            # the officer outside the battleground is the one a player can walk to
            if walk.subs.get(npc) in walk.npcs:
                npc = walk.subs[npc]
            # a quest reward no vendor sells names the quest's giver
            if not npc and giver and giver[0] and (giver[0] in walk.npcs or giver[0] in walk.givers):
                npc = giver[0]
            c = table.get(item)
            tag = tags.get(item, "")
            if item in by_pattern or (c and c[0] == 9) or tag == "RECIPE!":
                kind = "r"
            elif tag == "MOUNT!":
                kind = "m"
            elif tag == "PET!":
                kind = "p"
            elif tag == "TOY!":
                kind = "t"
            elif c and c[2] in INV and c[2] not in (18, 27):
                kind = "g"
            elif c and (c[0] == 1 or c[2] in (18, 27)):
                kind = "b"
            else:
                kind = "o"
            line, spell = by_pattern.get(item, (0, 0))
            # a pattern a faction's vendor sells with no standing named asks for none (owner,
            # 2026-12-09: Aisarra Nightmeadow sells hers to anyone): Neutral, never "not known"
            if not standing and kind == "r":
                standing = NEUTRAL
            row = [item, standing, cost, cur, npc, kind, SLOTS.index(slot_of(item, table)) + 1, line, spell, level]
            # a quest's reward: the quest, so the window knows once it was done
            quest = giver[1] if len(giver) > 1 and not cost else 0
            # and, unless that one repeats, every other one that gives it (the pattern not chosen
            # before, at a higher standing)
            more = [n for s, q in sorted(walk.gives.get((fid, item), ())) if q != quest for n in (s, q)] if quest > 0 else []
            out.append(row + ([quest] + ([more] if more else []) if quest else []))
            if item in att_items:
                names[item] = att_items[item]
            if isinstance(npc, str) and fid in QUARTERMASTERS:
                npcs[npc] = QUARTERMASTERS[fid]
            elif npc and (npc in walk.npcs or npc in walk.givers):
                m, x, y, s = walk.npcs.get(npc) or walk.givers[npc]
                npcs[npc] = (att_npcs.get(npc, ""), m, x, y, s or side)
        rep[fid] = sorted(out, key=lambda r: (r[1] or 99, r[5], r[7], names.get(r[0], ""), r[9], r[0]))

    def group(fid):
        if fid in FOREVER or fid >= FOREVER_FROM:
            return "forever"
        return "city" if fid in CITY else "classic"

    order = {"forever": 0, "classic": 1, "city": 2}
    factions = []
    for fid in rep:
        sides = {r[5] for r in walk.rows[fid].values()}
        side = SIDE.get(fid) or (sides.pop() if len(sides) == 1 else "")
        factions.append((fid, faction_names.get(fid, "Faction %d" % fid), side, group(fid)))
    factions.sort(key=lambda f: (order[f[3]], -len(rep[f[0]]), f[1]))
    used = {row[i] for rows in recipes.values() for row in rows for i in range(9, len(row), 2)}
    vend = cp_vend & used
    world, unknown = world_drops(att, table, search)
    for row in world:
        if row[0] in att_items:
            names[row[0]] = att_items[row[0]]
    t0_rows, t0_sets, t0_drops, t0_names = tier0(att, table, search)
    listed = {row[0] for row in world}
    world += [r for r in t0_rows if r[0] not in listed]
    world.sort(key=lambda r: (-r[6], -r[5], r[0]))
    names.update(t0_names)
    cur, real, spots, lost = reals(att, table, search, walk.maps, slot_of)
    for row in real:
        if row[0] in att_items:
            names[row[0]] = att_items[row[0]]
        if row[9] in spots:
            npcs[row[9]] = (att_npcs.get(row[9], ""),) + spots[row[9]]
    gone_items, gone_spells = gone_content(att)
    gone = {"s": {}, "i": {}}
    for rows in recipes.values():
        for row in rows:
            spell, kind, ref = row[0], row[7], row[8]
            why = gone_spells.get(spell) or (kind != KINDS["trainer"] and ref and gone_items.get(ref))
            if why and kind != KINDS["trainer"] and ref in raid_places:
                why = None  # it drops in a raid that is open
            if not why and kind == KINDS["other"] and ref in SOD_ITEMS:
                why = GONE_SOD
            if not why and spell in NOT_GIVEN:
                why = GONE_HIDDEN
            if why:
                gone["s"][spell] = why
    used_items = {r[0] for rows in rep.values() for r in rows} | {r[0] for r in world} | {r[0] for r in real}
    for item in used_items:
        if item in gone_items:
            gone["i"][item] = gone_items[item]
    pv, pv_spots, pv_names, pv_bad = pvp(att, table, search, walk.maps)
    npcs.update(pv_spots)
    for item, name in pv_names.items():
        names.setdefault(item, name)
    pv["bad"] = pv_bad
    fair = faire(att, table, search, walk.maps, slot_of)
    if fair:
        npcs.update(fair["places"])
        for item, name in fair["names"].items():
            names.setdefault(item, name)
    return (recipes, pat, factions, rep, npcs, names, fx, vend, world, unknown, (cur, real, lost),
            (t0_sets, t0_drops, rdrop, raid_areas), gone, pv, fair)


def lua(recipes, pat, factions, rep, npcs, names, fx, vend, world, real, t0, gone, pv, fair=None):
    out = [
        "-- Generated by tools/treasury/build_data.py from the WoW Forever profession pages of Wowhead,",
        "-- the QuestieDB Forever data (GPLv3, https://github.com/Questie/QuestieDB) as Craft Profit",
        "-- reads them, and AllTheThings' WoW Forever data (MIT,",
        "-- https://github.com/ATTWoWAddon/AllTheThings). Do not edit by hand.",
        "local _, ns = ...",
        "ns.Data = {",
        "slots = {%s}," % ",".join(quote(s) for s in SLOTS),
        "lines = {%s}," % ",".join(str(x) for x in LINES),
        "recipes = {",
    ]
    for line in LINES:
        out.append("[%d]={" % line)
        for row in recipes[line]:
            out.append("{%s}," % ",".join(str(v) for v in row))
        out.append("},")
    out.append("}, pat = {")
    for k in sorted(pat):
        out.append("[%d]={%s}," % (k, ",".join(quote(v) for v in pat[k])))
    out.append("}, factions = {")
    for fid, name, side, grp in factions:
        out.append("{%d,%s,%s,%s}," % (fid, quote(name), quote(side), quote(grp)))
    out.append("}, rep = {")
    for fid, _, _, _ in factions:
        out.append("[%d]={" % fid)
        for r in rep[fid]:
            npc = quote(r[4]) if isinstance(r[4], str) else str(r[4])
            out.append("{%d,%d,%d,%d,%s,%s,%d,%d,%d,%d%s}," % (r[0], r[1], r[2], r[3], npc, quote(r[5]), r[6], r[7],
                                                              r[8], r[9], "".join(",%d" % r[10] for _ in r[10:11])
                                                              + "".join(",{%s}" % ",".join(map(str, m)) for m in r[11:12])))
        out.append("},")
    out.append("}, npc = {")
    for k in sorted(npcs, key=str):
        name, m, x, y, side = npcs[k]
        key = "[%d]" % k if isinstance(k, int) else "[%s]" % quote(k)
        out.append("%s={%s,%d,%s,%s,%s}," % (key, quote(name), m, num(x), num(y), quote(side)))
    out.append("}, names = {")
    for k in sorted(names):
        out.append("[%d]=%s," % (k, quote(names[k])))
    out.append("}, fx = {")
    for k in sorted(fx):
        out.append("[%d]=%s," % (k, quote(fx[k])))
    out.append("}, vend = {")
    for k in sorted(vend):
        out.append("[%d]=true," % k)
    out.append("}, world = {")
    for row in world:
        out.append("{%s}," % ",".join(str(v) for v in row))
    out.append("}, real = { cur = %d, rows = {" % real[0])
    for row in real[1]:
        out.append("{%s}," % ",".join(str(v) for v in row))
    out.append("} }, t0 = { sets = {")
    for name, cls in t0[0]:
        out.append("{%s,%d}," % (quote(name), cls))
    out.append("}, drops = {")
    for item in sorted(t0[1]):
        out.append("[%d]={%s}," % (item, ",".join("{%d,%s}" % (a, quote(b)) for a, b in t0[1][item])))
    out.append("} }, rdrop = { areas = {")
    for area in sorted(t0[3]):
        out.append("[%d]=%s," % (area, quote(t0[3][area])))
    out.append("}, drops = {")
    for item in sorted(t0[2]):
        out.append("[%d]={%s}," % (item, ",".join("{%d,%s}" % (a, quote(b)) for a, b in t0[2][item])))
    out.append("} }, gone = { s = {")
    for k in sorted(gone["s"]):
        out.append("[%d]=%d," % (k, gone["s"][k]))
    out.append("}, i = {")
    for k in sorted(gone["i"]):
        out.append("[%d]=%d," % (k, gone["i"][k]))
    out.append("} }, pvp = { honor = %d, rank = %d, marks = {%s}, seals = {" % (
        PVP_HONOR, pv["rank"], ",".join(str(m) for m in PVP_MARKS)))
    for row in pv["seals"]:
        out.append("{%s}," % ",".join(str(v) for v in row))
    out.append("}, sets = {")
    for sd, cls, rare, epic, pieces in pv["sets"]:
        out.append("{%s,%d,%s,%s,{%s}}," % (quote(sd), cls, quote(rare), quote(epic),
                                             ",".join("{%s}" % ",".join(str(v) for v in p) for p in pieces)))
    out.append("}, weapons = {")
    for row in pv["weapons"]:
        out.append("{%d,%s,%s}," % (row[0], quote(row[1]), ",".join(str(v) for v in row[2:])))
    out.append("}, rewards = {")
    for row in pv["rewards"]:
        out.append("{%d,%s,%d,%s,%s}," % (row[0], quote(row[1]), row[2], quote(row[3]),
                                          ",".join(str(v) for v in row[4:])))
    out.append("}, vendors = {")
    for sd in sorted(pv["vendors"]):
        v = pv["vendors"][sd]
        out.append("%s={armor=%d,weapon=%d,acc=%d,mount=%d}," % (sd, v["armor"], v["weapon"], v["acc"], v["mount"]))
    out.append("} }")
    if fair:
        out.append(", fair = { cur = %d, faction = %d, maps = {%s}, tiers = {%s}, rows = {" % (
            FAIR_CUR, FAIR_FACTION, ",".join(str(m) for m in fair["maps"]), ",".join(str(t) for t in fair["tiers"])))
        for row in fair["rows"]:
            out.append("{%s%s}," % (",".join(str(v) for v in row[:11]), row[11] and ("," + row[11]) or ""))
        out.append("} }")
    out.append("}")
    return "\n".join(out) + "\n"


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    recipes, pat, factions, rep, npcs, names, fx, vend, world, unknown, real, t0, gone, pv, fair = build(sys.argv[1])
    total = sum(len(v) for v in recipes.values())
    items = sum(len(v) for v in rep.values())
    if pv["bad"]:
        sys.exit("PvP pieces of one slot or weapon type with different costs: %s" % pv["bad"])
    if len(pv["sets"]) < 20 or len(pv["weapons"]) < 30 or len(pv["seals"]) != 8:
        sys.exit("too little PvP data (%d sets, %d weapons, %d seals)"
                 % (len(pv["sets"]), len(pv["weapons"]), len(pv["seals"])))
    if total < 1500 or len(factions) < 20 or items < 300 or len(world) < 200 or len(real[1]) < 30:
        sys.exit("too little data (%d recipes, %d factions, %d reputation items, %d world drops, "
                 "%d items for Reals): are the inputs right?"
                 % (total, len(factions), items, len(world), len(real[1])))
    if fair:
        parts = [sum(1 for r in fair["rows"] if r[1] == i + 1) for i in range(len(FAIR_PARTS))]
        if parts[0] != 4 or parts[1] < 10 or parts[3] < 20 or len(fair["tiers"]) != 5:
            sys.exit("too little Darkmoon Faire data (decks, tickets, gold, turn-ins: %s)" % parts)
        print("Darkmoon Faire: %d deck trinkets, %d for tickets, %d for gold, %d turn-ins" % tuple(parts))
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(lua(recipes, pat, factions, rep, npcs, names, fx, vend, world, real, t0, gone, pv, fair))
    print("not in the game yet: %d recipes, %d items" % (len(gone["s"]), len(gone["i"])))
    print("%d recipes, %d factions with %d items, %d places, %d world drops, %d items for Reals -> %s"
          % (total, len(factions), items, len(npcs), len(world), len(real[1]), OUT))
    if unknown:
        print("world drop gear with no quality in the client's table or world-items.json (left out): %s"
              % ", ".join(str(i) for i in unknown))
    if real[2]:
        print("items sold for Reals that no client table knows (left out): %s"
              % ", ".join(str(i) for i in real[2]))


if __name__ == "__main__":
    main()
