"""Run luacheck on the addons and keep only the warnings that point at real bugs.

Usage: python3 tools/lint/luacheck.py

Kept: a global set or changed that is not ours (a leak, or a typo of a local), a local that is
read but never set (such as `local a, b = f and f()`, which keeps one value), unreachable code,
a loop that runs at most once, and a key written twice in one table (the first value is lost:
Craft Profit's map tip showed the pinned route's text), in the tests too. Ours are `Gulli*`,
`SLASH_GULLI*` and `BINDING_*`, and the game tables in GAME_TABLES that addons may write to.

A global that is only read must be one the game (or another addon) has: a typo reads nil without a
word. globals.txt lists every name the addons read. A new name: look it up in wow-ui-source
(branch `forever`; it may also be a C function its documentation does not list), then add its line.
A name nobody reads any more is reported too, so the list stays what the code uses.
"""
import re
import subprocess
import sys
import os
from concurrent.futures import ThreadPoolExecutor

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CODES = ("W111", "W112", "W121", "W122", "W221", "W314", "W511", "W571")
READ = ("W113",)
GLOBALS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "globals.txt")
OURS = re.compile(r"^(Gulli\w*|SLASH_GULLI\w*|BINDING_\w+)$")
GAME_TABLES = {"SlashCmdList", "StaticPopupDialogs", "ChatFrame_DisplayTimePlayed"}


def luacheck(files):
    return subprocess.run(["luacheck", "--std", "lua51", "--codes", "--no-color", "--no-max-line-length",
                           "--formatter", "plain", "-q"] + files,
                          cwd=ROOT, capture_output=True, text=True).stdout.splitlines()


def main():
    files = sorted(
        os.path.join(d, f)
        for top in os.listdir(ROOT) if top.startswith("Gulli-") and os.path.isdir(os.path.join(ROOT, top))
        for d in (top, os.path.join(top, "Tweaks")) if os.path.isdir(os.path.join(ROOT, d))
        for f in os.listdir(os.path.join(ROOT, d)) if f.endswith(".lua") and f != "Data.lua"
    )
    tests = sorted(os.path.join("tests", d, f) for d in os.listdir(os.path.join(ROOT, "tests"))
                   if os.path.isdir(os.path.join(ROOT, "tests", d))
                   for f in os.listdir(os.path.join(ROOT, "tests", d)) if f.endswith(".lua"))
    known = set(open(GLOBALS, encoding="utf-8").read().split())
    bad, read, ours_read = [], set(), {}
    # our own globals: set in code, a saved variable of a TOC, or a frame named in a string
    made = set()
    for f in files:
        made.update(re.findall(r'"(Gulli\w+)"', open(os.path.join(ROOT, f), encoding="utf-8").read()))
    for d in os.listdir(ROOT):
        toc = os.path.join(ROOT, d, d + ".toc")
        if os.path.isfile(toc):
            for names in re.findall(r"^## SavedVariables(?:PerCharacter)?:(.*)$", open(toc, encoding="utf-8").read(), re.M):
                made.update(n.strip() for n in names.split(","))
    # four runs at once: luacheck itself uses one core
    with ThreadPoolExecutor(4) as pool:
        out = [line for part in pool.map(luacheck, [files[k::4] for k in range(4)]) for line in part]
    for line in out:
        m = re.search(r"\((W\d+)\)", line)
        code = m and m.group(1)
        if code == "W143":  # string.fnd: the libraries of Lua are known whole
            bad.append(line)
            continue
        g = re.search(r"variable '?([\w.]+)'?", line) if code else None
        name = g and g.group(1).split(".")[0]
        if code in READ and name and OURS.match(name):
            ours_read.setdefault(name, line)
        elif code == "W111" and name:
            made.add(name)
        if code in READ and name and not OURS.match(name):
            read.add(name)
            if name not in known:
                bad.append(line + " (a typo? else add it to tools/lint/globals.txt)")
        elif code in CODES and not (name and code != "W314" and (OURS.match(name) or name in GAME_TABLES)):
            bad.append(line)
    bad += [line + " (no addon makes this global)" for name, line in sorted(ours_read.items()) if name not in made]
    bad += [line for line in luacheck(tests) if "(W314)" in line]
    bad += ["tools/lint/globals.txt: no addon reads %s any more, take it out" % n for n in sorted(known - read)]
    for line in bad:
        print("::error::" + line if os.environ.get("GITHUB_ACTIONS") else line)
    print("luacheck: %d files, %d problems." % (len(files) + len(tests), len(bad)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
