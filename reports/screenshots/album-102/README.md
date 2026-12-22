# Album detail verification

Product commit built and tested: `a74eac36d8a6b23b912ecba3b659e63de10ff1ba`.
Baseline for this follow-up round: `ea015e7` (PR #109 / issue #102, prior product revision `d5187a9`).
Spec authority: the approved final Album compact rules recorded in `design/DESIGN_SYSTEM.md` §3.3 and §3.14, cross-checked against design #97 (`149e24e`) board `design/canvas/03-Home-Browse.dc.html` artboards `3.3` and `3.3b` and the same-width Artist detail pages (`design/canvas/05-Collection.dc.html` `5.1a` / `5.1b`, §3.15).

The evidence commit contains only `reports/screenshots/album-102`. Product code, tests and `design/DESIGN_SYSTEM.md` are identical to product commit `a74eac36d8a6b23b912ecba3b659e63de10ff1ba` (verified with clean `git diff` on `Sources/`, `Tests/`, `Apps/` and `design/`).

## Build and test commands of record

| Command | Result | Log |
|---|---|---|
| `swift build` | exit 0 | `logs/swift-build.log` |
| `swift test` | exit 0 — **625 tests, 3 skipped, 0 failures** | `logs/swift-test.log` |
| `xcodegen generate` | exit 0 | `logs/xcodegen.log` |
| `xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS -destination 'platform=macOS' -derivedDataPath <fresh tmp dir> build` | exit 0 — **BUILD SUCCEEDED** on fresh DerivedData; temp DerivedData removed after run | `logs/app-build.log` |

Pasted output from this product commit:

```text
Executed 625 tests, with 3 tests skipped and 0 failures (0 unexpected) in 66.314 (66.452) seconds
** BUILD SUCCEEDED **
```

## Red / green / mutation evidence (this round, new)

Machine-readable index: `logs/red-green-mutation-summary.json`.

- **TDD red before implementation** (`logs/tdd-red-preimplementation.log`): tests in `AlbumDetailHeaderPlanTests` and updated `Wave2DetailLayoutTests` were written first against `AlbumDetailLayout.headerPlan` / `AlbumHeaderPlan` / `isCompact` / `backBottom` / `availableHeaderBudget` before those symbols existed; `swift test` exited 1 with missing-member compile errors.
- **Behavioral red via rule mutations on implemented code**: three separate single-rule mutations of `AlbumDetailLayout.swift`, each followed by `swift test --filter 'AlbumDetailHeaderPlanTests|Wave2DetailLayoutTests'` (all exit 1), then restored byte-identically:
  1. Narrow `backLinkTop` inset `12 -> 4` (album-specific nav compression): exit 1, 27 assertion-failure lines (`logs/mutation-nav-override-red.log`).
  2. Compact `coverSize` forced to fixed `144` instead of `min(144, B)`: exit 1, 9 assertion-failure lines (`logs/mutation-cover-fixed-144-red.log`).
  3. `B >= 168` standalone-edition branch disabled (`if budget >= 168` -> `if false`): exit 1, 10 assertion-failure lines (`logs/mutation-edition-inline-threshold-red.log`).
- **Green**: restored code passed focused tests (`Executed 24 tests, with 0 failures`, `logs/tdd-green-focused.log`) and full `swift test` above.

## Isolation and background native verification

- All native captures use the fictional isolated Debug Demo library (`REBORN_ZUNE_DEBUG_DEMO_LIBRARY=1`). SwiftData store was isolated with `REBORN_ZUNE_DEBUG_STORE` inside `~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/album102-verify/` (per `CODING_STANDARDS.md`), and `REBORN_ZUNE_DEBUG_LIBRARY_FOLDER` pointed at an empty temporary folder so the owner Music folder was never scanned or touched.
- Runs were strictly serial: **at most one app instance alive at any moment**, launched directly from the built `.app` binary. No installation, no permission changes, no LaunchServices copy, and no `--restore-window` flag was ever used. `NSWorkspace.frontmostApplication` was read on every launch and capture: the frontmost PID stayed the pre-existing owner app (never our PID). Every instance was closed in `finally` and the script verified `pgrep` returned no remaining `Reborn Zune` processes.
- Screenshots were captured window-only with `screencapture -x -o -l <cgWindowID>` (no shadow, works while another window is in front) and normalized with `sips` from the 2x Retina backing store to exact window point dimensions (900×600, 1100×700, etc.), matching the earlier set's pixel convention.
- **Every PNG below was opened and visually inspected individually**, and `png-sha256.txt` verifies **15 distinct SHA-256 hashes** (0 duplicates).
- Machine-readable native check index: `logs/native-summary.json` (**42/42 passed**), `logs/native-run.log` (full run output plus clean re-capture pass appended).

### AX coordinate convention

`detail-back-button`, `pivot-*`, `album-play-button` and track-row AX frames include a 3 pt focus clearance on each side on this build:
- Back link AX `y=89, h=34` (narrow) → inner `y=92..120` (T = 120); wide AX `y=117, h=34` → inner `y=120..148` (T = 148).
- Track row AX `h=62` → inner row height `56`, inner top = `y + 3`, inner bottom = `y + h - 3`.
- `album-cover` and `album-add-to-playlist-button` have exact frames with no focus halo.

## Screenshots (all from product commit `a74eac3`)

The four 900×600 baselines and their coordinate files were replaced:

| File | What I saw on inspection and measured geometry |
|---|---|
| `album-single-900.png` | 900×600 single-line "long island city" (64 pt), stats hidden, `Wayne Holloway` and all four action labels on one bottom row. Cover AX `(32,120) 128×128`, right column inner x = `184`, `add to playlist` at `y=212, h=36` (bottom 248), play target inner `y=212..248`. First inner row top `248`, fifth inner bottom `528`, mini player starts at `528`. Back inner `92..120`, Pivot inner top `36`. Five complete rows visible. Row 03 shows hover options with duration `3:51` fixed. Coordinates: `logs/single-frames.json`. |
| `album-long-en-900.png` | 900×600 long English with edition. Two-line title at **44 pt** (line height 40; old baseline was 48 with a squeezed inline fragment). Edition is omitted as a whole field because `B=128 < 168` cannot fit the inline 48/40 layout: **no truncated `deluxe edition ·…` fragment and no orphan separator**. Long artist tail is ellipsized (`Marisol Vega & The Night Shif…`) with full name in `AXHelp` and accessibility label; four action labels are 100% complete. `AXHelp` on `album-title` is the exact full string `The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]`. Cover `(32,120)128`, rows `248..528` (five complete). Coordinates: `logs/long-en-frames.json`. |
| `album-cjk-900.png` | 900×600 CJK two-line title at **36 pt** (line height 39, fits `B-48=80` with ≥12 gap to bottom row). Full artist `青木 澄与海边室内乐团` fits untruncated beside all four complete action labels. Cover `(32,120)128`, first inner row top `248`, fifth inner bottom `528`. Coordinates: `logs/cjk-frames.json`. |
| `album-multi-disc-900.png` | 900×600 multi-disc fixture (2 songs on D1, then D2). Five songs crossing D1 → D2 are all complete above the mini player (`248..528`), with the existing passing inline disc-boundary convention (`D1.1` on first D1 row, `D2.1` on first D2 row, unchanged from prior approved behavior). Cover `(32,120)128`. Coordinates: `logs/multi-disc-frames.json`. |

Other replaced or added baselines / regression captures:

- `album-missing-900.png` — isolated missing-track run. Missing row (`After Hours`) renders dimmed with `MISSING` tag and pink selected left edge, duration `3:51` fixed in place, five complete rows visible. Menu check in `logs/missing-track-menu.json` confirms `Play Now`, `Play Next` and `Add to Queue` have `enabled=false` and there is no `Remove from Playlist`.
- `album-1100.png` — 1100×700 is compact under the new rule (`height < 800`), with width-based T = 148 (back `120..148`, Pivot top 48). B = `700−72−280−148 = 200`, cover 144 at `(40,204)` (bottom `348` = first inner row top), action row bottom `348` (`add to playlist` y `312..348`), fifth inner row bottom `628` = mini player top. Single-line Stage 1 keeps stats (`2024, 11 tracks, 42:18`) because the stacked-with-stats layout fits `B=200`. Recorded in `logs/header-geometry.json`.
- `album-1440.png` — 1440×900 non-compact wide ("其他宽版保持"). Matches board `3.3` header geometry: Pivot top 48 / height 104, back inner `120..148`, cover 288 at `(56,168)`, single-line 132 pt title, artist + stats row, 44 pt action targets with 21 pt secondary words, first inner row top `484` (board `3.3`: `104 + (16+28) + 20 + 288 + 28 = 484`). Six complete rows above the mini player.
- `album-long-en-1440.png` (new) — 1440×900 long English with edition, compared to board `3.3b`: cover 288 at `(56,168)`, two-line 80 pt title, standalone 24/32 edition subtitle at 12 top gap (`deluxe edition · 2024 remaster`), full untruncated artist `Marisol Vega & The Night Shift Orchestra` + stats, action row 44 pt, first inner row top `484` (`logs/header-geometry.json` key `album-1440-long-en-board33b`).
- `album-edition-standalone-900x640.png` (new) — 900×640 gives `B = 168` (narrow threshold). Standalone `deluxe edition · 2024 remaster` subtitle (20/24, 8 gap) is visibly rendered between the 48 pt two-line title and the bottom artist/actions row; no inline edition; cover 144 bottom-aligned at first row top (`288`); five complete rows from `288` to `568`, above the mini player at `568`.
- `artist-900.png` (new) and `artist-1100.png` (replaced) — same-width Artist pages captured with zero playback requested and no toast overlay. Pivot and Back match Album exactly at the same widths (see `logs/nav-parity.json`, all 5 widths 900 / 999 / 1000 / 1100 / 1440 `ok: true`). Artist's own row metrics are untouched.
- `playlist-1100.png` — populated Playlist (`夜航电台`, isolated fixture in the isolated debug store) at 1100×700; shares the fixed Pivot/back positions (`Pivot` top 48, back `120..148`). Playlist's own row layout is untouched.

## Boundary sweep, multi-disc, menus and three-size return focus

### Width / height critical thresholds (`logs/boundary-geometry.json`)

32 native window sizes checked in one isolated background instance via AX `AXSize` resize + settle + fresh AX read-back (`ok: true` for all 32):

- Widths `999` and `1000`, crossed with heights `600`, `615/616/617`, `639/640/641`, `643/644/645`, `667/668/669`, `799/800/801`.
- Verified at every compact state: Pivot inner top `36` (width 999) / `48` (width 1000), back inner bottom T `120` / `148`, cover `min(144, B)` bottom-aligned at `T + B`, `add to playlist` action row `y = T + B - 36, h = 36` (so `212..248` at 900×600), artist inner x = `gutter + cover + 24` (`184` at 900×600), first inner row top `T + B = H − 352` and fifth inner bottom `H − 72` (five complete 56 pt rows directly above mini player), 56 pt inner row height, row inner x = gutter, scroll at top.
- Exact threshold examples from native AX read-back:
  - Width 900: H `615` → cover `143`, H `616` → cover `144` (B = 144).
  - B = 168: width 900 H `639` → B `167`, H `640` → B `168`; width 1000 H `667` → B `167`, H `668` → B `168` (cover `144`, cover y `148` at 1000×668).
  - Width 1000 cover 144 threshold: H `643` → cover `143`, H `644` → cover `144`.
  - Height 800 threshold: `999×800` compact (cover 144) vs `1000×800` non-compact (cover `288` at `(40,168)`, stats present, T = 148).
  - `1000×600`: cover `100` at `(40,148)` (B = 100).

### Multi-disc across boundaries (`logs/multi-disc-boundaries.json`)

14 native sizes (`999/1000` × `600, 615, 616, 640, 644, 668, 800`) checked on the multi-disc fixture:

- All **13 compact** states (`width < 1000` or `height < 800`, including `999×800` and `1000×799`) show the exact first five cross-disc track IDs (`stress-english-01..05`, D1 then D2) in five complete 56 pt rows ending at `H − 72`, with inline disc boundary numbers and no standalone disc-heading rows. Cross-disc five complete songs is the compact budget rule (B reserves 280 pt for five rows with zero disc-heading rows inside that reserve).
- The one non-compact state `1000×800` intentionally preserves the wide layout per "其他宽版保持" (cover 288, standalone disc headings enabled, no inline `D#.#` numbering, back bottom 148); with two standalone disc headings inserted, its 5th song is not guaranteed inside the 5-row reserve and was not asserted to be.

### Menus, duration and missing tracks (native)

- `logs/options-menu-900.json`: `options` menu opened by real background left click after row selection. Top-level items read from AX: `Play Now`, `Play Next`, `Add to Queue`, `Add to Playlist`, `Go to Artist` (and submenu `New Playlist…` in the subtree) — **`Remove from Playlist` absent**, `Play Next` present. Duration `x` unchanged between before selection, after selection and menu open. Menu closed via `AXCancel` (`AXUIElementPerformAction` `AXCancel` on the open menu); AX read-back confirmed menu closed and AX focus returned to the exact `album-song-options-<id>` control.
- Menu implementation note: `ResonantTrackRow` passes the same `collectionMenuEntries` array to `AlbumTextMenu` (`options`) and renders the identical `collectionMenuEntries` in `.contextMenu { menuItems }` (`ResonantTrackRow.swift:397, 499-513, 596-616`), so right-click menu contents equal what was read above.
- `logs/missing-track-menu.json`: on a missing track's menu, `Play Now`, `Play Next`, `Add to Queue` all `enabled=false`; `Go to Artist` remains available; no `Remove from Playlist`.

### Three spec sizes: return from Artist restores row, focus and scroll (`logs/focus-{900,1100,1440}-{before,returned}.json`)

Verified natively at 900×600, 1100×700 and 1440×900 on fresh isolated instances with non-zero scroll and a specific row selected:

- Navigation path: options menu on the target row → `Go to Artist` menu item (`AXPress`, confirmed `onArtistVisited` via back label `Back to album (⌘[)` and absence of `album-cover`) → Back (`detail-back-button` `AXPress`).
- Read back via AX after settle, **before** any toast dismissal:

| Size | Target row | Restored focus identifier | Scroll bar value before → returned | Visible row frames match |
|---|---|---|---|---|
| 900×600 | `album-track-a01-04` | `album-song-options-a01-04` | `0.4166666666666667` → `0.4166666666666667` | yes (exact) |
| 1100×700 | `album-track-a01-07` | `album-song-options-a01-07` | `0.4166666666666667` → `0.4166666666666667` | yes (exact) |
| 1440×900 | `album-track-a01-01` | `album-song-options-a01-01` | `0.5357142857142857` → `0.5357142857142857` | yes (exact) |

In each case the restored focused control belongs to the exact target row, the scroll offset and row positions are unchanged, and `options` is visible on that row in the returned screenshot. `scroll-focus-{900,1100,1440}.png` were then captured after dismissing the non-audible Demo playback toast (`DISMISS` click) **for clean visuals only**; scroll position was re-read after dismissal and remained identical. Album row counts were never replaced with Artist row counts.

## Old vs new evidence (do not mix)

- **New evidence (this round)** — every PNG in this folder, `png-sha256.txt`, and all files directly inside `logs/` (build/test logs, red/mutation logs, geometry/focus/menu JSONs, `native-summary.json`, `native-run.log`). All produced against product commit `a74eac36d8a6b23b912ecba3b659e63de10ff1ba` (or its pre-implementation test-only tree for the TDD red log).
- **Old evidence (`logs/prior-round/`)** — all 19 files that existed under `logs/` at baseline `ea015e7`, moved here unmodified. They were produced from earlier product revisions (`d5187a9` / earlier rounds) with compressed album nav (`top 28 / height 72`, back `y 104` region), a 144 pt cover at 900×600 and old coordinates (`raw y 245` first row under different back geometry, etc.). They are kept strictly for provenance and diff comparison and are **not** evidence for the current build. Old images from those commits remain accessible in git history (all PNGs in the working tree are new).

## Entity and tool limits (explicit)

- **Synthetic background input vs physical input**: native input consisted of Orca background synthetic clicks (`delivery: background`, element-index or window coordinate), AX `AXPress` actions (Back, artist header, menu items, window resize via `AXSize`), and one `AXCancel` on the open menu. Physical mouse and keyboard hardware events were **not** exercised. Every action was separated from observation and verified by reading AX state back.
- **Right-click and keyboard menu events in background not natively delivered**: macOS routes `Shift+F10` (guarded in `AlbumTextMenuKeyMonitor` by `event.window == view.window`) and context-menu keyboard handling through the key window. Making our isolated window key/active was forbidden because it would steal the owner's focus. Orca also refused background right-click (`top ok: False`) and background row-body coordinate clicks returned `verification: unverified` with no selection. Per `CODING_STANDARDS.md` retry limits, we stopped after multiple distinct strategies. Consequences:
  - Right-click `.contextMenu` itself was not opened natively in this background run; its entry equality with `options` is established by the shared `collectionMenuEntries` code path plus unit tests.
  - Physical/synthetic-keyboard `Shift+F10`, arrow-key menu traversal, Return-on-row, Esc and Shift+F10 focus restoration were **not** re-exercised natively; they remain covered by existing unit tests (`ResonantButtonKeyboardTests`, `Wave2TrackInteractionTests`, etc.) which all passed in the full `swift test` run. Esc-triggered Back was observed once during probing (background `Escape` while no menu was open left Album), confirming keyboard Escape delivery to non-key window was unreliable.
  - Pure row-body click select-without-play was **not** verified natively in background. Orca's element-index click on a row container clicked the center of the row, landing on the title button (`collectionTitleButton`), which by design requested playback (`title click plays`) on placeholder Demo media paths (`/dev/null/demo/...`). That produced the real non-audible playback error toast (`COULDN'T PLAY THE CURRENT SONG...`) mentioned above. Row-click selection semantics remain covered by unit tests. Playback request from title hit area was therefore exercised natively (request only, not audible output).
- **Audible output**: none. Demo tracks point to non-existent placeholder media paths so audio playback itself cannot be verified. `Add to Queue` / `Add to Playlist` never interrupting playback and Play Next / context menu action execution were not altered in this round and are covered by existing passing tests.
- **Truncation vs full-field rules**: long artist names ellipsize at the tail in narrow columns (`Wayne Holloway` and `青木 澄与海边室内乐团` fit fully; `Marisol Vega & The Night Shift Orchestra` truncates at `…` with full string in `help` and accessibility label). Version fields are never truncated to fragments: they are either shown whole or omitted whole, with full title and full version text in `album-title` `AXHelp` and accessibility label (and on `album-inline-edition` when inline). Inline edition branch (`B < 168`, two lines, short artist + short edition) is asserted in unit tests (`testEditionInlineAllowedOnlyBelowBudget168AndTwoLines`); native wide fixtures use long artist/edition combinations where inline edition does not fit and whole-field omission is shown. Because `AlbumHeroTitle` exposes one combined accessible label (`children: .ignore`, label = full raw `album.title`), the standalone edition subtitle's individual `AXStaticText` is merged into that parent element; its 20/24/8pt rendering is verified in `AlbumHeroTitle` and visually in the PNGs (`album-edition-standalone-900x640.png`, `album-long-en-1440.png`), while placement/geometry are unit- and AX-tested.
