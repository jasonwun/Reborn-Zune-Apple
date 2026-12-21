# Collection review fixes — ac50524

Verified app commit: `ac50524c0b1d63839ed39325c92bd60e2608ab52`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-ac50524c0b1d63839ed39325c92bd60e2608ab52/Reborn-Zune-ac50524c0b1d63839ed39325c92bd60e2608ab52-debug.app`

Executable SHA-256: `fc798cefaf2e66722fc782bf06aa54b6fe5f0b1d57977bc226bdf173b016e937`.

This directory contains only new captures from that app. Earlier `57888bf` evidence remains in its own directory and is not relabeled. Every archived PNG was opened and inspected; all eight SHA-256 hashes are distinct.

## Changes and red/green evidence

- `6152c18`: batch Play Next / Play Later accept parallel source entry IDs while generating independent queue UUIDs. Whole-playlist queueing uses the same filtered resolved entries and IDs. Removal, Clear Up Next and library deletion prune source mappings. The focused test first failed on the absent batch API and mapping counter, then passed; duplicate-source queue entries, unresolved filtering and cleanup have direct tests. PlaybackEngine: 59 tests passed; PlaylistStore: 20 tests passed.
- `7a09265`: an excluded gesture cannot restart on a later changed event before ended/cancelled, and the monitor coordinator receives current panel width on resize. Both state tests passed after the missing `canBegin` red check; Collection: 38 tests passed.
- `ca6228e`: ending a vertical or otherwise unlocked mouse gesture restores the current pivot position, allowing later horizontal handoff. The focused test first failed on the absent cancellation operation, then passed; Collection: 38 tests passed.
- `ac50524`: resizing cancels settling and clears temporary gesture/transition state. This was added after native logging showed normal mouseDown but no DragGesture callback after repeated resize sequences; it does not resolve all native failures listed below.
- `f710a8b`: removed the blank line at EOF from both historical build logs. `git diff --check 149e24e...HEAD` passes.

All temporary logging was removed before the retained app was built. Logs under `logs/` include the focused red/green commands, full test output, build and signing results, and the diagnostic evidence.

## Image inventory

- `900-sequence-mid.png`: the 900 forward/vertical/reverse recording shows the complete albums header and tile during the sequence. Phase read-back confirms albums after horizontal and vertical actions, then songs with live rows after reverse.
- `900-sequence-after.png`: stable songs after that sequence, with four complete rows above the player.
- `1100-sequence-mid.png`: the same sequence after resizing to 1100×700 shows the album header and tile. Phase read-back again confirms both directions.
- `1100-sequence-after.png`: stable songs after the 1100 sequence.
- `1440-forward-mid.png`: a fresh 1440×900 instance entering albums with both moving panels and complete content.
- `1440-forward-after.png`: stable albums after that forward drag.
- `queue-first-entry-1100.png`: after whole-playlist Add to Queue, only the first Pavilion entry has the playing indicator. The visible missing-file error belongs to the demo media and was read back explicitly.
- `queue-second-entry-1100.png`: one Forward action moves the indicator to only the second Late Light entry; the third identical row remains unmarked.

Motion frames use the preserved two-times ScreenCaptureKit harness. The upper-left purple badge is the system synthetic-input indicator, not another app window. Stable images came from Orca at one pixel per point. All input stayed in the background.

## Unresolved native failures and limits

The 900/1100 sequences above passed. After repeated sequences and a resize to 1440, an outside-release drag remained on songs; diagnostic logs show an allowed real mouseDown but no DragGesture callback. A fresh 1440 window completed a forward inside drag, but a subsequent reverse drag remained on albums. Those failures are preserved in `logs/zune239-review5-ac-wide-sequence*`, `logs/zune239-review5-ac-wide-inside-reverse*`, `logs/zune239-review5-diagnostic3-app.log` and `logs/zune239-review5-diagnostic4-app.log`; the successful forward image does not clear them.

The queue's first and second entry markers passed as shown. Continuing to the third entry hit the demo missing-file path and stopped playback; `logs/queue-third*.json` show the cleared playing state. No successful third-entry native marker is claimed. Direct engine/store tests cover both duplicate entries and filtered unresolved entries without relying on audio files.

Physical devices and audible output were not tested. No PR, workflow, installation or user instance was touched.
