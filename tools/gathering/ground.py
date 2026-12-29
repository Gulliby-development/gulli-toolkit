"""Builds the ground data of Gulli-Gathering: three load-on-demand folders and their release zip.

    python3 -I tools/gathering/ground.py <folder with the ground packs> <out dir> <version>
    python3 -I tools/gathering/ground.py --check <release zip> <version>
    python3 -I tools/gathering/ground.py --retoc <release zip> <out dir> <new version>

The packs are the three ground folders of the addon that Gulli-Gathering/Ground.lua names (GPL-3.0-or-later), as they
are installed in Interface/AddOns. They are read as text and never run: a line that is not one of the known forms stops
the build. The strings stay as they are (their format is described in Ground.lua); the global, the header and the TOC
become ours.

Writes <out dir>/Gulli-GatheringGround_<Continent>/ (never committed: about 105 MB), and next to them
Gulli-GatheringGround-<version>-forever.zip and release.json, the two files of the release GatheringGround-v<version>.
The zip goes to GitHub on a branch of its own and .github/workflows/ground.yml checks and releases it (AGENTS.md,
Releases). --check reads a zip and stops at anything that is not the three folders with ground data in them.
--retoc makes a new version of a released zip whose data stays and whose TOCs changed; the packs are not needed.
Release a new version only when the packs change or a new game version asks for a new Interface line: every player
downloads all of it again.
"""

import json
import os
import re
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
# our continent -> the pack's folder ending, the instance id, the name in the game's list
PACKS = (("Azeroth", 0, "Eastern Kingdoms"), ("Kalimdor", 1, "Kalimdor"), ("Zephras", 2991, "Zephras Isle"))
SOURCE = "NodeRadar_Ground_"
INTERFACE = 16001

B64 = r'"[A-Za-z0-9+/]*"'
LINES = [re.compile(p) for p in (
    r"^$",
    r"^--.*$",
    r"^local g = \{ wc = \d+, sc = \d+, tc = \d+, tb = \d+ \}$",
    r"^g\.taxi = \{ *(-?[\d.]+(, -?[\d.]+)*,?)? *\}$",
    r"^g\.(wcells|scells|tcells|walk|steep|tags) = " + B64 + "$",
    r"^g\.(walk|steep|tags) = \{ at = \{ ?\d+(, \d+)*,? ?\} \}$",
    r"^g\.(walk|steep|tags)\[\d+\] = " + B64 + "$",
    r"^g\.files = \d+$",
    r"^g\.complete = g\.files == \d+$",
)]
GLOBALS = (
    ("NodeRadarGroundData = NodeRadarGroundData or {}", "GulliGroundData = GulliGroundData or {}"),
    ("NodeRadarGroundData[%d] = g", "GulliGroundData[%d] = g"),
    ("local g = NodeRadarGroundData[%d]", "local g = GulliGroundData[%d]"),
)
HEADER = """-- The ground of %s for Gulli-Gathering, file %d of %d: heights, steep ground and layer tags in the format that
-- Gulli-Gathering/Ground.lua describes. Taken from the ground packs of NodeRadar 3.25.1, Copyright (C) 2026 ThPi,
-- GPL-3.0-or-later, which come from Guidelime Pathfinder 0.8.0 by Jag (GPL-3.0-or-later); the flight points are the
-- client's TaxiNodes table via Shortest Path Forever by Cillian Berragan (GPL-3.0-or-later). Changed by us: the name
-- of the table. This file is free software under the GNU General Public License, version 3 or later (LICENSE.txt).
-- Written by tools/gathering/ground.py of the Gulli Toolkit repository; do not edit.
"""
# No Dependencies line: Pocket Neats loads these folders too, and it steps back while Gulli-Gathering is on. So the icon
# is one of the game's own.
TOC = """## Interface: %d
## Title: Gulli-Gathering Ground: %s
## Notes: How high the land is in %s, for addons such as Gulli-Gathering that draw on the ground. The game loads it only while something is drawn there.
## Author: Gulliby
## Version: %s
## Category: Gulli
## IconTexture: Interface\\Icons\\INV_Misc_Map_01
## LoadOnDemand: 1
## X-License: GPL-3.0-or-later

%s
"""


def convert(text, instance, where):
    """The lines of one pack file with our global; anything but the known forms stops the build."""
    out = []
    for n, line in enumerate(text.replace("\r\n", "\n").split("\n"), 1):
        for was, now in GLOBALS:
            if "%d" in was:
                was, now = was % instance, now % instance
            if line == was:
                out.append(now)
                break
        else:
            if not any(p.match(line) for p in LINES):
                raise SystemExit("%s line %d is not ground data: %s" % (where, n, line[:80]))
            if not line.startswith("--"):
                out.append(line)
    return "\n".join(out).strip("\n") + "\n"


def build(source, out, version):
    if not re.match(r"^\d+\.\d+\.\d+$", version):
        raise SystemExit("version x.y.z, not %r" % version)
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(ROOT, "LICENSE"), encoding="utf-8") as f:
        licence = f.read()
    folders = []
    for name, instance, title in PACKS:
        pack = os.path.join(source, SOURCE + name)
        files = sorted((f for f in os.listdir(pack) if re.match(r"^%s_\d+\.lua$" % name, f)),
                       key=lambda f: int(re.findall(r"\d+", f)[-1]))
        if [int(re.findall(r"\d+", f)[-1]) for f in files] != list(range(1, len(files) + 1)) or not files:
            raise SystemExit("%s: files %s" % (pack, files))
        folder = "Gulli-GatheringGround_" + name
        folders.append(folder)
        os.makedirs(os.path.join(out, folder), exist_ok=True)
        last = ""
        for i, fname in enumerate(files, 1):
            with open(os.path.join(pack, fname), encoding="ascii") as f:
                last = convert(f.read(), instance, fname)
            with open(os.path.join(out, folder, fname), "w", encoding="ascii", newline="\n") as f:
                f.write(HEADER % (title, i, len(files)) + last)
        if "g.complete = g.files == %d\n" % len(files) not in last:
            raise SystemExit("%s: the last file does not close the data" % pack)
        with open(os.path.join(out, folder, folder + ".toc"), "w", encoding="ascii", newline="\n") as f:
            f.write(TOC % (INTERFACE, title, title, version, "\n".join(files)))
        with open(os.path.join(out, folder, "LICENSE.txt"), "w", encoding="utf-8", newline="\n") as f:
            f.write(licence)
    asset = "Gulli-GatheringGround-%s-forever.zip" % version
    with zipfile.ZipFile(os.path.join(out, asset), "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for folder in folders:
            for f in sorted(os.listdir(os.path.join(out, folder))):
                z.write(os.path.join(out, folder, f), folder + "/" + f)
    with open(os.path.join(out, "release.json"), "w") as f:
        json.dump({"releases": [{"name": "Gulli-GatheringGround", "version": version, "filename": asset, "nolib": False,
                                 "metadata": [{"flavor": "forever", "interface": INTERFACE}]}]}, f)
        f.write("\n")
    print("%s: %.1f MB" % (asset, os.path.getsize(os.path.join(out, asset)) / 1e6))


def retoc(old, out, version):
    """A release zip again as another version: the data byte for byte, the TOCs from TOC."""
    asset = "Gulli-GatheringGround-%s-forever.zip" % version
    os.makedirs(out, exist_ok=True)
    titles = {"Gulli-GatheringGround_%s" % name: title for name, _, title in PACKS}
    with zipfile.ZipFile(old) as was, zipfile.ZipFile(os.path.join(out, asset), "w", zipfile.ZIP_DEFLATED, compresslevel=9) as z:
        for name in was.namelist():
            data = was.read(name)
            folder, _, fname = name.partition("/")
            if fname == folder + ".toc":
                files = [n for n in data.decode("ascii").split("\n") if n.endswith(".lua")]
                data = (TOC % (INTERFACE, titles[folder], titles[folder], version, "\n".join(files))).encode("ascii")
            z.writestr(zipfile.ZipInfo(name, (2026, 1, 1, 0, 0, 0)), data, zipfile.ZIP_DEFLATED, 9)
    check(os.path.join(out, asset), version)


def check(path, version):
    """Stops unless the zip holds exactly what build() writes: known files, known lines, our TOCs."""
    left = {name: 0 for name, _, _ in PACKS}
    with zipfile.ZipFile(path) as z:
        if z.testzip():
            raise SystemExit("%s is damaged at %s" % (path, z.testzip()))
        names = z.namelist()
        if len(names) != len(set(names)):
            raise SystemExit("%s has a file twice" % path)
        with open(os.path.join(ROOT, "LICENSE"), encoding="utf-8") as f:
            licence = f.read()
        for name, instance, title in PACKS:
            folder = "Gulli-GatheringGround_" + name
            files = []
            while "%s/%s_%d.lua" % (folder, name, len(files) + 1) in names:
                files.append("%s_%d.lua" % (name, len(files) + 1))
            ours = [now % instance if "%d" in now else now for _, now in GLOBALS]
            text = ""
            for f in files:
                text = z.read(folder + "/" + f).decode("ascii")
                for n, line in enumerate(text.split("\n"), 1):
                    if line not in ours and not any(p.match(line) for p in LINES):
                        raise SystemExit("%s line %d is not ground data: %s" % (f, n, line[:80]))
            if not files or "g.complete = g.files == %d\n" % len(files) not in text:
                raise SystemExit("%s: the last file does not close the data" % folder)
            if z.read("%s/%s.toc" % (folder, folder)).decode("ascii") != TOC % (INTERFACE, title, title, version, "\n".join(files)):
                raise SystemExit("%s: the TOC is not ours for version %s" % (folder, version))
            if z.read(folder + "/LICENSE.txt").decode("utf-8") != licence:
                raise SystemExit("%s: LICENSE.txt is not the repository's" % folder)
            left[name] = len(files) + 2
        if sum(left.values()) != len(names):
            raise SystemExit("%s holds other files too" % path)
    print("%s: %d files, all ground data" % (os.path.basename(path), len(names)))


if __name__ == "__main__":
    if len(sys.argv) == 5 and sys.argv[1] == "--retoc":
        retoc(*sys.argv[2:])
        sys.exit()
    if len(sys.argv) != 4:
        raise SystemExit(__doc__)
    if sys.argv[1] == "--check":
        check(sys.argv[2], sys.argv[3])
        sys.exit()
    build(sys.argv[1], sys.argv[2], sys.argv[3])
