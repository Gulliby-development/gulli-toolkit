"""Writes tools/treasury/classic-standings.json: the standing the classic game asked for each item
of the battleground supply officers, for the items WoW Forever's client table names no standing for.

    python3 tools/treasury/classic_standings.py <ClassicDB_1_12_1_*.sql>

The input is the world database of the cmangos classic-db project (GPLv3,
https://github.com/cmangos/classic-db, Full_DB/ClassicDB_1_12_1_*.sql.gz, unpacked), read as text:
`npc_vendor` (what each officer sells and the condition on it), `conditions` (a minimum rank with a
faction) and `item_template` (RequiredReputationRank, RequiredLevel). An item with no requirement
is sold from Neutral. The file changes only when a supply officer is added to OFFICERS.

Out: { "source": ..., "factions": { faction id: { item id: [standing 4..8, required level] } } }.
"""
import json
import os
import re
import sys

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "classic-standings.json")
# supply officer -> the faction it sells for
OFFICERS = {13216: 730, 13217: 730, 13218: 729, 13219: 729, 14753: 890, 14754: 889, 15126: 510, 15127: 509}
RANK_MIN = 5    # the condition type "at least this rank with this faction"
ROW = re.compile(r"\((?:[^()']|'(?:[^'\\]|\\.)*')*\)")
VALUE = re.compile(r"'(?:[^'\\]|\\.)*'|[^,()]+")


def rows(text, table):
    for m in re.finditer(r"INSERT INTO `%s` VALUES (.*?);\n" % table, text, re.S):
        for r in ROW.finditer(m.group(1)):
            yield [v.strip().strip("'") for v in VALUE.findall(r.group(0)[1:-1])]


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        text = f.read()
    head = re.search(r"CREATE TABLE `item_template` \((.*?)\n\) ENGINE", text, re.S)
    cols = re.findall(r"^\s*`(\w+)`", head.group(1), re.M)
    at = {c: i for i, c in enumerate(cols)}
    items = {}
    for r in rows(text, "item_template"):
        if len(r) == len(cols):
            items[int(r[0])] = (int(r[at["RequiredReputationFaction"]]), int(r[at["RequiredReputationRank"]]),
                                int(r[at["RequiredLevel"]]))
    cond = {int(r[0]): [int(x) for x in r[1:4]] for r in rows(text, "conditions")}

    def rank(cid, faction, seen=()):
        """The lowest rank (Neutral is 3) a condition asks of the faction, or None."""
        c = cond.get(cid)
        if not c or cid in seen:
            return None
        kind, a, b = c
        if kind < 0:    # "and" and "or" of two other conditions
            got = [g for g in (rank(x, faction, seen + (cid,)) for x in (a, b)) if g is not None]
            return min(got) if got else None
        return b if kind == RANK_MIN and a == faction else None

    out = {}
    for r in rows(text, "npc_vendor"):
        npc, item, cid = int(r[0]), int(r[1]), int(r[5])
        if npc not in OFFICERS or item not in items:
            continue
        faction = OFFICERS[npc]
        need_faction, need_rank, level = items[item]
        # both sides' officers sell some items that name one side's faction: the rank counts
        k = need_rank if need_faction else (rank(cid, faction) if cid else None)
        out.setdefault(str(faction), {})[str(item)] = [(k if k is not None else 3) + 1, level]
    if len(out) != len(set(OFFICERS.values())):
        sys.exit("not every faction has items: is this the classic world database?")
    data = {"source": "cmangos classic-db (GPLv3), " + os.path.basename(sys.argv[1]),
            "factions": {f: dict(sorted(v.items(), key=lambda kv: int(kv[0]))) for f, v in sorted(out.items())}}
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, separators=(",", ":"))
        f.write("\n")
    print({f: len(v) for f, v in data["factions"].items()}, "->", OUT)


if __name__ == "__main__":
    main()
