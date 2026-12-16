#!/usr/bin/env python3
"""Writes the item lists of the disenchant table into Gulli-Toolkit/Skin.lua.

The lists come from our snapshot of DustFlip (koenma-studio/DustFlip, MIT, its notice in
DustFlip-LICENSE.txt beside this file): `dustflip/NoDisenchant.lua`, the weapons and armour the
client flags as not disenchantable (its tools/make_nodisenchant.py reads them from the client's
ItemSparse table), and the NATURE_ITEMS of `dustflip/Data.lua`, the Hyjal Summit and Barrow Deeps
epics that also give a Malleable Essence of Nature. A newer DustFlip is a new snapshot and a run
by hand; then run tools/skin/sync.sh.

    python3 tools/disenchant/build_data.py [--check]
"""
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
SKIN = os.path.join(ROOT, "Gulli-Toolkit", "Skin.lua")
WIDTH = 104


def ids_of(text):
    """Every item id of the `add({ ... })` and `ipairs({ ... })` lists of a file."""
    out = set()
    for block in re.findall(r"(?:add|ipairs)\(\{(.*?)\}\)", text, re.S):
        block = re.sub(r"--[^\n]*", "", block)
        for n in re.findall(r"\b\d{3,}\b", block):
            out.add(int(n))
    return sorted(out)


def nature(text):
    part = text.split("Data.NATURE_ITEMS = {}", 1)[1].split("Data.NATURE_ITEMS[id]", 1)[0]
    return ids_of(part + "})") if "ipairs({" in part else []


def ranges(ids):
    """"4614,11287-11289,...": runs of ids as a-b."""
    out, i = [], 0
    while i < len(ids):
        j = i
        while j + 1 < len(ids) and ids[j + 1] == ids[j] + 1:
            j += 1
        out.append(str(ids[i]) if i == j else "%d-%d" % (ids[i], ids[j]))
        i = j + 1
    return out


def lua_string(name, parts):
    lines, cur = [], ""
    for p in parts:
        if len(cur) + len(p) + 1 > WIDTH:
            lines.append(cur)
            cur = ""
        cur += p + ","
    if cur:
        lines.append(cur)
    body = " ..\n".join('    "%s"' % line for line in lines)
    return "local %s =\n%s\n" % (name, body)


def main():
    with open(os.path.join(HERE, "dustflip", "NoDisenchant.lua"), encoding="utf-8") as f:
        blocked = ids_of(f.read())
    with open(os.path.join(HERE, "dustflip", "Data.lua"), encoding="utf-8") as f:
        nat = nature(f.read())
    if len(blocked) < 2000 or len(nat) < 150:
        sys.exit("too few ids: %d blocked, %d nature" % (len(blocked), len(nat)))
    block = ("-- <disenchant lists> written by tools/disenchant/build_data.py, never by hand\n"
             + "-- %d items the client never disenchants, %d that also give the essence of nature.\n"
             % (len(blocked), len(nat))
             + lua_string("DE_BLOCKED", ranges(blocked)) + lua_string("DE_NATURE", ranges(nat))
             + "-- </disenchant lists>\n")
    with open(SKIN, encoding="utf-8") as f:
        skin = f.read()
    new, n = re.subn(r"-- <disenchant lists>.*?-- </disenchant lists>\n", lambda m: block, skin, flags=re.S)
    if n != 1:
        sys.exit("Skin.lua has no <disenchant lists> block")
    if "--check" in sys.argv:
        if new != skin:
            sys.exit("Skin.lua's disenchant lists differ from the snapshot. Run tools/disenchant/build_data.py.")
        return
    if new != skin:
        with open(SKIN, "w", encoding="utf-8") as f:
            f.write(new)
    print("%d blocked, %d nature" % (len(blocked), len(nat)))


main()
