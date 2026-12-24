# Historical raw logs from evidence commit `215e4b3d4c6232da904c1144c6eefbf8edb02f09` (product `a74eac36d8a6b23b912ecba3b659e63de10ff1ba`)

These files are unmodified byte copies recovered with `git show 215e4b3d4c6232da904c1144c6eefbf8edb02f09:reports/screenshots/album-102/logs/<name>`. They are archived here so the current top-level `logs/` only holds current-round (`db6ebe7abb1c83edfa4b26dc69a62dce9934c6ac`) or explicitly listed reused files.

## Invalidated check (do not cite as a pass)

- `native-summary.json` in this folder records `"allPassed": true`, `"passedChecks": 42`, and marks `"row container click applies selected trait and stays on album"` as `"ok": true`.
- That check is **INVALID for row-body click selection**. Its own `detail` shows the element-index click on the row container landed on the title hit area: `focus` became `"album-track-title-a01-02"`, `miniBefore` was `["Open Now Playing", "—", "Play Loop"]` and `miniAfter` became `["Open Now Playing", "Cadence", "Play Loop"]` — a playback request was triggered by clicking the title button. Selection was not isolated to a row-body click.
- The matching run lines are also in `native-run.log` here. Both files are preserved strictly for provenance and audit and are **superseded and invalid** for any row-click pass claim.

The other archived files are historical raw records from product `a74eac36d8a6b23b912ecba3b659e63de10ff1ba` (or earlier pre-implementation states for `tdd-red-preimplementation.log`); they are superseded for current-HEAD claims by the new logs at `logs/` root. See the folder-level `README.md` for the reused vs new mapping.
