#!/bin/sh
# Draws the window pictures of docs/ again from the addons' own code (docs-images.txt says which).
# Run from the repository root, after tools/preview/icons.sh:
#   sh tools/preview/docs.sh                every picture
#   sh tools/preview/docs.sh crates         only the ones of docs/crates
# Needs lua5.1, node with Playwright, python3 with Pillow. Look at each picture before you commit it.
set -e
unset LOCALE
# Atlas Treasury's scenes take the recipe names from here
python3 - <<'PY'
import json
skills = json.load(open("tools/craftprofit/wowhead-professions.json"))["skills"]
with open("tools/preview/.cache/treasury-names.lua", "w") as f:
    f.write("return {\n")
    for line in skills.values():
        for r in line["recipes"]:
            if r.get("name"): f.write("[%d] = %s,\n" % (r["spell"], json.dumps(r["name"], ensure_ascii=False)))
    f.write("}\n")
PY
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
grep -v '^#' tools/preview/docs-images.txt | grep "^${1:-}" >"$tmp/list"
while read -r pic folder scene dock; do
  tool=shoot; [ "$dock" = dock ] && tool=dock
  html="$tmp/$(echo "$pic" | tr '/.' '__').html"
  lua5.1 "tools/preview/$tool.lua" "$folder" "$html" "$scene" >"$html.log" 2>&1 </dev/null ||
    { echo "$pic failed:" >&2; tail -3 "$html.log" >&2; }
done <"$tmp/list"
SCALE=2 node tools/preview/shoot.js "$tmp"/*.html
python3 - "$tmp" <<'PY'
import os, sys
from PIL import Image
tmp = sys.argv[1]
for line in open(tmp + "/list"):
    pic = line.split()[0]
    shot = "%s/%s.png" % (tmp, pic.replace("/", "_").replace(".", "_"))
    if not os.path.exists(shot): continue
    out, im = "docs/" + pic, Image.open(shot).convert("RGB")
    if out.endswith(".jpg"):
        for q in (88, 80, 72, 64):
            im.save(out, quality=q, optimize=True, progressive=True)
            if os.path.getsize(out) < 400000: break
    else:
        im.save(out, optimize=True)
        if os.path.getsize(out) > 400000:
            im.quantize(256, dither=Image.Dither.FLOYDSTEINBERG).save(out, optimize=True)
    print(out, im.size, os.path.getsize(out) // 1024, "KB")
PY
