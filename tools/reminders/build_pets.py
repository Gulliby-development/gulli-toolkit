"""Builds Gulli-Reminders/PetData.lua: the ranks of the hunter pet skills and who teaches them.

    python3 tools/reminders/build_pets.py <questiedb-checkout> <allthethings-checkout> [easypetmoves-checkout]

Three sources, each for what only it has:

- The WoW Forever client tables that AllTheThings keeps (.contrib/.db/forever/.config/.wago):
  SkillLineAbility gives every rank of a pet skill by spell id (the game then names it in the
  client's language), AreaTable, UiMap and UiMapAssignment the map of an area.
- Petopia Forever (https://www.wow-petopia.com/forever/abilities.php): the pet level each rank
  asks for and the beasts that teach it. Petopia refuses servers, so we read it as the
  Easy Pet Moves addon wrote it down (https://github.com/GREYsaurus/EasyPetMoves, MIT, see
  EasyPetMoves-LICENSE.txt). pet-skills.json is our snapshot of it; with the third argument it
  is read again from the checkout first. Petopia calls this data beta: a beast it marks as
  doubtful is left out.
- QuestieDB Forever (GPLv3): where a beast spawns, and the pet trainers.

Never edit PetData.lua by hand. A skill Petopia adds gets its first spell id in SKILLS.
"""
import csv
import glob
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "questcleaner"))
import questie  # noqa: E402

OUT = os.path.join(HERE, "..", "..", "Gulli-Reminders", "PetData.lua")
SNAPSHOT = os.path.join(HERE, "pet-skills.json")

# npcKeys of QuestieDB (src/meta/npcMeta.lua).
N_NAME, N_SPAWNS, N_ZONE, N_SIDE, N_SUB = 1, 7, 9, 13, 14

# The skill lines of the pet families and the one every pet has (270).
PET_LINES = {203, 208, 209, 210, 211, 212, 213, 214, 215, 217, 218, 236, 251, 270, 653, 654, 655,
             656, 2897, 3015, 3016}

# Petopia's name of a skill -> its rank 1 spell, or every rank where the client does not chain
# them (SupercedesSpell). The rank count must match Petopia's.
SKILLS = {
    "Growl": 2649, "Great Stamina": 4187, "Natural Armor": 24545,
    "Arcane Resistance": 24493, "Fire Resistance": 23992, "Frost Resistance": 24446,
    "Nature Resistance": 24492, "Shadow Resistance": 24488,
    "Bite": 17253, "Claw": 16827, "Cower": 1742, "Dash": 23099, "Dive": 23145,
    "Charge": [7371, 26177, 26178, 26179, 26201, 27685],
    "Furious Howl": 24604, "Prowl": 24450, "Demoralizing Screech": 24423,
    "Scorpid Poison": 24640, "Lightning Breath": 24844, "Shell Shield": 26064,
    "Thunderstomp": 26090, "Lava Breath": 444678,
    # WoW Forever's own family skills.
    "Swipe": 1264494, "Pinch": 1264735, "Dismember": 1264758, "Tendon Rip": 1265038,
    "Mine!": 1265054, "Savage Rend": 1265065, "Web": 1265843, "Dust Cloud": 1265899,
    "Sonic Blast": [1264478, 1264479, 1264480, 1264481, 1264482],
    "Trickster's Dance": 1278934,
}

BEAST = re.compile(r'\{\s*(\d+),\s*"((?:[^"\\]|\\.)*)",\s*"([^"]+)",\s*(\d+),\s*(\d+),\s*'
                   r'"((?:[^"\\]|\\.)*)"(?:,\s*"([^"]*)")?\s*\}')
SKILL = re.compile(r'^\["((?:[^"\\]|\\.)*)"\]\s*=\s*\{\s*source\s*=\s*"(\w+)"', re.M)
RANK = re.compile(r'\bR\((\d+),\s*(\d+),\s*"')


def unescape(s):
    return s.replace('\\"', '"').replace("\\\\", "\\")


def read_easypetmoves(root):
    """Easy Pet Moves' Data.lua as { skill: { source, ranks: [ { level, beasts } ] } }."""
    path = os.path.join(root, "EasyPetMoves", "Data.lua")
    with open(path, encoding="utf-8") as f:
        text = f.read()
    text = text[text.index("D.abilities"):]
    heads = list(SKILL.finditer(text))
    skills = {}
    for i, h in enumerate(heads):
        block = text[h.end():heads[i + 1].start() if i + 1 < len(heads) else len(text)]
        marks = list(RANK.finditer(block))
        ranks = []
        for k, m in enumerate(marks):
            part = block[m.end():marks[k + 1].start() if k + 1 < len(marks) else len(block)]
            beasts = [[int(b[0]), unescape(b[1]), b[2], int(b[3]), int(b[4]), unescape(b[5]), b[6]]
                      for b in BEAST.findall(part)]
            ranks.append({"level": int(m.group(1)), "beasts": beasts})
        skills[unescape(h.group(1))] = {"source": h.group(2), "ranks": ranks}
    return skills


def refresh_snapshot(root):
    try:
        skills = read_easypetmoves(root)
    except (OSError, ValueError) as e:
        print("WARNING: Easy Pet Moves not read (%s); keeping the snapshot" % e)
        return
    beasts = sum(len(r["beasts"]) for s in skills.values() for r in s["ranks"])
    if len(skills) < 25 or beasts < 300:
        print("WARNING: Easy Pet Moves gave %d skills, %d beasts; keeping the snapshot" % (len(skills), beasts))
        return
    data = {
        "source": "Petopia Forever (wow-petopia.com/forever/abilities.php), as written down by "
                  "Easy Pet Moves (github.com/GREYsaurus/EasyPetMoves, MIT)",
        "skills": skills,
    }
    with open(SNAPSHOT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(data, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write("\n")


def table(att, name):
    files = glob.glob(os.path.join(att, ".contrib", ".db", "forever", ".config", ".wago", name + ".*.csv"))
    if not files:
        sys.exit("no %s table under %s" % (name, att))
    with open(sorted(files)[-1], encoding="utf-8", newline="") as f:
        return list(csv.DictReader(f))


def chains(att):
    """Rank 1 spell -> every rank, from the pet skill lines' SupercedesSpell."""
    nxt, pet = {}, set()
    for r in table(att, "SkillLineAbility"):
        if int(r["SkillLine"]) in PET_LINES:
            spell, old = int(r["Spell"]), int(r["SupercedesSpell"])
            pet.add(spell)
            if old:
                nxt[old] = spell
    def chain(first):
        out = [first]
        while out[-1] in nxt and nxt[out[-1]] not in out:
            out.append(nxt[out[-1]])
        return out
    return chain, pet


def maps(att):
    """Area id -> (uiMapID, the map above it), and area name -> the ids of that name."""
    parent = {int(r["ID"]): int(r["ParentUiMapID"]) for r in table(att, "UiMap")}
    by_area = {}
    for r in table(att, "UiMapAssignment"):
        area, ui = int(r["AreaID"]), int(r["UiMapID"])
        if area and ui in parent:
            by_area.setdefault(area, (ui, parent[ui]))
    names = {}
    for r in table(att, "AreaTable"):
        names.setdefault(r["AreaName_lang"], []).append((int(r["ID"]), int(r["ParentAreaID"])))
    return by_area, names


def seq(v):
    """A Lua list as luadata reads it (a dict with keys from 1) or a Python list, as a list."""
    if isinstance(v, dict):
        return [v[k] for k in sorted(v, key=lambda k: (not isinstance(k, int), k))]
    return list(v) if isinstance(v, (list, tuple)) else []


def spot(points):
    """The spawn nearest the middle of them all."""
    good = []
    for p in seq(points):
        p = seq(p)
        if len(p) >= 2 and isinstance(p[0], (int, float)) and p[0] > 0 and p[1] > 0:
            good.append((p[0], p[1]))
    if not good:
        return None
    cx = sum(p[0] for p in good) / len(good)
    cy = sum(p[1] for p in good) / len(good)
    return min(good, key=lambda p: (p[0] - cx) ** 2 + (p[1] - cy) ** 2)


def place(npc, zone, by_area, names):
    """(area id, x, y) of a beast: its spawns in Petopia's zone first, else where most are."""
    wanted = [a for a, _ in names.get(zone, [])]
    spawns = npc.get(N_SPAWNS) if isinstance(npc, dict) else None
    if isinstance(spawns, dict) and spawns:
        zones = sorted(spawns, key=lambda z: (z not in wanted, -len(seq(spawns[z])), z))
        for z in zones:
            p = spot(spawns[z])
            if p:
                return z, p[0], p[1]
        return zones[0], 0, 0
    # No spawn: the zone alone. A zone with a map first, then the one with no area above it.
    best = sorted(names.get(zone, []), key=lambda a: (a[0] not in by_area, a[1] != 0, a[0]))
    return (best[0][0] if best else 0), 0, 0


def num(v):
    return ("%.1f" % v).rstrip("0").rstrip(".")


def lua_str(s):
    return '"' + (s or "").replace("\\", "\\\\").replace('"', '\\"') + '"'


def main(root, att, epm=None):
    if epm:
        refresh_snapshot(epm)
    with open(SNAPSHOT, encoding="utf-8") as f:
        snap = json.load(f)["skills"]
    chain, pet = chains(att)
    by_area, names = maps(att)
    _, npcs, _, _ = questie.load_forever(root)

    skills, teach, beasts, problems = [], {}, {}, []
    for name in sorted(snap, key=lambda n: (snap[n]["source"] != "trainer", n)):
        s = snap[name]
        first = SKILLS.get(name)
        if not first:
            problems.append("no spell for the skill %s: add it to SKILLS" % name)
            continue
        ids = first if isinstance(first, list) else chain(first)
        if any(i not in pet for i in ids):
            problems.append("%s: a rank is in no pet skill line" % name)
            continue
        if len(ids) != len(s["ranks"]):
            problems.append("%s: the client has %d ranks, Petopia %d" % (name, len(ids), len(s["ranks"])))
        ranks = []
        for spell, r in zip(ids, s["ranks"]):
            ranks.append((spell, r["level"]))
            for b in r["beasts"]:
                nid, bname, _, lo, hi, zone, flag = b
                if flag == "?":
                    continue
                npc = npcs.get(nid)
                area, x, y = place(npc, zone, by_area, names)
                known = isinstance(npc, dict) and npc.get(N_NAME)
                beasts[nid] = (known or bname, lo, hi, area, x, y, 1 if flag in ("D", "R") else 0)
                teach.setdefault(spell, []).append(nid)
        skills.append((ids[0], s["source"] == "trainer", ranks))

    trainers = []
    for nid, n in sorted(npcs.items()):
        if not isinstance(n, dict) or "Pet Trainer" not in str(n.get(N_SUB) or ""):
            continue
        spawns = n.get(N_SPAWNS)
        if not isinstance(spawns, dict):
            continue
        for z in sorted(spawns):
            p = spot(spawns[z])
            if p and z in by_area:
                trainers.append((n.get(N_NAME) or "", n.get(N_SIDE) or "AH", z, p[0], p[1]))
                break

    areas = sorted({b[3] for b in beasts.values() if b[3] in by_area} | {t[2] for t in trainers})
    lines = [
        "-- Generated by tools/reminders/build_pets.py. Do not edit by hand.",
        "-- The ranks of the hunter pet skills are the WoW Forever client's (spell ids), the pet level",
        "-- of a rank and the beasts that teach it Petopia Forever's (wow-petopia.com/forever), read as",
        "-- the Easy Pet Moves addon wrote them down (MIT, Copyright (c) 2026 GREYsaurus), and the",
        "-- places QuestieDB's (GPLv3).",
        "local _, ns = ...",
        "",
        "-- Built when a hunter first asks for it, so no other class pays for it.",
        "function ns.PetDataLoad()",
        "    return {",
        "        -- A skill by its rank 1 spell: its ranks as { spell, pet level }; t = a pet trainer",
        "        -- teaches it, else a tamed beast.",
        "        skills = {",
    ]
    for first, trainer, ranks in skills:
        lines.append("            [%d] = { %s%s }," % (
            first, "t = true, " if trainer else "",
            ", ".join("{ %d, %d }" % r for r in ranks)))
    lines += ["        },", "        -- A rank's spell -> the beasts that know it (npc ids, lowest level first).",
              "        teach = {"]
    for spell in sorted(teach):
        ids = sorted(set(teach[spell]), key=lambda i: (beasts[i][1], beasts[i][0]))
        lines.append("            [%d] = { %s }," % (spell, ", ".join(str(i) for i in ids)))
    lines += ["        },",
              "        -- A beast: English name, min level, max level, area id, x, y (0, 0 = no known spot),",
              "        -- 1 when it lives in a dungeon or a raid.",
              "        npc = {"]
    for nid in sorted(beasts):
        b = beasts[nid]
        lines.append("            [%d] = { %s, %d, %d, %d, %s, %s%s }," % (
            nid, lua_str(b[0]), b[1], b[2], b[3], num(b[4]), num(b[5]), ", 1" if b[6] else ""))
    lines += ["        },", "        -- An area with a map: area id -> { uiMapID, the map above it }.", "        map = {"]
    for a in areas:
        lines.append("            [%d] = { %d, %d }," % (a, by_area[a][0], by_area[a][1]))
    lines += ["        },", "        -- The pet trainers: English name, side (A, H or AH), area id, x, y.",
              "        trainers = {"]
    for t in trainers:
        lines.append("            { %s, %s, %d, %s, %s }," % (lua_str(t[0]), lua_str(t[1]), t[2], num(t[3]), num(t[4])))
    lines += ["        },", "    }", "end"]
    with open(OUT, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lines) + "\n")
    for p in problems:
        print("WARNING: " + p)
    print("%d skills, %d ranks with a beast, %d beasts (%d with a spot), %d pet trainers -> %s" % (
        len(skills), len(teach), len(beasts), sum(1 for b in beasts.values() if b[4] > 0), len(trainers), OUT))


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(*sys.argv[1:4])
