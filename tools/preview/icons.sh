#!/bin/sh
# Fetches the game icons the addons name (Interface\Icons\...) as PNG from the
# Gethe/wow-ui-textures mirror, and turns each addon's icon.tga into a PNG, into
# tools/preview/.cache so the previews show real icons. Needs curl and python3 with Pillow.
# Run from the repository root.
set -e
dir=tools/preview/.cache
mkdir -p "$dir/icons" "$dir/addons" "$dir/tracking"
# the minimap tracking pictures (auctioneer, banker, ...) the addons use as icons
grep -ohE 'Interface\\\\+Minimap\\\\+Tracking\\\\+[A-Za-z0-9_]+' Gulli-*/*.lua | sed -E 's/.*\\//' | sort -u | while read -r n; do
  low=$(echo "$n" | tr 'A-Z' 'a-z')
  [ -s "$dir/tracking/$low.png" ] && continue
  curl -fsS -o "$dir/tracking/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/MINIMAP/TRACKING/$n.PNG" ||
    { rm -f "$dir/tracking/$low.png"; echo "no tracking icon: $n" >&2; }
done
# the quest marks of the gossip window (the "?" and "!" of a quest)
mkdir -p "$dir/gossip"
grep -ohE 'Interface\\\\+GossipFrame\\\\+[A-Za-z0-9_]+' Gulli-*/*.lua | sed -E 's/.*\\//' | sort -u | while read -r n; do
  low=$(echo "$n" | tr 'A-Z' 'a-z')
  [ -s "$dir/gossip/$low.png" ] && continue
  curl -fsS -o "$dir/gossip/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/GossipFrame/$n.PNG" ||
    { rm -f "$dir/gossip/$low.png"; echo "no quest mark: $n" >&2; }
done
# the game's button pictures (the loot roll dice, coin and pass, the refresh arrows)
mkdir -p "$dir/buttons"
grep -ohE 'Interface\\\\+Buttons\\\\+UI-(GroupLoot-[A-Za-z-]+|RefreshButton)' Gulli-*/*.lua | sed -E 's/.*\\//' | sort -u | while read -r n; do
  low=$(echo "$n" | tr 'A-Z' 'a-z')
  [ -s "$dir/buttons/$low.png" ] && continue
  curl -fsS -o "$dir/buttons/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/Buttons/$n.PNG" ||
    { rm -f "$dir/buttons/$low.png"; echo "no button: $n" >&2; }
done
{ grep -ohE 'Interface\\\\+Icons\\\\+[A-Za-z0-9_]+' Gulli-*/*.lua tools/preview/scenes.lua | sed -E 's/.*\\//'
  grep -ohE '"(INV|Inv|Spell|Ability|Trade|Racial|Achievement|achievement)_[A-Za-z0-9_]+"' Gulli-*/*.lua tools/preview/scenes.lua tools/preview/simplemacros.lua tools/preview/gathering.lua | tr -d '"'; } | sort -u | while read -r n; do
  low=$(echo "$n" | tr 'A-Z' 'a-z')
  [ -s "$dir/icons/$low.png" ] && continue
  # the WoW Forever client has the whole retail icon set: an icon the classic branch lacks
  # (a faction's crest, an achievement) comes from the forever branch; the game reads names
  # in any case but this address does not, and a few files there are named in capitals (#1539)
  curl -fsS -o "$dir/icons/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/ICONS/$n.PNG" 2>/dev/null ||
    curl -fsS -o "$dir/icons/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/ICONS/$n.PNG" 2>/dev/null ||
    curl -fsS -o "$dir/icons/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/ICONS/$(echo "$n" | tr 'a-z' 'A-Z').PNG" ||
    { rm -f "$dir/icons/$low.png"; echo "no icon: $n" >&2; }
done
# the journal's dungeon pictures (Dungeon Journal's banners) and each addon's own art as PNG
mkdir -p "$dir/ej"
grep -ohE '\{ [0-9]+, "[A-Za-z]+"' Gulli-DungeonPrep/Core.lua | sed -E 's/.*"([A-Za-z]+)"/\1/' | sort -u | while read -r n; do
  low=$(echo "$n" | tr 'A-Z' 'a-z')
  [ -s "$dir/ej/$low.png" ] && continue
  curl -fsS -o "$dir/ej/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/EncounterJournal/UI-EJ-DUNGEONBUTTON-$n.PNG" 2>/dev/null ||
    curl -fsS -o "$dir/ej/$low.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/EncounterJournal/UI-EJ-DUNGEONBUTTON-$n.PNG" ||
    { rm -f "$dir/ej/$low.png"; echo "no dungeon picture: $n" >&2; }
done
# the zone maps the Gathering and Farm Tracker previews show, in the game's own twelve tiles
{ sed -n '/^D.art = /,/}/p' tools/preview/gathering.lua; grep '^local FT_TILES = ' tools/preview/scenes.lua; } | grep -oE '"[A-Za-z]+"' | tr -d '"' | while read -r z; do
  low=$(echo "$z" | tr 'A-Z' 'a-z')
  mkdir -p "$dir/worldmap/$low"
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do
    f="$dir/worldmap/$low/$low$i.png"
    [ -s "$f" ] && continue
    curl -fsS -o "$f" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/classic/WorldMap/$z/$z$i.PNG" ||
      { rm -f "$f"; echo "no map tile: $z$i" >&2; }
  done
done
python3 - "$dir/art" <<'P'
import sys, glob, os
from PIL import Image
for t in glob.glob("Gulli-*/Art/*.tga") + glob.glob("Gulli-*/Banners/*.tga"):
    addon, kind, name = t.split("/")
    out = os.path.join(sys.argv[1], addon.lower())
    os.makedirs(out, exist_ok=True)
    name = name[:-4].lower()
    Image.open(t).save(os.path.join(out, ("banners-" if kind == "Banners" else "") + name + ".png"))
P
python3 - "$dir/addons" <<'P'
import sys, glob, os
from PIL import Image
for t in glob.glob("Gulli-*/icon.tga"):
    name = t.split("/")[0].lower()
    Image.open(t).save(os.path.join(sys.argv[1], name + ".png"))
# Dungeon Journal's maps, as the window shows them
os.makedirs(os.path.join(sys.argv[1], "..", "maps"), exist_ok=True)
for t in glob.glob("Gulli-DungeonPrep/Maps/*.tga"):
    Image.open(t).save(os.path.join(sys.argv[1], "..", "maps", os.path.basename(t)[:-4] + ".png"))
os.makedirs(os.path.join(sys.argv[1], "..", "art"), exist_ok=True)
for t in glob.glob("Gulli-DungeonPrep/Art/*.tga"):
    Image.open(t).save(os.path.join(sys.argv[1], "..", "art", os.path.basename(t)[:-4] + ".png"))
P
# A stand-in for the game's Friz Quadrata in the title texts (it may not be embedded).
mkdir -p "$dir/fonts"
[ -s "$dir/fonts/Philosopher-Bold.ttf" ] || curl -fsS -o "$dir/fonts/Philosopher-Bold.ttf" \
  "https://raw.githubusercontent.com/google/fonts/main/ofl/philosopher/Philosopher-Bold.ttf" || echo "no title font" >&2
mkdir -p "$dir/target"
# the raid target icons (the places of Dungeon Journal's groups panel)
for i in 1 2 3 4 5 6 7 8; do
  [ -s "$dir/target/ui-raidtargetingicon_$i.png" ] ||
    curl -fsS -o "$dir/target/ui-raidtargetingicon_$i.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/TARGETINGFRAME/UI-RaidTargetingIcon_$i.PNG" 2>/dev/null ||
    curl -fsS -o "$dir/target/ui-raidtargetingicon_$i.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/TARGETINGFRAME/UI-RAIDTARGETINGICON_$i.PNG" ||
    echo "no raid icon $i" >&2
done
# the game's small role marks (Dungeon Journal's groups panel)
mkdir -p "$dir/lfg"
[ -s "$dir/lfg/ui-lfg-icon-portraitroles.png" ] ||
  curl -fsS -o "$dir/lfg/ui-lfg-icon-portraitroles.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/LFGFRAME/UI-LFG-ICON-PORTRAITROLES.PNG" ||
  echo "no role marks" >&2
# the game's skull (a boss that died in the run, Dungeon Journal)
mkdir -p "$dir/target"
[ -s "$dir/target/ui-targetingframe-skull.png" ] ||
  curl -fsS -o "$dir/target/ui-targetingframe-skull.png" "https://raw.githubusercontent.com/Gethe/wow-ui-textures/forever/TARGETINGFRAME/UI-TargetingFrame-Skull.PNG" ||
  echo "no skull picture" >&2
