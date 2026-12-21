# Collection detail verification — e97bd6f

Verified commit: `e97bd6f44ca0f10bb90d3d73afdd3148f7ec6fad`.

Retained ad-hoc signed Debug app:

`~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/zune98-review-e97bd6f44ca0f10bb90d3d73afdd3148f7ec6fad/Reborn-Zune-e97bd6f44ca0f10bb90d3d73afdd3148f7ec6fad-debug.app`

Executable SHA-256: `b0d807206cc3c2edbd942a5c7dd04f1bf410d591cfedcec13351fcd24c56afdd`.

All screenshots are direct captures of the isolated native app window at one pixel per window point. They are not ImageRenderer composites and contain no other app windows. Every PNG was opened and inspected. `logs/png-sha256.txt` records 12 distinct hashes.

## Image inventory

- `artist-songs-900x600.png`: Wayne Holloway songs at 900×600. The header, right-aligned cover, playback bar and four complete 56 pt rows are visible; the fourth row ends above the player.
- `artist-albums-900x600.png`: the same artist after a committed left drag. The complete album header and Long Island City tile are at the top.
- `artist-songs-1100x700.png`: songs at 1100×700 with four complete rows above the player. Selection, title focus and pointer hover are visible on separate rows.
- `artist-albums-1100x700.png`: albums at 1100×700 after a right drag. The selected albums pivot, complete header and album tile are visible; AX scroll value is 0.
- `artist-songs-1440x900.png`: songs at 1440×900 with seven complete rows and the fixed mini player.
- `artist-albums-1440x900.png`: albums at 1440×900 after a committed left drag. The complete header and album tile remain aligned at the top.
- `playlist-900x600.png`: 夜航电台 at 900×600 with one song/time count, playlist actions and four complete rows above the player.
- `playlist-1100x700.png`: 夜航电台 at 1100×700 with four complete rows above the player.
- `playlist-1440x900.png`: 夜航电台 at 1440×900 with seven complete rows. This is the replacement for an earlier capture that was read back at 1100×700 and discarded.
- `artist-long-name-900x600.png`: Marisol Vega & The Night Shift Orchestra at 900×600. The stepped-down lowercase title fits without truncation, the artwork stays on the right, and four rows remain complete.
- `artist-cjk-1440x900.png`: 青木 澄与海边室内乐团 at 1440×900. The full CJK title uses the system face, with seven complete rows and no title/artwork stacking.
- `playlist-reorder-1100x700.png`: the scrolled playlist immediately after Shift selection and Option+Down. Rows 1, 2 and 4 remain selected, Hold is fourth, and its title owns focus.

## Commands and results

```sh
xcodegen generate
xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS \
  -destination 'platform=macOS' build
swift test
```

The app build succeeded. The full test log records 579 tests, three existing skips and zero failures in 26.579 seconds. `ResonantButtonKeyboardTests` completed in 1.741 seconds; `testFocusedDefaultActionButtonActivatesOnceOnReturn` passed in 0.020 seconds. No local test hang occurred.

```sh
codesign --verify --deep --strict --verbose=2 <retained-app>
shasum -a 256 <retained-app>/Contents/MacOS/Reborn\ Zune
```

Code signing validation passed on disk and against the designated requirement. See `logs/final-xcodebuild.log`, `logs/final-full-test.log`, `logs/final-codesign.log` and `logs/final-binary-sha256.txt`.

The retained app was launched directly as one instance at a time with `REBORN_ZUNE_DEBUG_STORE` pointing only at `acceptance.store` or `stress.store` beside the retained app, plus the debug demo fixture flags. No user library or existing user instance was accessed.

Native actions used Orca background input without `--restore-window`. Window-local coordinates came from AX geometry, and state was read back after each action. On the final binary:

- A first ordinary pointer click on the Cadence title loaded Cadence after the asynchronous action settled (`logs/final-title-first-pointer-settled.json`).
- Command-clicking Cassette preserved both Cadence and Cassette selections without changing the current track (`logs/final-title-command-cassette-state.json`).
- Dragging a title did not start playback or change the songs pivot (`logs/final-title-1440-drag-state.json`).
- Shift-selection followed by Option+Down moved entry `0FFD8920` from position 3 to 4. SQLite kept entry `F0412F71` at position 8 and preserved all other positions; focus remained on `playlist-track-title-0FFD8920-…` (`logs/final-reorder-sqlite-*.txt`, `logs/final-reorder-focus.txt`).
- On duplicate playlist entry `CBC00906-…`, native Tab focused `playlist-song-options-CBC00906-…`. AXPress opened the menu under that same entry, and Escape closed it while preserving that exact focus target (`logs/final-focus-tab-ax.txt`, `logs/final-focus-options-axpress-state.json`, `logs/final-focus-escape-ax.txt`).

## Limits

No final-commit animation middle frame is claimed. The background `postToPid` capture probe produced identical stable images and no drag on this instance, so those files were discarded. Complete-panel middle frames from the preceding `dbdd0b5` panel-only build remain in `/tmp/zune98-final-evidence/full-panels-green/`; they are not represented as e97bd6f captures. Final-commit committed and cancelled drag behavior is covered by tests and stable native read-back, while final-commit settle continuity still needs a foreground frame capture.

On the final background session the app reported `active=false`. Return did not open the focused options menu, and menu-keyboard Go to Artist closed the menu without navigation. AXPress and Escape provided the positive control described above. These two keyboard paths still require foreground physical-key verification; the failed background attempts and final state are preserved in `logs/final-focus-return-after-escape-state.json` and `logs/final-focus-after-menu-return.json`.
