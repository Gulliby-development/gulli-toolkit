"""Which other places does a change touch? Prints them from tools/review/impact.json.

Usage: python3 tools/review/places.py [<base>]      the branch against <base> (origin/main), with what is not committed
       python3 tools/review/places.py --check       every place of the map still exists (CI)
       python3 tools/review/places.py --fix <base>  a bug fix has a test or a check with it (CI)

A row of the map:
  id      its name
  path    a pattern of the changed files it is about
  line    optional: a pattern of an added or removed line (with its + or -); the row counts only then
  why     why other places care
  places  [file, a text that stands in it]: where the same thing also lives
  ask     the questions the reviewer answers for this change

A bug that a second place caused gets a row (or a place in one) in the pull request that fixes it.
"""
import json
import os
import re
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
MAP = os.path.join(ROOT, "tools", "review", "impact.json")
COPIES = re.compile(r"^Gulli-(?!Toolkit/)[A-Za-z]+/(Skin|Game)\.lua$|^Gulli-BagSpace/Junk\.lua$")


def git(*args):
    return subprocess.run(["git", "-c", "core.quotepath=off", *args], cwd=ROOT, capture_output=True, text=True,
                          encoding="utf-8", errors="replace", check=True).stdout


def read_map():
    with open(MAP, encoding="utf-8") as f:
        return json.load(f)


def changes(base):
    """file -> its added and removed lines, each with its sign."""
    start = git("merge-base", base, "HEAD").strip()
    out, name = {}, None
    for line in git("diff", "-U0", "--no-renames", start).splitlines():
        if line.startswith("diff --git "):
            name = line.split(" b/", 1)[1]
            out[name] = []
        elif name and line[:1] in "+-" and not line.startswith(("+++", "---")):
            out[name].append(line)
    for f in git("ls-files", "--others", "--exclude-standard").splitlines():
        if f.endswith("/"):  # another repository inside this one
            continue
        with open(os.path.join(ROOT, f), encoding="utf-8", errors="replace") as h:
            out[f] = ["+" + x for x in h.read().splitlines()]
    return {f: v for f, v in out.items() if not COPIES.match(f)}


def rows_for(rows, changed):
    for row in rows:
        path, line = re.compile(row["path"]), re.compile(row["line"]) if row.get("line") else None
        files = [f for f, lines in changed.items()
                 if path.search(f) and (not line or any(line.search(x) for x in lines))]
        if files:
            yield row, files


def check(rows):
    bad, files = [], git("ls-files").splitlines()
    for row in rows:
        if not any(re.search(row["path"], f) for f in files):
            bad.append("%s: no file matches its path" % row["id"])
        if row.get("line"):
            re.compile(row["line"])
        for f, text in row["places"]:
            full = os.path.join(ROOT, f)
            if not os.path.isfile(full):
                bad.append("%s: %s is gone" % (row["id"], f))
                continue
            with open(full, encoding="utf-8", errors="replace") as h:
                if text not in h.read():
                    bad.append("%s: %s has no %r any more" % (row["id"], f, text))
    for b in bad:
        print("::error::tools/review/impact.json: " + b)
    if not bad:
        print("impact map: %d rows, every place exists" % len(rows))
    return 1 if bad else 0


def fix(base):
    """A pull request from bugfix/ brings a test or a check that fails without it, or says why not."""
    changed = changes(base)
    if not any(f.startswith("Gulli-") and f.endswith(".lua") for f in changed):
        return 0
    if any(f.startswith(("tests/", "tools/")) for f in changed):
        return 0
    why = re.search(r"^[-*\s]*No test:\s*(\S.{9,})", os.environ.get("PR_BODY", ""), re.M)
    if why:
        print("No test: " + why.group(1))
        return 0
    print("::error::A bug fix changes tests/ or tools/ too, so the bug cannot come back. When only the game can show it, "
          "say so in the pull request with a line `No test: <why>` (AGENTS.md, Task workflow).")
    return 1


def main(argv):
    rows = read_map()
    if argv[:1] == ["--check"]:
        return check(rows)
    if argv[:1] == ["--fix"]:
        return fix(argv[1])
    changed = changes(argv[0] if argv else "origin/main")
    found = 0
    for row, files in rows_for(rows, changed):
        found += 1
        print("\n## %s\n%s" % (row["id"], row["why"]))
        print("changed: " + ", ".join(files[:6]) + (" and %d more" % (len(files) - 6) if len(files) > 6 else ""))
        for f, text in row["places"]:
            print("  look: %s (%s)%s" % (f, text, "  [changed here too]" if f in changed else ""))
        for q in row["ask"]:
            print("  ask:  " + q)
    print("\n%d files changed, %d rows of the impact map apply." % (len(changed), found))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
