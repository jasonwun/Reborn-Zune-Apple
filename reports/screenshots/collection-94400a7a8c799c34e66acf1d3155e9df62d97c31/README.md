# Outside-release and resize verification — 94400a7

Source evidence commit: `94400a7a8c799c34e66acf1d3155e9df62d97c31`. The reviewed app is the retained `ac50524c0b1d63839ed39325c92bd60e2608ab52` build, whose only later changes were evidence files.

App:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-ac50524c0b1d63839ed39325c92bd60e2608ab52/Reborn-Zune-ac50524c0b1d63839ed39325c92bd60e2608ab52-debug.app`

Executable SHA-256: `fc798cefaf2e66722fc782bf06aa54b6fe5f0b1d57977bc226bdf173b016e937`.

All input used background delivery without foreground activation. Each action has an `.action.json`, `.action.exit`, `.after.json` and frame list under `logs/`. Every archived PNG was opened and inspected; all 12 hashes are distinct.

## Valid starting points and thresholds

Every reviewed drag starts in empty content outside the title, cover, pivots, shuffle, track titles and options. The actual displacement exceeds the 26% threshold of panel width + 40 pt:

- 900: panel 836, travel 876, threshold 227.76 pt. Forward `(600,200)→(-200,200)` travels 800 pt left. Reverse `(600,400)→(900,400)` travels 300 pt right.
- 1100: panel 1020, travel 1060, threshold 275.6 pt. Forward `(700,260)→(-200,260)` travels 900 pt left. Reverse `(800,450)→(1200,450)` travels 400 pt right.
- 1440: panel 1328, travel 1368, threshold 355.68 pt. Forward `(800,300)→(-200,300)` travels 1000 pt left. Reverse `x=800→1200` travels 400 pt right and releases inside the window.

The same retained instance completed 900→1100→1440 resizing. Every forward action read back selected albums; every reverse action read back selected songs with scroll value 0. The 1440 reverse `x=800→1200` released inside the window; the following new inside drag `(800,300)→(400,300)` also entered albums, proving the next input was accepted. The later `collection-0440033d559a923747171036aa4deefff5f26e43` evidence separately covers a 1440 reverse released beyond the window's right edge.

A separate fresh 1440 launch of the same signed app performed the exact same `(800,300)→(-200,300)` and entered albums. See `logs/1440-fresh-same-coordinate.*` and `logs/window-*.json`.

## Image inventory

- `900-forward-mid.png`: the entering 900 albums panel contains the complete title, metadata, controls and tile while the songs panel moves out.
- `900-forward-after.png`: stable albums after the outside release.
- `900-reverse-mid.png`: the 900 reverse frame contains both moving panels and existing song rows.
- `900-reverse-after.png`: stable songs after the outside release, with four complete rows.
- `1100-forward-mid.png`: the complete 1100 albums header and tile enter together.
- `1100-forward-after.png`: stable albums after resizing from 900 and dragging outside.
- `1100-reverse-mid.png`: both 1100 panels move with content during reverse.
- `1100-reverse-after.png`: stable songs after the 1100 outside release.
- `1440-forward-mid.png`: the wide albums header and tile are present during movement.
- `1440-forward-after.png`: stable 1440 albums after the outside release.
- `1440-reverse-mid.png`: the wide reverse frame contains song rows and the outgoing album tile without a late content insertion.
- `1440-reverse-after.png`: stable 1440 songs with seven complete rows.

Motion frames use the two-times ScreenCaptureKit harness. The upper-left purple badge is the system synthetic-input indicator; no other app window is present. Stable images use Orca at one pixel per point.

## Earlier failed paths and diagnosis

The earlier failed paths began on track-number text rather than the valid empty regions used above. A fresh diagnostic run also recorded a non-finite synthetic mouseDown followed by the real coordinate, an allowed real mouseDown and an outside mouseUp. Those raw observations remain in `logs/fresh-diagnostic.log` and `logs/fresh-*.json`.

With valid empty starting points, the new-launch and resized-instance comparisons pass. The earlier failures are therefore not attributed to residual state and are not presented as a confirmed product root cause. No additional production change was made in this review.

## Capture error handling

The historical `collection-57888bf…/logs/record.sh` remains unchanged. Its `set -e` could skip read-back if drag returned an error. This round's `logs/record.sh` writes the original action exit code, waits for capture, reads the final UI and only then exits with that code. `logs/record-sequence.sh` applies the same rule after each phase and stops before a later phase after a failed action.

## Build and tests

The retained app build and strict code-signing verification passed. The full suite executed 590 tests with zero failures and three existing skips in 30.547 seconds. `logs/full-test.log`, `logs/zune239-review5-resize-build.log`, `logs/zune239-review5-final-codesign.log` and `logs/zune239-review5-final-binary-sha256.txt` preserve the outputs.

The remaining historical build-log EOF issue was cleaned in `f710a8b`; `git diff --check 149e24e...HEAD` passes. Physical trackpad/mouse hardware and audible playback were not tested. No PR, workflow, installation or user instance was touched.
