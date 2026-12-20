#!/bin/bash
set -euo pipefail

name=$1
pid=$2
windowID=$3
width=$4
case "$width" in
    900) horizontal=(-305 300); vertical=(500 400 500 480); reverse=(850 500 1200 500) ;;
    1100) horizontal=(-350 300); vertical=(600 400 600 480); reverse=(950 500 1350 500) ;;
    1440) horizontal=(-400 300); vertical=(700 400 700 480); reverse=(1300 500 1800 500) ;;
    *) exit 2 ;;
esac

rm -f "$name.ready"
/tmp/zune239-final/capture "$windowID" "$name" "$pid" > "$name.frames" 2> "$name.err" &
capturePID=$!
ready=0
for _ in {1..120}; do
    [[ -f "$name.ready" ]] && { ready=1; break; }
    sleep 0.02
done
[[ "$ready" == 1 ]] || { wait "$capturePID" || true; exit 1; }

run_drag() {
    local label=$1
    shift
    set +e
    orca computer drag --app "pid:$pid" --window-id "$windowID" \
        --from-x "$1" --from-y "$2" --to-x "$3" --to-y "$4" \
        --no-screenshot --json > "$name.$label.json"
    local actionStatus=$?
    set -e
    printf '%s\n' "$actionStatus" > "$name.$label.exit"
    orca computer get-app-state --app "pid:$pid" --window-id "$windowID" \
        --no-screenshot --json > "$name.$label-state.json"
    if [[ "$actionStatus" != 0 ]]; then
        wait "$capturePID" || true
        exit "$actionStatus"
    fi
}

run_drag horizontal 45 300 "${horizontal[0]}" "${horizontal[1]}"
run_drag vertical "${vertical[0]}" "${vertical[1]}" "${vertical[2]}" "${vertical[3]}"
run_drag reverse "${reverse[0]}" "${reverse[1]}" "${reverse[2]}" "${reverse[3]}"
wait "$capturePID" || true
orca computer get-app-state --app "pid:$pid" --window-id "$windowID" \
    --screenshot-scale 1 --json > "$name.after.json"
path=$(jq -r '.result.screenshot.path // empty' "$name.after.json")
[[ -z "$path" ]] || cp "$path" "$name.after.png"
jq -r '.result.snapshot.treeText | split("\n")[] | select(test("Show songs|Show albums|container|scroll bar|focused"))' "$name.after.json"
