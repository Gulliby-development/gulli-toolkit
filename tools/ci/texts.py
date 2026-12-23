"""Texts: every key the code asks for is there, and no fallback is written that can never work.

Usage: python3 tools/ci/texts.py

`ns.L` gives a key it does not know back as it is, so a missing text shows as its key in the game
(Craft Profit's KIND_keep, #1362), and `L["PROF_" .. id] or name` never reaches its fallback. A text
that may be missing is asked for with `ns.Text(key)` (Game.lua), which gives nil then.

Fails on
- a key written out in the code (`L.KEY`, `L["KEY"]`) that the English table lacks;
- a prefix built on (`L["KIND_" .. kind]`) that no English key starts with;
- `L[...] or fallback` that is no `x and L[...] or y`: the fallback is dead code.
Keys built from data are checked while the tests and the preview scenes run (tests/texts.lua).
"""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KEY = re.compile(r'(?:^|[,{\s])(?:([A-Za-z_]\w*)|\["([^"]+)"\])\s*=(?!=)')
USE = re.compile(r'(?<![\w.])(?:ns\.)?L(?:\.([A-Za-z_]\w*)|(\[))')
# `ns.D.L` and the generated Data_<lang>.lua files keep their own `L` tables: not texts of ns.L.
SKIP = re.compile(r'^(Locales|Data|JournalNames|JournalData|MapData|TacticsText|TacticsNotes)(_\w+)?\.lua$')


def strip(src):
    """The code with its comments blanked out (strings stay, line numbers too)."""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c in "\"'":
            j = i + 1
            while j < n and src[j] != c and src[j] != "\n":
                j += 2 if src[j] == "\\" else 1
            out.append(src[i:j + 1])
            i = j + 1
        elif src.startswith("--[[", i):
            j = src.find("]]", i)
            j = n if j < 0 else j + 2
            out.append(re.sub(r"[^\n]", " ", src[i:j]))
            i = j
        elif src.startswith("--", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
        else:
            out.append(c)
            i += 1
    return "".join(out)


def english(src):
    """The keys of every English table (`en = { ... }`) of a Locales.lua."""
    code, keys = strip(src), set()
    for m in re.finditer(r"\ben\s*=\s*\{", code):
        keys |= table_keys(code, m.end())
    return keys


def table_keys(code, start):
    """The keys of the flat table whose first character is at start."""
    keys, i, depth = set(), start, 1
    while i < len(code) and depth:
        c = code[i]
        if c in "\"'":
            i += 1
            while code[i] != c:
                i += 2 if code[i] == "\\" else 1
        elif c == "{":
            depth += 1
        elif c == "}":
            depth -= 1
        i += 1
    body = re.sub(r'(?<!\[)"(?:[^"\\\n]|\\.)*"', '""', code[start:i - 1])
    for a, b in KEY.findall(body):
        keys.add(a or b)
    return keys


def closing(code, i):
    """The index after the bracket that closes the one at i."""
    depth = 0
    while i < len(code):
        c = code[i]
        if c in "\"'":
            i += 1
            while code[i] != c:
                i += 2 if code[i] == "\\" else 1
        elif c in "[({":
            depth += 1
        elif c in "])}":
            depth -= 1
            if depth == 0:
                return i + 1
        i += 1
    return i


def check(code, keys):
    """[(line, message)] of one file."""
    bad = []
    for m in USE.finditer(code):
        line = code.count("\n", 0, m.start()) + 1
        if m.group(1):
            end, inner = m.end(), None
            if m.group(1) not in keys and code[end:end + 1] != "[":
                bad.append((line, "no text L.%s" % m.group(1)))
        else:
            end = closing(code, m.end() - 1)
            inner = code[m.end():end - 1].strip()
            lit = re.match(r'^"([^"]*)"$', inner)
            pre = re.match(r'^"([^"]*)"\s*\.\.', inner)
            if lit and lit.group(1) not in keys:
                bad.append((line, 'no text L["%s"]' % lit.group(1)))
            if pre and not any(k.startswith(pre.group(1)) for k in keys):
                bad.append((line, 'no text starts with "%s"' % pre.group(1)))
        if re.match(r"\s*or\b", code[end:]):
            before = code[:m.start()].rstrip()
            while before.endswith("("):
                before = before[:-1].rstrip()
            if not re.search(r"\band$", before):
                bad.append((line, "a fallback after ns.L never runs, since ns.L gives a missing key back: "
                                  "use ns.Text(key) or ..., or drop the fallback"))
    return bad


def main():
    rc = files = 0
    for top in sorted(os.listdir(ROOT)):
        loc = os.path.join(ROOT, top, "Locales.lua")
        if not (top.startswith("Gulli-") and os.path.isfile(loc)):
            continue
        keys = english(open(loc, encoding="utf-8").read())
        if len(keys) < 10:
            print("::error file=%s/Locales.lua::the English table could not be read" % top)
            rc = 1
            continue
        for d, _, names in os.walk(os.path.join(ROOT, top)):
            for name in sorted(names):
                if not name.endswith(".lua") or SKIP.match(name):
                    continue
                # the modules' copies of the core's shared files are checked once, in the core
                if name in ("Skin.lua", "Game.lua") and top != "Gulli-Toolkit":
                    continue
                files += 1
                path = os.path.relpath(os.path.join(d, name), ROOT)
                for line, msg in check(strip(open(os.path.join(d, name), encoding="utf-8").read()), keys):
                    print("::error file=%s,line=%d::%s" % (path, line, msg))
                    rc = 1
    print("texts: %d files checked%s" % (files, ", problems above" if rc else ""))
    return rc


if __name__ == "__main__":
    sys.exit(main())
