#!/bin/bash
set -uo pipefail

work=$1
pid=$2
windowID=$3
mkdir -p "$work"

run_phase() {
    local name=$1 fromX=$2 fromY=$3 toX=$4 toY=$5 beforePivot=$6 afterPivot=$7
    local base="$work/$name"
    local actionStatus captureStatus readbackStatus

    orca computer get-app-state --app "pid:$pid" --window-id "$windowID" \
        --no-screenshot --json > "$base.before.json"
    printf '%s\n' "$?" > "$base.before.exit"
    if ! jq -e --arg pivot "$beforePivot" '
        .result.snapshot.window.width == 1440 and
        .result.snapshot.window.height == 900 and
        (.result.snapshot.treeText | contains("button (selected) Show " + $pivot + " by"))
    ' "$base.before.json" > /dev/null; then
        return 2
    fi

    rm -f "$base.ready"
    /tmp/zune239-final/capture "$windowID" "$base" "$pid" \
        > "$base.frames" 2> "$base.capture.err" &
    local capturePID=$!
    local ready=0
    for _ in {1..120}; do
        if [[ -f "$base.ready" ]]; then
            ready=1
            break
        fi
        sleep 0.02
    done
    if [[ "$ready" != 1 ]]; then
        wait "$capturePID"
        printf '%s\n' "$?" > "$base.capture.exit"
        return 3
    fi

    orca computer drag --app "pid:$pid" --window-id "$windowID" \
        --from-x "$fromX" --from-y "$fromY" --to-x "$toX" --to-y "$toY" \
        --no-screenshot --json > "$base.action.json"
    actionStatus=$?
    printf '%s\n' "$actionStatus" > "$base.action.exit"

    wait "$capturePID"
    captureStatus=$?
    printf '%s\n' "$captureStatus" > "$base.capture.exit"

    orca computer get-app-state --app "pid:$pid" --window-id "$windowID" \
        --screenshot-scale 1 --json > "$base.after.json"
    readbackStatus=$?
    printf '%s\n' "$readbackStatus" > "$base.after.exit"
    if [[ "$readbackStatus" == 0 ]]; then
        local path
        path=$(jq -r '.result.screenshot.path // empty' "$base.after.json")
        if [[ -n "$path" ]]; then
            cp "$path" "$base.after.png"
        fi
    fi

    jq -e --arg pivot "$afterPivot" '
        .result.snapshot.window.width == 1440 and
        .result.snapshot.window.height == 900 and
        (.result.snapshot.treeText | contains("button (selected) Show " + $pivot + " by"))
    ' "$base.after.json" > /dev/null
    printf '%s\n' "$?" > "$base.assert.exit"

    if [[ "$actionStatus" != 0 ]]; then return "$actionStatus"; fi
    if [[ "$captureStatus" != 0 ]]; then return "$captureStatus"; fi
    if [[ "$readbackStatus" != 0 ]]; then return "$readbackStatus"; fi
    [[ "$(cat "$base.assert.exit")" == 0 ]]
}

run_phase wide-forward 800 300 300 300 songs albums || exit $?
run_phase wide-reverse-outside 800 300 1500 300 albums songs || exit $?
run_phase wide-next-input 800 300 400 300 songs albums || exit $?
