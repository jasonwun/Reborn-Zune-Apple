# Reborn-Zune (Apple)

A native Swift / SwiftUI port of the original UWP **Reborn-Zune** music player,
recreating the Zune-style animated tile wall with pixel-perfect parity on the
composition lighting effects, built for macOS.

## Prerequisites

- Xcode 16 or later (developed against Xcode 26.4.1, Swift 6)
- xcodegen — `brew install xcodegen`

## Setup

Generate the Xcode project from `project.yml`:

```sh
xcodegen generate
```

This produces `RebornZune.xcodeproj` (gitignored — regenerated on demand).

## Build & test

```sh
# Swift Package (RebornZuneCore) — runs on the host
swift build
swift test

# App target
xcodebuild -project RebornZune.xcodeproj -scheme RebornZune-macOS \
    -destination 'platform=macOS' build
```

## Layout

- `Package.swift` / `Sources/RebornZuneCore/` — shared core library
- `Tests/RebornZuneCoreTests/` — XCTest suite for the core
- `Apps/macOS/` — thin macOS app shell
- `project.yml` — xcodegen spec for the macOS app target
- `specs/` — design docs (`PROJECT_SPEC.md`, milestone specs)
- `agents/` — executor / evaluator role docs
- `reports/` — per-milestone executor + evaluator reports

See [`specs/PROJECT_SPEC.md`](specs/PROJECT_SPEC.md) and
[`specs/MILESTONES.md`](specs/MILESTONES.md) for the design and milestone plan.
