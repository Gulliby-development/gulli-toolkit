"""Builds Gulli-WorthIt/Data.lua from the QuestieDB Forever data.

    python3 tools/worthit/build_data.py <questiedb-checkout>
    python3 tools/worthit/build_data.py <questiedb-checkout> --unlinked

A reward worth a quest is an item of one of KINDS (by item class and subclass) that a quest gives
(the item data's `questRewards`, plus the hand list EXTRA for what the data does not link). For
each such quest: its chain back to the first step, and for every step who gives it and where,
who takes it back, and where its work is (the zone with the most spawns of what it asks for).
Repeatable quests and the quests in EXCLUDE are left out.

Class quests come from the Wowhead snapshot CLASS_SNAPSHOT (WoW Forever's class-specific
quests that give an item, collected on a player's computer since Wowhead refuses servers): each
one QuestieDB knows gets the same chain and places, and goes into D.class with the items it
gives (CLASS_ITEM_CLASSES only) and its class mask. Raids Forever has not opened (CLOSED_RAIDS),
profession quests (a quest sort that is no class's, for more than one class) and quests above
level 60 are left out.

Library books come from the librarians (TAKERS): every quest for no one class they take back that asks for
one item is a book's hand-in, and that item lies on a world object whose spawns are its places
(BOOK_PLACES adds a place the data lacks). The milestone quests (TIERS, with the number of books
the game asks for, which no data holds) give their rewards from the item data's `questRewards`,
plus TIER_ITEMS where the data does not link them. D.books, D.librarian and D.tiers.

`--unlinked` lists the Forever items of a kind that no quest, drop or vendor gives and that are
not in seen.txt: candidates for EXTRA once players find their quest.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "questcleaner"))
import questie  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "Gulli-WorthIt", "Data.lua")
SEEN = os.path.join(HERE, "seen.txt")
CLASS_SNAPSHOT = os.path.join(HERE, "wowhead-classquests.json")

# questKeys, npcKeys, objectKeys, itemKeys of QuestieDB (src/meta/*Meta.lua).
Q_NAME, Q_STARTED_BY, Q_FINISHED_BY, Q_REQ_LEVEL, Q_LEVEL, Q_RACES, Q_CLASSES = 1, 2, 3, 4, 5, 6, 7
Q_OBJECTIVES, Q_PRE_GROUP, Q_PRE_SINGLE, Q_SPECIAL = 10, 12, 13, 24
REPEATABLE = 1
N_NAME, N_SPAWNS, N_ZONE, N_FACTION = 1, 7, 9, 13
O_NAME, O_SPAWNS, O_ZONE = 1, 4, 5
I_NAME, I_NPC_DROPS, I_OBJECT_DROPS, I_ITEM_DROPS, I_QUEST_REWARDS, I_CLASS, I_SUBCLASS, I_VENDORS = 1, 2, 3, 4, 6, 12, 13, 14
FOREVER_ITEMS = 200000

# The kinds of reward, in window order: key and the test on (item class, subclass). A new kind is
# a row here, a KIND_<KEY> text in every language and an icon in ns.KIND_ICON; the window needs
# no change.
KINDS = [
    ("bag", lambda c, s: c == 1 and (s or 0) == 0),
    ("ammo", lambda c, s: c == 11),
    ("soul", lambda c, s: c == 1 and s == 1),
    ("prof", lambda c, s: c == 1 and (s or 0) >= 2),
    ("secret", lambda c, s: False),
]

# Lasting rewards no item class marks, or that a hidden quest gives: item id -> (kind of KINDS,
# what it is: xp, pet, toy, gear; the window's GAIN_<WHAT> and SHORT_<WHAT> texts). A kind used
# only here tests False above, so it keeps its place in the window order. A secret goes in here
# only once players found the whole way to it (a guide or the quest's page, named in a comment).
ITEM_KINDS = {
    211527: ("secret", "xp"),    # Cozy Sleeping Bag: sleeping in it gives up to +3% XP (This Must Be The Place)
    275682: ("secret", "pet"),   # Excitable Slime: /dance with the Undercity canal slime (WRIGGLE.)
    277206: ("secret", "gear"),  # Brilliant Cloak: Strahnbrad Mystery, from the Singed Note
    280456: ("secret", "pet"),   # Weevil K. Neevil: My Little Friends, Amaryllis Webb in Elwynn
    276188: ("secret", "gear"),  # Eluvi'ana: the solved first part of the Dawn Waker secret
}

# Secrets no quest gives: the item lies somewhere or a hidden creature gives it. Each gets a
# made-up quest id, minus the item's id, and the place to go: an NPC of the data (`npc`) or a
# place by hand (`at`: label, area, x, y). The window counts one as got when the game says the
# toy or pet is known, or the item is in the bags (wowhandbook.com/secrets, the ATT data).
SPOTS = [
    # Traveler's Symbols: a ledge in Blackrock Depths; the pin is the dungeon's entrance
    {"item": 221315, "what": "toy", "level": 55, "req": 50, "at": ("Blackrock Depths", 46, 29.4, 37.6)},
    # Musical Gustjumper: /sing to the frogs on the rock above the waterfall, Zephras Isle
    {"item": 268109, "what": "pet", "level": 5, "req": 1, "npc": 259843},
    # Baby Crocolisk: a drop of the Sewer Beast, level 50, in the Stormwind canals
    {"item": 282047, "what": "pet", "level": 50, "req": 45, "npc": 3581, "side": "A"},
    # Eluvi'tor and the Shen'dorei Wisp: the end of the Dawn Waker secret, solved 2026-12-10, at
    # Altairus on Zephras Isle (wowhead.com/forever/news/...-384178, warcraft-secrets.com/guides/
    # eluvitor-the-dawn-waker); level as the Libram of Binding quest 98685. `name` until QuestieDB
    # has the items.
    {"item": 284042, "what": "gear", "level": 60, "req": 54, "npc": 251461, "name": "Eluvi'tor"},
    {"item": 282291, "what": "pet", "level": 60, "req": 54, "npc": 251461, "name": "Shen'dorei Wisp"},
    # Scarlet Hearthstone: a drop of High General Abbendis, a rare elite in Tyr's Hand (AllTheThings;
    # umbralmarket.com/forever/secrets/scarlet-hearthstone). Wowhead has her as npc 243893 too,
    # which QuestieDB has without a spawn.
    {"item": 284164, "what": "toy", "level": 60, "req": 55, "npc": 10828},
]

# Where a quest's work is when its objectives do not say (area, x, y): the Strahnbrad forge.
WORK_FIX = {95534: (36, 59.4, 46.4)}

# Quest levels the data gives as -1 (the quest takes the player's level): the level players do it at.
LEVEL_FIX = {97029: 14, 93161: 14}

# Rewards the data does not link to their quest: (item id, quest id). Only with a source a
# player can check (the quest's page), named in a comment.
EXTRA = [
    (260307, 93269),  # Hyjal Postal Satchel: Top of the Post (wowhead.com/forever/quest=93269)
    (1652, 79192),    # Sturdy Lunchbox, the other choice of Stepping Stones (wowhead.com/forever/quest=79192)
    # Big Bauble Bag, 22 slots, added to The Wild King Must Die by a hotfix
    # (method.gg/wow-forever/how-to-get-the-big-bauble-bag-in-wow-forever)
    (294110, 99602),
]

# Items of EXTRA that QuestieDB does not have yet: item id -> (English name, item class, subclass).
# Drop a row once QuestieDB has the item.
ITEMS_HAND = {
    294110: ("Big Bauble Bag", 1, 0),
}

# Quests that give such an item but are no one-time quest a levelling player can do.
EXCLUDE = {
    9223,  # Superior Armaments of Battle: a reputation hand-in like its repeatable twins
    7634,  # Ancient Sinew Wrapped Lamina: needs a Molten Core drop, and Forever has no Molten Core
}

# Class quests: the item classes worth listing (bags, weapons, armour, totems and other class
# reagents, quivers), Wowhead's quest sorts of the classes, and the raids Forever has not opened
# (Zul'Gurub, Ruins and Temple of Ahn'Qiraj, Molten Core, Blackwing Lair, Naxxramas). A raid
# that opens leaves CLOSED_RAIDS.
CLASS_ITEM_CLASSES = {1, 2, 4, 5, 11}
CLASS_SORTS = {-61, -81, -82, -141, -161, -162, -261, -262, -263}
CLOSED_RAIDS = {1977, 3429, 3428, 2717, 2677, 3456}
MAX_LEVEL = 60

# Class quests of WoW Forever that the Wowhead snapshot misses, with the reason; their items come
# from the item data's `questRewards`. Only a quest QuestieDB's Forever data has.
CLASS_EXTRA = {
    97257: "Call of Fire for the Forever Horde shamans of Olariaan Swiftburn: Fire Totem",
    1782: "Furen's Armor, the warriors' Fire Hardened Mail chain: Fire Hardened Hauberk",
    # The class books of Dire Maul, handed in at its library: a Royal Seal of Eldre'Thalas each
    7498: "Garona: A Study on Stealth and Treachery, rogue", 7499: "Codex of Defense, warrior",
    7500: "The Arcanist's Cookbook, mage", 7501: "The Light and How To Swing It, paladin",
    7502: "Harnessing Shadows, warlock", 7503: "The Greatest Race of Hunters, hunter",
    7504: "Holy Bologna, priest", 7505: "Frost Shock and You, shaman", 7506: "The Emerald Dream..., druid",
}
# A quest whose starting item drops in a dungeon that the data gives no spot for: quest -> area id
START_ZONES = {q: 2557 for q in range(7498, 7507)}  # Dire Maul: any wing's bosses, the Dusty Tomes

# Library books. Who takes the books back, Alliance then Horde: the librarians (Garion Wendell in
# Stormwind, Owen Thadd in Undercity) and, for the level 60 books, the mage trainers beside them
# (Jennea Cannon, Oran Snakewrithe); the milestone quests with the books they ask for (from the players' guides:
# Warcraft Tavern, foreverchanges.pro); books that are not in WoW Forever; places the data lacks.
TAKERS = [(211033, 211022), (5497, 7825)]
TIERS = {78150: 10, 79536: 20, 82208: 25, 84394: 35}
TIER_ITEMS = {84394: [281637, 277202, 281636]}  # warcrafttavern.com/forever/guides/library-books
NOT_BOOKS = {81951}  # The Liminal and the Arcane: Season of Discovery only (foreverchanges.pro/library-books)
BOOK_PLACES = {79953: [(8, 61.2, 22.2)]}  # A Luddite's Guide: caged in Fallow Sanctuary (the guides above)

KALIMDOR = [14, 15, 16, 17, 141, 148, 215, 331, 357, 361, 400, 405, 406, 440, 490, 493, 618, 1377,
            1637, 1638, 1657, 2548]
ALLIANCE, HORDE = 1 + 4 + 8 + 64, 2 + 16 + 32 + 128
FOREVER_IDS = 84000  # WoW Forever's own quest ids start here
# Era quests WoW Forever gives under its own ids (QuestieDB's Forever corrections say so): the
# tier 0.5 hand-ins. Only these ranges, since other Era quests have Forever copies beside them.
FOREVER_REPLACED = set(range(8905, 9023))

# The tier 0.5 set (Dungeon Set 2): the four hand-ins of its chain in order, each giving pieces of
# the class's set. QuestieDB links no reward to WoW Forever's copies of these quests, so the
# pieces and the step that gives each come from My BiS List's generator (its wowtbc.gg snapshot,
# `build_sets`); they replace the snapshot's rows of these quests in D.class, marked with the step.
SET_STEPS = ["An Earnest Proposition", "Just Compensation", "Anthion's Parting Words", "Saving the Best for Last"]
CLASS_BIT = {"WARRIOR": 1, "PALADIN": 2, "HUNTER": 4, "ROGUE": 8, "PRIEST": 16, "SHAMAN": 64,
             "MAGE": 128, "WARLOCK": 256, "DRUID": 1024}


def seq(t):
    return [t[k] for k in sorted(t)] if isinstance(t, dict) else []


def lua_str(s):
    return '"' + (s or "").replace("\\", "\\\\").replace('"', '\\"') + '"'


def num(v):
    return ("%.1f" % v).rstrip("0").rstrip(".") if v else "0"


def kind_of(item, iid=None):
    if iid in ITEM_KINDS:
        return ITEM_KINDS[iid][0]
    for key, test in KINDS:
        if test(item.get(I_CLASS), item.get(I_SUBCLASS)):
            return key
    return None


def zones_of(rec, spawns_key, zone_key):
    z = set()
    if rec.get(zone_key):
        z.add(rec[zone_key])
    if isinstance(rec.get(spawns_key), dict):
        z.update(rec[spawns_key].keys())
    return z


def points(rec, spawns_key):
    """zone -> the spawn points on a map (map percent)."""
    out = {}
    for zone, pts in (rec.get(spawns_key) or {}).items() if isinstance(rec.get(spawns_key), dict) else []:
        for p in seq(pts):
            xy = seq(p)
            if len(xy) >= 2 and xy[0] >= 0 and xy[1] >= 0:
                out.setdefault(zone, []).append((xy[0], xy[1]))
            else:
                out.setdefault(zone, [])
    return out


def forever_twin(quests, qid, mask):
    """The quest WoW Forever gives in place of an Era quest of the snapshot, else the quest itself.

    Forever replaces some Era class quests with its own ids (the tier 0.5 hand-ins 8905-9022 by
    84147-84210 and 974xx, given by the new Deliana and Mokvar): the quest of the same name, class
    and side in Forever's own id range. The rewards stay the snapshot's."""
    q = quests.get(qid)
    if not q or qid not in FOREVER_REPLACED:
        return qid
    side = (q.get(Q_RACES) or 0) & (ALLIANCE | HORDE)
    for fid, f in quests.items():
        if (fid >= FOREVER_IDS and f.get(Q_NAME) == q.get(Q_NAME) and (f.get(Q_CLASSES) or 0) == mask
                and (f.get(Q_RACES) or 0) & (ALLIANCE | HORDE) == side):
            return fid
    return qid


def class_links(quests, items, snapshot):
    """(quest, class mask, items) for every class quest of the snapshot worth listing."""
    out = []
    for row in snapshot:
        qid, mask = forever_twin(quests, row["id"], row["classes"]), row["classes"]
        if row["category"] in CLOSED_RAIDS or row["level"] > MAX_LEVEL:
            continue
        if row["category"] not in CLASS_SORTS and bin(mask).count("1") > 1:
            continue
        q = quests.get(qid)
        # a correction stub (a name and texts, no level or class) is no quest of the game
        if not q or not q.get(Q_LEVEL) or qid in EXCLUDE or (q.get(Q_SPECIAL) or 0) % 2 == REPEATABLE:
            continue
        got = []
        for iid in row["rewards"] + row["choices"]:
            it = items.get(iid)
            if iid not in got and (not it or it.get(I_CLASS) in CLASS_ITEM_CLASSES):
                got.append(iid)
        if got:
            out.append((qid, mask, got))
    listed = {qid for qid, _, _ in out}
    for qid in sorted(CLASS_EXTRA):
        q = quests.get(qid)
        if not q or qid in listed:
            continue
        got = sorted(iid for iid, it in items.items()
                     if qid in seq(it.get(I_QUEST_REWARDS) or {}) and it.get(I_CLASS) in CLASS_ITEM_CLASSES)
        if got:
            out.append((qid, q.get(Q_CLASSES) or 0, got))
    return out


def set_pieces():
    """class mask -> step -> the tier 0.5 pieces that step gives, from My BiS List's generator."""
    import importlib.util
    path = os.path.join(HERE, "..", "bislist", "build_data.py")
    spec = importlib.util.spec_from_file_location("bislist_build", path)
    bis = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(bis)
    with open(bis.SNAP, encoding="utf-8") as f:
        snap = json.load(f)
    extra = {}
    if os.path.exists(bis.SET_ITEMS):
        with open(bis.SET_ITEMS, encoding="utf-8") as f:
            extra = json.load(f)
    rows, _, _, steps = bis.build_sets(snap, extra)
    out = {}
    for r in rows:
        if r[2] == "t05" and r[3] in CLASS_BIT:
            for iid in r[7]:
                if steps.get(iid):
                    out.setdefault(CLASS_BIT[r[3]], {}).setdefault(steps[iid], []).append(iid)
    return out


def set_links(quests, classq, pieces):
    """The tier 0.5 hand-ins of WoW Forever (its own ids) with the pieces each gives the class,
    in place of the snapshot's rows of the same quests: (quest, class mask, items, step)."""
    out = [r for r in classq if (quests.get(r[0]) or {}).get(Q_NAME) not in SET_STEPS]
    for qid, q in sorted(quests.items()):
        name, mask = q.get(Q_NAME), q.get(Q_CLASSES) or 0
        if name not in SET_STEPS or qid < FOREVER_IDS or (q.get(Q_SPECIAL) or 0) % 2 == REPEATABLE:
            continue
        step = SET_STEPS.index(name) + 1
        got = sorted((pieces.get(mask) or {}).get(step) or [])
        if got:
            out.append((qid, mask, got, step))
    return out


def build(quests, npcs, objects, items, classq=()):
    def place(rec, spawns_key, zone_key, name_key):
        zs = sorted(zones_of(rec, spawns_key, zone_key))
        zone = rec.get(zone_key) or (zs[0] if zs else 0)
        pts = points(rec, spawns_key).get(zone) or []
        x, y = pts[0] if pts else (0, 0)
        return rec.get(name_key) or "", zone, x, y

    def starter(qid, q):
        # only the dungeon: the item that starts it has the quest's own name
        return ("", START_ZONES[qid], 0, 0) if qid in START_ZONES else who(q, Q_STARTED_BY)

    def who(q, key):
        by = q.get(key) or {}
        for nid in seq(by.get(1) or {}):
            return place(npcs.get(nid) or {}, N_SPAWNS, N_ZONE, N_NAME)
        for oid in seq(by.get(2) or {}):
            return place(objects.get(oid) or {}, O_SPAWNS, O_ZONE, O_NAME)
        if key == Q_STARTED_BY:
            for iid in seq(by.get(3) or {}):
                return item_place(items.get(iid) or {})
        return "", 0, 0, 0

    def item_place(it):
        """An item that starts a quest is taken where it lies or drops: the object that holds it,
        else the mob that drops it and has the most spawns. Named "Item (Source)"."""
        name = it.get(I_NAME) or ""
        best = None
        for oid in seq(it.get(I_OBJECT_DROPS) or {}):
            got = place(objects.get(oid) or {}, O_SPAWNS, O_ZONE, O_NAME)
            if got[1] and (got[2] or got[3]):
                best = got
                break
        if not best:
            most = -1
            for nid in seq(it.get(I_NPC_DROPS) or {}):
                rec = npcs.get(nid) or {}
                got = place(rec, N_SPAWNS, N_ZONE, N_NAME)
                n = sum(len(v) for v in points(rec, N_SPAWNS).values())
                if got[1] and (got[2] or got[3]) and n > most:
                    best, most = got, n
        if not best:
            return name, 0, 0, 0
        label = name if best[0] in ("", name) else "%s (%s)" % (name, best[0])
        return label, best[1], best[2], best[3]

    def takers_by_side(q):
        """side -> (name, area, x, y) of who takes the quest back, when each side has its own."""
        out = {}
        for nid in seq((q.get(Q_FINISHED_BY) or {}).get(1) or {}):
            rec = npcs.get(nid) or {}
            if rec.get(N_FACTION) in ("A", "H") and rec[N_FACTION] not in out:
                out[rec[N_FACTION]] = place(rec, N_SPAWNS, N_ZONE, N_NAME)
        return out

    def faction(q):
        races = q.get(Q_RACES) or 0
        low = races % 2 ** 32
        if races:
            if low & ALLIANCE and not low & HORDE:
                return "A"
            if low & HORDE and not low & ALLIANCE:
                return "H"
            return ""
        # every NPC counts: a quest that the trainers of both sides give (Cenarion Aid, the
        # first step of the priests' Sunken Temple chain) is for both sides
        for key in (Q_STARTED_BY, Q_FINISHED_BY):
            sides = set()
            for nid in seq((q.get(key) or {}).get(1) or {}):
                f = (npcs.get(nid) or {}).get(N_FACTION)
                if f in ("A", "H"):
                    sides.add(f)
            if len(sides) == 1:
                return sides.pop()
            if sides:
                return ""
        return ""

    def work(q, qid=None):
        """Where the quest's work is: the zone with the most spawns of what it asks for, and
        the middle spawn there. 0, 0 for a zone without a map (a dungeon)."""
        if qid in WORK_FIX:
            return WORK_FIX[qid]
        by_zone = {}

        def add(rec, spawns_key):
            for zone, pts in points(rec, spawns_key).items():
                by_zone.setdefault(zone, []).extend(pts or [None])

        obj = q.get(Q_OBJECTIVES) or {}
        for row in seq(obj.get(1) or {}):
            add(npcs.get((seq(row) or [0])[0]) or {}, N_SPAWNS)
        for row in seq(obj.get(2) or {}):
            add(objects.get((seq(row) or [0])[0]) or {}, O_SPAWNS)
        for row in seq(obj.get(3) or {}):
            it = items.get((seq(row) or [0])[0]) or {}
            for nid in seq(it.get(I_NPC_DROPS) or {}):
                add(npcs.get(nid) or {}, N_SPAWNS)
            for oid in seq(it.get(I_OBJECT_DROPS) or {}):
                add(objects.get(oid) or {}, O_SPAWNS)
        if not by_zone:
            return 0, 0, 0
        zone = max(sorted(by_zone), key=lambda z: len(by_zone[z]))
        pts = sorted(p for p in by_zone[zone] if p)
        if not pts:
            return zone, 0, 0
        # the spawn nearest the middle of them all, so the pin is on a real spot
        mx = sum(p[0] for p in pts) / len(pts)
        my = sum(p[1] for p in pts) / len(pts)
        x, y = min(pts, key=lambda p: (p[0] - mx) ** 2 + (p[1] - my) ** 2)
        return zone, x, y

    def pres(qid):
        q = quests.get(qid) or {}
        return seq(q.get(Q_PRE_GROUP) or {}) + seq(q.get(Q_PRE_SINGLE) or {})[:1]

    def depth(qid, seen=()):
        if qid in seen or len(seen) > 30:
            return 0
        return max([1 + depth(p, seen + (qid,)) for p in pres(qid) if p in quests] or [0])

    def chain(qid):
        mask = (quests.get(qid) or {}).get(Q_CLASSES) or 0
        side = ((quests.get(qid) or {}).get(Q_RACES) or 0) % 2 ** 32 & (ALLIANCE | HORDE)

        # Of several quests before (any one opens the step: the tier 0.5 hand-ins of every class
        # and side), one of the quest's own class and side.
        def fits(p):
            pq = quests.get(p) or {}
            pm, ps = pq.get(Q_CLASSES) or 0, (pq.get(Q_RACES) or 0) % 2 ** 32 & (ALLIANCE | HORDE)
            return (not mask or not pm or bool(mask & pm)) and (not side or not ps or bool(side & ps))

        path, cur = [qid], qid
        while len(path) < 40:
            back = [p for p in pres(cur) if p in quests and p not in path]
            singles = [p for p in seq((quests.get(cur) or {}).get(Q_PRE_SINGLE) or {}) if p in quests and p not in path]
            if singles and singles[0] in back and not fits(singles[0]):
                back = [p for p in back if p != singles[0]] + [p for p in singles if fits(p)][:1]
            if not back:
                break
            cur = max(back, key=lambda p: (fits(p), depth(p), -p))
            path.insert(0, cur)
        return path

    links = []
    for iid, it in items.items():
        k = kind_of(it, iid)
        if k:
            for qid in seq(it.get(I_QUEST_REWARDS) or {}):
                links.append((iid, k, qid))
    for iid, qid in EXTRA:
        k = kind_of(items.get(iid) or {}, iid)
        if k and (iid, k, qid) not in links:
            links.append((iid, k, qid))

    def alternatives(qid):
        """The quests of an "any one of" earlier quest, each with the others that may stand for it."""
        q = quests.get(qid) or {}
        single = [p for p in seq(q.get(Q_PRE_SINGLE) or {}) if p in quests]
        return {p: [o for o in single if o != p] for p in single} if len(single) > 1 else {}

    rewards, used, chains, alt = [], set(), {}, {}
    for iid, k, qid in sorted(links, key=lambda r: ((quests.get(r[2]) or {}).get(Q_LEVEL) or 0, r[2], r[0])):
        q = quests.get(qid)
        # a correction stub (a name and texts, no level or class) is no quest of the game
        if not q or not q.get(Q_LEVEL) or qid in EXCLUDE or (q.get(Q_SPECIAL) or 0) % 2 == REPEATABLE:
            continue
        rewards.append((iid, k, qid))
        path = chain(qid)
        for step in path:
            for p, others in alternatives(step).items():
                alt.setdefault(p, [o for o in others])
                used.add(p)
        used.update(path)
        if len(path) > 1:
            chains[qid] = path

    classes = []
    for r in sorted(classq, key=lambda r: ((quests.get(r[0]) or {}).get(Q_LEVEL) or 0, r[0])):
        qid = r[0]
        classes.append((qid, r[1], r[2], r[3] if len(r) > 3 else 0))
        path = chain(qid)
        for step in path:
            for p, others in alternatives(step).items():
                alt.setdefault(p, [o for o in others])
                used.add(p)
        used.update(path)
        if len(path) > 1:
            chains[qid] = path

    rows, sides = {}, {}
    for qid in sorted(used):
        q = quests[qid]
        by_side = takers_by_side(q)
        if len(by_side) > 1:
            sides[qid] = by_side
        rows[qid] = (q.get(Q_NAME) or "", LEVEL_FIX.get(qid, q.get(Q_LEVEL) or 0), q.get(Q_REQ_LEVEL) or 0, q.get(Q_RACES) or 0,
                     q.get(Q_CLASSES) or 0, faction(q)) + starter(qid, q) + who(q, Q_FINISHED_BY) + work(q, qid)
    for spot in SPOTS:
        iid = spot["item"]
        if "npc" in spot:
            label, area, x, y = place(npcs.get(spot["npc"]) or {}, N_SPAWNS, N_ZONE, N_NAME)
            side = spot.get("side") or (npcs.get(spot["npc"]) or {}).get(N_FACTION)
            side = side if side in ("A", "H") else ""
        else:
            (label, area, x, y), side = spot["at"], spot.get("side", "")
        name = (items.get(iid) or {}).get(I_NAME) or spot.get("name", "")
        rewards.append((iid, "secret", -iid))
        rows[-iid] = (name, spot["level"], spot["req"], 0, 0, side, label, area, x, y, label, area, x, y, area, x, y)
    return rewards, rows, chains, alt, classes, sides


def library(quests, npcs, objects, items):
    """(books, takers, tiers): books as (quest, item, level, places, name, taker index), the
    takers as a list of side -> (name, area, x, y), the tiers as (quest, books, required level, items, givers)
    where givers is side -> (name, area, x, y)."""
    def npc_place(nid):
        n = npcs.get(nid) or {}
        pts = points(n, N_SPAWNS)
        zone = n.get(N_ZONE) or (sorted(pts)[0] if pts else 0)
        x, y = (pts.get(zone) or [(0, 0)])[0]
        return n.get(N_NAME) or "", zone, x, y

    def givers(q):
        out = {}
        for nid in seq((q.get(Q_FINISHED_BY) or {}).get(1) or {}):
            side = (npcs.get(nid) or {}).get(N_FACTION)
            if side in ("A", "H") and side not in out:
                out[side] = npc_place(nid)
        return out

    books = []
    for qid, q in sorted(quests.items()):
        ends = set(seq((q.get(Q_FINISHED_BY) or {}).get(1) or {}))
        taker = next((i + 1 for i, ids in enumerate(TAKERS) if ends & set(ids)), None)
        if not taker or qid in TIERS or qid in NOT_BOOKS or q.get(Q_CLASSES):
            continue
        wanted = [seq(r)[0] for r in seq((q.get(Q_OBJECTIVES) or {}).get(3) or {}) if seq(r)]
        if len(wanted) != 1:
            continue
        iid = wanted[0]
        places = []
        for oid in seq((items.get(iid) or {}).get(I_OBJECT_DROPS) or {}):
            for zone, pts in sorted(points(objects.get(oid) or {}, O_SPAWNS).items()):
                for x, y in pts[:1]:
                    places.append((zone, x, y))
        places += [p for p in BOOK_PLACES.get(qid, []) if p not in places]
        books.append((qid, iid, q.get(Q_LEVEL) or 0, places, q.get(Q_NAME) or "", taker))
    books.sort(key=lambda b: (b[2], b[0]))

    takers = []
    for ids in TAKERS:
        by = {}
        for nid in ids:
            side = (npcs.get(nid) or {}).get(N_FACTION)
            if side in ("A", "H"):
                by[side] = npc_place(nid)
        takers.append(by)

    tiers = []
    for qid, need in sorted(TIERS.items(), key=lambda t: t[1]):
        q = quests.get(qid)
        if not q:
            continue
        got = sorted(iid for iid, it in items.items() if qid in seq(it.get(I_QUEST_REWARDS) or {}))
        got += [i for i in TIER_ITEMS.get(qid, []) if i not in got]
        tiers.append((qid, need, q.get(Q_REQ_LEVEL) or 1, got, givers(q)))
    return books, takers, tiers


def unlinked(items):
    seen = set()
    if os.path.exists(SEEN):
        for line in open(SEEN, encoding="utf-8"):
            line = line.split("#")[0].strip()
            if line:
                seen.add(int(line))
    out = []
    for iid, it in sorted(items.items()):
        if iid < FOREVER_ITEMS or iid in seen or not kind_of(it) or "(DNT)" in str(it.get(I_NAME) or ""):
            continue
        if any(seq(it.get(k) or {}) for k in (I_QUEST_REWARDS, I_NPC_DROPS, I_OBJECT_DROPS, I_ITEM_DROPS, I_VENDORS)):
            continue
        if any(iid == e[0] for e in EXTRA):
            continue
        out.append((iid, it.get(I_NAME) or "", kind_of(it)))
    return out


def write(rewards, rows, chains, names, alt=None, classes=(), lib=None, sides=None):
    lines = [
        "-- Generated by tools/worthit/build_data.py from QuestieDB (Forever data). Do not edit.",
        "-- Quest data (c) the Questie team and contributors, GPLv3.",
        "local _, ns = ...",
        "local D = {}",
        "ns.Data = D",
        "",
        "-- The kinds of reward, in window order.",
        "D.kinds = {%s}" % ",".join(lua_str(k) for k, _ in KINDS),
        "",
        "-- Rewards: { item, kind, the quest that gives it }, lowest quest level first.",
        "D.rewards = {",
    ]
    for iid, k, qid in rewards:
        lines.append("{%d,%s,%d}, -- %s" % (iid, lua_str(k), qid, names.get(iid, "")))
    perks = dict((iid, what) for iid, (_, what) in ITEM_KINDS.items())
    perks.update((s["item"], s["what"]) for s in SPOTS)
    lines += ["}", "",
              "-- What a reward that is no bag gives: item -> xp, pet, toy or gear. A negative quest id of",
              "-- D.rewards is a secret no quest gives (minus the item's id); its D.quest row is the place.",
              "D.perk = {"]
    lines += ["[%d]=%s," % (iid, lua_str(perks[iid])) for iid in sorted(perks)]
    lines += ["}", "", "-- Quest -> who takes it back on each side, when the sides have their own: { A = { name, area, x, y }, H = ... }.",
              "D.sides = {"]
    for qid in sorted(sides or {}):
        by = sides[qid]
        lines.append("[%d]={%s}," % (qid, ",".join("%s={%s,%d,%s,%s}" % (sd, lua_str(by[sd][0]), by[sd][1], num(by[sd][2]), num(by[sd][3])) for sd in sorted(by))))
    lines += ["}", "",
              "-- Class quests: { quest, class mask (1 warrior ... 1024 druid), items it gives, the step of the",
              "--   tier 0.5 set's chain it is (1-4) or nil }, lowest level first.",
              "D.class = {"]
    for qid, mask, got, step in classes:
        lines.append("{%d,%d,{%s}%s}, -- %s" % (qid, mask, ",".join(str(i) for i in got),
                                               ",%d" % step if step else "", rows[qid][0]))
    lines += ["}", "",
              "-- Quest -> { English name, level, required level, race mask, class mask, side (A, H or \"\"),",
              "--   giver, its area, x, y, who takes it back, area, x, y, the area of its work, x, y }.",
              "-- x, y are map percent; 0, 0 is a place with no map (a dungeon) or one the data lacks.",
              "D.quest = {"]
    for qid in sorted(rows):
        r = rows[qid]
        lines.append("[%d]={%s,%d,%d,%d,%d,%s,%s,%d,%s,%s,%s,%d,%s,%s,%d,%s,%s}," % (
            qid, lua_str(r[0]), r[1], r[2], r[3], r[4], lua_str(r[5]),
            lua_str(r[6]), r[7], num(r[8]), num(r[9]), lua_str(r[10]), r[11], num(r[12]), num(r[13]),
            r[14], num(r[15]), num(r[16])))
    lines += ["}", "", "-- Reward quest -> its chain, first step first (only chains of two steps or more).", "D.chain = {"]
    for qid in sorted(chains):
        lines.append("[%d]={%s}," % (qid, ",".join(str(x) for x in chains[qid])))
    lines += ["}", "", "-- Step -> the quests that may stand for it (an \"any one of\" earlier quest, one per side).",
              "D.alt = {"]
    for qid in sorted(alt or {}):
        lines.append("[%d]={%s}," % (qid, ",".join(str(x) for x in alt[qid])))
    books, takers, tiers = lib or ([], [], [])

    def place(p):
        return "{%s,%d,%s,%s}" % (lua_str(p[0]), p[1], num(p[2]), num(p[3]))

    lines += ["}", "",
              "-- Library books: { hand-in quest, the book (item), the quest's level, { area, x, y, area, x, y ... }",
              "--   (where it lies; a book in two places has both), who takes it back (D.takers) }, lowest level first.",
              "D.books = {"]
    for qid, iid, level, places, name, taker in books:
        flat = ",".join("%d,%s,%s" % (z, num(x), num(y)) for z, x, y in places)
        lines.append("{%d,%d,%d,{%s},%d}, -- %s" % (qid, iid, level, flat, taker, name))
    lines += ["}", "", "-- Who takes the books back, by side: { name, area, x, y }; the librarians first.",
              "D.takers = {"]
    for by in takers:
        lines.append("{%s}," % ",".join("%s=%s" % (side, place(by[side])) for side in sorted(by)))
    lines += ["}",
              "", "-- The milestones: { quest, books it asks for, required level, { reward items },",
              "--   { A = who gives it, H = ... } }, fewest books first.",
              "D.tiers = {"]
    for qid, need, req, got, giv in tiers:
        lines.append("{%d,%d,%d,{%s},{%s}}," % (qid, need, req, ",".join(str(i) for i in got),
                                                ",".join("%s=%s" % (side, place(giv[side])) for side in sorted(giv))))
    lines += ["}", "", "-- Areas on Kalimdor; the others are in the Eastern Kingdoms.",
              "D.kalimdor = {%s}" % ",".join(str(a) for a in sorted(set(KALIMDOR)))]
    # English names of every item above, shown while the client still fetches an item (or never
    # gets it): the client's own name wins once it has one.
    shown = set(iid for iid, _, _ in rewards)
    for _, _, got, _ in classes:
        shown.update(got)
    for _, iid, _, _, _, _ in books:
        shown.add(iid)
    for _, _, _, got, _ in tiers:
        shown.update(got)
    named = [(iid, names[iid]) for iid in sorted(shown) if names.get(iid)]
    lines += ["", "-- English item names, until the client has its own.", "D.names = {"]
    lines += ["[%d]=%s," % (iid, lua_str(name)) for iid, name in named]
    lines += ["}", ""]
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    quests, npcs, objects, items = questie.load_forever(sys.argv[1])
    for iid, (name, cls, sub) in ITEMS_HAND.items():
        items.setdefault(iid, {I_NAME: name, I_CLASS: cls, I_SUBCLASS: sub})
    if "--unlinked" in sys.argv:
        for iid, name, k in unlinked(items):
            print("%d # %s (%s)" % (iid, name, k))
        sys.exit(0)
    with open(CLASS_SNAPSHOT, encoding="utf-8") as f:
        snapshot = json.load(f)["quests"]
    classq = set_links(quests, class_links(quests, items, snapshot), set_pieces())
    rewards, rows, chains, alt, classes, sides = build(quests, npcs, objects, items, classq)
    lib = library(quests, npcs, objects, items)
    names = dict((s["item"], s["name"]) for s in SPOTS if s.get("name"))
    names.update((iid, it.get(I_NAME)) for iid, it in items.items() if it.get(I_NAME))
    write(rewards, rows, chains, names, alt, classes, lib, sides)
    print("%d rewards, %d class quests, %d quests, %d chains, %d books, %d tiers" % (
        len(rewards), len(classes), len(rows), len(chains), len(lib[0]), len(lib[2])))
