# Playlist history and playback identity — 44d5fa4

Source and retained app commit: `44d5fa4bc28bd911125848f426b691c92fd9417f`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-44d5fa4bc28bd911125848f426b691c92fd9417f/Reborn-Zune-44d5fa4bc28bd911125848f426b691c92fd9417f-debug.app`

Executable SHA-256: `f0800a04c6535cafcbeee2a1deafc3fd16919cf3aecbac08985c62a3363d7c8c`.

## Per-visit playlist history — d5167f2

`HistoryEntry` now snapshots PlaylistDetailState alongside artist state. The regression covers playlist A→playlist library→the same A with a changed selection, then two Back actions and two Forward actions. Each visit restores its own scroll offset, selected entry and focus target.

`logs/router-red.log` records the second visit's 96 pt / entry-9 state incorrectly replacing the first visit's 448 pt / entry-2 state. `logs/router-green.log` records the passing back/forward regression.

## Playlist playing marker — 35a5025

`PlaylistPlaybackMarker.playingEntryID` first honors an exact source UUID present in the current playlist. When that source belongs to another view, it falls back to the current track ID only if exactly one resolved playlist entry contains the track. Duplicate entries therefore do not all light up, while exact duplicate source playback still marks only its own entry.

`logs/marker-red.log` records the missing-helper red test. `logs/marker-green.log` covers artist-originated playback entering a single-entry playlist, duplicate rejection and exact second-duplicate playback. A later review found that this commit's computed `playingEntryID` still re-resolved entries when read by each row; the follow-up moves resolution and marker calculation outside `ForEach` and passes their shared results to every row.

## Restored inserted sources — 44d5fa4

PlaybackQueueSnapshot adds `activeSourceEntryIDs`, aligned with persisted active entry IDs. StoredQueueState stores the new array as an optional field; old snapshots load it as empty and retain the existing identity-rebuilding behavior. Restore recreates only nonidentity source mappings for resolved active entries, preserving independent queue UUIDs.

The regression starts one track, inserts the same track through Play Next and Play Later with different source UUIDs, advances to the second duplicate, saves and restores. It verifies the second queue UUID and source UUID, then Previous restores the first inserted entry and source. `logs/restore-red.log` records the pre-field compile failure; `logs/restore-green.log` passes. Removing the restore mapping in `logs/restore-mutation.log` produces the expected two source-identity failures.

`logs/queue-store.log` proves the aligned source array survives an actual persistent QueueStore save and container recreation. Existing legacy-snapshot tests pass in the final suite.

## Evidence correction and final verification

The historical `collection-94400a7a8c799c34e66acf1d3155e9df62d97c31` README now describes its old 1440 reverse only as `x=800→1200`, released inside the window, without an unverified y coordinate. The separate verified outside-release sequence remains in `collection-0440033d559a923747171036aa4deefff5f26e43` and was not rerun.

`swift test` on `44d5fa4` executed 599 tests with zero failures and three existing skips in 32.712 seconds; see `logs/final-full-test.log`. Independent `xcodegen generate` and `xcodebuild` with fresh DerivedData passed; see `logs/final-app-build.log`. Strict code-signing verification passed; see `logs/final-codesign.log` and `logs/final-binary-sha256.txt`.

No native walkthrough was repeated for these state and persistence fixes. The existing limitation remains: native delivery of a pre-resize touchpad changed/ended sequence has not been obtained; state-machine and mutation coverage is archived with the 0440033 evidence.
