import AppKit
import SwiftData
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class CollectionDetailGeometryTests: XCTestCase {
    private var windows: [NSWindow] = []

    override func tearDown() async throws {
        for window in windows {
            window.orderOut(nil)
            window.contentViewController = nil
        }
        windows = []
    }

    func testPlaylistRowsKeep56PointPitchAndClearMiniPlayerAtEveryWidth() throws {
        for size in [
            CGSize(width: 900, height: 600),
            CGSize(width: 1100, height: 700),
            CGSize(width: 1440, height: 900),
        ] {
            let frames = try makePlaylistWindow(size: size)
            let requiredCount = size.width >= 1280 ? 7 : 4
            XCTAssertGreaterThanOrEqual(frames.count, requiredCount, "size: \(size)")
            for index in 0..<frames.count - 1 {
                XCTAssertEqual(
                    frames[index].minY - frames[index + 1].minY,
                    ResonantTrackRow.Variant.playlist.rowHeight,
                    accuracy: 0.01,
                    "adjacent rows \(index), \(index + 1), size: \(size)"
                )
            }
            let lastRequired = size.width >= 1280 ? 6 : 3
            XCTAssertEqual(frames[lastRequired].height, 56, accuracy: 0.01, "size: \(size)")
            XCTAssertGreaterThanOrEqual(
                frames[lastRequired].minY,
                ResonantWindowTokens.miniPlayerHeight - 0.01,
                "last required row intersects player, size: \(size)"
            )
        }
    }

    private func makePlaylistWindow(size: CGSize) throws -> [CGRect] {
        let container = try RebornZunePersistence.makeInMemoryContainer()
        let context = ModelContext(container)
        let store = PlaylistStore(modelContext: context)
        let tracks = (0..<8).map { index in
            Music(
                id: "geometry-\(index)",
                url: URL(fileURLWithPath: "/tmp/geometry-\(index).m4a"),
                title: "Track \(index + 1)",
                artist: "Artist",
                albumArtist: "Artist",
                albumTitle: "Album",
                year: 2026,
                duration: 60,
                artworkData: nil
            )
        }
        let playlist = try store.createPlaylist(named: "Geometry")
        try store.addTracks(tracks.map(\.id), to: playlist)
        let library = ResonantLibrary.from(tracks: tracks)
        let backHeight: CGFloat = size.width < 1000 ? 40 : 44
        let root = VStack(spacing: 0) {
            Color.clear.frame(height: PivotNavLayout.height(windowWidth: size.width))
            Color.clear.frame(height: backHeight)
            PlaylistScreen(
                playlist: playlist,
                library: library,
                spacing: .cozy,
                engine: PlaybackEngine()
            )
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: ResonantWindowTokens.miniPlayerHeight)
        }
        .modelContainer(container)
        .environment(\.resonantLayout, .mac(screen: size))
        .environment(\.resonantWindowSize, size)

        let controller = NSHostingController(rootView: root)
        controller.sizingOptions = []
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = controller
        controller.view.frame = NSRect(origin: .zero, size: size)
        window.orderFrontRegardless()
        controller.view.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.05))
        controller.view.layoutSubtreeIfNeeded()
        windows.append(window)

        let content = try XCTUnwrap(window.contentView)
        return collectRowFrames(from: controller.view, in: content)
            .sorted { $0.minY > $1.minY }
    }

    private func collectRowFrames(from view: NSView, in content: NSView) -> [CGRect] {
        let own = view.accessibilityIdentifier().hasPrefix("playlist-entry-frame-")
            ? [view.convert(view.bounds, to: content)]
            : []
        return own + view.subviews.flatMap { collectRowFrames(from: $0, in: content) }
    }
}
