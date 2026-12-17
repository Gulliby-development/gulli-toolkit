"""Adds the WoW Forever raids to the Wowhead snapshot (wowhead-dungeons.json).

    python3 tools/dungeonprep/merge_raids.py <raids.json>

<raids.json> is read in a browser on www.wowhead.com (Wowhead refuses servers): {"zones": {zone id:
{"zoneDrops": [{id, name, quality, class, subclass, slot, ilvl, reqLevel}]}}, "npcs": {npc id:
the NPC page as collector.js reads it}}. Each raid of RAIDS gets its bosses (their NPC pages, as
raid bosses) and its zone drops, each with the boss whose page lists it; a zone drop no boss's
page lists is what the raid's ordinary mobs drop (D.zone). Onyxia's classic zone page has no
drops, so her own are AllTheThings' list (att-walk.json). The file is untrusted: JSON only.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
SNAP = os.path.join(HERE, "wowhead-dungeons.json")
WALK = os.path.join(HERE, "att-walk.json")
TRASH_QUALITY = 3     # the green world drops Wowhead also lists for a raid's zone are no raid trash
RAIDS = {
    "HYJAL": (16597, "Hyjal Summit", [249790, 263564, 250081, 250070, 250077, 253861, 256409, 250079,
                                      250076, 257638, 250075, 249787, 250074, 250078,
                                      250080, 250082, 250083, 250084]),
    "BARROW": (16871, "The Barrow Deeps", [259867, 259902, 259907, 259905, 259904, 259866, 259911, 278397, 259913]),
    "ONYXIA": (2159, "Onyxia's Lair", [10184]),
}


def main(src):
    with open(src, encoding="utf-8") as f:
        raw = json.load(f)
    with open(SNAP, encoding="utf-8") as f:
        snap = json.load(f)
    with open(WALK, encoding="utf-8") as f:
        walk = json.load(f)
    pages = {int(k): v for k, v in (raw.get("npcs") or {}).items() if isinstance(v, dict)}
    for key, (zone, name, npcs) in RAIDS.items():
        bosses, owner = [], {}
        for npc in npcs:
            p = pages.get(npc)
            if not p:
                print("%s: no page for %d" % (key, npc))
                continue
            drops = [dict(d) for d in p.get("drops") or [] if isinstance(d, dict)]
            for d in drops:   # Wowhead's count -1: seen, but not counted
                if not isinstance(d.get("count"), int) or d["count"] < 0:
                    d["count"] = d["outof"] = None
            for d in drops:
                owner.setdefault(int(d["id"]), npc)
            bosses.append({"id": npc, "name": p.get("name"), "tag": None, "minLevel": None, "maxLevel": None,
                           "classification": 3, "displayId": p.get("displayId") or 0,
                           "abilities": p.get("abilities") or [], "drops": drops})
        z = (raw.get("zones") or {}).get(str(zone)) or {}
        drops = [d for d in z.get("zoneDrops") or [] if isinstance(d, dict)]
        if not drops:   # Onyxia: her own loot, as AllTheThings lists it
            loot = {int(i) for v in ((walk.get(key) or {}).get("loot") or {}).values() for i in v}
            drops = [dict(d, ilvl=d.get("ilvl")) for p in bosses for d in p["drops"] if int(d["id"]) in loot]
        zone_drops, seen = [], set()
        for d in drops:
            i = int(d["id"])
            if i in seen:
                continue
            seen.add(i)
            npc = owner.get(i)
            if npc is None and (d.get("quality") or 0) < TRASH_QUALITY:
                continue
            zone_drops.append({"id": i, "name": d.get("name"), "quality": d.get("quality"), "class": d.get("class"),
                               "subclass": d.get("subclass"), "slot": d.get("slot"), "ilvl": d.get("ilvl"),
                               "reqLevel": d.get("reqLevel"), "count": None, "outof": None, "pct": None,
                               "npcId": npc, "npcName": pages[npc].get("name") if npc else None})
        snap["dungeons"][key] = {"zone": zone, "zoneName": name, "npcCount": len(bosses),
                                 "bosses": bosses, "rares": [], "zoneDrops": zone_drops}
        print("%s: %d bosses, %d zone drops, %d of them trash" % (
            key, len(bosses), len(zone_drops), sum(1 for d in zone_drops if not d["npcId"])))
    with open(SNAP, "w", encoding="utf-8", newline="\n") as f:
        json.dump(snap, f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main(sys.argv[1])
