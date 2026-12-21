# Outside-release reverse and resize sequence evidence — 0440033

Source and retained app commit: `0440033d559a923747171036aa4deefff5f26e43`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-0440033d559a923747171036aa4deefff5f26e43/Reborn-Zune-0440033d559a923747171036aa4deefff5f26e43-debug.app`

Executable SHA-256: `fbf5277d5bcee71cede466ad5fe8ec661626d8ac28743de910b7e562edb85509`.

Launch the isolated demo by executing `Contents/MacOS/Reborn Zune` inside that app. Verification used one background-delivery instance, PID 44187 and window 68070. The app was closed afterward; no user instance or user library was accessed.

## Resize cancellation red-green and mutations

`testArtistResizePreventsStaleChangedAndEndedFromRestartingOldGesture` extends the existing resize cancellation test to cover both input paths. After a real size change, `ArtistGestureInput.mouseSequenceExcluded` prevents the old SwiftUI mouse DragGesture from restarting until mouse-up. `ArtistPivotScrollState.cancelForResize()` prevents an old precise-scroll changed event from beginning a new transition; its ended event cannot commit the old target. A genuine new began sequence still works.

- `logs/resize-red.log`: the new regression initially did not compile because the resize cancellation operation did not exist.
- `logs/resize-green.log`: the final regression passes.
- `logs/resize-collection.log`: all 39 CollectionDetailSpecTests pass.
- `logs/mouse-mutation.log`: removing the mouse exclusion produces the expected mouse assertion failure.
- `logs/scroll-mutation.log`: making resize cancellation a plain reset produces four failures, including a stale changed restart and an ended commit to albums.

Native touchpad delivery of a pre-resize changed/ended sequence was not obtained. Touchpad cancellation coverage is the state-machine test above; the native mouse sequence below verifies ordinary input after resizing from 1100×700 to 1440×900.

## Same-instance 1440 outside-release sequence

The window was read back as 1440×900 before every action. The panel is 1328 pt wide, travel is 1368 pt and the 26% commit threshold is 355.68 pt. Each starting point `(800,300)` is inside the 56–1384 panel gutter and in a blank region outside the title, cover, pivot controls, shuffle and track controls.

`logs/record-wide-reverse.sh` records all coordinates and the capture/action/read-back order. Each phase has separate `.before.exit`, `.capture.exit`, `.action.exit`, `.after.exit` and `.assert.exit` files; every exit code is zero for these three phases. Synthetic actions themselves report `unverified (synthetic input)`, so the results below come from subsequent AX state and pixels, not from the action acknowledgement.

1. `wide-forward`: songs `(800,300)→(300,300)`, displacement 500 pt. AX reads selected albums, establishing the required starting panel for reverse.
2. `wide-reverse-outside`: albums `(800,300)→(1500,300)`, displacement 700 pt with mouse-up at x=1500, beyond the 1440 window edge. AX reads selected songs and the original row.
3. `wide-next-input`: songs `(800,300)→(400,300)`, displacement 400 pt. AX reads selected albums again, proving that the next input is accepted by the same instance.

The initial attempt at `(800,600)` returned an action exit code of zero but produced no visible or AX change, and its assertion exit code is 1. The script stopped before reverse. Its separate read-back and statuses are retained under `logs/failed-y600/`; no product root cause is inferred from that no-op.

## Image inventory

All four archived PNGs were opened and inspected, and all four SHA-256 hashes are distinct. Motion frames are two-times ScreenCaptureKit captures with the system synthetic-input badge; stable frames are one-pixel-per-point Orca window captures. No other application window is present.

- `1440-reverse-outside-mid.png`: the songs panel enters from the left while the albums tile and header move right during the outside-release drag.
- `1440-reverse-outside-after.png`: stable songs after release beyond the right edge, with the title, cover and Dat Stick row restored.
- `1440-next-input-mid.png`: the next forward drag moves the albums tile and header in from the right while songs move left.
- `1440-next-input-after.png`: stable albums after the next input.

`wide-forward.after.png` was pixel-identical to `1440-next-input-after.png`, so the duplicate was not archived. Its AX and command statuses remain under `logs/`.

The `collection-94400a7a8c799c34e66acf1d3155e9df62d97c31` README now describes its `(800,300)→(1200,300)` reverse accurately as an in-window release and references this separate outside-release result.

## Playable duplicate third entry

The isolated WAV evidence in `collection-e67c67ea403ca1e0b29134cb3ccaec207673c733` remains the verified third-entry result: only the third duplicate Anchor row has the playing indicator after the second Forward action, and its two predecessors show their numbers. The current commit changes only artist resize input handling, so those images are referenced rather than duplicated.

## Final commands and results

`swift test` on `0440033` executed 595 tests with zero failures and three existing skips in 30.730 seconds; see `logs/final-full-test.log`. Independent `xcodegen generate` and `xcodebuild` with a fresh DerivedData passed; see `logs/final-app-build.log`. Strict `codesign --verify --deep --strict --verbose=4` and designated-requirement verification passed; see `logs/final-codesign.log`. Executable and PNG hashes are under `logs/`.
