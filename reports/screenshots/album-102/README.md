# Album detail verification

Product revision: `d5187a97ae21d64ed4c78c8133721448842f2c48`.

All native captures use fictional isolated Debug Demo data. The app was launched by Orca with `delivery: background`; no owner Library, permission grant, installation or foreground takeover was used. Input was directed synthetic accessibility or keyboard input, not physical hardware input.

## Commands

- `swift build` — succeeded. See `logs/swift-build.log`.
- `swift test` — **611 tests, 3 skipped, 0 failures**. See `logs/swift-test.log`.
- `xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS -destination 'platform=macOS' build` — **BUILD SUCCEEDED**. See `logs/app-build.log`.

Red/green records cover track-only compilation artist loading, inline multi-disc boundaries and the nonzero-scroll reset. See `logs/track-only-artist-{red,green}.log`, `logs/multidisc-{red,green}.log` and `logs/scroll-reset-red-*.json`.

## Screenshots

- `album-single-900.png` — 900×600 single-line header, 144 pt cover, metadata and five complete 56 pt rows.
- `album-long-en-900.png` — two-line long English title; artist, edition and actions share the bottom row; five complete rows.
- `album-multi-disc-900.png` — two D1 songs followed by inline D2.1; five complete songs without standalone disc-heading rows.
- `album-cjk-900.png` — two-line CJK title with artist and actions on one row and five complete songs.
- `album-missing-900.png` — isolated Demo missing track with disabled metadata treatment and fixed duration.
- `album-1100.png`, `album-1440.png` — regular and wide Album layouts with 24 pt song titles.
- `artist-1100.png`, `playlist-1100.png` — shared Artist and populated Playlist regressions; their song titles remain 22 pt.
- `scroll-focus-900.png`, `scroll-focus-1100.png`, `scroll-focus-1440.png` — returned scrolled states. The corresponding focused-element JSON is under `logs/`.

Every PNG was opened and inspected. `png-sha256.txt` records distinct hashes.

## Geometry and focus

AX row frames are 62 pt high because they include 3 pt focus clearance on each side. Visible content uses the inner 56 pt row.

- Long English, multi-disc and CJK: raw first/fifth y = 245/469, giving visible first top **248** and fifth bottom **528**. See `logs/*-frames.json`.
- Normal 900×600 uses the same first top and fifth bottom. The fixed player begins at y = 528.
- Nonzero scroll and Wayne Holloway focus both survive Artist → Back:
  - 900×600: `0.4166666666666667`
  - 1100×700: `0.4580152671755725`
  - 1440×900: `0.5357142857142857`
- Before/after evidence: `logs/focus-{900,1100,1440}-{before,returned}.json`.

The multi-disc fixture has only two songs on D1, crosses into D2 within the first five songs and retains the edition subtitle. The track-only Artist coordinator test also confirms that Various Artists still loads both compilation songs and that the original Album identity is preserved.

## Limits

Physical mouse/keyboard input and audible output were not exercised. Compilation Artist loading and unavailable-artist behavior are covered by coordinator/unit tests; native Artist/Playlist captures use the shared Demo fixtures. No personal media or private library content appears in this evidence.
