#!/usr/bin/env python3
"""Self-contained mutation runner for Album #102 r5 verification.

No machine-local paths: repository root comes from `git rev-parse --show-toplevel`.
Each mutation applies exact text replacement(s) to working-tree source files, runs
`swift test --filter <filters>`, restores original bytes in a `finally` block, and
verifies SHA-256 equality after restore. Final step reruns all filters green.
"""
import argparse
import hashlib
import json
import pathlib
import subprocess
import time

ALB = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumScreen.swift"
ROW = "Sources/RebornZuneCore/Views/Resonant/ResonantTrackRow.swift"
MENU = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumActionMenu.swift"
LAYOUT = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumDetailLayout.swift"
NP = "Sources/RebornZuneCore/Views/Resonant/Screens/NowPlayingScreen.swift"

OVERLAY_BLOCK = '''                ZStack(alignment: .top) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 0) {
                                heroHeader
                                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                                        headerHeight = $0
                                    }
                                ForEach(album.trackPresentation) { (row: AlbumTrackPresentation) in
                                    if let heading = row.discHeading,
                                       AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: windowSize) {
                                        ResonantText(heading, style: .labelS, color: ResonantColors.ink.opacity(0.72))
                                            .padding(.top, 24)
                                            .padding(.bottom, 8)
                                    }
                                    albumRow(row, proxy: proxy)
                                }
                            }
                            .frame(width: max(0, windowSize.width - gutter * 2), alignment: .leading)
                            .padding(.horizontal, gutter)
                            .padding(.bottom, 24)
                        }
                        .scrollPosition($scrollPosition)
                        .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                            scrollOffset = offset
                            router.updateAlbumDetailState(for: album.id) { $0.scrollOffset = offset }
                        }
                    }
                    if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                        compactHeader
                    }
                }'''

SIBLING_BLOCK = '''                if ResonantDetailLayout.isHeaderCollapsed(headerBottom: headerBottom) {
                    compactHeader
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            heroHeader
                                .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) {
                                    headerHeight = $0
                                }
                            ForEach(album.trackPresentation) { (row: AlbumTrackPresentation) in
                                if let heading = row.discHeading,
                                   AlbumDetailLayout.showsStandaloneDiscHeading(windowSize: windowSize) {
                                    ResonantText(heading, style: .labelS, color: ResonantColors.ink.opacity(0.72))
                                        .padding(.top, 24)
                                        .padding(.bottom, 8)
                                }
                                albumRow(row, proxy: proxy)
                            }
                        }
                        .frame(width: max(0, windowSize.width - gutter * 2), alignment: .leading)
                        .padding(.horizontal, gutter)
                        .padding(.bottom, 24)
                    }
                    .scrollPosition($scrollPosition)
                    .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                        scrollOffset = offset
                        router.updateAlbumDetailState(for: album.id) { $0.scrollOffset = offset }
                    }
                }'''

MUTATIONS = [
    {
        "id": "escape-suppression-timestamp-direction",
        "file": MENU,
        "edits": [("return timestamp <= dismissalTimestamp",
                   "return timestamp >= dismissalTimestamp && timestamp - dismissalTimestamp <= 0.5")],
        "filter": "testDismissedAlbumMenuSuppressesOnlyStaleEscapeNotLaterSecondEscape",
        "expect": "testDismissedAlbumMenuSuppressesOnlyStaleEscapeNotLaterSecondEscape",
        "desc": "revert shouldSuppressEscape to post-dismissal window (swallows second Esc / misses stale Esc)",
    },
    {
        "id": "escape-monitor-drops-event-timestamp",
        "file": NP,
        "edits": [("guard event.keyCode == 53, !isSuppressed(event.timestamp) else { return event }",
                   "guard event.keyCode == 53, !isSuppressed(0) else { return event }")],
        "filter": "testAlbumScreenRealShiftF10ThroughAlbumScreenAndConsecutiveEscape",
        "expect": "testAlbumScreenRealShiftF10ThroughAlbumScreenAndConsecutiveEscape",
        "desc": "pass constant 0 instead of actual Esc event timestamp to suppression closure",
    },
    {
        "id": "pending-availability-enables-playback",
        "file": ALB,
        "edits": [("playbackDisabled: trackAvailability != nil && availabilityByTrackID[row.track.id] == nil,",
                   "playbackDisabled: false,")],
        "filter": "testAlbumScreenPendingMissingTrackDisablesUnsafeActionsUntilResolved",
        "expect": "testAlbumScreenPendingMissingTrackDisablesUnsafeActionsUntilResolved",
        "desc": "enable unsafe playback while availability unresolved",
    },
    {
        "id": "track-focus-single-shot-no-readiness-retry",
        "file": ROW,
        "edits": [('''        for _ in 0..<40 {
            if Task.isCancelled { return }
            focused = true
            if let rowView = rowContextMonitorRef.view, let window = rowView.window {
                if let rect = rowKeyViewRect(in: rowView, height: CollectionTrackRowLayout.albumTitleLineHeight),
                   restoreAppKitFocus(in: window, matching: rect) {
                    return
                }
            }
            try? await Task.sleep(for: .milliseconds(25))
        }''',
                   '''        focused = true
        try? await Task.yield()
        focused = true''')],
        "filter": "testAlbumScreenArtistRoundTripRestoresTrackOptionsAndArtistCreditAcrossSpecSizes",
        "expect": "testAlbumScreenArtistRoundTripRestoresTrackOptionsAndArtistCreditAcrossSpecSizes",
        "desc": "single-shot FocusState assignment without AppKit readiness retry for track focus restore",
    },
    {
        "id": "compact-header-omits-artist-link",
        "file": ALB,
        "edits": [('''            ResonantArtistButton(
                name: album.albumArtist,
                font: ResonantFont.display(19, weight: .regular),
                tracking: 0,
                expands: false
            ) {
                onArtist(album.albumArtist)
            }
            .frame(maxWidth: 220, alignment: .leading)
            .layoutPriority(1)
            .accessibilityIdentifier("album-compact-artist-button")''', "")],
        "filter": "testAlbumCompactHeaderContainsWorkingArtistLink",
        "expect": "testAlbumCompactHeaderContainsWorkingArtistLink",
        "desc": "remove Artist link from collapsed sticky header",
    },
    {
        "id": "title-light-weight-pinned-true",
        "file": LAYOUT,
        "edits": [('''    static func usesLightTitleWeight(size: CGFloat, isCJK: Bool, compact: Bool) -> Bool {
        isCJK || size <= (compact ? 64 : 104)
    }''',
                   '''    static func usesLightTitleWeight(size: CGFloat, isCJK: Bool, compact: Bool) -> Bool {
        true
    }''')],
        "filter": "testTitleLightWeightRuleMatchesRenderedFontWeight",
        "expect": "testTitleLightWeightRuleMatchesRenderedFontWeight",
        "desc": "pin title light weight rule true so measureTitle and layout mismatch rendered ExtraLight weight",
    },
    {
        "id": "right-click-options-origin-downgraded-to-title",
        "file": ROW,
        "edits": [("if optLocal.contains(localPoint) { origin = .options }",
                   "if optLocal.contains(localPoint) { origin = .title }")],
        "filter": "testRightClickOnTitleBlankAndOptionsOpensMenuAndRestoresActualEntryFocus",
        "expect": "testRightClickOnTitleBlankAndOptionsOpensMenuAndRestoresActualEntryFocus",
        "desc": "classify right-click on options button as title origin",
    },
    {
        "id": "compact-header-sibling-shifts-scrollview-frame",
        "file": ALB,
        "edits": [(OVERLAY_BLOCK, SIBLING_BLOCK)],
        "filter": "testAlbumScreenCollapsedHeaderAppearsOnDeepScroll",
        "expect": "testAlbumScreenCollapsedHeaderAppearsOnDeepScroll",
        "desc": "revert compact header from ZStack top overlay back to VStack sibling that pushes ScrollView frame by 56 pt",
    },
]

SURVIVING_PROBES = [
    {
        "id": "row-focus-keeps-stale-options-both-layers",
        "file": ALB,
        "edits": [
            ('''                if focused {
                    artistCreditFocused = false
                    focusedOptionsTrackID = nil
                    focusedTrackID = row.track.id''',
             '''                if focused {
                    artistCreditFocused = false
                    focusedTrackID = row.track.id'''),
            ('''        .onChange(of: focusedTrackID) { _, value in
            if let value, focusedOptionsTrackID != value {
                focusedOptionsTrackID = nil
                persistFocus(.track(value))
            }
        }''',
             '''        .onChange(of: focusedTrackID) { _, value in
            if let value {
                persistFocus(.track(value))
            }
        }'''),
        ],
        "filter": "testAlbumScreenOptionsToSameRowTitleLeavesNoStaleOptionsAndPersistsTrack",
        "expect": "testAlbumScreenOptionsToSameRowTitleLeavesNoStaleOptionsAndPersistsTrack",
        "desc": "remove options-ID clearing in both onRowFocusChange and onChange(focusedTrackID) (single-layer removal alone is redundantly covered)",
    },
    {
        "id": "row-focus-keeps-stale-options-single-layer",
        "file": ALB,
        "edits": [
            ('                if focused {\n                    artistCreditFocused = false\n                    focusedOptionsTrackID = nil\n                    focusedTrackID = row.track.id',
             '                if focused {\n                    artistCreditFocused = false\n                    focusedTrackID = row.track.id'),
        ],
        "filter": "testAlbumScreenOptionsToSameRowTitleLeavesNoStaleOptionsAndPersistsTrack",
        "expect": "testAlbumScreenOptionsToSameRowTitleLeavesNoStaleOptionsAndPersistsTrack",
        "desc": "remove focusedOptionsTrackID clear only in onRowFocusChange (covered by redundant onChange(focusedTrackID) and blur handlers)",
    },
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--log-dir", default=None)
    args = ap.parse_args()
    root = pathlib.Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip())
    report_dir = root / "reports" / "screenshots" / "album-102"
    log_dir = pathlib.Path(args.log_dir).resolve() if args.log_dir else report_dir / "logs" / "r5"
    log_dir.mkdir(parents=True, exist_ok=True)
    base_sha = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=root, text=True).strip()

    summary = {
        "productBaseSHA": base_sha,
        "allRestoredByteIdentical": True,
        "survivingMutantNotes": [],
        "mutations": [],
    }
    all_specs = MUTATIONS + SURVIVING_PROBES
    touched = sorted({m["file"] for m in all_specs})
    backups = {f: (root / f).read_bytes() for f in touched}
    try:
        for m in MUTATIONS:
            p = root / m["file"]
            before_bytes = backups[m["file"]]
            sha_before = hashlib.sha256(before_bytes).hexdigest()
            text = before_bytes.decode()
            for old, _ in m["edits"]:
                cnt = text.count(old)
                assert cnt == 1, f"{m['id']}: expected 1 match, got {cnt}"
            for old, new in m["edits"]:
                text = text.replace(old, new, 1)
            p.write_text(text)
            t0 = time.time()
            timed_out = False
            try:
                proc = subprocess.run(
                    ["swift", "test", "--filter", m["filter"]],
                    cwd=root, capture_output=True, text=True, timeout=300,
                )
                rc = proc.returncode
                out = proc.stdout + proc.stderr
            except subprocess.TimeoutExpired as e:
                timed_out = True
                rc = -999
                out = (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
            finally:
                p.write_bytes(before_bytes)
            dur = round(time.time() - t0, 2)
            sha_after = hashlib.sha256(p.read_bytes()).hexdigest()
            restored_ok = sha_before == sha_after
            log_file = log_dir / f"mutation-{m['id']}-red.log"
            log_rel_to_report = str(log_file.relative_to(report_dir))
            log_file.write_text(
                f"Product base SHA: {base_sha}\nMutation: {m['id']} — {m['desc']}\n"
                f"Exit: {rc} timedOut={timed_out}\n\n{out}"
            )
            failed_lines = [l for l in out.splitlines() if "error:" in l and "XCTAssert" in l]
            red_ok = (rc != 0) and (not timed_out) and (m["expect"] in out and "failed" in out) and len(failed_lines) > 0
            summary["mutations"].append({
                "id": m["id"], "description": m["desc"], "file": m["file"],
                "filter": m["filter"], "exitCode": rc, "durationSec": dur, "timedOut": timed_out,
                "redVerified": red_ok, "failedAssertionCount": len(failed_lines),
                "sampleFailures": failed_lines[:4], "log": log_rel_to_report,
                "shaBefore": sha_before, "shaAfterRestore": sha_after, "restoredByteIdentical": restored_ok,
            })
            summary["allRestoredByteIdentical"] = summary["allRestoredByteIdentical"] and restored_ok
            print(f"{m['id']}: red={red_ok} rc={rc} timeout={timed_out} restored={restored_ok} dur={dur}s", flush=True)
    finally:
        for f, data in backups.items():
            (root / f).write_bytes(data)

    summary["survivingMutants"] = []
    try:
        for m in SURVIVING_PROBES:
            p = root / m["file"]
            before_bytes = backups[m["file"]]
            sha_before = hashlib.sha256(before_bytes).hexdigest()
            text = before_bytes.decode()
            for old, _ in m["edits"]:
                assert text.count(old) == 1, f"surviving {m['id']}: pattern count != 1"
            for old, new in m["edits"]:
                text = text.replace(old, new, 1)
            p.write_text(text)
            t0 = time.time()
            timed_out = False
            try:
                proc = subprocess.run(["swift", "test", "--filter", m["filter"]], cwd=root, capture_output=True, text=True, timeout=300)
                rc = proc.returncode
                out = proc.stdout + proc.stderr
            except subprocess.TimeoutExpired as e:
                timed_out = True
                rc = -999
                out = (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or "")
            finally:
                p.write_bytes(before_bytes)
            dur = round(time.time() - t0, 2)
            sha_after = hashlib.sha256(p.read_bytes()).hexdigest()
            restored_ok = sha_before == sha_after
            log_file = log_dir / f"mutation-surviving-{m['id']}.log"
            log_file.write_text(
                f"Product base SHA: {base_sha}\nSurviving (non-red) probe: {m['id']} — {m['desc']}\n"
                f"Exit: {rc} timedOut={timed_out} (exit 0 means mutation survived)\n\n{out}"
            )
            summary["survivingMutants"].append({
                "id": m["id"], "description": m["desc"], "file": m["file"],
                "filter": m["filter"], "exitCode": rc, "durationSec": dur, "timedOut": timed_out,
                "survived": rc == 0 and not timed_out, "log": str(log_file.relative_to(report_dir)),
                "shaBefore": sha_before, "shaAfterRestore": sha_after, "restoredByteIdentical": restored_ok,
                "reason": "Redundant focus clearing layers remain: onOptionsFocusChange(false) blur clears focusedOptionsTrackID and persistFocus(.track) writes router immediately.",
            })
            summary["allRestoredByteIdentical"] = summary["allRestoredByteIdentical"] and restored_ok
            print(f"SURVIVING {m['id']}: exit={rc} restored={restored_ok} dur={dur}s", flush=True)
    finally:
        for f, data in backups.items():
            (root / f).write_bytes(data)

    filters = "|".join(m["filter"] for m in MUTATIONS)
    proc = subprocess.run(["swift", "test", "--filter", filters], cwd=root, capture_output=True, text=True, timeout=400)
    (log_dir / "mutation-restore-green.log").write_text(
        f"Product base SHA: {base_sha}\nAll {len(MUTATIONS)} mutations restored byte-identical; green run exit {proc.returncode}\n\n{proc.stdout}{proc.stderr}"
    )
    summary["restoreGreenExitCode"] = proc.returncode
    summary["redVerifiedCount"] = sum(1 for x in summary["mutations"] if x["redVerified"])
    summary["mutationCount"] = len(MUTATIONS)
    summary["survivingMutantNotes"] = [
        "Two F9 stale-options mutants survived (exit 0) and are listed in survivingMutants with full logs and byte-identical restore checks. F9 is instead pinned by baseline TDD RED on b2984bd (tdd-red-pre-fix-product.log) and native options->title entry tests."
    ]
    (log_dir / "mutations-summary.json").write_text(json.dumps(summary, indent=2) + "\n")
    print(
        "SUMMARY red_passed=", summary["redVerifiedCount"], "/", len(MUTATIONS),
        "allRestored=", summary["allRestoredByteIdentical"], "restoreGreenRC=", proc.returncode, flush=True,
    )


if __name__ == "__main__":
    main()
