"""Writes Gulli-DungeonPrep/PosData.lua: what the Map tab needs to find the player inside a
dungeon, where the game gives no position.

- D.pos.floors: uiMapID -> { instance, x0, x1, y0, y1, z0, z1 }: the world box of each floor's
  map frame (world x runs north, y west), from the game's UiMapAssignment table. WoW Forever's
  own client lists no dungeon map there, so the box comes from the classic client
  (wow_anniversary), which has the same dungeons. z0/z1 are false where the map has no height.
- D.pos.nodes: taxi node -> { x, y, z, side } (side 1 Alliance, 2 Horde, 3 both), WoW Forever's
  own flight masters (TaxiNodes of the wowf client).
- D.pos.anchors: instance -> { a = { ... }, h = { ... } }: the taxi nodes to measure distances
  to, best first, for an Alliance and a Horde character. Picked greedily so their directions from
  the dungeon span all three axes (the most volume of sum u u^T), which keeps the solve steady.

The tables are read from wago.tools as CSV, or from files given as arguments:
    python3 tools/dungeonprep/build_pos.py [UiMapAssignment.csv TaxiNodes.csv]
"""
import csv
import io
import math
import pathlib
import re
import sys
import urllib.request

ROOT = pathlib.Path(__file__).resolve().parents[2]
OUT = ROOT / "Gulli-DungeonPrep" / "PosData.lua"
MAPDATA = ROOT / "Gulli-DungeonPrep" / "MapData.lua"
WAGO = "https://wago.tools/db2/{}/csv?product={}"
ANCHORS = 10
# Taxi rows that are no flight master: boats, zeppelins, quest flights, test and old rows.
SKIP_NAME = re.compile(r"^(Transport|Generic|Quest Path|zzOLD|Programmer)", re.I)


def table(name, product, path=None):
    if path:
        text = pathlib.Path(path).read_text(encoding="utf-8")
    else:
        req = urllib.request.Request(WAGO.format(name, product), headers={"User-Agent": "gulli-build"})
        text = urllib.request.urlopen(req, timeout=60).read().decode("utf-8")
    return list(csv.DictReader(io.StringIO(text)))


def map_ids():
    """The uiMapIDs of every floor the journal draws."""
    text = MAPDATA.read_text(encoding="utf-8")
    ids = set()
    for m in re.finditer(r"maps = \{([\d,]+)\}", text):
        ids.update(int(x) for x in m.group(1).split(",") if x != "0")
    return sorted(ids)


def floors(rows, wanted):
    out = {}
    for ui in wanted:
        rs = [r for r in rows if int(r["UiMapID"]) == ui]
        if not rs:
            continue
        rs.sort(key=lambda r: int(r["OrderIndex"]))
        r = rs[0]
        f = lambda k: float(r[k])
        x0, y0, x1, y1 = f("Region_0"), f("Region_1"), f("Region_3"), f("Region_4")
        # The region fills UiMin..UiMax of the frame: stretch it to the whole frame.
        u0, v0, u1, v1 = f("UiMin_0"), f("UiMin_1"), f("UiMax_0"), f("UiMax_1")
        wy, wx = (y1 - y0) / (u1 - u0), (x1 - x0) / (v1 - v0)
        y1, x1 = y1 + u0 * wy, x1 + v0 * wx
        y0, x0 = y1 - wy, x1 - wx
        zs = [(float(q["Region_2"]), float(q["Region_5"])) for q in rs if int(q["MapID"]) == int(r["MapID"])]
        z0, z1 = min(z[0] for z in zs), max(z[1] for z in zs)
        out[ui] = (int(r["MapID"]), x0, x1, y0, y1, z0 if z0 > -9999 else None, z1 if z1 < 99999 else None)
    return out


def nodes(rows):
    out = {}
    for r in rows:
        side = int(r["Flags"]) & 3
        x, y, z = float(r["Pos_0"]), float(r["Pos_1"]), float(r["Pos_2"])
        if side == 0 or int(r["ContinentID"]) not in (0, 1) or SKIP_NAME.match(r["Name_lang"]):
            continue
        if abs(x) < 1 and abs(y) < 1:
            continue
        out[int(r["ID"])] = (x, y, z, side, r["Name_lang"])
    return out


def det3(m):
    return (m[0][0] * (m[1][1] * m[2][2] - m[1][2] * m[2][1])
            - m[0][1] * (m[1][0] * m[2][2] - m[1][2] * m[2][0])
            + m[0][2] * (m[1][0] * m[2][1] - m[1][1] * m[2][0]))


def pick(centre, cands):
    """Greedy: each next node adds the most to det(eps I + sum u u^T) of the unit directions."""
    dirs = {}
    for i, (x, y, z, *_rest) in cands.items():
        d = (x - centre[0], y - centre[1], z - centre[2])
        n = math.sqrt(sum(c * c for c in d)) or 1
        dirs[i] = tuple(c / n for c in d)
    chosen, m = [], [[1e-3 if a == b else 0 for b in range(3)] for a in range(3)]
    while len(chosen) < min(ANCHORS, len(dirs)):
        best, bestv = None, -1
        for i, u in sorted(dirs.items()):
            if i in chosen:
                continue
            t = [[m[a][b] + u[a] * u[b] for b in range(3)] for a in range(3)]
            v = det3(t)
            if v > bestv:
                best, bestv = i, v
        chosen.append(best)
        u = dirs[best]
        m = [[m[a][b] + u[a] * u[b] for b in range(3)] for a in range(3)]
    return chosen


def num(v):
    return "false" if v is None else ("%.2f" % v).rstrip("0").rstrip(".")


def main():
    args = sys.argv[1:]
    uma = table("UiMapAssignment", "wow_anniversary", args[0] if args else None)
    taxi = table("TaxiNodes", "wowf", args[1] if len(args) > 1 else None)
    fl = floors(uma, map_ids())
    nd = nodes(taxi)
    lines = [
        "-- Generated by tools/dungeonprep/build_pos.py from the game's UiMapAssignment (classic client)",
        "-- and TaxiNodes (WoW Forever client) tables. Do not edit.",
        "local _, ns = ...",
        "local D = ns.Data",
        "D.pos = { floors = {}, nodes = {}, anchors = {} }",
        "local P = D.pos",
        "-- uiMapID -> { instance, x0, x1, y0, y1, z0, z1 }: the world box of the floor's map frame.",
    ]
    for ui, f in sorted(fl.items()):
        lines.append("P.floors[%d] = { %d, %s }" % (ui, f[0], ", ".join(num(v) for v in f[1:])))
    lines.append("-- taxi node -> { x, y, z, side }: side 1 Alliance, 2 Horde, 3 both.")
    for i, n in sorted(nd.items()):
        lines.append("P.nodes[%d] = { %s, %s, %s, %d } -- %s" % (i, num(n[0]), num(n[1]), num(n[2]), n[3], n[4]))
    lines.append("-- instance -> the nodes to measure, best first, for each side.")
    insts = {}
    for f in fl.values():
        insts.setdefault(f[0], []).append(f)
    missing = [ui for ui in map_ids() if ui not in fl]
    for inst, fs in sorted(insts.items()):
        cx = sum((f[1] + f[2]) / 2 for f in fs) / len(fs)
        cy = sum((f[3] + f[4]) / 2 for f in fs) / len(fs)
        centre = (cx, cy, 0)
        a = pick(centre, {i: n for i, n in nd.items() if n[3] & 1})
        h = pick(centre, {i: n for i, n in nd.items() if n[3] & 2})
        lines.append("P.anchors[%d] = { a = { %s }, h = { %s } }" % (inst, ", ".join(map(str, a)), ", ".join(map(str, h))))
    OUT.write_text("\n".join(lines) + "\n", encoding="utf-8", newline="\n")
    print("%s: %d floors, %d nodes, %d instances; no box for %s" % (OUT.relative_to(ROOT), len(fl), len(nd), len(insts), missing or "none"))


if __name__ == "__main__":
    main()
