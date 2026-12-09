# macOS is the only supported platform

The roadmap focuses on the macOS app first, so the iPadOS and tvOS app targets
and every line of code that existed only for them have been removed. The
repository now builds one app target, `RebornZune-macOS`, over the
`RebornZuneCore` package, whose only declared platform is macOS 27. Core code
contains no `#if os(iOS)` / `os(tvOS)` / `canImport(UIKit)` branches, and
layout is screen-fixed through `ResonantLayout.mac(screen:)` rather than
bucketed by device class and orientation.

This supersedes the platform parts of ADR-0001 (three platforms and their OS
floors), ADR-0002 (three thin app targets), ADR-0003 (Files-app picker on
iPadOS and bundled music on tvOS), and ADR-0008 (the α tvOS tier and iPadOS in
the β tier). Mentions of iPadOS or tvOS in other ADRs, and throughout `specs/`
and `reports/`, are historical.

## Considered options

- Keep the iPadOS and tvOS targets building while only macOS ships: rejected,
  the parallel UI trees (`Tv*`, `IPadShell`, bucketed layout) and the
  conditional-compilation branches cost review and CI time on every change
  without serving the roadmap.
- Keep iPhone support: not applicable, the iOS target was iPad-only
  (`TARGETED_DEVICE_FAMILY: 2`).

## Consequences

Re-adding another Apple platform means restoring a target in `project.yml`, a
platform in `Package.swift`, and a platform-specific shell and library source;
the removed code is recoverable from git history before this ADR. The
`silence.m4a` test fixture moved from the tvOS app resources to
`Tests/RebornZuneCoreTests/Fixtures/`.
