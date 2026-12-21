# Debug demo playback scope — f84192a

Source and retained app commit: `f84192a3b3a767e5e809e28c12e26efd31df5d45`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-f84192a3b3a767e5e809e28c12e26efd31df5d45/Reborn-Zune-f84192a3b3a767e5e809e28c12e26efd31df5d45-debug.app`

Executable SHA-256: `89686e2743acbfffb51f7f056dcbd679b333cabc9369c4158e445b958faa0366`.

## Playback access red-green

`ResonantDemoLibrary.allowsDirectPlayback(of:)` now requires all of the following:

- a DEBUG compilation;
- `REBORN_ZUNE_DEBUG_DEMO_LIBRARY=1`;
- a nonempty `REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY`;
- a standardized file URL contained by that directory, including rejection of sibling-prefix paths such as `audio-other`.

The previous implementation used only directory containment. `logs/demo-red.log` records two failures with DEMO_LIBRARY absent and set to `0`. After the guard was added, `logs/demo-green.log` records the focused test passing and `logs/demo-suite.log` records all six ResonantDemoLibraryTests passing.

The new negative test also covers an ordinary `/Users/example/Music/ordinary.mp3` URL with DEMO_LIBRARY enabled but no isolated media directory. It rejects direct playback, so the unchanged app closure falls through to `LibraryCoordinator.startPlaybackAccess(for:)`. In non-DEBUG compilation the helper returns false unconditionally; `logs/release-build.log` records the Release core build completing successfully.

No app instance was started for this nonvisual playback-policy change. Existing isolated third-entry playback evidence remains in `collection-e67c67ea403ca1e0b29134cb3ccaec207673c733`.

## Resize sequence coverage

The requested began→changed→resize→changed beyond threshold→ended regression already exists in `collection-0440033d559a923747171036aa4deefff5f26e43`. Its red-green logs and separate mouse and touchpad mutations are archived there. The mouse sequence remains excluded until mouse-up, and the precise-scroll state remains cancelled until the old phase ends; a genuinely new began or mouse-down sequence is accepted. The same directory contains the verified 1440×900 outside-release reverse and next-input evidence. Those checks were not repeated.

Native delivery of the specific pre-resize touchpad changed/ended sequence remains unverified; its coverage is the state-machine and mutation tests.

## Final verification

`swift test` on `f84192a` executed 596 tests with zero failures and three existing skips in 30.552 seconds; see `logs/final-full-test.log`. Independent `xcodegen generate` and `xcodebuild` with fresh DerivedData passed; see `logs/final-app-build.log`. Strict `codesign --verify --deep --strict --verbose=4` and designated-requirement verification passed; see `logs/final-codesign.log` and `logs/final-binary-sha256.txt`.
