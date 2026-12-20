# Collection regression evidence — 0309f95

All PNGs in this directory were captured from the single isolated instance of the signed Debug build at commit `0309f955d1477531899418c457e02afc033159d6`. Capture used native `screencapture -x -l 66899 -o <file>` so only the target window is included. The SQLite store was an isolated backup at `~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-0309f955d1477531899418c457e02afc033159d6/acceptance.store`; no user library was used.

## Image descriptions

### 900×600 pivot

- `900-before.png`: songs before the drag, with the fourth row aligned to the content top and scroll value 0.85.
- `900-drag-1.png`: first capture of the forward drag, before visible panel movement.
- `900-drag-2.png`: second forward-drag frame; compare both panels' vertical positions with the first frame.
- `900-drag-3.png`: third forward-drag frame; albums enters from its own top while songs retains its offset.
- `900-drag-4.png`: middle forward-drag frame; the album title/year are visible at the album panel's top while the song column remains at its original offset.
- `900-drag-5.png`: fifth forward-drag frame; continued horizontal movement without a vertical jump.
- `900-drag-6.png`: sixth forward-drag frame; continued horizontal movement without a vertical jump.
- `900-drag-7.png`: final forward-drag capture before the settled image.
- `900-after.png`: settled albums page with the complete header and scroll value 0; the id-based header target remained effective after layout.
- `900-reverse-1.png`: first capture of the reverse drag from the album panel's blank area.
- `900-reverse-2.png`: second reverse-drag frame; songs enters using its stored vertical offset.
- `900-reverse-3.png`: third reverse-drag frame; both panels retain independent vertical positions.
- `900-reverse-4.png`: fourth reverse-drag frame; no release-time vertical jump is introduced.
- `900-reverse-5.png`: fifth reverse-drag frame; the song panel approaches its original horizontal position.
- `900-reverse-6.png`: sixth reverse-drag frame; the song panel approaches its original horizontal position.
- `900-reverse-7.png`: final reverse-drag capture before settling.
- `900-reverse-final.png`: settled songs with the fourth row again at the top; AX scroll value is 0.8502415458937198.
- `900-cancel-before.png`: songs before a below-threshold drag, at the same 0.8502415458937198 scroll value.
- `900-cancel-after.png`: songs after release below 26%; pivot and scroll value are unchanged.

### 1100×700 pivot

- `1100-before.png`: songs before resizing the same instance to 1100×700 and dragging.
- `1100-drag-1.png`: first 1100 forward-drag capture.
- `1100-drag-2.png`: second 1100 forward-drag capture; compare against the initial vertical positions.
- `1100-drag-3.png`: third 1100 forward-drag capture; albums uses its own top offset.
- `1100-drag-4.png`: middle 1100 forward-drag capture; songs remains at its original offset while the album title/year enter at the panel top.
- `1100-drag-5.png`: fifth 1100 forward-drag capture; horizontal movement continues without a vertical jump.
- `1100-drag-6.png`: sixth 1100 forward-drag capture; horizontal movement continues without a vertical jump.
- `1100-drag-7.png`: final 1100 forward-drag capture before settling.
- `1100-after.png`: settled 1100 albums page with complete header and scroll value 0.

### 1440×900 pivot

- `1440-before.png`: songs before the 1440×900 drag in the same instance.
- `1440-drag-1.png`: first 1440 forward-drag capture.
- `1440-drag-2.png`: second 1440 forward-drag capture; the panels retain independent vertical positions.
- `1440-drag-3.png`: middle 1440 forward-drag capture; the complete header and album card are at the top.
- `1440-drag-4.png`: fourth 1440 forward-drag capture; no vertical jump is introduced.
- `1440-drag-5.png`: fifth 1440 forward-drag capture; no vertical jump is introduced.
- `1440-drag-6.png`: final 1440 forward-drag capture before settling.
- `1440-after.png`: settled 1440 albums page; the content fits without a scroll bar and the albums pivot is selected.

### Title drag and pointer control

- `title-1100-before.png`: 1100 songs before dragging the title from (582,398) to (458,398).
- `title-1100-drag-after.png`: after the 1100 title drag; playback remains empty and no error is added.
- `title-pointer-click-after.png`: after an ordinary pointer click on the focused, visible See You at the Bridge title; the mini player selects that track and displays the expected missing-demo-audio error. The pointer sequence established focus first, then clicked the same title; this evidence does not change the row's existing first-click focus behavior.
- `title-1440-before.png`: 1440 songs with See You at the Bridge active before the drag from (904,610) to (809,612).
- `title-1440-drag-after.png`: after the 1440 title drag; the current track and existing error state remain unchanged, with no new playback action.

### Modified selection and reorder

- `selection-before-reorder.png`: 1100 playlist during the modified-selection input sequence, after the eighth-entry options → artist → Back path and return to the top. The final selection readback is recorded after the reorder event.
- `reorder-after.png`: after Option+Down; AX reports Cadence, Cassette, and Hold selected and Play Hold focused. Hold is now fourth, and the missing-demo-audio error from the pointer control remains visible.

The SQLite diff contains only:

```diff
-3|a01-03|0FFD8920
-4|a01-04|1486C542
+3|a01-04|1486C542
+4|a01-03|0FFD8920
```

The former focused eighth entry remains at index 8. The separate third-duplicate-entry check on the same final binary returned `playlist-song-options-CBC00906-42F6-4FBA-9704-5C9F0D8BD993` after Go to Artist → Back, after Return opened its menu, after bounded menu cancellation, and after Tab → Shift+F10 → Esc.

## Commands and logs

- Full suite: `swift test`; `/tmp/zune98-final-evidence/final-0309-full-test.log` records 574 tests, 3 skipped, 0 failures.
- Independent build: `xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS -destination 'platform=macOS' -derivedDataPath <isolated-derived> build`; `/tmp/zune98-final-evidence/final-0309-build.log`.
- Signature: `codesign --verify --deep --strict --verbose=2 <app>`; `/tmp/zune98-final-evidence/final-0309-codesign.log` reports valid on disk and satisfies its Designated Requirement.
- Binary SHA-256: `5c9a95200a78ca67a2a3567c9431d400f40d6608dd61c09687beb35a673b7856`.
- Return and Esc readbacks: `/tmp/zune98-final-evidence/0309-return/` and `/tmp/zune98-final-evidence/0309-escape/`.
- SQLite before/after: `/tmp/zune98-final-evidence/gui-followup-run/0309-reorder-before.order` and `0309-reorder-after.order`.
- Red/green development logs: `selection-reorder-{red,green}.log`, `panel-offset-{red,green}.log`, `title-drag-{red,green}.log`, `title-drag-mouseup-green.log`, and the route/anchor diagnostic logs under `/tmp/zune98-final-evidence/`.

Final signed application:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-0309f955d1477531899418c457e02afc033159d6/Reborn-Zune-0309f955d1477531899418c457e02afc033159d6-debug.app`
