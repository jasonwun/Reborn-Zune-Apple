#!/usr/bin/env python3
"""r6 extra foreground native checks for #102 on top of sibling verify_album_native.py.

Self-contained relative imports of sibling verify_album_native / AxProbe.swift; no hardcoded
machine-local binary or DerivedData paths (--app-bin or REBORN_ZUNE_APP_BIN required).
Checks:
- 1100x700 original fixture row a01-07 (options and track focus) at bottom-clamped non-zero scroll:
  exact focused identifier, focus frame center delta, scrollbar value and common row frames across
  Artist round trip. Safe-band position is recorded informationally, not used as an extra pass gate.
- Duration static-text AX position/width unchanged across baseline, select-only, title focus and
  open options menu at 1100x700.
- Artist row options Shift+F10 -> real Esc closes menu, stays on Artist and restores exact options
  focus target; Artist title Shift+F10 -> Esc also verified with recorded focus target.
- Preflight refuses to touch input if mouse button is held or hardware input occurred within
  --min-idle-seconds (stagger with human foreground use). Sessions run sequentially, one isolated
  Demo instance at a time, container-tmp Store and silent WAVs, abort input on focus loss and
  restore original frontmost app on exit. Script never calls cancelTracking.
"""
import argparse
import json
import os
import pathlib
import re
import subprocess
import sys
import time

HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import verify_album_native as base  # noqa: E402

VK_ESC = base.VK_ESC
VK_SHIFT_F10 = base.VK_SHIFT_F10
VK_LEFT_BRACKET = base.VK_LEFT_BRACKET
SHIFT = base.SHIFT
CMD = base.CMD


def center_of(fi):
    if not fi or not fi.get("pos") or not fi.get("size"):
        return None
    return [round(fi["pos"][0] + fi["size"][0] / 2.0, 3), round(fi["pos"][1] + fi["size"][1] / 2.0, 3)]


def duration_for_row(snap, track_id):
    title = base.by_id(snap, f"album-track-title-{track_id}")
    row = base.by_id(snap, f"album-track-{track_id}")
    if not title or not row:
        return None
    row_mid_y = row["pos"][1] + row["size"][1] / 2.0
    title_right = title["pos"][0] + title["size"][0]
    matches = []
    for e in snap.get("elements", []):
        if e.get("role") != "AXStaticText" or not e.get("pos") or not e.get("size"):
            continue
        txt = str(e.get("value") or e.get("title") or "")
        if not re.fullmatch(r"\d+:\d{2}", txt):
            continue
        cy = e["pos"][1] + e["size"][1] / 2.0
        if abs(cy - row_mid_y) < 20 and e["pos"][0] > title_right - 4:
            matches.append(e)
    if not matches:
        return None
    matches.sort(key=lambda e: e["pos"][0])
    d = matches[-1]
    return {
        "x": round(d["pos"][0], 2), "w": round(d["size"][0], 2),
        "y": round(d["pos"][1], 2), "text": str(d.get("value") or d.get("title")),
    }


def scroll_to_bottom_clamped(sess, size):
    sess.set_size_checked(size[0], size[1])
    stable_hits = 0
    last_sb = None
    for _ in range(24):
        s = sess.snap()
        sb = base.scrollbar_value(s)
        if sb is not None and sb >= 0.995 and last_sb is not None and abs(sb - last_sb) < 0.0005:
            stable_hits += 1
            if stable_hits >= 2:
                break
        else:
            stable_hits = 0
        last_sb = sb
        wx0, wy0, wx1, wy1 = base.window_inner_bounds(s)
        sess.act_scroll((wx0 + wx1) / 2, wy0 + 240, -900)
        sess.wait_scroll_idle(timeout=1.2)
    return sess.snap()


def enter_artist_from_row_menu(sess, track_id, focus_kind):
    s = sess.snap()
    target_id = f"album-track-title-{track_id}" if focus_kind == "track" else f"album-song-options-{track_id}"
    el = base.by_id(s, target_id)
    if not el or not el.get("pos"):
        return False, {"error": "target element missing for right-click", "targetId": target_id}
    sess.act_mouse(el["pos"][0] + min(20, el["size"][0] / 2), el["pos"][1] + el["size"][1] / 2, "right")
    opened = base.wait_until(lambda: base.menu_open(sess.snap()), timeout=2.5)
    mp = base.menu_payload(sess.snap())
    gi = mp["titles"].index("Go to Artist") if "Go to Artist" in mp["titles"] else -1
    press = sess.act_press_menu_item("Go to Artist") if opened and gi >= 0 else {"ok": False}
    went = base.wait_until(lambda: base.has_artist_route_marker(sess.snap()), timeout=5.0)
    return bool(opened and gi >= 0 and went), {
        "opened": opened, "menuTitles": mp["titles"],
        "goToArtistEnabled": mp["enabled"][gi] if gi >= 0 else None,
        "pressMenuItemOK": press.get("ok"), "onArtistVisited": bool(went),
        "input": "real CGEvent right-click on row control; AXPress on Go to Artist menu item",
    }


def run_a01_07_case(sess, focus_kind, return_kind, size=(1100, 700)):
    label = f"1100x700 bottom-clamped a01-07 {focus_kind}"
    track_id = "a01-07"
    s0 = scroll_to_bottom_clamped(sess, size)
    title_id = f"album-track-title-{track_id}"
    opt_id = f"album-song-options-{track_id}"
    target_id = opt_id if focus_kind == "options" else title_id
    row_vis = base.by_id(s0, f"album-track-{track_id}") or base.by_id(s0, title_id)
    ok_f, f_det = sess.focus_options(track_id) if focus_kind == "options" else sess.focus_title(track_id)
    if not ok_f:
        return sess.record(f"{label} precondition focus", False, f_det)
    sess.wait_scroll_idle()
    s_before = base.settled_album_snapshot(sess, timeout=4.0)
    fi_before = base.focused_info(s_before)
    sb_before = base.scrollbar_value(s_before)
    fr_before = base.focus_readback(s_before, target_id)
    pre_ok = fi_before.get("id") == target_id and fr_before.get("ok") and sb_before is not None and sb_before > 0.2
    if not pre_ok:
        return sess.record(f"{label} baseline focus settled on exact target control", False, {
            "fiBefore": fi_before, "frBefore": fr_before, "sbBefore": sb_before,
            "a01_07InAXBefore": bool(row_vis),
        })

    entry_ok, entry_detail = enter_artist_from_row_menu(sess, track_id, focus_kind)
    if not entry_ok:
        return sess.record(f"{label} enter Artist via Go to Artist menu", False, entry_detail)

    if return_kind == "cmd-bracket-hid":
        sess.act_key(VK_LEFT_BRACKET, CMD)
    elif return_kind == "escape-hid":
        sess.act_key(VK_ESC)
    else:
        sess.act_press("detail-back-button")

    s_ret = base.wait_until(lambda: sess.snap() if base.on_album(sess.snap()) else None, timeout=5.0)
    if not s_ret:
        return sess.record(f"{label} returns to Album by {return_kind}", False, {"routeStillNotAlbum": True})
    s_ret = base.settled_album_snapshot(sess, timeout=4.0)
    fi_after = base.focused_info(s_ret)
    sb_after = base.scrollbar_value(s_ret)
    fr_after = base.focus_readback(s_ret, target_id)
    cb, ca = center_of(fi_before), center_of(fi_after)
    center_delta = [round(ca[i] - cb[i], 3) for i in range(2)] if (cb and ca) else None
    center_ok = bool(center_delta and abs(center_delta[0]) <= 1.0 and abs(center_delta[1]) <= 1.0)
    sb_diff = abs(sb_after - sb_before) if (sb_before is not None and sb_after is not None) else None
    sb_ok = (sb_diff <= 0.005) if sb_diff is not None else False
    before_map = {r[0]: r[1:] for r in base.row_frames(s_before)}
    after_map = {r[0]: r[1:] for r in base.row_frames(s_ret)}
    common = sorted([k for k in before_map if k in after_map], key=lambda k: before_map[k][1])[:8]
    row_diffs = {k: [round(a - b, 3) for a, b in zip(before_map[k], after_map[k])] for k in common[:4]}
    row_match = len(common) >= 4 and all(
        all(abs(v) <= 1.0 for v in vals) for vals in list(row_diffs.values())
    )
    wx0, wy0, wx1, wy1 = base.window_inner_bounds(s_ret)
    cy_after = ca[1] if ca else None
    in_band = (wy0 + 150) < cy_after < (wy1 - 78) if cy_after is not None else None
    shot_rel = sess.shot(f"native-1100-a01-07-{focus_kind}-returned-by-{return_kind}.png")
    ok = bool(
        base.on_album(s_ret) and fi_after.get("id") == target_id and fr_after.get("ok")
        and center_ok and sb_ok and row_match
    )
    return sess.record(
        f"{label} -> Go to Artist -> return by {return_kind} restores exact focus target, frame and scroll",
        ok,
        {
            "focusTargetId": target_id,
            "appFocusedBefore": fi_before, "appFocusedAfter": fi_after,
            "focusReadbackBeforeOK": fr_before.get("ok"), "focusReadbackAfterOK": fr_after.get("ok"),
            "focusCenterDelta": center_delta, "scrollbarBefore": sb_before, "scrollbarAfter": sb_after,
            "scrollbarAbsDiff": sb_diff, "commonRowFramesChecked": len(common),
            "sampleRowFrameDiffs": row_diffs, "rowFramesMatchWithin1pt": row_match,
            "a01_07InAXAtBottomBeforeFocus": bool(row_vis),
            "focusCenterYAfter": cy_after, "safeBandForReferenceOnly": [wy0 + 150, wy1 - 78],
            "inSafeBandInformationalOnly": in_band,
            "entry": entry_detail, "returnTrigger": return_kind, "screenshot": shot_rel,
        })


def run_duration_fixed_case(sess):
    size = (1100, 700)
    sess.set_size_checked(*size)
    wx0, wy0, wx1, wy1 = base.window_inner_bounds(sess.snap())
    for _ in range(8):
        sb = base.scrollbar_value(sess.snap())
        if sb is not None and sb <= 0.01:
            break
        sess.act_scroll((wx0 + wx1) / 2, wy0 + 240, 500)
        sess.wait_scroll_idle(timeout=1.0)
    track_id = "a01-02"
    s = base.settled_album_snapshot(sess, timeout=3.0)
    d_base = duration_for_row(s, track_id)
    if not d_base:
        return sess.record("Duration AX static text located on baseline", False, {"track": track_id})

    row_el = base.by_id(s, f"album-track-{track_id}")
    title_el = base.by_id(s, f"album-track-title-{track_id}")
    blank_x = row_el["pos"][0] + row_el["size"][0] * 0.62
    blank_y = title_el["pos"][1] + title_el["size"][1] / 2.0
    sess.act_mouse(blank_x, blank_y, "left")
    base.wait_until(lambda: (base.by_id(sess.snap(), f"album-track-{track_id}") or {}).get("selected"), timeout=2.0)
    s_sel = sess.snap()
    d_sel = duration_for_row(s_sel, track_id)

    ok_t, _ = sess.focus_title(track_id)
    s_focus = sess.snap()
    d_focus = duration_for_row(s_focus, track_id)

    kr = sess.open_shift_f10_keyup()
    opened = base.wait_until(lambda: base.menu_open(sess.snap()), timeout=2.5)
    s_menu = sess.snap()
    d_menu = duration_for_row(s_menu, track_id)
    esc_closed, _ = sess.esc_and_wait_closed()
    shot_rel = sess.shot("native-duration-fixed-after-esc-1100.png")

    vals = {"baseline": d_base, "selectOnly": d_sel, "titleFocus": d_focus, "menuOpen": d_menu}
    xs = [d["x"] for d in vals.values() if d]
    ws = [d["w"] for d in vals.values() if d]
    ok = bool(
        len(xs) == 4 and len(set(xs)) == 1 and len(set(ws)) == 1
        and all(d["text"] == d_base["text"] for d in vals.values() if d)
        and ok_t and opened and esc_closed
    )
    return sess.record(
        "Duration x/width stays identical (0pt delta) across baseline, selection, focus and real menu open/close at 1100x700",
        ok,
        {"durationFrames": vals, "focusTitleOK": ok_t, "menuOpened": opened, "menuClosedByEsc": esc_closed, "screenshot": shot_rel})


def run_artist_esc_focus_cases(sess):
    s0 = sess.set_size_checked(1100, 700)
    art = base.by_id(s0, "album-artist-button")
    if not art or not art.get("pos"):
        return sess.record("Artist link visible before click", False, {})
    sess.act_mouse(art["pos"][0] + min(30, art["size"][0] / 2), art["pos"][1] + art["size"][1] / 2, "left")
    on_art = base.wait_until(lambda: sess.snap() if base.has_artist_route_marker(sess.snap()) else None, timeout=5.0)
    if not on_art:
        return sess.record("Navigated to Artist screen by real click on Album Artist link", False, {})

    def find_opt():
        s = sess.snap()
        wx0, wy0, wx1, wy1 = base.window_inner_bounds(s)
        opts = [e for e in s.get("elements", []) if e.get("id", "").startswith("artist-song-options-") and e.get("pos")]
        for e in opts:
            if wy0 + 160 < e["pos"][1] < wy1 - 110:
                return e
        return opts[0] if opts else None

    o0 = find_opt()
    if not o0:
        return sess.record("Artist options AX element found", False, {})
    opt_id = o0["id"]
    rid = opt_id[len("artist-song-options-"):]
    title_id = f"artist-track-title-{rid}"

    # Case 1: options Shift+F10 -> Esc
    ax1 = sess.ax.raw(["focus-id", sess.pid, opt_id])
    base.wait_until(lambda: base.focused_info(sess.snap()).get("id") == opt_id, timeout=2.0)
    fb1 = base.focused_info(sess.snap())
    sess.act_key(VK_SHIFT_F10, SHIFT)
    opened1 = base.wait_until(lambda: base.menu_open(sess.snap()), timeout=2.5)
    mp1 = base.menu_payload(sess.snap())
    sess.act_key(VK_ESC)
    closed1 = base.wait_until(lambda: not base.menu_open(sess.snap()), timeout=2.5)
    time.sleep(0.25)
    s1 = sess.snap()
    fa1 = base.focused_info(s1)
    ok1 = bool(opened1 and closed1 and not base.on_album(s1) and fa1.get("id") == opt_id and fa1.get("id") == fb1.get("id"))
    shot1 = sess.shot("native-artist-options-shiftf10-esc-focus-restored.png")
    sess.record(
        "Artist options Shift+F10 -> real Esc closes menu, stays on Artist and restores exact options focus id",
        ok1, {
            "precondition": "AXFocused focus-id placement on options (disclosed); Shift+F10 and Esc via System Events",
            "focusBefore": fb1, "focusAfterEsc": fa1, "menuTitles": mp1["titles"],
            "menuOpened": opened1, "menuClosedByEsc": closed1, "stillOnArtist": not base.on_album(s1),
            "screenshot": shot1,
        })

    # Case 2: Artist title Shift+F10 -> Esc
    ax2 = sess.ax.raw(["focus-id", sess.pid, title_id])
    base.wait_until(lambda: base.focused_info(sess.snap()).get("id") == title_id, timeout=2.0)
    sess.act_key(VK_SHIFT_F10, SHIFT)
    opened2 = base.wait_until(lambda: base.menu_open(sess.snap()), timeout=2.5)
    mp2 = base.menu_payload(sess.snap())
    sess.act_key(VK_ESC)
    closed2 = base.wait_until(lambda: not base.menu_open(sess.snap()), timeout=2.5)
    time.sleep(0.25)
    s2 = sess.snap()
    fa2 = base.focused_info(s2)
    expected_after_title = f"artist-song-options-{rid}"
    ok2 = bool(opened2 and closed2 and not base.on_album(s2) and fa2.get("id") == expected_after_title)
    sess.record(
        "Artist title Shift+F10 -> real Esc closes menu, stays on Artist and returns focus to that row's options (shared AlbumTextMenu)",
        ok2, {
            "precondition": "AXFocused focus-id placement on title (disclosed); Shift+F10 and Esc via System Events",
            "focusAfterEsc": fa2, "expectedFocusId": expected_after_title,
            "menuTitles": mp2["titles"], "menuOpened": opened2, "menuClosedByEsc": closed2,
            "stillOnArtist": not base.on_album(s2),
        })


def run_session(runner, name, body_fn):
    sess = base.Session(runner, name, base.DEFAULT_EN_TITLE, size=(1100, 700))
    summary = {"name": name, "productSHA": runner.product_sha, "frontmostBefore": sess.frontmost_before}
    try:
        sess.launch()
        body_fn(sess)
        sess.record(f"{name} completed without focus guard abort", not sess.aborted_on_focus_loss, {"abortedOnFocusLoss": sess.aborted_on_focus_loss})
    except base.FocusLost as e:
        sess.aborted_error = f"focus guard aborted input: {e}"
    except Exception as e:
        import traceback
        sess.aborted_error = f"{type(e).__name__}: {e}\n{traceback.format_exc()}"
    finally:
        sess.cleanup()
    if sess.aborted_error:
        sess.record(f"{name} session body completed without harness error", False, {"abortedError": sess.aborted_error})
    summary.update({
        "passed": sum(1 for c in sess.checks if c["status"] == "passed"),
        "failed": sum(1 for c in sess.checks if c["status"] == "failed"),
        "unverified": sum(1 for c in sess.checks if c["status"] == "unverified"),
        "checks": sess.checks,
        "screenshots": sess.shots,
        "abortedOnFocusLoss": sess.aborted_on_focus_loss,
        "abortedError": sess.aborted_error,
        "focusPauses": sess.focus_pauses,
        "focusRestoredToOriginal": sess.focus_restored_to_original,
        "frontmostAfterRestore": sess.frontmost_after_restore,
        "remainingAppProcesses": sess.remaining_processes,
        "scriptCancelTrackingFallbackUsed": False,
        "inputKind": "System Events keyboard (Shift+F10, Esc, Command-[, Return via session methods) and CGEvent HID mouse/right-click/wheel; AXPress only for Go to Artist menu item; documented AXFocused focus-id preconditions on Artist options/title; screencapture -l window capture",
        "logLines": sess.log_lines,
    })
    path = runner.out_dir / name / "summary.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
    return summary


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--app-bin", default=os.environ.get("REBORN_ZUNE_APP_BIN"))
    ap.add_argument("--out-dir", default=str(HERE.parent / "logs" / "r6" / "native-extra"))
    ap.add_argument("--product-sha", default=None)
    ap.add_argument("--min-idle-seconds", type=float, default=3.0)
    args = ap.parse_args()
    if not args.app_bin:
        ap.error("--app-bin or REBORN_ZUNE_APP_BIN is required")
    root = pathlib.Path(__file__).resolve().parents[4]
    sha = args.product_sha or subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=str(root), text=True, timeout=10).strip()

    out_dir = pathlib.Path(args.out_dir).resolve()
    out_dir.mkdir(parents=True, exist_ok=True)
    runner = base.Runner(args.app_bin, out_dir, sha)
    summaries = []
    t0 = time.time()
    preflight = None
    try:
        idle = runner.ax.raw(["user-input-idle"])
        preflight = {"userInputIdleReadback": idle, "minIdleSecondsRequired": args.min_idle_seconds}
        if idle.get("leftButtonDown") or idle.get("rightButtonDown") or idle.get("secondsSinceLastEventType", 999) < args.min_idle_seconds:
            raise RuntimeError(f"Foreground preflight deferred: user input active or button down: {idle}")
        if base.find_reborn_pids():
            raise RuntimeError(f"Foreground preflight found existing Reborn Zune processes: {base.find_reborn_pids()}")

        for name, fn in [
            ("r6-a01-07-duration", lambda s: (run_a01_07_case(s, "options", "cmd-bracket-hid"), run_a01_07_case(s, "track", "escape-hid"), run_duration_fixed_case(s))),
            ("r6-artist-esc-focus", run_artist_esc_focus_cases),
        ]:
            # Re-check no human mouse button held between sessions (our own input is finished and keys released).
            idle_between = runner.ax.raw(["user-input-idle"])
            if idle_between.get("leftButtonDown") or idle_between.get("rightButtonDown"):
                raise RuntimeError(f"User mouse button held between sessions; refusing to start next session: {idle_between}")
            summaries.append(run_session(runner, name, fn))

        pngs = sorted(out_dir.rglob("*.png"))
        hashes = [base.sha256_file(p) for p in pngs]
        index = {
            "productSHA": sha,
            "durationSec": round(time.time() - t0, 2),
            "preflight": preflight,
            "totals": {
                "passed": sum(s["passed"] for s in summaries),
                "failed": sum(s["failed"] for s in summaries),
                "unverified": sum(s["unverified"] for s in summaries),
            },
            "sessions": [
                {
                    "name": s["name"], "passed": s["passed"], "failed": s["failed"], "unverified": s["unverified"],
                    "abortedOnFocusLoss": s["abortedOnFocusLoss"], "focusRestoredToOriginal": s["focusRestoredToOriginal"],
                    "remainingAppProcesses": s["remainingAppProcesses"],
                    "scriptCancelTrackingFallbackUsed": s["scriptCancelTrackingFallbackUsed"],
                    "summaryPath": str((out_dir / s["name"] / "summary.json").relative_to(out_dir)),
                } for s in summaries
            ],
            "pngCount": len(pngs),
            "pngUniqueSha256Count": len(set(hashes)),
            "pngs": [{"path": str(p.relative_to(out_dir)), "sha256": h} for p, h in zip(pngs, hashes)],
        }
        (out_dir / "r6-native-extra-index.json").write_text(json.dumps(index, indent=2, ensure_ascii=False) + "\n")
        print("R6 NATIVE EXTRA SUMMARY", json.dumps(index["totals"]), "focusRestored", [s["focusRestoredToOriginal"] for s in summaries], "remainingProcs", [s["remainingAppProcesses"] for s in summaries], "abortedOnFocusLoss", [s["abortedOnFocusLoss"] for s in summaries])
        if index["totals"]["failed"] > 0 or index["totals"]["unverified"] > 0:
            raise SystemExit(1)
    finally:
        runner.close_tools()


if __name__ == "__main__":
    main()
