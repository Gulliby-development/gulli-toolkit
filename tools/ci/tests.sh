#!/bin/sh
# Every tests/<name>/test.lua, four at a time (one a core), with the output of each one whole.
# Exits 1 when any fails. Run from the repository root: sh tools/ci/tests.sh [-q]
#   -q  prints only the tests that fail
quiet=$1
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
# the biggest first, so four at a time end together
ls -S tests/*/test.lua | OUT=$out xargs -P "$(nproc 2>/dev/null || echo 4)" -I{} sh -c '
    name=$(basename "$(dirname "{}")")
    lua5.1 "{}" > "$OUT/$name.txt" 2>&1; echo $? > "$OUT/$name.rc"'
rc=0
for f in "$out"/*.rc; do
    name=$(basename "$f" .rc)
    if [ "$(cat "$f")" != 0 ]; then
        rc=1
        echo "== $name FAILED"; cat "$out/$name.txt"
        [ -n "$GITHUB_ACTIONS" ] && echo "::error::tests/$name/test.lua failed"
    elif [ "$quiet" != "-q" ]; then
        echo "== $name"; tail -n 1 "$out/$name.txt"
    fi
done
exit $rc
