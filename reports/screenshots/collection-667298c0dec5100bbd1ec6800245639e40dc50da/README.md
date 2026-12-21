# Resize lifecycle and isolated audio evidence — 667298c

> Superseded for the third-entry marker by `e67c67e`: publishing `currentIndex` fixed updates between equal Music values. The images below remain the pre-fix evidence.

Source evidence commit: `667298c0dec5100bbd1ec6800245639e40dc50da`.

Retained app commit: `cdc34e0ee24afd902ddc66b93a02f4fc076b985e`.

App:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-cdc34e0ee24afd902ddc66b93a02f4fc076b985e/Reborn-Zune-cdc34e0ee24afd902ddc66b93a02f4fc076b985e-debug.app`

Executable SHA-256: `9dbb7ba91c0b05db90a8643c105f1d28fef32b77dd3512598b873ee5892e757a`.

## Hit-region review

The earlier sequence's `x=45` is outside the 1440 panel's 56 pt gutter. Monitor acceptance alone cannot prove DragGesture hit-testing. The existing `94400a7` comparison uses valid blank points inside each panel and beyond its actual 26% threshold, so those results remain the qualified native drag evidence. This directory does not relabel those images.

## Resize lifecycle

`0e40bb7` resets `ArtistPivotScrollState` when the input monitor observes an actual window-size change. The focused test first failed because no resize operation existed, then proved that an ended event from the pre-resize horizontal sequence has no commit target and that a new sequence can begin normally. Collection regression: 39 tests passed.

A direct `postToPid` scroll-phase probe did not create visible movement before resize. It is not valid native gesture evidence. `scroll-phase-no-movement-900.png` and `logs/zune239-review7-before-resize.json` preserve that limitation; the state-machine result is the verified coverage for stale ended handling.

## Isolated playable audio

The debug-only `REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY` changes demo URL roots without affecting the default `/dev/null/demo` path. `51578f4` added that root override. `4a19a97` limited bookmark-free playback sessions to that directory. `cdc34e0` added `.wav` after AVFoundation reported the same extensionless file as `isPlayable=false`; the resulting `.wav` reported true.

Eleven generated five-second mono WAV files lived inside the isolated app container. No user media or user instance was accessed. The tests cover default paths, directory containment, URL naming and the second duplicate queue entry. Demo suite: five tests passed.

## Images and remaining limits

- `queue-second-valid-audio-1100.png`: after whole-playlist Add to Queue and one Forward action, only the second identical entry is marked. AX reads a real 0:05 duration from the WAV and no playback error.
- `queue-third-unresolved-1100.png`: the next action still displays the second row's marker. This is a failed native third-entry result, not a pass.
- `scroll-phase-no-movement-900.png`: the scroll-phase probe leaves the panel visibly unmoved, so no resize/ended claim is made from it.

Engine tests independently prove that the second duplicate source entry is reached with a distinct queue UUID before the queue stops. The native third-row marker remains unresolved. Physical input and listening were not tested.

## Final verification

The full suite executed 594 tests with zero failures and three existing skips in 27.499 seconds. The app build and strict signing verification passed; outputs are under `logs/`. Historical diagnostic README references were corrected in `9f2b613`, and `git diff --check 149e24e...HEAD` passes after the log cleanup.
