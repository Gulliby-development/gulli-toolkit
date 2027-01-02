#!/usr/bin/env python3
"""Fails on code that repeats a bug the addons already had (one row of RULES per kind of bug).

A bug found in one module is mostly in others too, or comes back with the next module. When its
cause can be seen in the text of the code, it becomes a row here: a name, what to look for, what
to do instead. The rows run over every Gulli-*/**/*.lua but the game layer (Game.lua, where the
right way lives), the copies of Skin.lua and the written data.

tools/ci/patterns.txt names the places that may stay: "<rule> <file> <count> <why>". A file may have
at most that many lines the rule finds. The list only shrinks: a new line there needs a reason a
reader can check, and a count that is too high now fails until it is lowered (--lower does it).
Usage: python3 tools/ci/patterns.py [--lower]
"""
import glob
import os
import re
import sys

ALLOW = "tools/ci/patterns.txt"

# name, what to look for in a line, what to do instead, and (optional) what makes the file fine, or
# None, and what makes the line fine
RULES = [
    ("talent-set", r'\b(?:GetSpecializationInfo|GetSpecialization|GetTalentTabInfo|GetPrimaryTalentTree)\b',
     "asked without a set, the client answers for the first set of talents, also while the second is played: "
     "ns.Game.MainTalentTab, TalentTab or SpecId"),
    ("own-name", r'[=~]=\s*UnitName\("player"\)|UnitName\("player"\)\s*[=~]=',
     "a WoW Forever name can have a surname that UnitName leaves out: ns.Game.IsMe(name)"),
    ("group-channel", r'"RAID"\s*\)?\s+or\s+"PARTY"|"PARTY"\s*\)?\s+or\s+"RAID"|return\s+"(?:RAID|PARTY)"',
     "a group of the group finder has INSTANCE_CHAT only: ns.Game.GroupChannel()"),
    ("and-nil-or", r'\band\s+(?:nil|false)\s+or\b',
     "'x and nil or y' is always y: write 'not x and y or nil'"),
    ("bank-bags", r'\bBANK_CONTAINER\b|CharacterBankTab',
     "container -1 is the keyring on WoW Forever and the bank has nine tabs: ns.Game.BankBags()"),
    ("private-fold", r'\\208\(\[|\\208\\129.*\\209\\145',
     "a copy of the game layer's lower case: ns.Game.Fold(text)"),
    ("gray-level", r'\b(?:UnitQuestTrivialLevelRange|GetQuestGreenRange|GetTrivialRange|GetQuestDifficultyColor)\b',
     "the client turns gray too early on WoW Forever: ns.Game.GrayLevel(level), S.LevelColor(level)"),
    ("lower", r':lower\(\)|\bstring\.lower\(',
     "string.lower leaves Cyrillic and accented letters as they are: ns.Game.Fold(text)", None,
     # a slash command, a class token, a texture path: always plain ASCII
     r'\b(?:msg|cmd)\b.*:lower\(\)|:sub\(2\):lower\(\)|\b(?:icon|path|hex|have|k|c\.key)\)?:lower\(\)'),
    ("byte-cut", r':sub\(1,\s*\d+\)(?!\s*[=~]=)',
     "a cut by bytes can end inside a letter: ns.Game.Cut(text, max)", None, r':sub\(1, 1\)|\bmsg:sub'),
    ("macro-by-name", r'\bGetMacroIndexByName\b',
     "it also finds a general macro of that name: look through the character's own macros"),
    ("game-frame-alpha", r'\b[A-Z]\w*(?:Frame|Bar|Tracker)\w*:SetAlpha\(1\)|\b(?:tracker|gameBar|bar)\(?\)?:SetAlpha\(1\)',
     "a frame of the game or of another addon gets back the alpha it had, not 1"),
    ("saved-or-empty", r'\b(?:Gulli\w*DB|ns\.db|ns\.cdb|db)\.(\w+)\s*=\s*(?:Gulli\w*DB|ns\.db|ns\.cdb|db)\.\1\s+or\s*\{\s*\}',
     "a broken save may hold a text there: if type(x) ~= \"table\" then x = {} end"),
    ("waypoint-pile", r'\bAddWaypoint\b',
     "every new TomTom point stays on the map: remove the one set before (RemoveWaypoint)",
     r'\bRemoveWaypoint\b'),
    ("map-levels", r'\bGetMapLevels\b',
     "WoW Forever answers 0 for every zone: take the levels from our own table (Legacy's ns.ZONE_LEVELS)"),
]


# a comment, but not two dashes inside a text
COMMENT = re.compile(r'("(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\')|--.*')


def files():
    for path in sorted(glob.glob("Gulli-*/**/*.lua", recursive=True)):
        base = os.path.basename(path)
        if base == "Game.lua" or re.match(r"(Data|Locales|JournalData|JournalNames|MapData|Tactics(Text|Notes))", base):
            continue
        if base == "Skin.lua" and not path.startswith("Gulli-Toolkit"):
            continue
        yield path


def find():
    """(rule name, file) -> [(line, message)]"""
    found = {}
    for path in files():
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = [COMMENT.sub(lambda m: m.group(1) or "", line) for line in f]
        whole = None
        for rule in RULES:
            name, look, message = rule[:3]
            hits = [n for n, code in enumerate(lines, 1) if re.search(look, code)
                    and not (len(rule) > 4 and re.search(rule[4], code))]
            if not hits:
                continue
            if len(rule) > 3 and rule[3]:
                whole = whole if whole is not None else "\n".join(lines)
                if re.search(rule[3], whole):
                    continue
            found[(name, path)] = [(n, message) for n in hits]
    return found


def no_pause():
    """A module whose Register has no `pause` runs on after the hub switched it off."""
    found = {}
    for toc in sorted(glob.glob("Gulli-*/*.toc")):
        folder = os.path.dirname(toc)
        if folder == "Gulli-Toolkit":
            continue
        code = ""
        for path in sorted(glob.glob(folder + "/*.lua")):
            if os.path.basename(path) != "Skin.lua":
                with open(path, encoding="utf-8", errors="replace") as f:
                    code += f.read()
        at = code.find("register({")
        if at < 0 or not re.search(r"\bpause\s*=", code[at:]):
            found[("no-pause", folder)] = [(1, "Register gives no pause(on): the hub cannot stop the module at once")]
    return found


def main(lower):
    allow, text = {}, []
    with open(ALLOW, encoding="utf-8") as f:
        for line in f:
            text.append(line)
            if line.strip() and not line.startswith("#"):
                name, path, count = line.split(None, 3)[:3]
                allow[(name, path)] = int(count)
    found = find()
    found.update(no_pause())
    bad = 0
    for key in sorted(found):
        hits, may = found[key], allow.get(key, 0)
        if len(hits) > may:
            for n, message in hits:
                print("%s:%d: [%s] %s" % (key[1], n, key[0], message))
            if may:
                print("  (%d such lines, %s allows %d)" % (len(hits), ALLOW, may))
            bad += 1
    high = {key: len(found.get(key, [])) for key, may in allow.items() if len(found.get(key, [])) < may}
    if high and lower:
        with open(ALLOW, "w", encoding="utf-8") as f:
            for line in text:
                parts = line.split(None, 3)
                key = tuple(parts[:2])
                if line.startswith("#") or key not in high:
                    f.write(line)
                elif high[key]:
                    f.write(" ".join(parts[:2] + [str(high[key])] + parts[3:]).rstrip() + "\n")
    elif high:
        for key in sorted(high):
            print("%s: %s %s has %d now: run python3 tools/ci/patterns.py --lower" % (ALLOW, key[0], key[1], high[key]))
        bad += len(high)
    if not bad:
        print("patterns: %d rules, nothing new" % (len(RULES) + 1))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main("--lower" in sys.argv[1:]))
