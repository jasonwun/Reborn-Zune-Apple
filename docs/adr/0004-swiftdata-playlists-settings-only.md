> **Note ([ADR-0011](0011-macos-only-platform-scope.md))** — macOS is now the only supported platform; iPadOS and tvOS references below are historical.

> **Superseded by [ADR-0009](0009-stable-track-identity-and-persisted-library.md)** — Library metadata is now persisted.

# SwiftData persistence limited to playlists and settings on macOS/iPadOS

The filesystem is the source of truth for music; we persist only what cannot be
derived from it. SwiftData stores playlists and settings, on macOS and iPadOS
only — tvOS has no persistence at all (its library is bundled, see ADR-0003).
Do not add persistence layers for library metadata: re-deriving from the
filesystem is deliberate.
