#!/bin/sh
# Builds every scene of tools/preview/scenes.lua, four at a time, and fails on
# - a scene that does not build (an error, or a text that is missing: tests/texts.lua),
# - room a window wastes at its bottom (R.Empty in frames.lua): a footer shown with nothing in it,
#   or a list that has more rows than it shows while nothing is under it,
#   or a header button shown without its words.
# Run from the repository root. The game's language is $LOCALE (enUS when not set).
if [ "$1" = one ]; then
    out="$4/$2.$3.html"
    if text=$(lua5.1 tools/preview/shoot.lua "$2" "$out" "$3" 2>&1); then
        echo "$text" | grep " empty: " | sed "s|^|$3: |"
    else
        echo "$2 $3: does not build"
        echo "$text" | tail -n 12
    fi
    rm -f "$out"
    exit 0
fi
dir=$(mktemp -d)
lua5.1 -e 'for m, t in pairs(dofile("tools/preview/scenes.lua")) do if type(t) == "table" then for s in pairs(t) do print(m .. " " .. s) end end end' \
    | sort | while read -r m s; do [ -d "tests/$m" ] && echo "$m $s $dir"; done > "$dir/list"
[ -s "$dir/list" ] || { echo "no scenes found"; exit 1; }
xargs -P 4 -n 3 sh "$0" one < "$dir/list" > "$dir/log"
echo "$(wc -l < "$dir/list") scenes built"
fail=0
if [ -s "$dir/log" ]; then
    cat "$dir/log"
    echo "A scene must build, and a page wastes no room at its bottom: hide an empty footer, let a list reach the bottom (AGENTS.md, window sizes). A header button without words is hidden."
    fail=1
fi
rm -rf "$dir"
exit $fail
