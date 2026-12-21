#!/bin/bash
set -euo pipefail

name=$1
fromX=$2
fromY=$3
toX=$4
toY=$5
pid=$6
windowID=$7

rm -f "$name.ready"
/tmp/zune239-final/capture "$windowID" "$name" "$pid" > "$name.frames" 2> "$name.err" &
capturePID=$!
ready=0
for _ in {1..120}; do
    if [[ -f "$name.ready" ]]; then
        ready=1
        break
    fi
    sleep 0.02
done
if [[ "$ready" != 1 ]]; then
    wait "$capturePID" || true
    exit 1
fi
set +e
orca computer drag --app "pid:$pid" --window-id "$windowID" \
    --from-x "$fromX" --from-y "$fromY" --to-x "$toX" --to-y "$toY" \
    --no-screenshot --json > "$name.action.json"
actionStatus=$?
set -e
printf '%s\n' "$actionStatus" > "$name.action.exit"
wait "$capturePID" || true
orca computer get-app-state --app "pid:$pid" --window-id "$windowID" \
    --screenshot-scale 1 --json > "$name.after.json"
path=$(jq -r '.result.screenshot.path // empty' "$name.after.json")
if [[ -n "$path" ]]; then
    cp "$path" "$name.after.png"
fi
wc -l "$name.frames"
jq -r '.result.snapshot.treeText | split("\n")[] | select(test("Show songs|Show albums|scroll bar|focused"))' "$name.after.json"
exit "$actionStatus"
