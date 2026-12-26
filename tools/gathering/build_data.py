"""Builds Gulli-Gathering/Nodes.lua and Gulli-Gathering/Data.lua.

    python3 tools/gathering/build_data.py <questiedb-checkout> <AllTheThings-checkout>
    python3 tools/gathering/build_data.py --take <newer spawn table>

--take writes source/Spawns.lua again from a newer copy of its source, with our nodes only.

- Nodes.lua: every herb and ore node (NODES below: the skill it asks for, its objects) with the item
  it gives (QuestieDB's object drops, else ITEMS) and its name in each client language (QuestieDB's
  object names).
- Data.lua: per zone (uiMapID) its frame in world yards, the places of each node and the loops.
  The places are QuestieDB's object spawns (GPLv3) and those of source/Spawns.lua (MIT, see its header),
  the ones within SAME yards of each other snapped to one place, since one spot grows one of several
  nodes. The loops are the paths of
  source/RouteData.lua (a snapshot, GPL-3.0-or-later, see its header); what a loop passes is
  counted here again from our own places.

Never edit the two Lua files by hand. A new node is a row of NODES.
"""
import csv
import glob
import math
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "questcleaner"))
import questie  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "Gulli-Gathering")
SOURCE = os.path.join(HERE, "source", "RouteData.lua")
SPAWNS = os.path.join(HERE, "source", "Spawns.lua")

# Object fields of QuestieDB (src/meta/objectMeta.lua) and the item's object drops.
O_NAME, O_SPAWNS = 1, 4
I_OBJECTS = 3
# Yards: spawns this near each other are one place; a loop sees a place this near its path.
SAME, RADIUS = 12, 150
LOCALES = ["deDE", "esES", "esMX", "frFR", "koKR", "ptBR", "ruRU", "zhCN", "zhTW"]
B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

# key, kind, English object names, skill asked for. The skills are WoW Forever's, as Wowhead's Forever
# object lists and the notes in Gulli-Gathering/Skill.lua give them. The first name is the node's own;
# the others are the same thing under another name (an ooze over a vein).
NODES = [
    ("peacebloom", "herb", 1, ["Peacebloom", "Wilted Peacebloom"]),
    ("silverleaf", "herb", 1, ["Silverleaf", "Stunted Silverleaf"]),
    ("silphium", "herb", 1, ["Hyjal Silphium"]),
    ("tombweed", "herb", 1, ["Tomb Weed"]),
    ("earthroot", "herb", 15, ["Earthroot"]),
    ("mageroyal", "herb", 50, ["Mageroyal"]),
    ("briarthorn", "herb", 70, ["Briarthorn"]),
    ("stranglekelp", "herb", 85, ["Stranglekelp"]),
    ("bruiseweed", "herb", 100, ["Bruiseweed"]),
    ("steelbloom", "herb", 115, ["Wild Steelbloom"]),
    ("gravemoss", "herb", 120, ["Grave Moss"]),
    ("kingsblood", "herb", 125, ["Kingsblood"]),
    ("nightmaremoss", "herb", 125, ["Nightmare Moss"]),
    ("liferoot", "herb", 150, ["Liferoot"]),
    ("fadeleaf", "herb", 160, ["Fadeleaf"]),
    ("goldthorn", "herb", 170, ["Goldthorn"]),
    ("khadgar", "herb", 185, ["Khadgar's Whisker"]),
    ("wintersbite", "herb", 195, ["Wintersbite"]),
    ("firebloom", "herb", 205, ["Firebloom"]),
    ("dreamroot", "herb", 205, ["Dreamroot"]),
    ("purplelotus", "herb", 210, ["Purple Lotus"]),
    ("arthastears", "herb", 220, ["Arthas' Tears"]),
    ("sungrass", "herb", 230, ["Sungrass"]),
    ("blindweed", "herb", 235, ["Blindweed"]),
    ("ghostmushroom", "herb", 245, ["Ghost Mushroom"]),
    ("gromsblood", "herb", 250, ["Gromsblood"]),
    ("moonroot", "herb", 250, ["Moonroot"]),
    ("starlotus", "herb", 250, ["Star Lotus"]),
    ("goldensansam", "herb", 260, ["Golden Sansam"]),
    ("dreamfoil", "herb", 270, ["Dreamfoil"]),
    ("silversage", "herb", 280, ["Mountain Silversage"]),
    ("plaguebloom", "herb", 285, ["Plaguebloom"]),
    ("icecap", "herb", 290, ["Icecap"]),
    ("blacklotus", "herb", 300, ["Black Lotus"]),
    ("demonsage", "herb", 300, ["Demonsage"]),
    ("marefoil", "herb", 300, ["Marefoil"]),
    ("copper", "ore", 1, ["Copper Vein"]),
    ("amber", "ore", 1, ["Chunk of Amber", "Large Chunk of Amber"]),
    ("tin", "ore", 65, ["Tin Vein"]),
    ("incendicite", "ore", 65, ["Incendicite Mineral Vein"]),
    ("silver", "ore", 75, ["Silver Vein", "Ooze Covered Silver Vein"]),
    ("bloodstone", "ore", 75, ["Lesser Bloodstone Deposit"]),
    ("iron", "ore", 125, ["Iron Deposit"]),
    ("coldiron", "ore", 125, ["Cold Iron Deposit"]),
    ("indurium", "ore", 150, ["Indurium Mineral Vein"]),
    ("gold", "ore", 155, ["Gold Vein", "Ooze Covered Gold Vein"]),
    ("mithril", "ore", 175, ["Mithril Deposit", "Ooze Covered Mithril Deposit"]),
    ("foolsgold", "ore", 175, ["Fool's Gold Vein"]),
    ("truesilver", "ore", 230, ["Truesilver Deposit", "Ooze Covered Truesilver Deposit"]),
    ("darkiron", "ore", 230, ["Dark Iron Deposit"]),
    ("thorium", "ore", 245, ["Small Thorium Vein", "Ooze Covered Thorium Vein"]),
    ("starsilver", "ore", 245, ["Starsilver Vein"]),
    ("moonstone", "ore", 245, ["Greater Moonstone Formation"]),
    ("richthorium", "ore", 275, ["Rich Thorium Vein", "Ooze Covered Rich Thorium Vein", "Hakkari Thorium Vein"]),
    ("heavythorium", "ore", 300, ["Heavy Thorium Vein"]),
]
# The item of a node, checked with tools/items/check.py. A node whose item no source names has none
# (its row then shows the icon of LIKE).
ITEMS = {
    "peacebloom": 2447, "silverleaf": 765, "earthroot": 2449, "mageroyal": 785, "briarthorn": 2450,
    "stranglekelp": 3820, "bruiseweed": 2453, "steelbloom": 3355, "gravemoss": 3369, "kingsblood": 3356,
    "liferoot": 3357, "fadeleaf": 3818, "goldthorn": 3821, "khadgar": 3358, "wintersbite": 3819,
    "firebloom": 4625, "purplelotus": 8831, "arthastears": 8836, "sungrass": 8838, "blindweed": 8839,
    "ghostmushroom": 8845, "gromsblood": 8846, "goldensansam": 13464, "dreamfoil": 13463,
    "silversage": 13465, "plaguebloom": 13466, "icecap": 13467, "blacklotus": 13468,
    "demonsage": 248821, "marefoil": 248823,
    "copper": 2770, "tin": 2771, "silver": 2775, "iron": 2772, "gold": 2776, "mithril": 3858,
    "truesilver": 7911, "darkiron": 11370, "thorium": 10620, "richthorium": 10620,
    "heavythorium": 248815, "incendicite": 3340, "bloodstone": 4278, "indurium": 5833,
}
LIKE = {"silphium": 2447, "tombweed": 3369, "nightmaremoss": 3369, "dreamroot": 2449, "moonroot": 13463,
        "starlotus": 13468, "amber": 2770, "coldiron": 2772, "foolsgold": 2776, "starsilver": 7911,
        "moonstone": 2775}


# The levels of each zone by uiMapID: the client names none (the ContentTuningID of every zone in its UiMap
# table is 0, so C_Map.GetMapLevels gives 0). The classic zones' own ranges; WoW Forever's zones by the levels
# of what lives there. main() names a zone whose creatures do not fit, or one that is missing.
LEVELS = {
    1411: (1, 10), 1412: (1, 10), 1413: (10, 25), 1416: (30, 40), 1417: (30, 40), 1418: (35, 45), 1419: (45, 55),
    1420: (1, 10), 1421: (10, 20), 1422: (51, 58), 1423: (53, 60), 1424: (20, 30), 1425: (40, 50), 1426: (1, 10),
    1427: (43, 50), 1428: (50, 58), 1429: (1, 10), 1431: (18, 30), 1432: (10, 20), 1433: (15, 25), 1434: (30, 45),
    1435: (35, 45), 1436: (10, 20), 1437: (20, 30), 1438: (1, 10), 1439: (10, 20), 1440: (18, 30), 1441: (25, 35),
    1442: (15, 27), 1443: (30, 40), 1444: (40, 50), 1445: (35, 45), 1446: (40, 50), 1447: (45, 55), 1448: (48, 55),
    1449: (48, 55), 1451: (55, 60), 1452: (53, 60),
    2482: (55, 60), 2521: (1, 10), 2548: (35, 42), 2652: (40, 45),
}
CITIES = {1453, 1454, 1455, 1456, 1457, 1458}
# Its creatures are mostly those inside Blackrock Mountain, so their levels say nothing about the zone.
MIXED = {1427}


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def table(att, name):
    found = glob.glob(os.path.join(att, ".contrib/.db/forever/.config/.wago", name + ".[0-9]*.csv"))
    if not found:
        sys.exit("No %s table in %s" % (name, att))
    with open(sorted(found)[-1], encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def seq(v):
    if isinstance(v, dict):
        return [v[k] for k in sorted(v)]
    return list(v or [])


def frames(att):
    """Area id and minus uiMapID -> (uiMapID, continent map, north, west, south, east), in world yards."""
    kind = {int(r["ID"]): int(r["Type"]) for r in table(att, "UiMap")}
    out = {}
    for r in table(att, "UiMapAssignment"):
        area, ui = int(r["AreaID"]), int(r["UiMapID"])
        if not area or kind.get(ui) != 3 or float(r["UiMax_0"]) - float(r["UiMin_0"]) < 0.99:
            continue
        south, east, north, west = (float(r["Region_%d" % i]) for i in (0, 1, 3, 4))
        out.setdefault(area, (ui, int(r["MapID"]), north, west, south, east))
        out.setdefault(-ui, out[area] if out[area][0] == ui else (ui, int(r["MapID"]), north, west, south, east))
    return out


def b64(value, size):
    out = ""
    for _ in range(size):
        out = B64[value % 64] + out
        value //= 64
    return out


def num(text, at, size):
    v = 0
    for c in text[at:at + size]:
        v = v * 64 + B64.index(c)
    return v


def places(points):
    """Points (east, north) by node -> the same with near points moved onto one place."""
    out, grid = {}, {}
    for node, pts in points:
        for e, n in pts:
            cell, hit = (int(e // SAME), int(n // SAME)), None
            for dx in (-1, 0, 1):
                for dy in (-1, 0, 1):
                    for p in grid.get((cell[0] + dx, cell[1] + dy), ()):
                        if hit is None and math.hypot(p[0] - e, p[1] - n) <= SAME:
                            hit = p
            if hit is None:
                hit = (e, n)
                grid.setdefault(cell, []).append(hit)
            out.setdefault(node, set()).add(hit)
    return out


def read_spawns(path):
    """Object id -> uiMapID -> [x, y, ...] (0..1 of the map), read as text."""
    out, obj, ui = {}, None, None
    with open(path, encoding="utf-8") as f:
        for line in f:
            m = re.match(r"^    \[(\d+)\] = \{$", line)
            z = re.match(r"^        \[(\d+)\] = \{$", line)
            if m:
                obj = out.setdefault(int(m.group(1)), {})
            elif z:
                ui = obj.setdefault(int(z.group(1)), [])
            elif re.match(r"^\s+[\d.]+, ", line):
                ui += [float(v) for v in re.findall(r"[\d.]+", line)]
    return out


def take(path):
    """source/Spawns.lua again, its header kept, with the places of our nodes from a newer table."""
    with open(SPAWNS, encoding="utf-8") as f:
        head = f.read().split("return {")[0]
    wanted = {int(i) for i in re.findall(r"\[(\d+)\] = \d+,", open(os.path.join(OUT, "Nodes.lua"), encoding="utf-8").read())}
    lines = [head + "return {"]
    for obj, zones in sorted(read_spawns(path).items()):
        if obj in wanted:
            lines.append("    [%d] = {" % obj)
            for ui, v in sorted(zones.items()):
                lines += ["        [%d] = {" % ui, "            " + ", ".join("%g" % n for n in v) + ",", "        },"]
            lines.append("    },")
    with open(SPAWNS, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines + ["}"]) + "\n")


def read_source():
    """Zone -> its origin, paths and loops of source/RouteData.lua, read as text."""
    with open(SOURCE, encoding="utf-8") as f:
        text = f.read()
    out = {}
    starts = list(re.finditer(r"\n\t\t\[(\d+)\] = \{ north = (-?[\d.]+), west = (-?[\d.]+),", text))
    for i, m in enumerate(starts):
        body = text[m.end():starts[i + 1].start() if i + 1 < len(starts) else len(text)]
        paths = re.findall(r'"([^"]*)"', re.search(r"paths = \{(.*?)\n\t\t\t\}", body, re.S).group(1))
        loops = {}
        routes = body[body.index("routes = {"):]
        for kind in ("ore", "herb", "both"):
            part = re.search(r"\n\t\t\t\t%s = \{(.*?)\n\t\t\t\t\}" % kind, routes, re.S)
            loops[kind] = [int(p) for p in re.findall(r"path = (\d+)", part.group(1))] if part else []
        out[int(m.group(1))] = (float(m.group(2)), float(m.group(3)), paths, loops)
    return out


def decode(path, north, west):
    south, east = num(path, 0, 3), num(path, 3, 3)
    pts = [(-(west - east * 0.5), north - south * 0.5)]
    for at in range(6, len(path) - 3, 4):
        south += num(path, at, 2) - 2047
        east += num(path, at + 2, 2) - 2047
        pts.append((-(west - east * 0.5), north - south * 0.5))
    return pts


def off(p, path):
    """How far a place is from a closed path."""
    best = 1e9
    for i, a in enumerate(path):
        b = path[(i + 1) % len(path)]
        dx, dy = b[0] - a[0], b[1] - a[1]
        l2 = dx * dx + dy * dy
        t = max(0, min(1, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / l2)) if l2 else 0
        best = min(best, math.hypot(p[0] - a[0] - dx * t, p[1] - a[1] - dy * t))
    return best


def names(root, wanted):
    """Locale -> object id -> its name in that client language."""
    out = {}
    for loc in LOCALES:
        got = {}
        for path in ("Classic/lookupObjects", "Forever/lookupObjects", "Forever/traces/lookupObjects"):
            file = os.path.join(root, "l10n", path, loc + ".lua")
            if os.path.exists(file):
                with open(file, encoding="utf-8") as f:
                    for i, name in re.findall(r'^\[(\d+)\] = "((?:[^"\\]|\\.)*)"', f.read(), re.M):
                        if int(i) in wanted:
                            got[int(i)] = name.replace('\\"', '"')
        out[loc] = got
    return out


def main(root, att):
    _, npcs, objects, items = questie.load_forever(root)
    by_name = {}
    for oid, o in objects.items():
        if isinstance(o, dict) and o.get(O_NAME):
            by_name.setdefault(o[O_NAME], []).append(oid)
    zone_of = frames(att)
    points, lost = {}, {}
    more = read_spawns(SPAWNS)
    ids = {}
    for index, (key, kind, need, titles) in enumerate(NODES, 1):
        ids[key] = [oid for t in titles for oid in sorted(by_name.get(t, []))]
        if not ids[key]:
            sys.exit("QuestieDB has no object for " + key)
        for oid in ids[key]:
            here = [(area, [seq(p) for p in seq(v)]) for area, v in (objects[oid].get(O_SPAWNS) or {}).items()]
            here += [(-ui, [(x * 100, y * 100) for x, y in zip(v[::2], v[1::2])])
                     for ui, v in more.get(oid, {}).items()]
            for area, spawns in here:
                frame = zone_of.get(area)
                for p in spawns:
                    if len(p) < 2 or p[0] < 0 or p[1] < 0:
                        continue
                    if not frame:
                        lost[area] = lost.get(area, 0) + 1
                        continue
                    ui, _, north, west, south, east = frame
                    points.setdefault(ui, {}).setdefault(index, []).append(
                        (-(west - p[0] / 100 * (west - east)), north - p[1] / 100 * (north - south)))

    lives = {}
    for n in npcs.values():
        level = isinstance(n, dict) and not n.get(N_RANK) and not n.get(N_SIDE) and n.get(N_LEVEL)
        for area, spawns in (n.get(N_SPAWNS) or {}).items() if level else ():
            if area in zone_of:
                lives.setdefault(zone_of[area][0], []).extend([level] * len(seq(spawns)))

    src = read_source()
    lines = [
        "-- Generated by tools/gathering/build_data.py. Do not edit by hand.",
        "-- Places: the object spawns of QuestieDB's Forever data (GPLv3) and of GatherLite (MIT, Copyright (c)",
        "-- 2019 Wuild; its notice is in tools/gathering/source/Spawns.lua and at the top of Core.lua), near ones",
        "-- snapped to one place.",
        "-- Loops: the paths of NodeRadar 3.25.1 by ThPi (GPL-3.0-or-later), computed over the walking graph of",
        "-- Guidelime Pathfinder 0.8.0 by Jag (GPL-3.0-or-later), with zone frames from Shortest Path Forever by",
        "-- Cillian Berragan and contributors (GPL-3.0-or-later). What a loop passes is counted from our places.",
        "-- [uiMapID] = { continent map id, north, west, south, east (world yards),",
        "--   levels = the zone's lowest and highest level, none for a city,",
        "--   nodes = { [node index] = places, each 2 + 2 base-64 symbols of 1/4095 of the map's width and height },",
        "--   oy, ox = the loops' origin, paths = { loop points: 3 + 3 symbols south and east of the origin in half",
        "--   yards, then 2 + 2 for each step, plus 2047 },",
        "--   ore, herb, both = { { path, length in yards, places it passes, { [node index] = places } } } }",
        "local _, ns = ...",
        "ns.ZoneData = function() return {",
    ]
    total = n_loops = 0
    for ui in sorted(points):
        _, cont, north, west, south, east = zone_of[-ui]
        got = places(sorted(points[ui].items()))
        low, high = LEVELS.get(ui, (None, None))
        lived = sorted(lives.get(ui, []))
        if ui not in CITIES | MIXED and not (low and lived and low <= lived[len(lived) // 2] <= high):
            print("zone %d: levels %s, half of what lives there is below %s"
                  % (ui, LEVELS.get(ui), lived and lived[len(lived) // 2]))
        lines.append("    [%d] = { %d, %.1f, %.1f, %.1f, %.1f," % (ui, cont, north, west, south, east))
        rows = []
        for index in sorted(got):
            text = ""
            for e, n in sorted(got[index]):
                x, y = (e + west) / (west - east), (north - n) / (north - south)
                text += b64(min(4095, max(0, round(x * 4095))), 2) + b64(min(4095, max(0, round(y * 4095))), 2)
            rows.append('[%d] = "%s"' % (index, text))
            total += len(got[index])
        if low:
            lines.append("        levels = { %d, %d }," % (low, high))
        lines.append("        nodes = { %s }," % ", ".join(rows))
        if ui in src:
            oy, ox, paths, loops = src[ui]
            used, out = [], []
            for kind in ("ore", "herb", "both"):
                good = []
                for p in loops[kind]:
                    pts = decode(paths[p - 1], oy, ox)
                    length = sum(math.dist(a, pts[(i + 1) % len(pts)]) for i, a in enumerate(pts))
                    seen, count = set(), {}
                    box = (min(q[0] for q in pts) - RADIUS, max(q[0] for q in pts) + RADIUS,
                           min(q[1] for q in pts) - RADIUS, max(q[1] for q in pts) + RADIUS)
                    near = {}
                    for index, spots in got.items():
                        if kind != "both" and NODES[index - 1][1] != kind:
                            continue
                        for s in spots:
                            if s not in near:
                                near[s] = (box[0] <= s[0] <= box[1] and box[2] <= s[1] <= box[3]
                                           and off(s, pts) <= RADIUS)
                            if near[s]:
                                seen.add(s)
                                count[index] = count.get(index, 0) + 1
                    if len(seen) >= 3 and length > 0:
                        if p not in used:
                            used.append(p)
                        good.append((used.index(p) + 1, length, len(seen), count))
                good.sort(key=lambda g: -g[2] / g[1])
                n_loops += len(good)
                if good:
                    out.append("        %s = { %s }," % (kind, ", ".join("{ %d, %d, %d, { %s } }" % (
                        g[0], round(g[1]), g[2], ", ".join("[%d] = %d" % c for c in sorted(g[3].items())))
                        for g in good)))
            if out:
                lines.append("        oy = %g, ox = %g," % (oy, ox))
                lines.append("        paths = { %s }," % ", ".join('"%s"' % paths[p - 1] for p in used))
                lines += out
        lines.append("    },")
    lines.append("} end")
    write("Data.lua", lines)

    wanted = {i for v in ids.values() for i in v}
    local = names(root, wanted)
    lines = [
        "-- Generated by tools/gathering/build_data.py from QuestieDB's Forever data (GPLv3). Do not edit by hand.",
        "-- ns.NODES[index] = { key, kind (herb or ore), skill it asks for, item id or nil, item whose icon it shows,",
        "--   English name }; ns.NODE_OF[object id] = index; ns.NodeNames = the other client languages.",
        "local _, ns = ...",
        "ns.NODES = {",
    ]
    for index, (key, kind, need, titles) in enumerate(NODES, 1):
        item = ITEMS.get(key)
        if item:
            drops = set(seq((items.get(item) or {}).get(I_OBJECTS)))
            if not drops & set(ids[key]):
                print("%s: QuestieDB does not tie item %d to it" % (key, item))
        lines.append('    { "%s", "%s", %d, %s, %d, %s }, -- %d' % (
            key, kind, need, item or "nil", item or LIKE[key], lua_str(titles[0]), index))
    lines.append("}")
    lines.append("ns.NODE_OF = {")
    for index, (key, _, _, _) in enumerate(NODES, 1):
        lines.append("    " + " ".join("[%d] = %d," % (oid, index) for oid in ids[key]))
    lines.append("}")
    lines.append("ns.NodeNames = {")
    for loc in LOCALES:
        row = []
        for index, (key, _, _, _) in enumerate(NODES, 1):
            name = next((local[loc][oid] for oid in ids[key] if oid in local[loc]), None)
            if name:
                row.append("[%d] = %s" % (index, lua_str(name)))
            else:
                print("%s has no %s name" % (key, loc))
        lines.append("    %s = function() return { %s } end," % (loc, ", ".join(row)))
    lines.append("}")
    lines += trainers(npcs, zone_of)
    write("Nodes.lua", lines)
    print("%d nodes, %d places in %d zones, %d loops" % (len(NODES), total, len(points), n_loops))
    print("zones with loops and no places: %s" % sorted(set(src) - set(points)))
    print("spawns with no zone map (dungeons, cities): %s" % lost)


# The profession trainers by side: the plain "<Profession> Trainer" of the NPC data, who teaches every
# rank. The Junior ones of WoW Forever teach only the first.
TRAINERS = {"herb": "Herbalism Trainer", "ore": "Mining Trainer", "skin": "Skinning Trainer"}
N_LEVEL, N_RANK, N_SPAWNS, N_ZONE, N_SIDE, N_SUB = 4, 6, 7, 9, 13, 14


def trainers(npcs, zone_of):
    lines = ["-- Who teaches the professions: { name, side (A, H or AH), uiMapID, x, y (0..1) }.", "ns.TRAINERS = {"]
    for kind, title in TRAINERS.items():
        rows = []
        for _, npc in sorted(npcs.items()):
            if npc.get(N_SUB) != title:
                continue
            spawns = npc.get(N_SPAWNS) or {}
            for area in sorted(spawns, key=lambda a: a != npc.get(N_ZONE)):
                frame, spots = zone_of.get(area), seq(spawns[area])
                if frame and spots:
                    x, y = seq(spots[0])[:2]
                    if x > 0:
                        rows.append('        { %s, "%s", %d, %.4f, %.4f },' % (
                            lua_str(npc[1]), npc.get(N_SIDE) or "AH", frame[0], x / 100, y / 100))
                        break
        print("%s: %d" % (title, len(rows)))
        lines += ["    %s = {" % kind] + rows + ["    },"]
    return lines + ["}"]


def write(name, lines):
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, name), "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    if sys.argv[1] == "--take":
        take(sys.argv[2])
        sys.exit()
    main(sys.argv[1], sys.argv[2])
