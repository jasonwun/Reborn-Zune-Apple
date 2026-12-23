# Album detail verification (PR #109 / issue #102)

Current product commit built and tested: `db6ebe7abb1c83edfa4b26dc69a62dce9934c6ac` (branch `jasonwun/zune-album-102`).
Prior follow-up round: evidence commit `215e4b3d4c6232da904c1144c6eefbf8edb02f09`, product commit `a74eac36d8a6b23b912ecba3b659e63de10ff1ba` (original milestone baseline `ea015e7`).
Spec authority: `design/DESIGN_SYSTEM.md` §3.3 and §3.14 (updated in the product commit together with code and unit tests), cross-checked against design #97 board `design/canvas/03-Home-Browse.dc.html` artboards `3.3` / `3.3b` and same-width Artist pages.

The product commit `db6ebe7` contains only product code, unit tests and `design/DESIGN_SYSTEM.md`. The evidence commit immediately on top contains only `reports/screenshots/album-102`. Every top-level file in `logs/` and every PNG in this folder is accounted for in `logs/evidence-provenance.json` as **new on `db6ebe7`**, **re-captured on `db6ebe7`**, or **reused byte-identical from `215e4b3` (`a74eac3`)**.

## What changed in this round (four focused items, no feature expansion)

1. **Plan-driven action button height and width**: `AlbumScreen` no longer computes `actionHeight` from `AlbumDetailActionLayout.buttonSize(windowWidth:)` on its own. `playAlbumAction`, `shuffleAction`, `addQueueAction` and `addPlaylistAction` all take `AlbumHeaderPlan` and read `plan.actionHeight`, `plan.secondaryFontSize` and `plan.playlistButtonWidth`. `AlbumDetailLayout.actionRowWidth` measures secondary labels at the same font size the views render (`actionHeight == 44 ? 21 : 19`, so 19 pt whenever height is 36, including `width >= 1280` compact windows). Compact `1440×700` now renders 36 pt targets and a 100 pt playlist button instead of 44 / 110. Non-compact wide layouts keep their prior metrics (`44 / 110 / 21` at width ≥1280, `36 / 100 / 19` at 1000–1279).
2. **Edition original-case `.help` and AX label, readable standalone element**: `AlbumHeroTitle` previously put `.accessibilityElement(children: .ignore)` on the whole VStack, merging/hiding the standalone edition child, and passed lowercased `layout.edition` to `.help` / label in compact mode. The title lines are now isolated inside the `album-title` group element (`children: .ignore`, full original `album.title` label and help), and the standalone edition subtitle is a sibling `AXStaticText` element with identifier `album-standalone-edition`, `AXHelp` and accessibility label set to `plan.standaloneEditionFullText` (original mixed case). Inline edition uses `plan.inlineEditionFullText` (original mixed case). Omitted edition produces no edition element and keeps the full raw title (all edition fields in original case) in `album-title` help and accessible name. Rule recorded in `design/DESIGN_SYSTEM.md` §3.14.
3. **Honest report and `native-summary.json`**: the invalid `42/42` row-container click entry and raw logs from `a74eac3` are archived unmodified in `logs/prior-round-a74eac3/` and explicitly marked invalid. New `logs/native-summary.json` reports `7 passed / 1 unverified / 0 failed` for the 8 current-commit product checks (`allPassed: false` because of the 1 unverified item) and separates lifecycle checks and reused checks. Background pure row-body click was attempted at a point verified outside every button frame; neither background delivery strategy produced a selection change, so it is reported as **unverified**, never passed.
4. **Dead code removal and visibility narrowing**: removed unused `topPadding`/`height` override parameters from `PivotNav` and `ResonantBackRow` (none of the 4 call sites passed them), removed `HomeTitleFitter.fitDetail(... heightSafeTwoLines:)` and `AlbumDetailLayout.titleWidth(windowSize:)`. `AlbumEditionPlacement`, `AlbumHeaderPlan` (and its members), `AlbumDetailLayout` and `AlbumDetailActionLayout` were narrowed from `public` to internal (Apps target does not use them; all tests use `@testable import`). `AlbumHeaderPlan.titleWidth` instance property is still used by the compact header and kept.

## Build and test commands of record (run on clean commit `db6ebe7`)

| Command | Result | Log |
|---|---|---|
| `swift build` | exit 0 | `logs/swift-build.log` |
| `swift test` | exit 0 — **Executed 628 tests, with 3 tests skipped and 0 failures** (37.26s) | `logs/swift-test.log` |
| `xcodegen generate` | exit 0 (no tracked `project.pbxproj` diff) | `logs/xcodegen.log` |
| `xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS -destination 'platform=macOS' -derivedDataPath <fresh tmp dir> build` | exit 0 — **BUILD SUCCEEDED** on fresh DerivedData; DerivedData removed after run | `logs/app-build.log` |

Two temporary DerivedData directories (`reborn-dd-album102-r2` used for native testing and `reborn-dd-album102-r2-fresh` for the clean-commit build) were both deleted after verification.

## Red / green / mutation evidence (`db6ebe7` round, all new)

Machine-readable index: `logs/red-green-mutation-summary.json`.

- **TDD compile red before implementation** (`logs/tdd-red-preimplementation.log`): new tests for `playlistButtonWidth`, `secondaryFontSize`, `standaloneEditionFullText`, `inlineEditionFullText` and rendered-font `actionRowWidth` were added to `AlbumDetailHeaderPlanTests` first; `swift test --filter AlbumDetailHeaderPlanTests` exited **1** with missing-member compile errors on the pre-implementation `215e4b3` tree.
- **Three behavioral mutations on implemented code**, each run against `swift test --filter AlbumDetailHeaderPlanTests` (all exited **1**), then restored byte-identically (source SHA-256 verified after each restore):
  1. Compact `actionHeight` at width ≥1280 forced back to `44` (width-based regression): exit 1, **9** assertion-failure lines — `logs/mutation-wide-short-action-height-44-red.log`.
  2. `actionRowWidth` secondary font size reverted to `windowWidth < 1280 ? 19 : 21` (mismatch with rendered 19 pt secondary words at 36 pt height): exit 1, **4** assertion-failure lines — `logs/mutation-action-row-width-font-by-width-red.log`.
  3. `standaloneEditionFullText` mutated to return lowercased text instead of original-case `fullEdition`: exit 1, **2** assertion-failure lines — `logs/mutation-edition-fulltext-lowercased-red.log`.
- **Green**: focused 5-class suite passed 62/62 (`logs/tdd-green-focused.log`), post-restore `AlbumDetailHeaderPlanTests` passed (`logs/mutation-restore-green.log`), full `swift test` passed 628/628 with 3 skipped (`logs/swift-test.log`).

## Isolation and background native verification

- All native runs used the fictional isolated Debug Demo library (`REBORN_ZUNE_DEBUG_DEMO_LIBRARY=1`), with `REBORN_ZUNE_DEBUG_STORE` inside `~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/album102-r2-verify/` (removed after the run) and `REBORN_ZUNE_DEBUG_LIBRARY_FOLDER` pointed at an empty temp folder. Personal music and permissions were never touched.
- Strictly serial execution: **at most one `Reborn Zune` instance alive at a time**, launched directly from the built `.app` binary without LaunchServices copies or `--restore-window`, and never calling `activate()`. `frontmostPid` stayed `32555` (`com.stablyai.orca`, the pre-existing owner app) on every launch, capture and click attempt; `restoredFrontmost` was `false` for all launches. All three instances were closed cleanly and `pgrep -f <app binary>` was empty at each close and at script end (`lifecycleAllOk: true` in `logs/native-summary.json`).
- Screenshots were captured window-only with `screencapture -x -o -l <cgWindowID>` and normalized with `sips` from 2x Retina pixels to exact window point dimensions. Every PNG in the final set was opened and inspected visually, and `png-sha256.txt` verifies **19 distinct SHA-256 hashes** (0 duplicates).

### AX coordinate convention (measured on `db6ebe7`)

- Buttons with focus ring clearance (`album-play-button`, `album-shuffle-button`, `album-add-queue-button`, `album-artist-button`, `detail-back-button`) and track rows report an AX frame expanded by 3 pt on each side. Their inner target frame is `(x + 3, y + 3, w - 6, h - 6)`.
- **`album-add-to-playlist-button` has an exact AX frame with no halo** (e.g. raw `y=312, h=36, w=100` at `1440×700`). Earlier prose treated it alongside halo buttons; scripts now compare it via raw frame and compute `inner` on the other buttons.
- `album-title` (`AXUnknown`, `children: .ignore` on lines) AX height includes font bounding-box leading (67 pt AX height for a 56 pt font whose plan line box is 51 pt). It is therefore not used as a glyph-ink / line-box bottom measurement; line-box budget is asserted in unit tests and visual spacing is inspected on the PNGs.

## Status summary (passed / unverified / failed / reused / invalidated)

| Category | Count / scope | Where recorded |
|---|---|---|
| **Passed on `db6ebe7` (new native checks)** | **7**: `1440×700` action plan check, 1279/1280 × 799/800 action boundary check, 32-state `999/1000` sweep check, and 4 edition AX checks (omitted `900×600`, standalone `900×640`, inline `1180×640`, wide standalone `1440×900`). Total current-commit product checks = 8 (7 passed, 1 unverified) | `logs/native-summary.json` (`checks` with `status: "passed"`), `native-run.log` |
| **Unverified on `db6ebe7` (new native attempt)** | **1**: pure row-body background click selects target row without playback request increase. Tool returned `ok: true` twice, but AX read-back showed `selectedAfter: []` both times and playback also unchanged. Not claimed as passed. | `logs/row-body-click.json`, `native-summary.json` (`status: "unverified"`) |
| **Failed on `db6ebe7`** | **0** | `logs/native-summary.json` (`failedChecks: 0`) |
| **Unverified native surfaces (carried over, unit-tested only)** | Right-click `.contextMenu` opened natively; physical/synthetic keyboard `Shift+F10`, menu arrow traversal, `Return`-on-row and Esc menu focus restore in a non-key background window. Code paths unchanged and unit-tested. | `native-summary.json` (`unverifiedNativeItems`), section below |
| **Reused passed checks from `a74eac3` (`215e4b3`)** | Options menu items / duration fixed / AXCancel focus return; missing-track menu disabling; three-size Artist return focus/scroll restoration; 5-width Album/Artist nav parity; 14-size multi-disc sweep. Code paths governing these were untouched by `a74eac3 → db6ebe7`; underlying JSON files are byte-identical to `215e4b3`. | `native-summary.json` (`reusedEvidence`), reused log table below |
| **Invalidated historical result (not counted)** | Prior `a74eac3` `"row container click applies selected trait and stays on album"` (`ok: true` inside `42/42`, `allPassed: true`) | `logs/prior-round-a74eac3/` (archived raw + `README.md`), `native-summary.json` (`supersededInvalidChecks`) |

## New and re-captured screenshots on product commit `db6ebe7` (5 PNGs, all visually inspected)

| File | Size | What I saw and measured geometry |
|---|---|---|
| `album-compact-wide-1440x700.png` | 1440×700 | **Compact wide-short** (height < 800, width ≥1280). Pivot inner top 48, back inner `120..148` (`T=148`), `B=200`. Cover 144 at `(56,204)` bottom `348`. Single-line 64 pt title with stats (`2024, 11 tracks, 42:18`) stacked above the action row. Action buttons all inner `y=312, h=36`, bottom `348`: `play album` pink pill inner `x=224, w=96.5` (raw `(221,309) 102.5×42`), `shuffle` inner `x=338.5, w=45`, `add to queue` inner `x=401.5, w=84.5`, `add to playlist` exact raw frame **`(504,312) 100×36`** (width 100, height 36 — the reported bug fixed). Artist inner x = `224` = right column x. Five complete 56 pt rows from first inner top `348` to fifth inner bottom `628` = mini player top (`700−72`). No button/row overlap, all four labels complete, mini player idle (`—`, `0:00`). Recorded in `logs/action-plan-geometry.json`. |
| `album-compact-wide-1280x799.png` | 1280×799 | Compact at width `1280`, height `799` (below 800). Gutter 56, Pivot inner top 48, back inner `120..148` (`T=148`), `B=299`, cover 144 at `(56,303)` bottom `447`. Stacked stats row (`2024, 11 tracks, 42:18`). Action buttons inner `y=411, h=36`, bottom `447`; playlist exact raw `(504,411) 100×36`; `play album` inner `x=224`. First inner row top `447`, fifth inner bottom `727` = mini player top (`799−72`). Five complete rows, no overlap. Recorded in `logs/action-plan-boundaries.json`. |
| `album-compact-1000x600.png` | 1000×600 | `T=148`, `B=100`, cover **100** at `(40,148)` bottom `248`, right column x `164` (measured artist inner x `164` = expected). Stats hidden; `Wayne Holloway` and all four action labels complete on the bottom row (`y=212..248`; playlist raw `(860,212) 100×36`, play inner `y=212, h=36`). First inner row top `248`, fifth inner bottom `528` = mini player top. Five complete rows, visible title glyph ink cleanly above the bottom row. |
| `album-edition-inline.png` | 1180×640 | Compact with `B = 140 < 168` and short-enough right-column budget for inline edition: two-line 48 pt title, bottom row `artist — inline edition — four actions`. Inline text `deluxe edition · 2024 remaster` is rendered whole (no fragment, no `·` separator added between artist and edition), AX frame `(503.5,258) 206.5×24` (bottom `282` < first inner row top `288`), 13 pt clear of artist AX right edge `490.5` and well left of `add to playlist` at `x=1040`. Artist tail visually ellipsizes (`Marisol Vega & The Night Shift Or…`) with full `Marisol Vega & The Night Shift Orchestra` in `AXHelp` and accessible text; all four action labels complete. AX read-back: `album-inline-edition` (`AXStaticText`) has `AXHelp` and accessible text/`AXValue` both equal to original mixed-case **`Deluxe Edition · 2024 Remaster`**, `album-title` name/help equal to the full raw title, and no `album-standalone-edition`. Recorded in `logs/edition-accessibility.json` (`inline-1180x640`). |
| `album-edition-standalone-900x640.png` | 900×640 | Re-captured on `db6ebe7` (replaces prior PNG). `B = 168` forces standalone placement. Standalone `deluxe edition · 2024 remaster` (20/24, 8 top gap) between the 48 pt two-line title and bottom row; cover 144 bottom-aligned at first inner row top `288`; five complete rows `288..568` above mini player at `568`. It is now its **own `AXStaticText` element** `album-standalone-edition` (frame `y=214, h=24`, below `album-title` bottom `213.5`) with `AXHelp` and accessible text/`AXValue` both equal to original-case **`Deluxe Edition · 2024 Remaster`** (visual lowercase unchanged), while `album-title` has full original title in name and help and `album-inline-edition` is absent. |

## Reused screenshots (byte-identical to `215e4b3` / product `a74eac3`, all 14 hashes verified)

These 14 PNGs were not re-captured because their visual layout code paths were unchanged (`AlbumHeroTitle` visual line fonts/sizes/frames unchanged — only AX grouping and `.help`/label source changed; compact `actionHeight` was already 36 at widths <1280; non-compact action heights unchanged). Each was visually inspected in the prior round; hashes match `215e4b3`'s `png-sha256.txt` and are all distinct from the 5 new/re-captured files.

- **Four 900×600 baselines** (coordinate JSONs `logs/single-frames.json`, `long-en-frames.json`, `cjk-frames.json`, `multi-disc-frames.json` are likewise byte-identical reused files):
  - `album-single-900.png` — single-line 64 pt `long island city`, stats hidden, `Wayne Holloway` + all four complete action labels on bottom row. Cover `(32,120) 128×128`, right column inner x `184`, playlist `y=212, h=36` (bottom `248`), first inner row top `248`, fifth inner bottom `528` = mini player top. Back inner `92..120`, Pivot inner top `36`. Row 03 hover options visible with fixed duration `3:51`.
  - `album-long-en-900.png` — two-line **44 pt** (line height 40) long Latin title. Edition omitted whole because `B=128 < 168` and inline cannot fit; no truncated `deluxe…` fragment or orphan separator. Artist tail ellipsized with full name in help, four action labels complete. `album-title` help = `The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]`. Cover `(32,120)128`, rows `248..528`. On `db6ebe7` `logs/edition-accessibility.json` additionally re-confirmed `album-title` full name/help and absence of standalone/inline edition AX elements at this exact state.
  - `album-cjk-900.png` — two-line **36 pt** CJK title (line height 39, fits `B−48=80` with ≥12 pt bottom-row gap). Full `青木 澄与海边室内乐团` untruncated beside four complete actions. Cover `(32,120)128`, rows `248..528`.
  - `album-multi-disc-900.png` — multi-disc fixture at 900×600: five cross-disc songs complete `248..528` with existing inline boundary numbers (`D1.1`, `D2.1`), cover `(32,120)128`.
- `album-missing-900.png` — missing track `After Hours` dimmed with `MISSING` tag, selected pink left bar, duration fixed; menu read-back in reused `logs/missing-track-menu.json` confirms `Play Now` / `Play Next` / `Add to Queue` `enabled=false` and no `Remove from Playlist`.
- `album-1100.png` — 1100×700 compact (`T=148`, `B=200`), cover 144 at `(40,204)` bottom `348`, action row `312..348`, fifth inner bottom `628` = mini player top, stacked stats kept (`B` fits single-line with stats). Recorded in reused `logs/header-geometry.json` key `album-1100` (geometry unchanged on `db6ebe7`).
- `album-1440.png` — 1440×900 non-compact wide matching board `3.3`: Pivot top 48 / height 104, back inner `120..148`, cover 288 at `(56,168)`, single-line 132 pt title, artist+stats row, 44 pt action targets with 21 pt secondary labels, playlist width 110 (verified unchanged on `db6ebe7` at non-compact `1280×800` / `1440×800` in `logs/action-plan-boundaries.json`), first inner row top `484`, six complete rows above mini player.
- `album-long-en-1440.png` — 1440×900 long English with edition matching board `3.3b`: cover 288 at `(56,168)`, two-line 80 pt title, standalone 24/32 edition at 12 top gap, full artist + stats, 44 pt actions, first inner row top `484`. On `db6ebe7` the standalone subtitle's individual AX element was re-verified at 1440×900 (`logs/edition-accessibility.json` key `standalone-1440x900`).
- `artist-900.png`, `artist-1100.png` — same-width Artist pages (Artist row metrics untouched); nav parity with Album recorded in reused `logs/nav-parity.json` (5 widths `ok: true`).
- `playlist-1100.png` — populated Playlist at 1100×700 sharing fixed Pivot/back positions; Playlist row layout untouched.
- `scroll-focus-900.png`, `scroll-focus-1100.png`, `scroll-focus-1440.png` — clean visuals (captured after dismissing the non-audible Demo playback toast for pixels only) corresponding to the three-size Artist return states whose AX focus/scroll assertions were made before toast dismissal. Details in the reused focus section below.

## Width / height boundary verification on `db6ebe7`

### Plan-driven action button boundaries (`logs/action-plan-boundaries.json`, new)

Seven sizes checked via AX resize + settle + fresh AX read-back on `db6ebe7` (plus `1440×700` recorded in `action-plan-geometry.json`). At every state: back inner bottom `148` (all widths ≥1000 here), Pivot inner top `48`, buttons horizontally in one row, action row bottom ≤ first row inner top (zero overlap with track rows), all four labels complete:

| Size | Mode (`isCompact`) | Measured action target height | Measured playlist width | Playlist inner y / h | First row inner top | Result |
|---|---:|---:|---:|---|---:|---|
| `1279×799` | compact (`h<800`) | 36 | 100 | `411 / 36` | 447 | pass |
| `1280×799` | compact (`h<800`) | 36 | 100 | `411 / 36` | 447 | pass |
| `1440×799` | compact (`h<800`) | 36 | 100 | `411 / 36` | 447 | pass |
| `1279×800` | non-compact (`h≥800, w≥1000`) | 36 | 100 | `420 / 36` | 484 | pass |
| `1280×800` | non-compact | 44 | 110 | `412 / 44` | 484 | pass |
| `1440×800` | non-compact | 44 | 110 | `412 / 44` | 484 | pass |
| `1440×700` | compact (`h<800`) | 36 | 100 | `312 / 36` | 348 | pass |

Non-compact `1279×800` intentionally keeps its original 36 pt target / 100 playlist button; non-compact `1280×800` and above keep 44 / 110. Compact wide-short states all use 36 / 100 / 19.

### 32-state `999/1000` critical sweep (`logs/boundary-geometry.json`, replaced on `db6ebe7`)

Swept widths are exactly **`999` and `1000`** (32 states = `999/1000` × `{600, 615, 616, 617, 639, 640, 641, 643, 644, 645, 667, 668, 669, 799, 800, 801}`). All **32** pass with zero errors and scrollbar at top. Recorded per state: `cover`, all four action raw and inner frames, `measuredArtistInnerX`, `expectedRightColumnX`, first row inner top, fifth row inner bottom and nav metrics.

- Compact states: Pivot inner top `36` at width 999 (`48` at 1000), back inner `92..120` (`T=120`) at width 999 (`120..148`, `T=148` at width 1000), cover `min(144, B)` bottom-aligned at `T+B`, playlist inner `y = T+B−36, h = 36` and raw `h = 36, w = 100`, first inner row top `T+B = H−352`, fifth inner bottom `H−72` (five complete 56 pt rows above mini player), row inner x = gutter (`32` at 999, `40` at 1000).
- **Artist inner x**: the prior `a74eac3` sweep JSON stored only `expected.rightColumnX` (artist inner x had been asserted at runtime within 1.5 pt but not written to the JSON, so prior prose cited an expectation only). This round's `boundary-geometry.json` stores `measuredArtistInnerX` (`artist AX x + 3`), and **`measuredArtistInnerX == expectedRightColumnX` exactly (within 0.05 pt) in all 32 states** (e.g. `199` at `999×615`, `200` at `999×616`, `164` at `1000×600`, `208` at `1000×668`, and non-compact `360` at `1000×800`).
- Exact measured threshold points (from `boundary-geometry.json`):
  - Narrow sweep points are at **width 999** (not 900): `999×615` → cover `143` at `(32,120)`; `999×616` → cover `144` at `(32,120)` (`B=144`).
  - Narrow `B = 168` threshold (sweep points at width 999): `999×639` → `B=167`, cover y `143`; `999×640` → `B=168`, cover 144 at `y=144` (action row `252..288`, first row top `288`, fifth bottom `568`). `900×640` (also `B=168`) is a **separate screenshot** (`album-edition-standalone-900x640.png` above), not a narrow-sweep point.
  - Width 1000 cover-144 threshold: `1000×643` → cover `143` (`y=148`); `1000×644` → cover `144` (`y=148`).
  - Width 1000 `B = 168` threshold: `1000×667` → `B=167`, cover y `171`; `1000×668` → `B=168`, **cover 144 at `y = 172`** (bottom `316`), **back bottom `T = 148`** (back inner `120..148`), action row `280..316`, first row inner top `316`, fifth inner bottom `596` (`= H−72`).
  - Height 800 boundary: `999×799` compact (`cover 144`, back bottom 120) vs `999×800` still compact (`width < 1000`, `cover 144`, back bottom 120) and `1000×800` non-compact (`cover 288` at `(40,168)`, back bottom 148, action row `420..464` height 44, first row top `484` — non-compact wide preserves its original layout and does not reserve only 5 rows at 800 pt height).
  - `1000×600`: cover `100` at `(40,148)` (`T=148`, back bottom 148).

## Multi-disc, menus and three-size return focus (reused from `a74eac3` where marked)

### Multi-disc across boundaries (reused `logs/multi-disc-boundaries.json`, byte-identical to `215e4b3`)

14 native sizes (`999/1000` × `600, 615, 616, 640, 644, 668, 800`) — these are the actual sizes present in the JSON. Disc numbering and row-height code (`showsStandaloneDiscHeading`, `inlineDiscNumber`, 56 pt rows) was not modified by `a74eac3 → db6ebe7`:

- All **13 compact** states (`width < 1000` or `height < 800`, including `999×800` and **`1000×668`**) show the exact first five cross-disc track IDs (`stress-english-01..05`, D1 then D2) in five complete 56 pt rows ending at `H − 72`, with inline `D1.1` / `D2.1` boundary numbers and no standalone disc-heading rows. Specifically the stored `1000×668` entry has `ok: true`, `firstFiveIds` = `stress-english-01..05`, `firstFiveInnerFrames` `316..372 … 540..596` (first row `316`, fifth bottom `596` = `668−72`), inline labels `["D1.1", "D2.1"]`, cover expected `y=172` (back bottom `T=148`). (`1000×799` is a point of the 32-state layout sweep, not of this multi-disc sweep.)
- The one non-compact state `1000×800` intentionally preserves the wide layout per "其他宽版保持" (cover 288, standalone disc headings enabled, no inline `D#.#` numbering, back bottom 148); with standalone disc headings inserted its 5th song is not guaranteed inside the 5-row reserve and was not asserted to be.

### Menus and missing tracks (reused `logs/options-menu-900.json` and `logs/missing-track-menu.json`)

- `options` menu opened by real background left click after selection: `Play Now`, `Play Next`, `Add to Queue`, `Add to Playlist`, `Go to Artist` (`Remove from Playlist` absent). Duration `x` unchanged (`835.5`) before selection, after selection and with menu open. Closed via AX `AXCancel`; AX read-back confirmed 0 open menus and AX focus restored to `album-song-options-a01-02`.
- `ResonantTrackRow.swift` was untouched between `a74eac3` and `db6ebe7`; `options` and `.contextMenu` both render the same `collectionMenuEntries` array (`ResonantTrackRow.swift:397, 579–590`). Right-click `.contextMenu` itself was still **not** natively opened in background (see limits).
- Missing track (`a01-03`, visually in reused `album-missing-900.png`): `Play Now`, `Play Next` and `Add to Queue` have `enabled=false`, `Add to Playlist` and `Go to Artist` `enabled=true`, no `Remove from Playlist`.

### Three spec sizes: return from Artist restores row, focus and scroll (reused 6 `focus-*` JSONs)

Reused from `a74eac3` (navigation stack, focus persistence/restoration and `ScrollPosition` code untouched by this round). All values asserted via AX before dismissing the Demo playback toast:

| Size | Target row | Restored focus identifier | Scroll bar value before → returned | Visible row frames match |
|---|---|---|---|---|
| 900×600 | `album-track-a01-04` | `album-song-options-a01-04` | `0.4166666666666667` → `0.4166666666666667` | yes (exact) |
| 1100×700 | `album-track-a01-07` | `album-song-options-a01-07` | `0.4166666666666667` → `0.4166666666666667` | yes (exact) |
| 1440×900 | `album-track-a01-01` | `album-song-options-a01-01` | `0.5357142857142857` → `0.5357142857142857` | yes (exact) |

Path was options menu on target row → `Go to Artist` (`AXPress`) → `Back` (`detail-back-button` `AXPress`), with the `options` control of the target row focused after return (`scroll-focus-{900,1100,1440}.png` captured after dismissing the non-audible Demo toast for clean pixels; scroll re-read unchanged). Album row counts were never replaced with Artist row counts.

## Edition accessibility and mixed-case verification (new on `db6ebe7`)

Unit tests (`AlbumDetailHeaderPlanTests.testEditionAccessibilityFullTextPreservesOriginalMixedCase`) cover a mixed-case title `Night Signal (Live At Red Rocks) [Remastered 2024]` at standalone (`900×640`, `1440×900`), inline (`Live Mix` at `900×622`) and omitted (`900×600`) placements, asserting `standaloneEditionFullText` / `inlineEditionFullText` equal `Live At Red Rocks · Remastered 2024` / `Live Mix` (original case) while visual display is lowercase for Latin and `accessibilityTitle` is always the full raw title.

Native AX read-back on `db6ebe7` (`logs/edition-accessibility.json`, accessible name read from `AXLabel`/`AXDescription`/`AXTitle`/`AXValue` as exposed by AppKit — recorded verbatim in the JSON as `text`/`value` — and help from `AXHelp`):

| State (size) | `album-title` name / help | Standalone / inline element | Element accessible name / `value` and `help` | Separately readable? |
|---|---|---|---|---|
| Omitted `900×600` | both = full raw `The Unbearable Lightness of Being Awake at 4 A.M. (Deluxe Edition) [2024 Remaster]` | none (both identifiers absent) | n/a | Full original-case description kept on title |
| Standalone `900×640` (`B=168`) | both = full raw title | `album-standalone-edition` (`AXStaticText`), `y=214` below title bottom `213.5` | both = **`Deluxe Edition · 2024 Remaster`** (original `D`, `E`, `R`, `R`) | **Yes** (parent no longer merges it) |
| Inline `1180×640` (`B=140`) | both = full raw title | `album-inline-edition` (`AXStaticText`), `x=503.5` | both = **`Deluxe Edition · 2024 Remaster`** | **Yes** |
| Wide standalone `1440×900` | both = full raw title (help verified) | `album-standalone-edition` | both = **`Deluxe Edition · 2024 Remaster`** | **Yes** |

## Row-body click selection: prior invalid pass and this round's background attempt

- **Why the prior result is invalid**: at `a74eac3`, `row container click applies selected trait and stays on album` clicked a row container by Orca element index. The container center landed on `collectionTitleButton` (`collectionTitleButton` spans `maxWidth: .infinity`, `ResonantTrackRow.swift:444`). The app followed title-click semantics and requested playback: focus became `album-track-title-a01-02` and the mini player changed from `—` to `Cadence` (placeholder `/dev/null/demo/...` media then produced the non-audible playback error toast). Selection occurred only alongside title-triggered playback, so it never verified "row-body click selects without playing". The prior run still recorded `ok: true` and summarized `42/42` (`allPassed: true`). Both original files are kept byte-identical in `logs/prior-round-a74eac3/` with a README marking them invalid; current `native-summary.json` does **not** report 42/42.
- **This round's pure row-body background attempt on `db6ebe7`** (`logs/row-body-click.json`):
  - Fresh isolated instance at `900×600`, zero prior playback, initial selected rows `[]`.
  - Target row 02 (`album-track-a01-02`): inner row frame `x=32..868, y=304..360` (`h=56`). Chosen window-local point **`(66, 332)`** sits in the 12 pt HStack gap after the 28 pt number column (`x=60..72`). Verified programmatically before clicking that the point is inside **no** AXButton frame (`buttonsContainingPoint: []`) and outside the title button AX frame (`x=72..720, y=319..345`). Physical cursor was not warped (`CGEvent.postToPid` / background delivery).
  - Strategy 1 — `axhelper left-click-at` (`CGEvent` left down/up posted directly to target pid): tool returned `{"ok": true}`; 0.8 s later AX read-back showed `selectedAfter: []`, focus still `pivot-home`, mini player bottom bar unchanged (transport still `Play`, title still `—`, position `0:00`), `playbackUnchanged: true`, no playback error toast.
  - Strategy 2 — Orca `computer click --app pid:<pid> --x 66 --y 332` (background window-coordinate click, no `--restore-window`): tool returned `ok: true` (`delivery: background`); read-back again showed `selectedAfter: []`, `playbackUnchanged: true`, focus still `pivot-home`, no error toast.
  - Per `CODING_STANDARDS.md` retry limits we stopped after two materially distinct background strategies. Because selection did not change and we did not confirm mouse-up delivery to the SwiftUI row tap gesture on a non-key window (and foreground activation / physical input was forbidden), the result is honestly **`unverified`** — not passed, and not reported as a product defect either. Notably **playback request count did not increase** in either attempt (playback stayed idle). Row click selection and modifier batch semantics remain covered by passing unit tests (`Wave2TrackInteractionTests`, `BrowseDetailSpecAlignmentTests`, `ResonantButtonKeyboardTests`, all green in the 628-test `swift test`).

## Old vs new evidence map (do not mix)

- **New on product commit `db6ebe7`**:
  - PNGs: `album-compact-wide-1440x700.png`, `album-compact-wide-1280x799.png`, `album-compact-1000x600.png`, `album-edition-inline.png`, plus `album-edition-standalone-900x640.png` re-captured on `db6ebe7` (5 files).
  - Logs in `logs/`: `native-summary.json`, `native-run.log`, `boundary-geometry.json`, `action-plan-geometry.json`, `action-plan-boundaries.json`, `edition-accessibility.json`, `row-body-click.json`, all build/test logs (`swift-build.log`, `swift-test.log`, `xcodegen.log`, `app-build.log`), all TDD/mutation logs (`tdd-red-preimplementation.log`, `tdd-green-focused.log`, `mutation-*.log`, `red-green-mutation-summary.json`).
- **Reused byte-identical from `215e4b3` (product `a74eac3`)** — 14 PNGs listed above, and 15 reused JSON files: `header-geometry.json` (geometry entries unchanged), `single-frames.json`, `long-en-frames.json`, `cjk-frames.json`, `multi-disc-frames.json`, `multi-disc-boundaries.json`, `nav-parity.json`, `options-menu-900.json`, `missing-track-menu.json`, and the six `focus-{900,1100,1440}-{before,returned}.json`. Verified programmatically to be byte-for-byte identical to their `215e4b3` blobs and listed in `logs/evidence-provenance.json`.
- **Historical archives (provenance only, never current evidence)**:
  - `logs/prior-round-a74eac3/` — unmodified copies from `215e4b3` of all 13 top-level log files that were overwritten or removed this round, with its own `README.md` explicitly invalidating `native-summary.json` / `native-run.log`'s row-click pass and `42/42` claim.
  - `logs/prior-round/` — the same 19 baseline log files from `ea015e7` (compressed album nav era: Pivot top 28 / height 72, back around y 104, cover 144 at 900×600) left unmodified from earlier rounds.

## Entity and tool limits (explicit)

- **Synthetic background input vs physical input**: native input on `db6ebe7` used window AX `AXSize` resize, AX `AXPress` (none required for this round's assertions), `CGEvent` mouse down/up posted via `postToPid`, and Orca background coordinate click. Physical mouse and keyboard hardware input were **not** exercised.
- **Background row-body click not delivered to selection**: confirmed by the two strategies above. Because making our isolated window key/active was forbidden (it would steal owner focus), SwiftUI's row `TapGesture` did not fire in a non-key window for either posted mouse events or Orca background coordinate clicks. Selection without playback is therefore **unverified natively in background** and verified by unit tests only.
- **Right-click and keyboard menu events in background not natively delivered**: macOS routes `Shift+F10` (guarded in `AlbumTextMenuKeyMonitor` by `event.window == view.window`) and context-menu keyboard handling through the key window. Right-click `.contextMenu` itself, physical/synthetic `Shift+F10`, arrow-key menu traversal, Return-on-row, Esc menu dismissal and menu focus restoration were **not** re-exercised natively; they remain covered by passing unit tests and the shared `collectionMenuEntries` code path (plus the reused passing `options` menu and `AXCancel` focus restoration evidence from `a74eac3`).
- **Audible output**: none. Demo track URLs point to `/dev/null/demo/<id>` placeholder paths, so actual audio playback cannot be verified; the prior round's title hit observed a playback *request* and its error banner, not sound. `Add to Queue` / `Add to Playlist` non-interruption and `Play Next` behavior were not modified in this round and are covered by passing unit tests.
- **Artist truncation vs full-field edition**: long artist names ellipsize at the tail in narrow columns (visually confirmed on inline `1180×640` and standalone `900×640`) with full untruncated artist in `AXHelp` and accessible text. Edition fields are never fragment-truncated: shown whole (standalone or inline) or omitted whole, with original-case full edition field in each shown edition element's `AXHelp` and accessible name/label and full raw title in `album-title` `AXHelp` and accessible name. Inline native fixture used `1180×640` (`B=140`); widths <1000 with this long artist name do not fit inline edition width and intentionally omit edition whole.
