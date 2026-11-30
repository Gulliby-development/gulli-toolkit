"""The standing each item of the battleground supply officers asks for, from Wowhead's WoW Forever pages.

    python3 tools/treasury/officers.py            what the snapshot holds and which pages are due

WoW Forever keeps this standing on the vendor, not on the item, so neither the client's item table
nor AllTheThings has it for most items (all of Alterac Valley's). Wowhead's NPC page of an officer
lists what it sells with the vendor's condition ("Requires Stormpike Guard - Exalted"). Wowhead
refuses servers, so the weekly read (tools/wowhead/weekly.py, kind `officer`) loads the pages in a
browser on a player's computer and calls merge() here.

The snapshot tools/treasury/wowhead-officers.json:
{ "collected": date, "read": { npc: date }, "factions": { faction: { item: [standing 4..8 or 0, required level] } } }
A row without a condition keeps standing 0: one officer of a pair lists none at all, so a missing
condition says nothing. build_data.py reads the snapshot; a new officer goes into OFFICERS.
"""
import datetime
import json
import os
import re
import sys

SNAPSHOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "wowhead-officers.json")
SITE = "https://www.wowhead.com/forever"
DAYS = 28   # an officer's page is read again after this many days
# supply officer -> the faction it sells for
OFFICERS = {13216: 730, 13217: 730, 13218: 729, 13219: 729, 14753: 890, 14754: 889, 15126: 510, 15127: 509,
            263569: 2799, 263570: 2798}
STANDING = {"Neutral": 4, "Friendly": 5, "Honored": 6, "Revered": 7, "Exalted": 8}
CONDITION = re.compile(r"^Requires .+ - (\w+)$")


def load():
    if not os.path.exists(SNAPSHOT):
        return {"collected": "", "read": {}, "factions": {}}
    with open(SNAPSHOT, encoding="utf-8") as f:
        return json.load(f)


def save(snap):
    snap["factions"] = {f: dict(sorted(v.items(), key=lambda kv: int(kv[0])))
                        for f, v in sorted(snap["factions"].items(), key=lambda kv: int(kv[0]))}
    snap["read"] = dict(sorted(snap["read"].items(), key=lambda kv: int(kv[0])))
    with open(SNAPSHOT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(snap, f, separators=(",", ":"))
        f.write("\n")


def due(today=None):
    """The officers whose page was never read, or longer than DAYS ago."""
    today = today or datetime.date.today()
    read = load().get("read", {})
    out = []
    for npc in sorted(OFFICERS):
        try:
            age = (today - datetime.date.fromisoformat(read.get(str(npc), ""))).days
        except ValueError:
            age = None
        if age is None or age >= DAYS:
            out.append(npc)
    return out


def standing_of(condition):
    m = CONDITION.match(condition or "")
    return STANDING.get(m.group(1), 0) if m else 0


def merge(snap, pages, today=None):
    """Takes officer pages { npc: { "sells": [[item, condition, required level], ...] } } into snap.

    Returns how many pages counted. A named standing is never lost to a page without one."""
    today = (today or datetime.date.today()).isoformat()
    done = 0
    for npc, page in pages.items():
        faction = OFFICERS.get(int(npc))
        sells = page.get("sells") if isinstance(page, dict) else None
        if not faction or not sells:
            continue
        rows = snap["factions"].setdefault(str(faction), {})
        for row in sells:
            try:
                item, level = int(row[0]), int(row[2] or 0)
            except (TypeError, ValueError, IndexError):
                continue
            standing = standing_of(row[1] if isinstance(row[1], str) else "")
            old = rows.get(str(item), [0, 0])
            rows[str(item)] = [standing or old[0], level or old[1]]
        snap["read"][str(int(npc))] = today
        done += 1
    if done:
        snap["collected"] = today
    return done


def main():
    snap = load()
    print("collected %s" % (snap.get("collected") or "never"))
    for faction, rows in snap["factions"].items():
        named = sum(1 for r in rows.values() if r[0])
        print("faction %s: %d items, %d with a standing" % (faction, len(rows), named))
    print("due: %s" % (", ".join(str(n) for n in due()) or "none"))


if __name__ == "__main__":
    sys.exit(main())
