#!/usr/bin/env python3
"""Fails on a module's own copy of a game layer helper (audit C1).

The game layer (Gulli-Toolkit/Game.lua, copied into every module) holds the small wrappers
every module needs: ns.Game.Secret / Readable / Plain, InCombat, PlayerMoney, ChatMoney.
A module takes them (`local secret = ns.Game.Secret`) instead of writing its own:
- a local function whose body asks issecretvalue,
- a local function that only returns InCombatLockdown() or GetMoney().
A new wrapper two modules need goes into Game.lua (AGENTS.md, Working conventions).
"""
import glob
import re
import sys

SKIP = ("Skin.lua", "Game.lua")
FUNC = re.compile(r"^\s*local function (\w+)\(([^)]*)\)(.*)$")
bad = []
for path in sorted(glob.glob("Gulli-*/*.lua") + glob.glob("Gulli-*/Tweaks/*.lua")):
    if path.endswith(SKIP):
        continue
    lines = open(path, encoding="utf-8").read().split("\n")
    for i, line in enumerate(lines):
        m = FUNC.match(line)
        if m:
            body = m.group(3) + "\n" + "\n".join(lines[i + 1:i + 4])
            body = body.split("\nend", 1)[0] if not m.group(3).rstrip().endswith("end") else m.group(3)
            short = len(body.strip().split("\n")) <= 3
            only_check = m.group(2).strip() == "v" and m.group(1) in ("secret", "readable", "plain", "val", "isSecret", "notSecret")
            if short and only_check and "issecretvalue" in body:
                bad.append((path, i + 1, "its own secret check: use ns.Game.Secret / Readable / Plain"))
            elif short and re.fullmatch(r"\s*return\s+\(?InCombatLockdown and InCombatLockdown\(\)\)?\s*(end)?\s*", body):
                bad.append((path, i + 1, "its own combat check: use ns.Game.InCombat"))
            elif short and re.fullmatch(r"\s*return\s+\(?GetMoney and GetMoney\(\)\)?\s*or 0\s*(end)?\s*", body):
                bad.append((path, i + 1, "its own money read: use ns.Game.PlayerMoney"))
for path, n, why in bad:
    print(f"::error file={path},line={n}::{why}")
sys.exit(1 if bad else 0)
