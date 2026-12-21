# Resize lifecycle and duplicate-entry playback evidence — e67c67e

Source and retained app commit: `e67c67ea403ca1e0b29134cb3ccaec207673c733`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-e67c67ea403ca1e0b29134cb3ccaec207673c733/Reborn-Zune-e67c67ea403ca1e0b29134cb3ccaec207673c733-debug.app`

Executable SHA-256: `4b2949885d43eb36b5404f3ff1cfde60672bae906ecf142d8704f0a6bf737d64`.

Launch the isolated demo by executing `Contents/MacOS/Reborn Zune` inside that app. The optional `REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY` environment variable points demo media only at a separate directory in the same app container. All self-started instances were closed after verification; the default library and user instance were not accessed.

## Qualified drag comparison

The older `record-sequence.sh` started at `x=45`, outside the 1440 panel's 56 pt gutter. Monitor acceptance alone does not establish DragGesture hit-testing. The existing `collection-94400a7a8c799c34e66acf1d3155e9df62d97c31` evidence uses valid blank starting points inside each panel and exceeds its actual 26% threshold for forward and reverse drags at 900, 1100 and 1440. That qualified comparison is reused without relabeling or duplicating its images.

## Resize lifecycle

`0e40bb7` resets `ArtistPivotScrollState` when the input monitor observes an actual window-size change. `logs/resize-red.log` records the initial compile failure because no resize operation existed. `logs/resize-green.log` proves that an ended event from the pre-resize horizontal sequence has no commit target and that a new sequence can begin normally. `logs/resize-collection.log` records all 39 Collection tests passing.

A direct `postToPid` began/changed scroll-phase probe produced no visible movement, so the native resize-then-stale-ended touch sequence remains unverified. The pre-fix image and AX output are retained in `collection-667298c0dec5100bbd1ec6800245639e40dc50da`; the verified coverage here is the state machine, not a claimed successful native touch sequence.

## Isolated audio and red-green coverage

`51578f4` added the debug media-root override. `4a19a97` limited bookmark-free playback sessions to that root. `cdc34e0` gave the generated five-second mono WAV files a `.wav` extension after AVFoundation rejected the extensionless form. `logs/audio-red.log`, `audio-green.log` and `audio-suite.log` preserve that red-green and demo regression run.

The original native run reached the second duplicate entry but left its marker visible after advancing to the third. The root cause was `@ObservationIgnored` on `PlaybackEngine.currentIndex`: equal Music values did not publish the distinct queue identity. In `e67c67e`, `logs/observation-red.log` records the unfulfilled observation expectation before the fix and `logs/observation-green.log` records it passing afterward. `logs/observation-engine.log` records all 61 PlaybackEngine tests passing, including both duplicate source UUIDs and independent queue UUIDs.

## Native images

Both PNGs are unique, native 1100×700 window captures from the retained `e67c67e` app after whole-playlist Add to Queue and Forward actions. Their action, post-action AX and screenshot JSON outputs are under `logs/`; both images were opened and inspected.

- `queue-second-playable-1100.png`: only the second Anchor row has the playing indicator. The first row shows its number and the third shows `03`. AX reads the playable second entry's 0:05 duration.
- `queue-third-playable-1100.png`: only the third Anchor row has the playing indicator. The first two rows show `01` and `02`. The third entry resolves to the separate demo fallback and AX reads 3:50; there is no playback error.

The earlier `queue-third-unresolved-1100.png` remains a pre-fix failure in the `667298c` directory. Its README explicitly marks that result superseded by these final images. Physical hardware input and listening were not tested.

## Final commands and results

`swift test` on `e67c67e` executed 595 tests with zero failures and three existing skips in 28.969 seconds; see `logs/final-full-test.log`. The independent `xcodebuild` Debug build passed with `** BUILD SUCCEEDED **`; see `logs/final-app-build.log`. `codesign --verify --deep --strict --verbose=4` and designated-requirement verification passed; see `logs/final-codesign.log`. `shasum -a 256` outputs for the executable and two distinct PNGs are in `logs/final-binary-sha256.txt` and `logs/png-sha256.txt`.
