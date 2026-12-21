# Coding Standards

## Build commands of record

Every change must leave these commands exiting 0 (run all that apply to the
change's scope):

```sh
# Generate Xcode project from project.yml
xcodegen generate

# Swift Package (core, runs on the host)
swift build
swift test

# App target (run after xcodegen)
xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS -destination 'platform=macOS' build
```

Run `xcodebuild` commands sequentially when they share DerivedData. For parallel
builds, give each invocation a distinct `-derivedDataPath`; sharing one build
database can fail with `build.db is locked`.

When a change touches `Package.swift`, `project.yml`, deployment targets, or
project-generation inputs, run the final app builds against a fresh temporary
`-derivedDataPath`. An incremental local build is not CI-equivalent: stale
modules can hide target/configuration mismatches. Record the commit SHA being
built, give each build stage its own timeout and status, and remove the temporary
DerivedData after the run.

GitHub Actions `build-and-test` is a required check on `main`. Bind each PR check
to its exact `headRefOid`; a historical green run on the same branch is not
evidence for the current head. A green PR run permits merging but does not
complete the work. After merging, watch the run for the merge commit on `main`
to a terminal state and record its URL and conclusion. If it fails, do not claim
completion: keep the originating issue open, or ask to reopen it if it was
already closed. An issue's closed state alone is never completion evidence.

## Evidence over claims

Every "this works" claim — in a ticket comment, PR body, or review reply — must
be backed by command output actually run: build output, test output, or a
screenshot. "Tests pass" without pasted output is not evidence. No
`--no-verify`, no skipping tests, no stub implementations claimed as complete.

For an intermittent failure, capture the focused red case before editing and
rerun that same case after the fix. Choose repetition counts that expose the
observed failure rate, and report both the red and repeated green runs; one
green run is not evidence of a nondeterministic fix.

When a wall-clock asynchronous test flakes, audit its entire test file or class
for fixed sleeps, unchecked collection indexing after asynchronous work, and
unhandled cancellation. Prefer a shared controlled-time or controlled-sleep
facility over another wall-clock delay. Preserve CI crash reports for signal
failures and collection bounds errors; a green rerun does not explain a crash.

Before a 50,000-track validation run, preflight the same fixture at 50–100
tracks. Verify seed, store, and source paths agree and that a second launch or
scan performs zero metadata extractions. Emit bounded progress markers for
seed, launch, scan, and snapshot phases. This preflight does not replace the
full-scale run.

Keep diagnostics bounded: log counts, cursors, and relevant identifiers rather
than whole collections. Give each iteration of a repeated test loop its own
timeout and fail fast so one hanging run cannot consume the session timeout.
Remove temporary instrumentation and stop spawned test processes before
finishing.

For native keyboard tests, verify the actual focused control before sending
Space or Return. Bound unexpected modal interactions and check both the intended
action and unwanted side effects. See `ResonantButtonKeyboardTests` for the
menu guard. For a stalled CI test, compare timing with a successful run and
collect a bounded reproduction or stack sample. The last buffered log line
alone cannot locate a hang.

## Visual verification for on-screen behavior

Any change that produces or alters on-screen behavior must be verified visually,
not just by green builds and tests:

- Boot the appropriate simulator (`xcrun simctl create` + `boot`) or run the
  macOS app natively.
- Drive native interactions as a read-back loop. An accessibility or synthetic
  input call succeeding is not behavior evidence: read the expected UI state
  after every action, and inspect `unverified`, `suspected_noop`, and timeout
  results before retrying. Refresh accessibility element indexes after each UI
  change rather than reusing stale targets.
- Separate action delivery from observation and evidence collection. After a
  tool error, read the latest UI before retrying because the action may already
  have succeeded. Do not use a compound command that skips state reconciliation
  or evidence collection when an earlier action returns an error.
- Stop retrying a surface after two identical no-op results or after two
  materially different strategies fail. Save the final state and classify the
  blocker as tool capability, environment/unverified, or suspected product
  behavior; escalate instead of repeatedly varying the same input. Restarting a
  shared system service requires explicit user authorization and is not an
  ordinary retry step.
- For hover-only controls and text fields, read the target's `AXPosition`,
  `AXSize`, and window origin to derive window-local coordinates. Confirm the
  hover control or text focus is visible before clicking or typing. Use scaled
  screenshot coordinates only when accessibility geometry is unavailable.
- Capture screenshots of the affected surface:
  - macOS: `screencapture -x output.png` full-screen, or
    `screencapture -x -R x,y,w,h output.png` for a region. Screen Recording
    permission has been granted to the harness terminal, so this works. macOS
    native captures show the actual Metal output; the snapshot harness's
    `ImageRenderer` does NOT, so only use it for layout-only verification.
  - For isolated Sandbox runs, keep `REBORN_ZUNE_DEBUG_STORE` inside
    `~/Library/Containers/dev.yjd.rebornzune.macos/Data/tmp/`. External Store
    paths are not writable without a separate user grant and fall back to
    in-memory persistence, invalidating relaunch verification. Keep only the
    test music folder outside the container and grant it through the app's
    Open Panel.
  - For Dock-menu verification, follow `docs/agents/macos-dock-verification.md`
    to launch an isolated LaunchServices copy and inspect the real menu through
    accessibility.
  - When other apps or system dialogs obscure the target, capture only its
    window with `screencapture -x -l <windowID> output.png`. Obtain the target
    window ID through accessibility tooling, and isolate it rather than
    changing system privacy settings for visual evidence.
- For responsive detail transitions, inspect the whole window at the ticket's
  sizes. For the 1.5 Artist and Playlist details these are 900×600, 1100×700
  and 1440×900 with 4, 4 and 7 complete rows respectively on the agreed
  fixture. Inspect start, intermediate and settled frames for the heading,
  cover and rows. Check short-drag cancellation, reversal and the first input
  after resizing from a verified in-panel point. Distinguish synthetic input,
  physical gestures, playback requests and audible output in the evidence.
- For animated content, capture at least two screenshots separated by enough
  time to expose the animation, and confirm they differ. For longer cycles
  (e.g. the 120 s lighting orbit) use
  `xcrun simctl io <UDID> recordVideo` for ~10 s, then sample frames.
- For every PR screenshot set, visually inspect each PNG and verify unique
  SHA-256 hashes (no duplicate captures or unrendered focus/hover states);
  exercise the 900pt narrow layout and confirm interactive controls are never
  crushed or clipped.
- Save captures under `reports/screenshots/` (or the ticket's own folder) and
  reference them. **Read each captured image yourself** and describe what you
  see — "the tile wall has visible warm wash on the left third drifting toward
  center, no obvious clipping or banding" — not just "screenshot taken".
- Where the spec or ticket lists specific visual properties (tile span
  distribution, light positions at known times), verify each one. A visual
  failure means the work is not done, even with build and tests green.

## Scope discipline

Build only what the spec or ticket asks for. No bonus features, no speculative
abstractions, no "while I'm here" cleanups outside scope. If you discover the
spec is wrong, say so explicitly in the ticket — do not silently work around
it. The explicit non-goals in ADR-0008 are binding.
