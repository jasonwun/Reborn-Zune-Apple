#!/usr/bin/env python3
"""Self-contained mutation runner for Album #102 r6 verification.

Repository root comes from `git rev-parse --show-toplevel`; --log-dir selects output.
Each mutation applies exact replacement(s) to working-tree source files, runs
`swift test --filter <filters>` under a per-mutant timeout, restores original bytes in a
`finally` block, and verifies SHA-256 equality after restore. Final step reruns the union
of filters green on restored sources. Writes no outside-temp machine-specific paths.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import time

REST = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumRestoration.swift"
AVAIL = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumAvailability.swift"
MENU = "Sources/RebornZuneCore/Views/Resonant/Screens/AlbumActionMenu.swift"
NP = "Sources/RebornZuneCore/Views/Resonant/Screens/NowPlayingScreen.swift"
ROW = "Sources/RebornZuneCore/Views/Resonant/ResonantTrackRow.swift"

R6_TEST = "RebornZuneCoreTests.AlbumRestorationAndAvailabilityTests"

MUTANTS = [
    {
        "id": "availability-concurrent-loader-serialized",
        "file": AVAIL,
        "old": "let workerCount = min(maxConcurrent, tracks.count)",
        "new": "let workerCount = 1",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderSlowTrackDoesNotBlockQueueProgressAndStaysBounded"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderSlowTrackDoesNotBlockQueueProgressAndStaysBounded"],
        "behavior": "Availability worker pool runs multiple workers concurrently so a slow track never blocks later tracks.",
    },
    {
        "id": "availability-cancelled-task-applies-late-result",
        "file": AVAIL,
        "old": "if Task.isCancelled || self.generation != runGeneration { return }",
        "new": "// mutation: deliver even when cancelled",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderCancelDropsResultsVsUncancelledControlWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderCancelDropsResultsVsUncancelledControlWindowless"],
        "behavior": "Cancelled availability worker tasks discard results when their provider resumes late.",
    },
    {
        "id": "pending-play-intent-not-recorded",
        "file": AVAIL,
        "old": "            pendingPlayTrackID = trackID\n            return .deferUntilAvailable",
        "new": "            return .deferUntilAvailable",
        "filters": [f"{R6_TEST}/testPendingTrackReturnDefersUntilAvailableAndPlaysOnce",
                    f"{R6_TEST}/testPendingPlayModelMissingNeverPlaysAndQueuesExcludeConfirmedMissing"],
        "windowlessFilters": [f"{R6_TEST}/testPendingPlayModelMissingNeverPlaysAndQueuesExcludeConfirmedMissing"],
        "behavior": "Pending play intent is recorded on unresolved track play.",
    },
    {
        "id": "pending-intent-not-cleared-on-new-start",
        "file": AVAIL,
        "old": "        pendingPlayTrackID = nil\n        return .start(start)",
        "new": "        return .start(start)",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testPendingIntentCancelledByAvailableTrackStartOrReset"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testPendingIntentCancelledByAvailableTrackStartOrReset"],
        "behavior": "Starting newer playback clears pendingPlayTrackID so a late resolution cannot hijack playback.",
    },
    {
        "id": "missing-tracks-included-in-play-queue",
        "file": AVAIL,
        "old": "return tracks.filter { availabilityByTrackID[$0.id].map { $0 != .missing } ?? false }",
        "new": "return tracks",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testBulkPlayableQueueOrderAndMissingPendingExclusion",
                    f"{R6_TEST}/testPendingPlayModelMissingNeverPlaysAndQueuesExcludeConfirmedMissing"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testBulkPlayableQueueOrderAndMissingPendingExclusion"],
        "behavior": "Immediate playback queues exclude confirmed missing tracks and preserve available order.",
    },
    {
        "id": "bulk-queue-includes-unresolved-pending",
        "file": AVAIL,
        "old": "return tracks.filter { availabilityByTrackID[$0.id].map { $0 != .missing } ?? false }",
        "new": "return tracks.filter { !isMissing($0.id) }",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testBulkPlayableQueueOrderAndMissingPendingExclusion"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testBulkPlayableQueueOrderAndMissingPendingExclusion"],
        "behavior": "Immediate bulk queues exclude unresolved pending tracks while preserving known-available relative order.",
    },
    {
        "id": "loader-ignores-concurrency-cap",
        "file": AVAIL,
        "old": "let workerCount = min(maxConcurrent, tracks.count)",
        "new": "let workerCount = tracks.count",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderSlowTrackDoesNotBlockQueueProgressAndStaysBounded"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLoaderSlowTrackDoesNotBlockQueueProgressAndStaysBounded"],
        "behavior": "Availability checks respect the maxConcurrent worker cap (default 8) on large Album/Artist/Playlist lists.",
    },
    {
        "id": "title-pointer-blocks-pending-intent-like-menu",
        "file": ROW,
        "old": "        disabled || (playbackDisabled && !allowsPendingPlayIntent)",
        "new": "        disabled || playbackDisabled",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testTitleDirectPlayRuleSharedTruthTableWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testTitleDirectPlayRuleSharedTruthTableWindowless"],
        "behavior": "Title pointer, Return and double-click share blocksDirectPlay allowing deferred pending play intent.",
    },
    {
        "id": "restoration-clip-target-not-applied",
        "file": REST,
        "old": "        if let targetY = targetScrollY, abs(clip.bounds.origin.y - targetY) > 0.5 {",
        "new": "        if let targetY = targetScrollY, false, abs(clip.bounds.origin.y - targetY) > 0.5 {",
        "count": 1,
        "filters": [f"{R6_TEST}/testClipPerturbationDuringInitialRestoreConvergesToSavedOffset"],
        "behavior": "Restoration applies saved scroll offset directly to real NSScrollView clip.",
    },
    {
        "id": "restoration-focus-steals-back-after-user-move",
        "file": REST,
        "old": "            if focusReachedTargetOnce, !matchesBefore {",
        "new": "            if false, focusReachedTargetOnce, !matchesBefore {",
        "filters": [f"{R6_TEST}/testRestorationNeverStealsFocusBackBetweenExplicitSteps"],
        "behavior": "Once focus reached the restored target, moving focus elsewhere never triggers focus steal-back.",
    },
    {
        "id": "restoration-abort-commits-unverified-state",
        "file": REST,
        "old": "                return consumeBudget(clipY: lastClipY)",
        "new": "                isRestoring = false; onFinished(clip.bounds.origin.y, nil); return false",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testControllerBudgetExhaustionDoesNotCommitPartialStateWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testControllerBudgetExhaustionDoesNotCommitPartialStateWindowless"],
        "behavior": "Budget/timeout/incomplete passes never commit unverified partial scroll or nil focus to verified-commit callback.",
    },
    {
        "id": "menu-shift-f10-autorepeat-guard-removed",
        "file": MENU,
        "old": "        guard rowFocused, !event.isARepeat,",
        "new": "        guard rowFocused,",
        "filters": ["AlbumActionAndTitleHitTests/testShiftF10MonitorPredicateRejectsAutoRepeatAndForeignWindow",
                    "AlbumActionAndTitleHitTests/testShiftF10AutoRepeatIgnoredAndMenuPresentGuardedWhileOpen"],
        "windowlessFilters": ["AlbumActionAndTitleHitTests/testShiftF10MonitorPredicateRejectsAutoRepeatAndForeignWindow"],
        "behavior": "Shift+F10 key auto-repeat is rejected by the key monitor predicate.",
    },
    {
        "id": "menu-present-guard-while-open-removed",
        "file": MENU,
        "old": "        guard let anchorView = targetView ?? view,\n              !AlbumMenuPresentationState.shared.isOpen else { return }",
        "new": "        guard let anchorView = targetView ?? view else { return }",
        "filters": ["AlbumActionAndTitleHitTests/testShiftF10AutoRepeatIgnoredAndMenuPresentGuardedWhileOpen"],
        "behavior": "AlbumMenuAnchor.present refuses to present a second modal menu while one is open.",
    },
    {
        "id": "menu-item-selection-triggers-focus-restore",
        "file": MENU,
        "old": "        if !delegate.externalClickClose, !delegate.didSelectItem {",
        "new": "        if !delegate.externalClickClose {",
        "filters": ["AlbumActionAndTitleHitTests/testRealMenuItemSelectionSkipsDismissFocusRestoreCallback"],
        "behavior": "Menu item selection does not invoke Escape-dismiss focus restoration.",
    },
    {
        "id": "menu-isOpen-deferred-clear-generation-removed",
        "file": MENU,
        "old": "            guard self.generation == closingGeneration else { return }\n",
        "new": "",
        "filters": [f"{R6_TEST}/testMenuPresentationIsOpenSurvivesImmediateSecondPresentation"],
        "windowlessFilters": [f"{R6_TEST}/testMenuPresentationIsOpenSurvivesImmediateSecondPresentation"],
        "behavior": "An earlier menu's deferred isOpen=false clear is generation-guarded and cannot clear a newer menu's isOpen.",
    },
    {
        "id": "escape-monitor-window-scoping-removed",
        "file": NP,
        "old": "guard event.keyCode == 53, let window = coordinator.view?.window,\n                      event.window === window, !coordinator.isSuppressed(event.timestamp) else { return event }",
        "new": "guard event.keyCode == 53, coordinator.view?.window != nil,\n                      !coordinator.isSuppressed(event.timestamp) else { return event }",
        "filters": [f"{R6_TEST}/testEscapeMonitorOnlyRespondsToKeyEventsInOwnWindow"],
        "behavior": "ResonantEscapeKeyMonitor only handles Escape keyDown events belonging to its own NSWindow.",
    },
    {
        "id": "late-insertion-drops-unknown",
        "file": AVAIL,
        "old": "                if value != .missing {\n                    insertFollowUps(matching, batchIndex: i, engine: engine)",
        "new": "                if value == .available {\n                    insertFollowUps(matching, batchIndex: i, engine: engine)",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLateUnknownResolutionMatchesImmediateQueueabilityWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLateUnknownResolutionMatchesImmediateQueueabilityWindowless"],
        "behavior": "Late follow-up insertion accepts every resolved non-missing value (.available and .unknown), matching playableTracks/canImmediatelyQueueTrack.",
    },
    {
        "id": "followup-batches-overwrite-instead-of-append",
        "file": AVAIL,
        "old": "        followUpBatches.append(batch)",
        "new": "        followUpBatches = [batch]",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testFollowUpBatchesPreserveBoundariesInsertionModesAndOverOrderWindowless",
                    "AlbumPlaybackSafetyAndLoaderWindowlessTests/testDeferringSingleIntentDoesNotWipePriorQueueBatchesWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testFollowUpBatchesPreserveBoundariesInsertionModesAndOverOrderWindowless",
                              "AlbumPlaybackSafetyAndLoaderWindowlessTests/testDeferringSingleIntentDoesNotWipePriorQueueBatchesWindowless"],
        "behavior": "Each bulk queue operation keeps an independent follow-up batch record instead of overwriting earlier batches.",
    },
    {
        "id": "late-insertion-deduplicates-occurrences",
        "file": AVAIL,
        "old": "                let matching = batch.remaining.filter { $0.track.id == trackID }",
        "new": "                let matching = Array(batch.remaining.filter { $0.track.id == trackID }.prefix(1))",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLateFollowUpDuplicateOccurrencesKeepExactMultiplicityWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testLateFollowUpDuplicateOccurrencesKeepExactMultiplicityWindowless"],
        "behavior": "Late resolution inserts every pending occurrence of a track ID in each batch (duplicate multiplicity preserved).",
    },
    {
        "id": "pointer-modifier-callback-bypassed",
        "file": ROW,
        "old": "            onSelectModifiers(modifiers)",
        "new": "            onSelect?()",
        "filters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testPointerSelectModifiersClosureReceivesExactFlagsWindowless"],
        "windowlessFilters": ["AlbumPlaybackSafetyAndLoaderWindowlessTests/testPointerSelectModifiersClosureReceivesExactFlagsWindowless"],
        "behavior": "Pointer selection with onSelectModifiers forwards actual pointer modifier flags through modifier-aware callback instead of dropping them to parameterless onSelect.",
    },
]



def sha256_bytes(b):
    return hashlib.sha256(b).hexdigest()


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--log-dir", required=True)
    ap.add_argument("--timeout-per-mutant", type=int, default=240)
    ap.add_argument("--restore-timeout", type=int, default=600)
    ap.add_argument("--product-sha", default=None)
    ap.add_argument("--windowless-only", action="store_true", help="Run only mutants with pure windowless test filters (no NSWindow shown, no event injection)")
    args = ap.parse_args()

    root = pathlib.Path(subprocess.check_output(
        ["git", "rev-parse", "--show-toplevel"], text=True, timeout=10).strip())
    log_dir = pathlib.Path(args.log_dir).resolve()
    log_dir.mkdir(parents=True, exist_ok=True)
    sha = args.product_sha or subprocess.check_output(
        ["git", "rev-parse", "HEAD"], cwd=root, text=True, timeout=10).strip()

    selected_mutants = [m for m in MUTANTS if not args.windowless_only or m.get("windowlessFilters")]
    deferred = [m["id"] for m in MUTANTS if m not in selected_mutants]
    pure_allowlist = {
        f"{R6_TEST}/testPendingPlayModelMissingNeverPlaysAndQueuesExcludeConfirmedMissing",
        f"{R6_TEST}/testMenuPresentationIsOpenSurvivesImmediateSecondPresentation",
        "AlbumActionAndTitleHitTests/testShiftF10MonitorPredicateRejectsAutoRepeatAndForeignWindow",
    }
    if args.windowless_only:
        for m in selected_mutants:
            for f in m["windowlessFilters"]:
                if not (f.startswith("AlbumPlaybackSafetyAndLoaderWindowlessTests/") or f in pure_allowlist):
                    raise SystemExit(f"Refusing non-windowless filter in --windowless-only mode: {f}; nothing run")

    for m in selected_mutants:
        txt = (pathlib.Path(subprocess.check_output(["git", "rev-parse", "--show-toplevel"], text=True).strip()) / m["file"]).read_text()
        if m["old"] not in txt:
            raise SystemExit(f"Preflight pattern missing for mutant {m['id']}; nothing modified")

    originals = {}
    sha_before = {}
    for m in selected_mutants:
        f = root / m["file"]
        data = f.read_bytes()
        if m["file"] not in originals:
            originals[m["file"]] = data
            sha_before[m["file"]] = sha256_bytes(data)

    warm_log = log_dir / "warmup-build.log"
    warm_start = time.time()
    warm_timed_out = False
    warm_rc = 0
    with open(warm_log, "w") as wf:
        wf.write(f"Command: swift build --build-tests\nProduct SHA: {sha}\nWarm-up build on pristine unmodified sources before mutant loop\n")
        wf.flush()
        try:
            wp = subprocess.run(["swift", "build", "--build-tests"], cwd=root, stdout=wf, stderr=subprocess.STDOUT, timeout=900)
            warm_rc = wp.returncode
        except subprocess.TimeoutExpired:
            warm_timed_out = True
            warm_rc = None
    warm_info = {"exitCode": warm_rc, "timedOut": warm_timed_out, "durationSec": round(time.time() - warm_start, 2), "log": warm_log.name}
    print(f"WARMUP BUILD exit={warm_rc} timedOut={warm_timed_out} durationSec={warm_info['durationSec']}", flush=True)
    if warm_rc != 0:
        raise SystemExit(f"Warm-up build failed or timed out ({warm_rc}); no mutant files modified")

    results = []
    t0 = time.time()
    all_restored = True

    def run_tests(filters, timeout, log_path):
        cmd = ["swift", "test", "--filter", "|".join(filters)]
        start = time.time()
        timed_out = False
        with open(log_path, "w") as lf:
            lf.write("Command: " + " ".join(cmd) + f"\nProduct SHA: {sha}\n")
            lf.flush()
            try:
                p = subprocess.run(cmd, cwd=root, stdout=lf, stderr=subprocess.STDOUT, timeout=timeout)
                rc = p.returncode
            except subprocess.TimeoutExpired:
                timed_out = True
                rc = None
            lf.write(f"\nExit: {rc} timedOut={timed_out} durationSec={round(time.time() - start, 2)}\n")
        text = log_path.read_text(errors="replace")
        xct_fails = [l.strip() for l in text.splitlines() if "error:" in l and "XCTAssert" in l]
        summaries = [l.strip() for l in text.splitlines() if "Executed " in l and "tests" in l]
        return {
            "exitCode": rc, "timedOut": timed_out,
            "durationSec": round(time.time() - start, 2),
            "xctAssertFailureCount": len(xct_fails),
            "xctAssertFailures": xct_fails[:6],
            "suiteSummaries": summaries[-3:],
        }

    try:
        for m in selected_mutants:
            target = root / m["file"]
            orig = target.read_text()
            cnt = m.get("count", 1)
            assert orig.count(m["old"]) >= 1, f"Pattern missing for {m['id']}"
            modified = orig.replace(m["old"], m["new"], cnt)
            assert modified != orig, f"No change for {m['id']}"
            log_path = log_dir / f"mutation-{m['id']}.log"
            filters = m["windowlessFilters"] if args.windowless_only else m["filters"]
            target.write_text(modified)
            try:
                info = run_tests(filters, args.timeout_per_mutant, log_path)
            finally:
                target.write_bytes(originals[m["file"]])
            restored_bytes = target.read_bytes()
            restored = restored_bytes == originals[m["file"]]
            all_restored = all_restored and restored
            killed = (info["exitCode"] == 1 and not info["timedOut"]
                      and info["xctAssertFailureCount"] > 0)
            entry = {
                "id": m["id"], "file": m["file"], "behavior": m["behavior"],
                "filters": filters, "killed": killed,
                "restoredByteIdentical": restored,
                "sha256Before": sha_before[m["file"]],
                "sha256AfterRestore": sha256_bytes(restored_bytes),
                "log": log_path.name,
                **info,
            }
            results.append(entry)
            print(f"MUTANT {m['id']} killed={killed} rc={info['exitCode']} fails={info['xctAssertFailureCount']} restored={restored}", flush=True)

        union_filters = sorted({f for m in selected_mutants for f in (m["windowlessFilters"] if args.windowless_only else m["filters"])})
        green_log = log_dir / "mutation-restore-green.log"
        green = run_tests(union_filters, args.restore_timeout, green_log)
        summary = {
            "productSHA": sha,
            "warmUpBuild": warm_info,
            "runner": "tools/run_mutations_r6.py",
            "scope": "windowless-only" if args.windowless_only else "all-windowed-and-pure-requires-isolated-or-CI-session",
            "mutantsDeferredToFullWindowedSession": deferred,
            "durationSec": round(time.time() - t0, 2),
            "mutantCount": len(results),
            "killedCount": sum(1 for r in results if r["killed"]),
            "survivingMutants": [r["id"] for r in results if not r["killed"]],
            "allRestoredByteIdentical": all_restored,
            "restoreGreen": green,
            "results": results,
        }
        (log_dir / "mutations-summary.json").write_text(
            json.dumps(summary, indent=2, ensure_ascii=False) + "\n")
        print(f"MUTATION SUMMARY killed={summary['killedCount']}/{summary['mutantCount']} allRestored={all_restored} restoreGreenExit={green['exitCode']} surviving={summary['survivingMutants']}")
        if summary["survivingMutants"] or not all_restored or green["exitCode"] != 0:
            raise SystemExit(1)
    finally:
        for f, data in originals.items():
            (root / f).write_bytes(data)


if __name__ == "__main__":
    main()
