# Mini player verification

The [build and test run](https://github.com/jasonwun/Reborn-Zune-Apple/actions/runs/50179591849) for e1a72f6 produced the following output. The project filename is shown without the runner directory.

~~~text
Created project at RebornZune.xcodeproj
Build complete! (62.87s)
Build complete! (27.55s)
Executed 532 tests, with 3 tests skipped and 0 failures (0 unexpected) in 52.703 (52.843) seconds
Executed 532 tests, with 3 tests skipped and 0 failures (0 unexpected) in 52.703 (52.851) seconds
** BUILD SUCCEEDED **
~~~

## Native screenshots

These captures span several revisions. Earlier focus and layout states document the changes. The mini-player-focus group shows the corrected outline. The full artist name appeared below the truncated line as recorded in [the tooltip transcript](pr94-mini-player-review/900-artist-tooltip.txt). The original crop included another window and was excluded.

| Capture | Visual observation |
| --- | --- |
| [pr94-explicit-seek/mini-ax5.png](pr94-explicit-seek/mini-ax5.png) | Elapsed and bubble both show 0:05 near the left edge. |
| [pr94-explicit-seek/mini-global30.png](pr94-explicit-seek/mini-global30.png) | The mini bar shows 0:30 above and beside the thumb. |
| [pr94-explicit-seek/now-arrow-resize.png](pr94-explicit-seek/now-arrow-resize.png) | The resized Now Playing bar shows 30:52 inside a white focus outline. |
| [pr94-explicit-seek/now-ax5.png](pr94-explicit-seek/now-ax5.png) | The full player shows 0:05 with the thumb near the start. |
| [pr94-explicit-seek/now-global30.png](pr94-explicit-seek/now-global30.png) | The full player shows 0:30 in the bubble and elapsed label. |
| [pr94-explicit-seek/now-hover-only.png](pr94-explicit-seek/now-hover-only.png) | The pointer previews 42:22 to the right of the 30:42 position. |
| [pr94-explicit-seek/now-normal-release.png](pr94-explicit-seek/now-normal-release.png) | The bubble and elapsed label agree at 30:42 near halfway. |
| [pr94-explicit-seek/now-right-back.png](pr94-explicit-seek/now-right-back.png) | The bubble reads 1:00:46 near the right edge with 15 seconds remaining. |
| [pr94-mini-player-focus/1100-focus-bottom.png](pr94-mini-player-focus/1100-focus-bottom.png) | The white outline leaves the pink fill and white thumb visible. |
| [pr94-mini-player-focus/1100-focus-full.png](pr94-mini-player-focus/1100-focus-full.png) | The focused bar reads 1:11 with a pause button below. |
| [pr94-mini-player-focus/1100-now-playing.png](pr94-mini-player-focus/1100-now-playing.png) | The full player shows 0:42 with a thin pink fill and play button. |
| [pr94-mini-player-focus/1100-pointer-bottom.png](pr94-mini-player-focus/1100-pointer-bottom.png) | The handle appears at 0:41 without a focus outline. |
| [pr94-mini-player-focus/1100-pointer-full.png](pr94-mini-player-focus/1100-pointer-full.png) | The 0:41 bubble sits above the thumb while the pause icon is visible. |
| [pr94-mini-player-focus/1100-run4-after-release.png](pr94-mini-player-focus/1100-run4-after-release.png) | After release the bubble and elapsed label show 0:03 with pause visible. |
| [pr94-mini-player-focus/1100-stable-bottom.png](pr94-mini-player-focus/1100-stable-bottom.png) | The paused strip shows 0:42 with clear space behind the previous button. |
| [pr94-mini-player-focus/1100-stable-full.png](pr94-mini-player-focus/1100-stable-full.png) | The paused window shows 0:42 under the album panel with no overlapping digits. |
| [pr94-mini-player-layout/1100-bottom.png](pr94-mini-player-layout/1100-bottom.png) | The zero position and hour duration flank the track. A faint mark behind the transport is absent in the later stable crop. |
| [pr94-mini-player-layout/1100-resting.png](pr94-mini-player-layout/1100-resting.png) | The wider track fits between the truncated metadata and volume controls. |
| [pr94-mini-player-layout/1440-bottom.png](pr94-mini-player-layout/1440-bottom.png) | The cover and two metadata lines fit left of the empty bar. |
| [pr94-mini-player-layout/1440-resting.png](pr94-mini-player-layout/1440-resting.png) | The preview reads 15:15 while elapsed remains zero. |
| [pr94-mini-player-layout/900-bottom.png](pr94-mini-player-layout/900-bottom.png) | The compact bar fits an hour duration beside the volume and queue controls. |
| [pr94-mini-player-layout/900-drag-cancel.png](pr94-mini-player-layout/900-drag-cancel.png) | The cancelled drag shows 45:45 near three quarters. |
| [pr94-mini-player-layout/900-drag-preview.png](pr94-mini-player-layout/900-drag-preview.png) | The drag preview shows 15:15 near one quarter. |
| [pr94-mini-player-layout/900-focus-bottom.png](pr94-mini-player-layout/900-focus-bottom.png) | The early white outline overlaps the fill. See the corrected focus crop above. |
| [pr94-mini-player-layout/900-focus.png](pr94-mini-player-layout/900-focus.png) | The early focused window shows 30:30 and the old overlapping outline. |
| [pr94-mini-player-layout/900-legacy-pan.png](pr94-mini-player-layout/900-legacy-pan.png) | The blue Slow Year panel is visible above an empty mini track. |
| [pr94-mini-player-layout/900-now-playing.png](pr94-mini-player-layout/900-now-playing.png) | The compact full player shows a half-filled track and separate transport row. |
| [pr94-mini-player-layout/900-resting.png](pr94-mini-player-layout/900-resting.png) | The compact home window shows truncated metadata and an empty track. |
| [pr94-mini-player-review/900-first-arrow.png](pr94-mini-player-review/900-first-arrow.png) | The first arrow moves elapsed to 30:35 with the earlier thin focus treatment. |
| [pr94-mini-player-review/900-now-playing.png](pr94-mini-player-review/900-now-playing.png) | The green full player shows 0:05 near the start. |
| [pr94-mini-player-review/900-pointer.png](pr94-mini-player-review/900-pointer.png) | The pointer state shows 30:30 and a white handle without a ring. |
| [pr94-mini-player/1100-long-hour.png](pr94-mini-player/1100-long-hour.png) | The medium width keeps the 1:01:01 duration visible at 45:45. |
| [pr94-mini-player/1440-drag-cancel-fixed.png](pr94-mini-player/1440-drag-cancel-fixed.png) | The cancelled preview returns to 45:45 with play visible. |
| [pr94-mini-player/1440-drag-commit.png](pr94-mini-player/1440-drag-commit.png) | The committed position shows 30:30 at halfway. |
| [pr94-mini-player/1440-drag-preview-fixed.png](pr94-mini-player/1440-drag-preview-fixed.png) | The bubble and thumb sit near one quarter at 15:15. |
| [pr94-mini-player/1440-keyboard-focus.png](pr94-mini-player/1440-keyboard-focus.png) | The wide keyboard state has a white outline at 45:45. |
| [pr94-mini-player/1440-long-hour-zero.png](pr94-mini-player/1440-long-hour-zero.png) | The zero position leaves the long track empty and the hour label visible. |
| [pr94-mini-player/1440-mouse-click.png](pr94-mini-player/1440-mouse-click.png) | The pointer click shows 30:30 without an outline. |
| [pr94-mini-player/900-long-hour.png](pr94-mini-player/900-long-hour.png) | The narrow bar fits both times and the queue icon at 45:45. |
| [pr94-mini-player/900-old-track-pan-settled.png](pr94-mini-player/900-old-track-pan-settled.png) | Slow Year is visible while the mini track stays at halfway. |
| [pr94-mini-player/900-playing-seek.png](pr94-mini-player/900-playing-seek.png) | The pause icon remains visible beneath the 30:30 handle. |
| [pr94-scrubber-tooltip/final-mini-pointer-recovery.png](pr94-scrubber-tooltip/final-mini-pointer-recovery.png) | A 46:04 preview sits to the right of the 30:30 thumb. |
| [pr94-scrubber-tooltip/final-mini-resize-3040.png](pr94-scrubber-tooltip/final-mini-resize-3040.png) | The compact focus outline surrounds the 30:40 position and matching bubble. |
| [pr94-scrubber-tooltip/final-now-pointer-recovery.png](pr94-scrubber-tooltip/final-now-pointer-recovery.png) | The wide player previews 42:22 while elapsed remains 30:40. |
| [pr94-scrubber-tooltip/final-now-resize-3040.png](pr94-scrubber-tooltip/final-now-resize-3040.png) | The wide player bubble returns to 30:40 over the focused thumb. |
| [pr94-scrubber-tooltip/mini-background-click.png](pr94-scrubber-tooltip/mini-background-click.png) | The inactive window still shows zero after the background event. |
| [pr94-scrubber-tooltip/mini-foreground-click.png](pr94-scrubber-tooltip/mini-foreground-click.png) | The active window shows 23:55 at the clicked position. |
| [pr94-scrubber-tooltip/mini-left-keyboard-0025.png](pr94-scrubber-tooltip/mini-left-keyboard-0025.png) | The compact keyboard state shows 0:25 near the left edge. |
| [pr94-scrubber-tooltip/mini-no-resize-3035.png](pr94-scrubber-tooltip/mini-no-resize-3035.png) | The wide mini bar shows matching 30:35 readings. |
| [pr94-scrubber-tooltip/mini-pointer-recovery.png](pr94-scrubber-tooltip/mini-pointer-recovery.png) | The mini bubble previews 46:04 while elapsed remains 30:40. |
| [pr94-scrubber-tooltip/mini-resize-3040.png](pr94-scrubber-tooltip/mini-resize-3040.png) | The resized mini bubble and elapsed label both show 30:40. |
| [pr94-scrubber-tooltip/now-no-resize-3035.png](pr94-scrubber-tooltip/now-no-resize-3035.png) | The narrow full player shows 30:35 over a half-filled focused track. |
| [pr94-scrubber-tooltip/now-pointer-recovery.png](pr94-scrubber-tooltip/now-pointer-recovery.png) | The full player previews 42:22 beyond the 30:40 thumb. |
| [pr94-scrubber-tooltip/now-resize-3040.png](pr94-scrubber-tooltip/now-resize-3040.png) | The wide full player shows matching 30:40 readings. |
