"""Builds Gulli-CraftProfit/Data.lua: the skill levels at which each recipe turns yellow, green
and grey, so the planner knows the chance of a skill point instead of guessing it.

    python3 tools/craftprofit/build_data.py <SkillLevelData1.lua> <questiedb-checkout> [wowhead.json] --att <AllTheThings>

The input is SkillLevelData1.lua of Skillet-Classic (GPLv3,
https://github.com/b-morgan/Skillet-Classic), the Classic Era tables made from the game's
SkillLineAbility data. Two tables come out:

- ns.Data.spell[recipe spell id] = { yellow, green, grey } (the modern API keys recipes by spell);
- ns.Data.item[made item id] = { orange, yellow, green, grey } (the classic API keys them by the
  item made; orange is the skill the recipe is learned at).

The QuestieDB Forever data (GPLv3, https://github.com/Questie/QuestieDB) adds where a pattern comes
from: ns.Data.src[recipe spell id] = { kind, pattern item id, "Vendor|AH", ... } with kind "v"
(sold by the vendors named, with the factions they serve), "q" (a quest reward), "d" (a drop) or
"c" (a pattern another profession's specialists make, so only the auction has it: Inlaid Mithril
Cylinder, Goblin Rocket Fuel).
A pattern is matched to its recipe by name ("Pattern: Green Silk Pack" -> "Green Silk Pack"), else by
AllTheThings' profession db pair i(<pattern>, <recipe>) (Formula: Enchant Bracer - Healing).
A recipe a pattern source names is marked as taught by a pattern in Book.lua too.
A recipe without a pattern comes from the trainer.

Not every recipe the client lists can be learned in WoW Forever. ns.Data.gone[recipe spell id] = true
marks the ones the app must leave out when the character does not know them:

- every Season of Discovery recipe (spell id from SOD_SPELL up: Invoker's Cord, the Gnomeregan and
  Scarlet Enclave sets, ...): the Forever client still has them, but no trainer or pattern gives them.
  The QuestieDB Forever data still names the Season of Discovery patterns (item ids in SOD_ITEMS)
  with their old vendors and drops, so those patterns are not a source. A Season of Discovery recipe
  stays only when a Forever pattern (an item id above SOD_ITEMS) teaches it, such as
  "Formula: Enchant Gloves - Holy Power";
- a recipe whose pattern is in the Forever data with no vendor, quest or drop (Molten Core and
  Naxxramas patterns, while Forever has not opened those raids), unless the pattern drops in an
  open WoW Forever raid by Dungeon Journal's loot snapshots (RAID_PATTERNS, through Atlas
  Treasury's raid_loot): such a pattern is a drop;
- with --att, what AllTheThings keeps commented out as not in WoW Forever yet (the same rule as
  Atlas Treasury's gone_content: Zul'Gurub's Rin'wosho, the Thorium Brotherhood's Lokhtos): such a
  recipe, and one whose pattern is such an item and no trainer price says otherwise.

Such a recipe gets no thresholds and no source, so nothing treats it as a trainer recipe.

WoW Forever moved many skill levels (Bolt of Mageweave is grey at 150, not 185) and has recipes
of its own (spell ids from FOREVER_SPELL up). Its profession pages on Wowhead, collected into
wowhead-professions.json on a player's computer (Wowhead refuses servers), win over Skillet:

- their colours replace the Skillet levels, and Forever's own recipes are added;
- ns.Data.train[recipe spell id] = the trainer's price in copper, for a recipe a trainer teaches
  (such a recipe gets no pattern source, even when a vendor sells its pattern too);
- ns.Data.how[recipe spell id] = "q" (quest), "d" (drop or fished) or "o" (nothing known) for a
  recipe no trainer teaches (no price, no trainer source; TRAINER_HAND by hand) and no pattern
  source names: Craft Profit never plans it as the trainer's (Gurubashi Mojo Madness);
- a pattern the Questie data does not tie to the recipe gets its source from Wowhead
  (vendors without a faction, "Name|AH");
- a recipe Wowhead marks unavailable is gone (unless a Forever pattern teaches it), and so is a
  Classic recipe that a Forever recipe of the same name replaced (Greater Healing Potion).

The Season of Discovery rules above stay: Wowhead lists those recipes too.

ns.Data.vend[item id] = true marks the trade supplies: a reagent of a recipe on those Wowhead pages
that no recipe makes and that at least VENDOR_MIN vendors of the QuestieDB Forever data sell
(threads, dyes, vials, fluxes, spices). An item only a few vendors sell is often in limited supply
(Strange Dust, herbs, leather), so it is left out. The app prices a supply at four times its sell
price until the player saw it at a vendor.

ns.Data.npc[name] = { area id, x, y } is where an NPC the addon names stands (the vendors of
`src` and NAMED_TRAINERS), in map percent, from the first spawn of the QuestieDB Forever data; an
NPC on no map (inside a dungeon) has no entry. The addon pins the map there.

Gulli-CraftProfit/Book.lua (ns.Data.book) is the recipe book for the simulation mode: every recipe
of each profession in BOOK_LINES that WoW Forever gives, from the Wowhead pages alone, so a
profession the character does not have can be planned:

    ns.Data.book[skill line] = { { spell, made item or 0, count, learn, yellow, grey, free, pattern, reagent, n, ... }, ... }

`learn` is the skill the recipe is learned at; `free` is 1 for a recipe that comes with the
profession (Wowhead gives it no orange level, no source and no price, and it turns yellow by
BOOK_STARTER); `pattern` is 1 when a pattern teaches it and no trainer does. It is written with Data.lua, or alone, without the other inputs:

    python3 tools/craftprofit/build_data.py --book [wowhead.json]

The file is parsed as text, never run.
"""
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "questcleaner"))
import questie  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "Gulli-CraftProfit", "Data.lua")

# Vanilla items have ids below this; the item table also lists later expansions.
MAX_ITEM = 25000
ENTRY = re.compile(r"^\[(-?\d+)\]\s*=\s*['\"](\d+)/(\d+)/(\d+)/(\d+)['\"]")


def section(text, name):
    start = text.index("Skillet.db.global.%s = {" % name)
    end = text.index("\n}", start)
    return text[start:end].splitlines()[1:]


def parse(text):
    spell, item = {}, {}
    for line in section(text, "SkillLineAbility"):
        m = ENTRY.match(line.strip())
        if m:
            sid, _, y, gr, g = (int(x) for x in m.groups())
            if 0 < y <= gr <= g:
                spell[sid] = (y, gr, g)
    for line in section(text, "SkillLevels"):
        m = ENTRY.match(line.strip())
        if m:
            iid, o, y, gr, g = (int(x) for x in m.groups())
            if 0 < iid < MAX_ITEM and o <= y <= gr <= g and y > 0:
                item[iid] = (o, y, gr, g)
    return spell, item


NAME = re.compile(r"""^\[(["'])(.+)\1\]\s*=\s*(\d+)""")
PREFIX = re.compile(r"^(Pattern|Plans|Recipe|Formula|Schematic|Manual): (.+)$")
# QuestieDB itemKeys and npcKeys (data/Forever/*.lua).
I_NAME, I_NPC_DROPS, I_OBJECT_DROPS, I_ITEM_DROPS, I_REWARD_OF, I_VENDORS = 1, 2, 3, 4, 6, 14
N_NAME, N_SPAWNS, N_ZONE, N_FRIENDLY = 1, 7, 9, 13
# Trainers the addon names (ns.TRAINERS in Scan.lua): their places are written too.
# and the NPCs of the rank books, rank quests and Artisan trainers (ns.RANK_WAYS in Core.lua)
NAMED_TRAINERS = ("Josephine Lister", "Jalane Ayrole",
                  "Shandrina", "Wulan", "Dirge Quikcleave", "Deneb Walker", "Balai Lok'Wein",
                  "Doctor Gustaf VanHowzen", "Doctor Gregory Victor", "Brikk Keencraft", "Annora",
                  "Timothy Worthington", "Daryl Stack", "Meilosh", "Kylanna Windwhisper", "Rogvar",
                  "Master Mycologist Shurome", "Drakk Stonehand", "Hahrana Ironhide",
                  "Buzzek Bracketswing", "Kaylaena Springwhisper")
MAX_VENDORS = 3
# Skillet lists the Season of Discovery recipes after the Classic ones; their spell ids start here.
SOD_SPELL = 400000
# Recipes with a pattern item that a trainer teaches anyway (the Gnomish and Goblin engineering
# trainers): never "gone" for lack of a pattern source.
TRAINER_TOO = {11454, 11456}  # Inlaid Mithril Cylinder, Goblin Rocket Fuel
# Taught by the First Aid doctors (Gregory Victor, Gustaf VanHowzen), whose Wowhead pages name
# no source: Heavy Mageweave, Runecloth and Heavy Runecloth Bandage.
TRAINER_HAND = {10841, 18629, 18630}
# Season of Discovery items; WoW Forever's own items come after them.
SOD_ITEMS = range(200000, 245000)


def names(text):
    """enUS recipe name -> spell id; the lowest id when two spells share a name (the Vanilla one)."""
    out = {}
    for line in section(text, "NameToSpellID"):
        m = NAME.match(line.strip())
        if m:
            name, sid = m.group(2).replace("\\'", "'"), int(m.group(3))
            out[name] = min(sid, out.get(name, sid))
    return out


# AllTheThings' profession db pairs a pattern with the recipe it teaches: i(<item>, <spell>).
TEACHES = re.compile(r"^i\((\d+),\s*(\d+)\)")


def att_teaches(att):
    """Pattern item -> recipe spell from AllTheThings' profession db. It ties a pattern whose name
    is not its recipe's (Formula: Enchant Bracer - Healing teaches Enchant Bracer - Healing
    Power), which the name match misses. A pair in a commented-out block counts too: it only
    names what a pattern teaches, never that the game gives it (the sources and gone decide)."""
    out = {}
    folder = os.path.join(att, ".contrib", ".db", "forever", "profession db")
    if not os.path.isdir(folder):
        return out
    for name in sorted(os.listdir(folder)):
        if name.endswith(".lua"):
            with open(os.path.join(folder, name), encoding="utf-8") as f:
                for line in f:
                    m = TEACHES.match(line.strip())
                    if m:
                        out.setdefault(int(m.group(1)), int(m.group(2)))
    return out


def sources(root, by_name, spell, teaches=None):
    # With the Forever corrections (vendors and drops Forever added).
    _, npcs, _, items = questie.load_forever(root)

    def field(row, k):
        return row.get(k) if isinstance(row, dict) else (row[k - 1] if len(row) >= k else None)

    out, unsourced, by_item, sellers = {}, set(), {}, {}
    for iid in sorted(items):
        row = items[iid]
        sellers[iid] = len(luadata_seq(field(row, I_VENDORS)))
        if iid in SOD_ITEMS:
            continue
        m = PREFIX.match(field(row, I_NAME) or "")
        if not m:
            continue
        sid = by_name.get(m.group(2))
        if sid not in spell:
            sid = (teaches or {}).get(iid)
        sid = sid if sid in spell else None
        vendors = []
        for nid in sorted(luadata_seq(field(row, I_VENDORS))):
            npc = npcs.get(nid)
            if npc and field(npc, N_NAME):
                # a vendor with no faction (Timbermaw, Forever quartermasters) sells to both
                vendors.append("%s|%s" % (field(npc, N_NAME), field(npc, N_FRIENDLY) or "AH"))
        if vendors:
            entry = ["v", iid] + vendors[:MAX_VENDORS]
        elif luadata_seq(field(row, I_REWARD_OF)):
            entry = ["q", iid]
        elif any(luadata_seq(field(row, k)) for k in (I_NPC_DROPS, I_OBJECT_DROPS, I_ITEM_DROPS)) \
                and not raid_only(field, row, iid, npcs):
            entry = ["d", iid]
        elif iid in RAID_PATTERNS:
            # Dungeon Journal's raid loot: it drops in an open WoW Forever raid (Formula: Enchant
            # Weapon - Spell Power in the Barrow Deeps), whatever the Forever data lacks. Its own
            # kind "r" (the game shows it as a drop) tells Atlas Treasury's generator that only
            # the raid gives it, so a classic world drop Onyxia's page lists is not called hers
            entry = ["r", iid]
        else:
            by_item[iid] = None
            if sid:
                unsourced.add(sid)
            continue
        by_item[iid] = entry
        # a pattern sold by a vendor wins over one that only drops
        if sid and (sid not in out or (entry[0] == "v" and out[sid][0] != "v")):
            out[sid] = entry
    return out, unsourced - set(out), by_item, sellers


def spots(root, src):
    """Where the NPCs the addon names stand (see the module docstring): name -> (area, x, y)."""
    _, npcs, _, _ = questie.load_forever(root)

    def field(row, k):
        return row.get(k) if isinstance(row, dict) else (row[k - 1] if len(row) >= k else None)

    want = {v.rsplit("|", 1)[0] for e in src.values() for v in e[2:]} | set(NAMED_TRAINERS)
    out = {}
    for nid in sorted(npcs):
        name = field(npcs[nid], N_NAME)
        if name not in want or name in out:
            continue
        spawns = field(npcs[nid], N_SPAWNS)
        spawns = spawns if isinstance(spawns, dict) else {}
        zone = field(npcs[nid], N_ZONE)
        for z in ([zone] if zone in spawns else []) + sorted(spawns):
            pts = luadata_seq(spawns[z])
            xy = luadata_seq(pts[0]) if pts else []
            if len(xy) >= 2 and xy[0] > 0 and xy[1] > 0:
                out[name] = (z, xy[0], xy[1])
                break
    return out


def gone(spell, src, unsourced):
    """Recipes no one can learn in WoW Forever (see the module docstring)."""
    return {sid for sid in spell if sid >= SOD_SPELL and sid not in src} | (set(unsourced) - TRAINER_TOO)


# Wowhead's source codes (wowhead-professions.json "sourceNames").
WH_CRAFTED, WH_DROP, WH_QUEST, WH_VENDOR, WH_TRAINER, WH_FISHED = 1, 2, 4, 5, 6, 16
# WoW Forever's own recipe spells start here (Skillet does not know them).
FOREVER_SPELL = 1000000


def starter(r):
    """A recipe that comes with the profession: no orange level, source, price or pattern."""
    c = r.get("colors") or []
    return (len(c) == 4 and not c[0] and not r.get("source") and not r.get("trainingcost")
            and not r.get("pattern") and 0 < c[1] <= BOOK_STARTER)


def wowhead(path, spell, item, src, out_gone, by_item, by_name, how=None):
    """Merges the WoW Forever profession pages of Wowhead (see the module docstring); returns the
    trainer prices. Changes spell, item, src and out_gone in place, and fills `how` (recipe ->
    q, d or o) for a recipe no trainer teaches and no pattern source names."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    recipes = [r for s in data["skills"].values() for r in s["recipes"]]
    forever_names = {r["name"] for r in recipes if r["spell"] >= FOREVER_SPELL and not r["unavailable"]}
    made = {}
    for r in recipes:
        if r.get("item"):
            made[r["item"]] = made.get(r["item"], 0) + 1
    known = {r["spell"] for r in recipes}
    # vendor name -> its faction; a name with two of them (or none) stays with both
    sides = {}
    for entry in by_item.values():
        for v in (entry or [])[2:] if entry and entry[0] == "v" else []:
            n, side = v.rsplit("|", 1)
            sides[n] = side if sides.get(n, side) == side else "AH"
    train = {}
    for r in recipes:
        sid = r["spell"]
        # a recipe WoW Forever added that Wowhead names a source for is given there, although the
        # Questie data does not know where from yet (Aisarra's quest reward patterns)
        if sid >= FOREVER_SPELL and not r["unavailable"] and \
                (r.get("source") or (r.get("patternSource") or {}).get("source")):
            out_gone.discard(sid)
        # Wowhead lists Season of Discovery recipes too: their availability stays the Questie rule
        if sid in out_gone or (SOD_SPELL <= sid < FOREVER_SPELL):
            continue
        if sid < SOD_SPELL and sid not in spell:
            continue
        p = r.get("pattern")
        # Wowhead's "unavailable" loses to a pattern the Forever data sells or drops (Stormcloth)
        if r["unavailable"] and not (sid in src or by_item.get(p)):
            out_gone.add(sid)
            continue
        c = list(r.get("colors") or [])
        if len(c) == 4 and c[3] and not (0 < c[1] <= c[2] <= c[3]):
            # Wowhead often gives only green and grey (Admiral's Hat 0/0/240/245): fill in the
            # rest as book() does, never keep Classic levels for a recipe WoW Forever moved
            grey = c[3]
            yellow = c[1] or max(1, 2 * (c[2] or grey) - grey)
            yellow = min(yellow, grey - 1)
            green = c[2] or (yellow + grey) // 2
            c = [c[0], yellow, min(max(green, yellow), grey), grey]
        if len(c) == 4 and 0 < c[1] <= c[2] <= c[3]:
            spell[sid] = (c[1], c[2], c[3])
            if r.get("item") and made[r["item"]] == 1:
                o = c[0] or r.get("learnedat") or c[1]
                item[r["item"]] = (min(o, c[1]), c[1], c[2], c[3])
        elif sid >= FOREVER_SPELL:
            continue
        if p and sid not in src:
            entry = (by_item.get(p) or from_pattern(r.get("patternSource") or {}, p, sides)
                     or from_pattern({"source": r.get("source")}, p))
            if entry:
                src[sid] = entry
            elif p in by_item and sid not in TRAINER_TOO and WH_TRAINER not in (r.get("source") or []):
                # the Forever data has the pattern, and no one sells or drops it
                out_gone.add(sid)
                continue
        codes = r.get("source") or []
        if r.get("trainingcost") and WH_TRAINER in codes:
            # the trainer teaches it: learning there wins over buying its pattern
            train[sid] = r["trainingcost"]
            src.pop(sid, None)
        if how is not None and sid not in src and sid not in train and not starter(r) \
                and not r.get("trainingcost") and WH_TRAINER not in codes and sid not in TRAINER_TOO | TRAINER_HAND:
            # nothing says a trainer teaches it: never a guessed trainer price (Gurubashi Mojo Madness)
            how[sid] = "q" if WH_QUEST in codes else "d" if WH_DROP in codes or WH_FISHED in codes else "o"
    # a Classic recipe that WoW Forever replaced with its own spell (Greater Healing Potion)
    for name, sid in sorted(by_name.items()):
        if sid < SOD_SPELL and sid in spell and sid not in known and name in forever_names:
            out_gone.add(sid)
    return train


# A reagent this many vendors sell is a trade supply, never in limited supply.
VENDOR_MIN = 20


def supplies(path, sellers):
    """The trade supplies (see the module docstring)."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    recipes = [r for s in data["skills"].values() for r in s["recipes"] if not r["unavailable"]]
    made = {r["item"] for r in recipes if r.get("item")}
    reagents = {int(k) for r in recipes for k in (r.get("reagents") or {})}
    return {i for i in reagents - made if sellers.get(i, 0) >= VENDOR_MIN}


def from_pattern(ps, p, sides=None):
    """A pattern's source from Wowhead, which names no faction: `sides` (vendor -> its faction in
    the Questie data) gives it where another pattern of that vendor tells."""
    kinds = ps.get("source") or []
    if WH_VENDOR in kinds:
        who = [f["name"] for f in ps.get("from") or [] if f.get("kind") == "npc" and f.get("name")]
        return ["v", p] + ["%s|%s" % (n, (sides or {}).get(n, "AH")) for n in who[:MAX_VENDORS]]
    if WH_QUEST in kinds:
        return ["q", p]
    if WH_DROP in kinds:
        return ["d", p]
    if WH_CRAFTED in kinds:
        # a pattern another profession makes (Gnomish engineers write the Inlaid Mithril
        # Cylinder plans): bought at the auction, never from this profession's trainer
        return ["c", p]
    return None


def luadata_seq(t):
    if isinstance(t, dict):
        return [t[k] for k in sorted(t)]
    return list(t or [])


def quote(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def standings(att, src):
    """Pattern -> [standing, "<faction id>|<side>", ...] for the vendor patterns factions sell above
    Neutral, from Atlas Treasury's generator: WoW Forever keeps most of these standings on the
    vendor, so the pattern's own tooltip says nothing about them. Where one side can buy it from
    several factions (Gelkis and Magram), each names its vendor too."""
    sys.path.insert(0, os.path.join(HERE, "..", "treasury"))
    import build_data as treasury  # noqa: E402 (a sibling generator, read only for its rows)
    built = treasury.build(att)
    side = {f[0]: f[2] or "AH" for f in built[2]}
    sold = {e[1] for e in src.values() if e[0] == "v"}
    found = {}
    for fid, rows in sorted(built[3].items()):
        for row in rows:
            if row[0] in sold and row[1] > 4:
                found.setdefault(row[0], []).append((fid, side[fid], row[1], built[4].get(row[4])))
    out = {}
    for item, rows in found.items():
        if len({r[2] for r in rows}) != 1:
            sys.exit("pattern %d: factions sell it at different standings" % item)
        rivals = any(sum(1 for r in rows if s in r[1]) > 1 for s in "AH")
        out[item] = [rows[0][2]]
        for fid, s, _, who in rows:
            if rivals and not who:
                sys.exit("pattern %d: no vendor known for faction %d" % (item, fid))
            out[item].append("%d|%s" % (fid, s) + ("|" + who[0] if rivals else ""))
    if len(out) < 200:
        sys.exit("too few patterns with a standing (%d)" % len(out))
    return out


def lua(spell, item, src, out_gone=(), train=None, vend=(), npc=None, how=None, rep=None):
    out = [
        "-- Generated by tools/craftprofit/build_data.py from Skillet-Classic's SkillLevelData1.lua",
        "-- (GPLv3, https://github.com/b-morgan/Skillet-Classic) and the QuestieDB Forever data",
        "-- (GPLv3, https://github.com/Questie/QuestieDB), with the WoW Forever profession pages of",
        "-- Wowhead (tools/craftprofit/wowhead-professions.json). Do not edit by hand.",
        "local _, ns = ...",
        "ns.Data = { spell = {",
    ]
    for k in sorted(spell):
        out.append("[%d]={%d,%d,%d}," % ((k,) + spell[k]))
    out.append("}, item = {")
    for k in sorted(item):
        out.append("[%d]={%d,%d,%d,%d}," % ((k,) + item[k]))
    out.append("}, src = {")
    for k in sorted(src):
        e = src[k]
        out.append("[%d]={%s}," % (k, ",".join([quote(e[0]), str(e[1])] + [quote(v) for v in e[2:]])))
    out.append("}, rep = {")
    for k in sorted(rep or {}):
        out.append("[%d]={%d,%s}," % (k, rep[k][0], ",".join(quote(v) for v in rep[k][1:])))
    out.append("}, train = {")
    for k in sorted(train or {}):
        out.append("[%d]=%d," % (k, train[k]))
    out.append("}, how = {")
    for k in sorted(how or {}):
        out.append("[%d]=%s," % (k, quote(how[k])))
    out.append("}, gone = {")
    for k in sorted(out_gone):
        out.append("[%d]=true," % k)
    out.append("}, vend = {")
    for k in sorted(vend):
        out.append("[%d]=true," % k)
    out.append("}, npc = {")
    for k in sorted(npc or {}):
        out.append("[%s]={%d,%s,%s}," % ((quote(k), npc[k][0]) + tuple("%g" % v for v in npc[k][1:])))
    out.append("} }")
    return "\n".join(out) + "\n"


WOWHEAD = os.path.join(HERE, "wowhead-professions.json")
BOOK_OUT = os.path.join(os.path.dirname(OUT), "Book.lua")
# The professions the simulation offers, by skill line (Mining is its smelting).
BOOK_LINES = (171, 164, 333, 202, 165, 197, 185, 129, 186)
# A recipe without an orange level, a source or a price that turns yellow by this skill comes
# with the profession (Bolt of Linen Cloth, Smelt Copper); later ones are learned at `learnedat`.
BOOK_STARTER = 100


def book(path, patterns=()):
    """The recipe book (see the module docstring): skill line -> rows. `patterns` are the recipe
    spells a pattern source of Data.lua teaches, also where Wowhead names no pattern."""
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
    out = {}
    for line in BOOK_LINES:
        rows = []
        for r in data["skills"][str(line)]["recipes"]:
            sid = r["spell"]
            c = r.get("colors") or []
            if r["unavailable"] or SOD_SPELL <= sid < FOREVER_SPELL or len(c) != 4 or c[3] <= 0:
                continue
            grey = c[3]
            # no yellow level: green is halfway between yellow and grey
            yellow = c[1] or max(1, 2 * (c[2] or grey) - grey)
            yellow = min(yellow, grey - 1) if grey > 1 else 1
            free = starter(r)
            learn = 1 if free else (c[0] or r.get("learnedat") or c[1] or grey)
            # a pattern teaches it, and no trainer does
            pat = (r.get("pattern") or sid in patterns) and WH_TRAINER not in (r.get("source") or [])
            row = [sid, r.get("item") or 0, r.get("count") or 1, learn, yellow, grey, 1 if free else 0, 1 if pat else 0]
            for k in sorted(r.get("reagents") or {}, key=int):
                row += [int(k), r["reagents"][k]]
            rows.append(row)
        out[line] = sorted(rows)
    return out


def book_lua(b):
    out = [
        "-- Generated by tools/craftprofit/build_data.py from the WoW Forever profession pages of",
        "-- Wowhead (tools/craftprofit/wowhead-professions.json). Do not edit by hand.",
        "local _, ns = ...",
        "ns.Data = ns.Data or {}",
        "ns.Data.book = {",
    ]
    for line in sorted(b):
        out.append("[%d]={" % line)
        for row in b[line]:
            out.append("{%s}," % ",".join(str(v) for v in row))
        out.append("},")
    out.append("}")
    return "\n".join(out) + "\n"


def write_book(path, patterns=()):
    b = book(path, patterns)
    with open(BOOK_OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(book_lua(b))
    print("%d recipes of %d professions -> %s" % (sum(len(v) for v in b.values()), len(b), BOOK_OUT))


def raid_patterns():
    """The patterns that drop in a WoW Forever raid, read from Dungeon Journal's loot snapshot
    through Atlas Treasury's generator (one rule for both): pattern item ids."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "treasury"))
    import build_data as treasury  # noqa: E402 (a sibling generator, read only for its rule)
    return set(treasury.raid_loot()[0])


RAID_PATTERNS = set()


def raid_only(field, row, iid, npcs):
    """A raid pattern whose droppers the Forever data names but places nowhere (the raid's own
    mobs, such as the Legashi of Hyjal Summit, with no record or only a name): the raid stays its
    source, so Atlas Treasury still says where it drops."""
    if iid not in RAID_PATTERNS:
        return False
    if luadata_seq(field(row, I_OBJECT_DROPS)) or luadata_seq(field(row, I_ITEM_DROPS)):
        return False
    for n in luadata_seq(field(row, I_NPC_DROPS)):
        npc = npcs.get(n)
        if npc and (field(npc, N_ZONE) or field(npc, N_SPAWNS)):
            return False
    return True


def closed(att, spell, src, train):
    """Recipes WoW Forever does not have yet by AllTheThings (the same rule as Atlas Treasury's
    gone_content), and those nothing teaches (its NOT_GIVEN): the recipe's own spell, or its
    pattern when no trainer teaches it (Mageblood
    Elixir: Rin'wosho the Trader stands on Yojamba Isle, which Forever keeps closed)."""
    sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "treasury"))
    import build_data as treasury  # noqa: E402 (a sibling generator, read only for its rule)
    items, spells = treasury.gone_content(att)
    out = {sid for sid in treasury.NOT_GIVEN if sid in spell}
    for sid in spell:
        e = src.get(sid)
        if e and len(e) > 1 and e[1] in RAID_PATTERNS:
            continue  # it drops in a raid that is open
        if sid in spells or (sid not in train and e and len(e) > 1 and e[1] in items):
            out.add(sid)
    return out


def main():
    att = None
    if "--att" in sys.argv:
        i = sys.argv.index("--att")
        att = sys.argv[i + 1]
        del sys.argv[i:i + 2]
    if len(sys.argv) in (2, 3) and sys.argv[1] == "--book":
        write_book(sys.argv[2] if len(sys.argv) == 3 else WOWHEAD)
        return
    if len(sys.argv) not in (3, 4):
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8") as f:
        text = f.read()
    spell, item = parse(text)
    by_name = names(text)
    RAID_PATTERNS.update(raid_patterns())
    src, unsourced, by_item, sellers = sources(sys.argv[2], by_name, spell, att_teaches(att) if att else None)
    if len(spell) < 500 or len(item) < 500:
        sys.exit("too few recipes (%d spells, %d items): is it the right file?" % (len(spell), len(item)))
    out_gone = gone(spell, src, unsourced)
    wh = sys.argv[3] if len(sys.argv) == 4 else WOWHEAD
    how = {}
    train = wowhead(wh, spell, item, src, out_gone, by_item, by_name, how)
    vend = supplies(wh, sellers)
    if att:
        out_gone |= closed(att, spell, src, train)
        sys.path.insert(0, os.path.join(HERE, "..", "treasury"))
        import build_data as treasury  # noqa: E402 (a sibling generator, read only for its rule)
        for sid, place in treasury.recipe_places(att).items():
            # AllTheThings names who teaches it (a trainer's rank, an NPC) or where it drops
            if how.get(sid) == "o":
                if place == "trainer":
                    del how[sid]
                else:
                    how[sid] = place[0]
    spell = {k: v for k, v in spell.items() if k not in out_gone}
    src = {k: v for k, v in src.items() if k not in out_gone}
    train = {k: v for k, v in train.items() if k not in out_gone}
    how = {k: v for k, v in how.items() if k not in out_gone and k not in src}
    npc = spots(sys.argv[2], src)
    if not att:
        sys.exit("--att <AllTheThings> is needed: without it the standings of the patterns are lost")
    rep = standings(att, src)
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write(lua(spell, item, src, out_gone, train, vend, npc, how, rep))
    print("%d spells, %d items, %d pattern sources, %d trainer prices, %d not in Forever, %d supplies, %d places -> %s"
          % (len(spell), len(item), len(src), len(train), len(out_gone), len(vend), len(npc), OUT))
    write_book(wh, set(src))


if __name__ == "__main__":
    main()
