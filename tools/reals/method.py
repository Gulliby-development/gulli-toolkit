"""Which dungeon bosses give Tarnished Undermine Reals, as Method's guide lists them, against our list.

    python3 tools/reals/method.py fetch     read Method's page into tools/reals/method-reals.json
    python3 tools/reals/method.py check     print where our lists differ from the snapshot

Method's page (METHOD) has a table per dungeon, boss -> how many Reals it gives (0 for none,
"Unconfirmed" while nobody knows). Our lists are `ns.REAL_BOSSES` in Gulli-Loot/Real.lua (who
gives one) and, where it has one, in Gulli-DungeonPrep/Contents.lua (who gives how many). A boss
Method gives a number for is matched by its name to an npc id: the journal's own names
(Gulli-DungeonPrep/JournalData.lua), else NAMES here. The weekly game data job fetches the page
(it stays as it was when the site refuses) and tools/health/forever_content.py reports what
`check` finds in the forever-content issue: a boss that gives Reals and is not on our list, one
on our list that Method says gives none, a different count, or a name to add to NAMES.
The page is untrusted text: it is only parsed, never run.
"""
import datetime
import html
import json
import os
import re
import sys
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
SNAPSHOT = os.path.join(HERE, "method-reals.json")
METHOD = ("https://www.method.gg/wow-forever/"
          "tarnished-undermine-reals-in-wow-forever-how-to-farm-them-and-all-items")
LOOT = os.path.join(ROOT, "Gulli-Loot", "Real.lua")
CONTENTS = os.path.join(ROOT, "Gulli-DungeonPrep", "Contents.lua")
JOURNAL = os.path.join(ROOT, "Gulli-DungeonPrep", "JournalData.lua")
# Method's name -> the npc ids it stands for, where the journal names it otherwise or not at all.
# A pair counts as giving when one of its npcs is on our list.
NAMES = {
    "Lord Alexei Barov": [10504],
    "Lady Illucia Barov": [10502],
    "Illyana Ravenoak": [11488],
    "Balnazzar": [10812, 10813],
    "Morphaz & Hazzas": [5719, 5722],
    "Dreamscythe & Weaver": [5721, 5720],
    "Jammal'an & Ogom": [5710, 5711],
    "Avatar of Hakkar": [8443, 8440],
    "Altar Minibosses": [5713, 5715, 5714, 5717, 5712, 5716],
    "Izha'Rel and Tor'Rel": [253214, 261811],
    "Slugger Spazzring": [9499],
    "The Seven": [9039],
    "Warder Stilgiss": [9041, 9042],
}


def fetch():
    req = urllib.request.Request(METHOD, headers={"User-Agent": "Mozilla/5.0 (gulli-toolkit data check)"})
    text = urllib.request.urlopen(req, timeout=60).read().decode("utf-8", "replace")
    dungeons = parse(text)
    if not dungeons:
        raise SystemExit("no boss tables on Method's page: left the snapshot as it was")
    try:
        if json.load(open(SNAPSHOT, encoding="utf-8")).get("dungeons") == dungeons:
            print("Method's tables did not change")
            return
    except (OSError, ValueError):
        pass
    with open(SNAPSHOT, "w", encoding="utf-8", newline="\n") as f:
        json.dump({"source": METHOD, "fetched": datetime.date.today().isoformat(), "dungeons": dungeons},
                  f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")
    print("%d dungeons -> %s" % (len(dungeons), SNAPSHOT))


def cell(s):
    return html.unescape(re.sub(r"<[^>]+>", "", s)).replace("’", "'").strip()


def parse(text):
    """{dungeon: [[boss, quantity or None]]} from the tables headed Boss | Quantity."""
    out = {}
    for m in re.finditer(r"<h4[^>]*>(.*?)</h4>\s*<table[^>]*>(.*?)</table>", text, re.S):
        rows = [[cell(c) for c in re.findall(r"<td[^>]*>(.*?)</td>", r, re.S)]
                for r in re.findall(r"<tr[^>]*>(.*?)</tr>", m.group(2), re.S)]
        if not rows or rows[0][:2] != ["Boss", "Quantity"]:
            continue
        bosses = []
        for r in rows[1:]:
            if len(r) >= 2 and r[0]:
                bosses.append([r[0], int(r[1]) if r[1].isdigit() else None])
        out[cell(m.group(1))] = bosses
    return out


def lua_list(path):
    """npc -> count of the REAL_BOSSES of a Lua file (1 unless its counts table names more), or None."""
    if not os.path.exists(path):
        return None
    text = open(path, encoding="utf-8").read()
    m = re.search(r"ns\.REAL_BOSSES = \{\}\s*for _, npc in ipairs\(\{(.*?)\}\) do", text, re.S)
    if not m:
        return None
    ids = {int(x): 1 for x in re.findall(r"\b(\d+)\b", re.sub(r"--[^\n]*", "", m.group(1)))}
    c = re.search(r"for npc, n in pairs\(\{(.*?)\}\) do ns\.REAL_BOSSES\[npc\] = n end", text, re.S)
    if c:
        for npc, n in re.findall(r"\[(\d+)\]\s*=\s*(\d+)", c.group(1)):
            ids[int(npc)] = int(n)
    return ids

# A Blizzard hotfix newer than Method's table: name -> (Reals it gives now, the hotfix's date). It wins
# over a snapshot fetched before that date, until Method's table says the same.
HOTFIX = {
    "Cinder": (1, "2026-12-15"),
    "Bolt": (1, "2026-12-15"),
    "Snowtalon": (1, "2026-12-15"),
    "Vitrix": (1, "2026-12-15"),
}


def journal_names(path=JOURNAL):
    names = {}
    for npc, name in re.findall(r'^\{(\d+),"((?:[^"\\]|\\.)*)"', open(path, encoding="utf-8").read(), re.M):
        names.setdefault(name.replace('\\"', '"'), []).append(int(npc))
    return names


def check(snapshot=None):
    """Report lines where our lists and Method's tables differ."""
    try:
        snap = snapshot or json.load(open(SNAPSHOT, encoding="utf-8"))
    except (OSError, ValueError):
        return ["- No snapshot of Method's Reals page: run `python3 tools/reals/method.py fetch`."]
    known = journal_names()
    lists = [(label, ids) for label, ids in (("Loot", lua_list(LOOT)), ("Dungeon Journal", lua_list(CONTENTS)))
             if ids is not None]
    lines = []
    for dungeon, bosses in sorted((snap.get("dungeons") or {}).items()):
        for boss, qty in bosses:
            fix = HOTFIX.get(boss)
            if fix and str(snap.get("fetched") or "") < fix[1]:
                qty = fix[0]
            if qty is None:
                continue
            npcs = NAMES.get(boss) or known.get(boss)
            if not npcs:
                lines.append("- %s: Method's **%s** is no name we know: add it to NAMES in "
                             "tools/reals/method.py." % (dungeon, boss))
                continue
            for label, ids in lists:
                have = [n for n in npcs if n in ids]
                if qty > 0 and not have:
                    lines.append("- %s: **%s** gives %d, %s's REAL_BOSSES lacks it." % (dungeon, boss, qty, label))
                elif qty == 0 and have:
                    lines.append("- %s: **%s** gives none, %s's REAL_BOSSES has it." % (dungeon, boss, label))
                elif qty > 1 and label == "Dungeon Journal" and max(ids[n] for n in have) != qty:
                    lines.append("- %s: **%s** gives %d, Dungeon Journal counts %d."
                                 % (dungeon, boss, qty, max(ids[n] for n in have)))
    return lines


def main(argv):
    if argv[:1] == ["fetch"]:
        fetch()
    elif argv[:1] == ["check"]:
        lines = check()
        print("\n".join(lines) if lines else "Our Real lists match Method's.")
    else:
        print(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
