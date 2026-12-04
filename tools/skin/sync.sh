#!/bin/sh
# Copies the shared look and game layer (Gulli-Toolkit/Skin.lua, Game.lua and its round shapes in Gulli-Toolkit/Media)
# into every module folder. Run from the repository root after editing them; CI fails when a
# copy differs.
#
# It also stamps the skin's version (the SKIN_V line of Skin.lua): a fingerprint of Skin.lua and
# Media, and the UTC time it changed. Copies of one version share their Media and fonts in the
# game, and the newest version lays out the shared tables, so a change needs a new stamp.
# `sync.sh --check` only tells whether the stamp matches (CI runs it).
set -e
SKIN=Gulli-Toolkit/Skin.lua
fingerprint() {
  {
    sed 's/^local SKIN_V = .*$/local SKIN_V/' "$SKIN" | tr -d '\r'
    find Gulli-Toolkit/Media -type f | LC_ALL=C sort | while read -r f; do echo "$f"; cat "$f"; done
  } | sha256sum | cut -c1-12
}
want=$(fingerprint)
have=$(sed -n 's/^local SKIN_V = [0-9]* -- stamp \([0-9a-f]*\)$/\1/p' "$SKIN")
if [ "$1" = "--check" ]; then
  if [ "$want" != "$have" ]; then
    echo "::error::$SKIN or Gulli-Toolkit/Media changed without a new skin version. Run tools/skin/sync.sh."
    exit 1
  fi
  exit 0
fi
if [ "$want" != "$have" ]; then
  v=$(date -u +%Y%m%d%H%M)
  sed -i "s/^local SKIN_V = .*$/local SKIN_V = $v -- stamp $want/" "$SKIN"
  echo "Skin version $v ($want)"
fi
for d in Gulli-*/; do
  [ "$d" = "Gulli-Toolkit/" ] && continue
  cp "$SKIN" "$d/Skin.lua"
  cp Gulli-Toolkit/Game.lua "$d/Game.lua"
  rm -rf "$d/Media"
  cp -r Gulli-Toolkit/Media "$d/Media"
done
