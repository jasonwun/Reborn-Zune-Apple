import SwiftData
import XCTest
@testable import RebornZuneCore

@MainActor
final class TrackAvailabilityTests: XCTestCase {
    func testImportedTrackBecomesMissingOnlyAfterItsFileDisappears() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("availability-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let fixture = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/wave.wav")
        let audio = root.appendingPathComponent("audio.wav")
        try FileManager.default.copyItem(at: fixture, to: audio)

        let coordinator = LibraryCoordinator(
            container: try RebornZunePersistence.makeInMemoryContainer(),
            source: FolderFileSource(root: root)
        )
        await coordinator.start()
        let track = try XCTUnwrap(coordinator.tracks.first)

        let available = await coordinator.trackAvailability(for: track)
        XCTAssertEqual(available, .available)

        try FileManager.default.moveItem(
            at: audio, to: root.appendingPathComponent("moved.wav"))

        let missing = await coordinator.trackAvailability(for: track)
        XCTAssertEqual(missing, .missing)

        try FileManager.default.moveItem(
            at: root.appendingPathComponent("moved.wav"), to: audio)

        let restored = await coordinator.trackAvailability(for: track)
        XCTAssertEqual(restored, .available)
    }

    func testTrackOutsideAvailableSourcesIsUnknownRatherThanMissing() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("availability-unknown-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let coordinator = LibraryCoordinator(
            container: try RebornZunePersistence.makeInMemoryContainer(),
            sources: [FolderFileSource(root: root)],
            bookmarkAccess: NoLibraryBookmarkAccess()
        )
        let track = Music(
            id: "outside", url: URL(fileURLWithPath: "/not-in-library/outside.wav"),
            title: "Outside", artist: nil, albumArtist: nil, albumTitle: nil,
            year: nil, duration: 1, artworkData: nil
        )

        let availability = await coordinator.trackAvailability(for: track)
        XCTAssertEqual(availability, .unknown)
    }
}
