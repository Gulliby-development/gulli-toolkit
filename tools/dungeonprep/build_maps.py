"""Writes Gulli-DungeonPrep/MapData.lua: the route and the boss spots of each dungeon map
(D.map), read from ForeverDungeonRoutes (github.com/Checkov23/ForeverDungeonRoutes, MIT,
Data/DefaultRoutes.lua) as text.

    python3 tools/dungeonprep/build_maps.py <ForeverDungeonRoutes checkout>

A spot is tied to our boss by its English name in JournalData.lua (D.boss), so the map shows
the journal's boss. A point is 0..1 of the game's map of that floor (1503 x 1002 with its
frame); the art in Maps/ has the same frame (tools/dungeonprep/maps.py).
A new map: a row in MAPS and LABELS, the floor art in tools/dungeonprep/maps/<KEY><n>.jpg, then this
script and maps.py.
"""
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Gulli-DungeonPrep" / "MapData.lua"
JOURNAL = ROOT / "Gulli-DungeonPrep" / "JournalData.lua"

# our dungeon key -> (ForeverDungeonRoutes key, its floor map ids in our floor order)
MAPS = {
    "DM": ("deadmines", [291, 292]),
    "RFC": ("ragefire", [213]),
    "THANES": ("hallofthanes", [1030651]),
    "LORDAERON": ("ruinsoflordaeron", [1029991]),
    "BLACKMAW": ("blackmawhold", [1029741, 1029742, 1029743, 1029744, 1029745, 1029746]),
}
# where each floor's name goes, on the name scroll of its drawing: x, y and the room for the
# name, 0..1 of the frame; maps.py draws a scroll there when the drawing has none. Keep it clear
# of the floor tabs (top left) and New run (top right).
LABELS = {
    "DM": [(0.5243, 0.0808, 0.19), (0.87, 0.9, 0.17)],
    "RFC": [(0.32, 0.098, 0.24)],
    "THANES": [(0.79, 0.9, 0.27)],
    "LORDAERON": [(0.5, 0.11, 0.27)],  # outdoor: the top, clear of the strip
    "BLACKMAW": [(0.5, 0.11, 0.27)] + [(0.79, 0.9, 0.27)] * 3 + [(0.84, 0.9, 0.27), (0.79, 0.9, 0.27)],
}
# a boss ForeverDungeonRoutes names otherwise than the game (its note says "Called X in the game")
ALIASES = {"Infurnus": "Magmatus", "The Butcher": "The Baron"}


def journal_npcs(key):
    text = JOURNAL.read_text(encoding="utf-8")
    block = re.search(r"\n%s = \{\n(.*?)\n\},\n" % re.escape(key), text, re.S)
    if not block:
        sys.exit("no D.boss entry for " + key)
    return {m.group(2): int(m.group(1)) for m in re.finditer(r'^\{(\d+),"([^"]*)"', block.group(1), re.M)}


def route_block(src, fdr_key):
    start = src.find('DR.DefaultRoutes["%s"]' % fdr_key)
    if start < 0:
        sys.exit("no route for " + fdr_key)
    end = src.find("\nDR.DefaultRoutes[", start + 10)
    return src[start:end if end > 0 else len(src)]


def nums(s):
    return [round(float(x), 4) for x in s.split(",") if x.strip()]


def lua_list(v):
    return "{" + ",".join(("%g" % x) for x in v) + "}"


# our languages -> the suffix of ForeverDungeonRoutes' floor names (name, nameDE, ...)
LANGS = [("en", ""), ("de", "DE"), ("fr", "FR"), ("es", "ES"), ("pt", "PT"), ("ru", "RU"), ("zh", "CN")]
GAME_MAPS = 1000000  # a floor id from here on is ForeverDungeonRoutes' own: the game has no map for it


def floor_names(pictures, floor):
    """The floor's name in every language, from ForeverDungeonRoutes' Data/Pictures.lua."""
    m = re.search(r"DR\.Floors\[%d\] = \{([^\n]*)" % floor, pictures)
    if not m:
        sys.exit("no name for floor %d" % floor)
    names = {}
    for code, suf in LANGS:
        n = re.search(r'\bname%s = "([^"]*)"' % suf, m.group(1))
        names[code] = n.group(1) if n else names["en"]
    return names


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def dungeon_name(dungeons, fdr_key):
    """the dungeon's English name in ForeverDungeonRoutes"""
    m = re.search(r'key = "%s",[^\n]*\n\s*name = "([^"]+)"' % re.escape(fdr_key), dungeons)
    if not m:
        sys.exit("no name for " + fdr_key)
    return m.group(1)


def build(fdr_src, key, fdr_key, floors, pictures="", dungeons=""):
    block = route_block(fdr_src, fdr_key)
    npcs = journal_npcs(key)
    paths, stops = [], []
    for m in re.finditer(r'\{kind="(main|side)", floor=(\d+)[^{]*?pts=\{([^}]*)\}\}', block):
        floor = int(m.group(2))
        if floor in floors:
            paths.append((m.group(1), floors.index(floor) + 1, nums(m.group(3))))
    for m in re.finditer(r'\{kind="(\w+)", floor=(\d+), x=([\d.]+), y=([\d.]+), name="([^"]+)"([^\n]*)', block):
        kind, floor, name = m.group(1), int(m.group(2)), m.group(5)
        if floor not in floors:
            continue
        npc = npcs.get(ALIASES.get(name, name))
        if not npc:
            sys.exit("%s: %s is not a boss of D.boss.%s" % (fdr_key, name, key))
        e = re.search(r"encounters=\{(\d+)", m.group(6))
        enc = int(e.group(1)) if e else 0
        stops.append((kind, floors.index(floor) + 1, round(float(m.group(3)), 4), round(float(m.group(4)), 4), npc, enc, name))
    lines = ["%s = {" % key, "  floors = %d," % len(floors), "  maps = %s," % lua_list([f if f < GAME_MAPS else 0 for f in floors]),
             "  labels = { %s }," % ", ".join(lua_list(xy) for xy in LABELS[key])]
    if len(floors) == 1 and dungeons:
        # one floor: its scroll names the dungeon, in English (owner's decision of 2026-11-29)
        lines.append("  title = %s," % lua_str(dungeon_name(dungeons, fdr_key)))
    if any(f >= GAME_MAPS for f in floors):
        rows = []
        for f in floors:
            n = floor_names(pictures, f) if f >= GAME_MAPS else None
            rows.append("{ %s }" % ", ".join("%s = %s" % (c, lua_str(n[c])) for c, _ in LANGS) if n else "false")
        lines.append("  names = { %s }," % ", ".join(rows))
    lines.append("  paths = {")
    for kind, fl, pts in paths:
        lines.append('    { %s, %d, %s },' % ("true" if kind == "main" else "false", fl, lua_list(pts)))
    lines.append("  },")
    lines.append("  stops = {")
    for kind, fl, x, y, npc, enc, name in stops:
        lines.append('    { "%s", %d, %g, %g, %d, %d }, -- %s' % (kind, fl, x, y, npc, enc, name))
    lines.append("  },")
    lines.append("},")
    return lines


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    fdr = pathlib.Path(sys.argv[1]) / "ForeverDungeonRoutes" / "Data" / "DefaultRoutes.lua"
    src = fdr.read_text(encoding="utf-8")
    pictures = (fdr.parent / "Pictures.lua").read_text(encoding="utf-8")
    dungeons = (fdr.parent / "Dungeons.lua").read_text(encoding="utf-8")
    out = [
        "-- Generated by tools/dungeonprep/build_maps.py from ForeverDungeonRoutes (Checkov23, MIT). Do not edit.",
        "local _, ns = ...",
        "local D = ns.Data",
        "-- D.map[dungeon] = { floors = n, maps = { uiMapID per floor, 0 where the game has none },",
        "--   labels = { { x, y, room } per floor }, names = { the floor's name by language, or false } (only",
        "--   where the game has no map, so no name of its own), title = the English name on the scroll of",
        "--   a dungeon of one floor,",
        "--   paths = { { main, floor, { x1, y1, x2, y2, ... } } },",
        "--   stops = { { kind (boss, rare, optional), floor, x, y, npc, encounter id } } }: the route",
        "--   of a group, floor by floor, and where each boss stands, as 0..1 of the floor's map.",
        "D.map = {",
    ]
    for key, (fdr_key, floors) in MAPS.items():
        out += build(src, key, fdr_key, floors, pictures, dungeons)
    out.append("}")
    OUT.write_text("\n".join(out) + "\n", encoding="utf-8", newline="\n")
    print(OUT.relative_to(ROOT))


if __name__ == "__main__":
    main()
