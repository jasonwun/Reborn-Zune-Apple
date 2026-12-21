# Playlist new visits and shared row inputs — 1484250

Final source and retained app commit: `1484250c8a7153b191df5ac6b324f2e420e34cf8`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-1484250c8a7153b191df5ac6b324f2e420e34cf8/Reborn-Zune-1484250c8a7153b191df5ac6b324f2e420e34cf8-debug.app`

Executable SHA-256: `c0e0717644f4b7c6efa9a5a2594102a5cf47a64f89ccec7fe0e5677722471839`.

## Engineering fixes

`13eee87` resets scroll, selection and focus when `Router.go` opens a new playlist visit. The existing history regression now asserts the cleared state before the second visit writes anything, then verifies independent Back/Forward snapshots. `logs/new-visit-red.log` records the old retained state; `new-visit-green.log` passes.

`d9f9cbf` moves `resolvedEntries` and `PlaylistPlaybackMarker.playingEntryID` outside `ForEach`. Every row receives the same resolved entries and a precomputed Boolean instead of rebuilding the library dictionary and resorting playlist entries through a computed property. `logs/shared-red.log` and `shared-green.log` preserve the structural regression; `marker-regression.log` confirms unique fallback and duplicate source behavior. The historical 44d5fa4 README was corrected accordingly.

An attempted Demo-only restore change was reverted in `1484250` after native investigation showed that demo IDs such as `a01-07` cannot enter the UUID-only persisted queue. It does not remain in the final implementation.

## Native visit and marker evidence

The native checks used one background-delivery instance at a time, an isolated demo.store and isolated WAV files. No user library or user instance was accessed. The screens below are native 1100×700 captures; every image was opened and all five hashes are distinct.

- `new-visit-cleared-1100.png`: the second explicit visit starts at scroll value 0 with no selected row and no restored options target; corresponding AX is `logs/second-open.json`.
- `first-visit-scrolled-1100.png`: the first visit has Bridge Hours selected, visible options focus and verified scroll value 0.2727272727272727; see `logs/first-scrolled.json`.
- `forward-second-visit-1100.png`: Forward returns to the second visit at scroll 0 with In Too Deep selected and its options focused; see `logs/second-restored.json`. The missing-file toast visible here is from an earlier short demo track and is not a navigation failure.
- `unique-playing-marker-1100.png`: after album-originated playback enters the playlist, only East River, 4 AM has the playing icon. AX removes its `04` text while other rows retain their numbers; see `logs/unique-final.json`.

The router's first-visit snapshot is covered by the unit Back/Forward sequence. Native Forward to the second visit was read back directly; the second Back at the playlist root had no earlier route, which matches the existing stack behavior.

## Restart limitation

Native restart restoration of the second appended duplicate is not verified. Demo playback can show the correct source marker before restart, but its non-UUID track IDs produce empty persisted track arrays; `logs/sqlite-demo-limit.txt` records the resulting `currentIndex=-1` and empty arrays. `restart-unverified-demo-1100.png` preserves the post-restart absence of a marker and is failure evidence.

A follow-up used a real isolated folder containing a 300-second WAV to exercise UUID persistence. Sandbox access to that folder required the system's Grant Access dialog, which was not opened under the no-foreground constraint. `logs/real-initial.json` records the permission failure. Therefore the engine restore and real QueueStore tests pass, but an end-to-end native restart remains outstanding rather than being claimed as successful.

## Final verification

The final `swift test` on `1484250` executed 600 tests with zero failures and three existing skips in 40.225 seconds; see `logs/final-full-test.log`. Independent `xcodegen generate` and `xcodebuild` with fresh DerivedData passed; see `logs/final-app-build.log`. Strict code-signing verification passed; see `logs/final-codesign.log` and `logs/final-binary-sha256.txt`.

Earlier intermediate full runs were superseded after native findings changed the code. The existing native pre-resize touchpad changed/ended limitation also remains unchanged.
