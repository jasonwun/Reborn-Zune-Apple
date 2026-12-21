# Collection final verification — 57888bf

Verified source and build commit: `57888bf0504ca863276674a21ae625b4f5adcdc5`.

Retained Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-57888bf0504ca863276674a21ae625b4f5adcdc5/Reborn-Zune-57888bf0504ca863276674a21ae625b4f5adcdc5-debug.app`

Executable SHA-256: `3c3f01f0fbfa92aebcca735517fb90bb2d944c1399b7a1767468b563df52a479`.

The app ran as one isolated instance at a time, always in the background (`active=false` during the keyboard checks). Stores were `demo.store` and `focus.store` beside this retained app. The latter is an independent SQLite backup of the coordinator's fixture, with 12-entry and 3-entry playlists; integrity check passed. No user library, existing user instance, or older app binary was used for the new captures.

## Capture methods

Stable images and AX trees came from Orca at one pixel per window point. Motion was recorded with the supplied ScreenCaptureKit harness at two pixels per point, approximately every 25 ms; `logs/*.frames` contain the actual frame indices, times and sizes. The purple badge at the upper-left of motion frames is the system synthetic-input indicator. No other application window is present. Stable Orca images do not contain that badge.

Every one of the 16 archived PNGs was opened and visually inspected. `logs/png-sha256.txt` contains their distinct hashes. The earlier `e97bd6f/9ba5ede9` review is copied only as `logs/reference-e97-review.txt`; none of its images are presented as current-commit evidence. `logs/record.sh`, `logs/capture.swift` and `logs/input.swift` preserve the capture and directed-input methods.

## Image inventory

- `900-control-after.png`: a drag beginning on shuffle leaves songs selected and the scroll value unchanged; the fourth row remains above the player.
- `900-cancel-after.png`: a 50 pt drag below the threshold returns to songs with AX scroll value `0.7971014492753623`, identical to its starting value.
- `900-forward-mid.png`: at 512 ms the entering albums panel already includes its title, metadata, pivots, shuffle and album tile while the scrolled songs panel moves out.
- `900-forward-after.png`: stable albums at the top with AX scroll value 0 after release outside the window.
- `900-reverse-mid.png`: the returning songs and albums panels are both visible during the reverse transition; song rows retain their scrolled relative positions.
- `900-reverse-after.png`: stable songs restore AX scroll value `0.7971014492753623` after an outside release.
- `1100-forward-mid.png`: the entering album header and tile are visible together with outgoing deep-scrolled song metadata.
- `1100-forward-after.png`: stable albums at 1100×700 with AX scroll value 0.
- `1100-reverse-mid.png`: reverse motion shows both panels without a last-frame header insertion.
- `1100-reverse-after.png`: stable songs restore AX scroll value `0.859375`.
- `1440-forward-mid.png`: at 512 ms the wide entering albums panel contains its complete header, cover and tile while the songs panel moves.
- `1440-forward-after.png`: stable albums at 1440×900.
- `1440-reverse-mid.png`: the wide reverse transition contains both moving panels and their existing content.
- `1440-reverse-after.png`: stable songs at 1440×900 with AX scroll value 0 for this fresh fixture.
- `nested-new-artist-1440.png`: A albums → album → A explicitly opens the nested artist on songs.
- `duplicate-options-escape-1100.png`: after the complete keyboard round trip, the third duplicate Drift entry remains selected and its own options control has the focus ring.

## Keyboard and navigation read-back

For playlist entry `CBC00906-42F6-4FBA-9704-5C9F0D8BD993`, directed native key events verified:

1. Tab focused `playlist-song-options-CBC00906-…`.
2. Return opened that entry's menu.
3. Five Down keys selected Go to Artist and Return entered Wayne Holloway.
4. Back restored focus to the same entry UUID.
5. Return reopened the menu; Escape closed it and retained the same focus target.

The relevant `.ax` and `.json` files are under `logs/duplicate-*`. Nested routing read-back is under `logs/nested-*`.

## Build and tests

```sh
xcodegen generate
xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS \
  -destination 'platform=macOS' build
swift test
```

The independent app build succeeded. The final full suite executed 585 tests with zero failures and three existing skips in 29.629 seconds. Code signing passed on disk and against the designated requirement. See `logs/final-app-build.log`, `logs/full-test.log`, `logs/final-codesign.log` and `logs/final-binary-sha256.txt`.

## Remaining limitation found during verification

After repeated outside-release drags at 900/1100, resizing that same instance to 1440 and attempting both row and header drags left it on songs. Fresh 1440 launch of the same signed binary then passed forward and reverse recording. This isolates a resize-after-gesture state issue without identifying its cause. The failed action/read-back and window sizes are preserved in `logs/wide-forward.*`, `logs/wide-header-forward.*` and `logs/window-*.json`; fresh-launch success does not clear that limitation.

Physical trackpad/keyboard hardware and audible playback were not tested; all native input was directed synthetically without foreground activation.
