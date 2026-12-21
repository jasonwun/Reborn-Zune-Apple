import Foundation
import XCTest
@testable import RebornZuneCore

/// M16 follow-up: the demo library must carry real, decodable artwork.
/// Before this, every demo track had `artworkData = nil`, which made the
/// Now Playing tile wall render solid black and hid the lighting effect.
final class ResonantDemoLibraryTests: XCTestCase {
    @MainActor
    func testDebugMediaDirectoryOverridesOnlyDemoTrackURLRoot() {
        unsetenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY")
        XCTAssertEqual(ResonantDemoLibrary.makeMusic().first?.url.path, "/dev/null/demo/a01-01")

        setenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY", "/container/audio", 1)
        defer { unsetenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY") }
        XCTAssertEqual(ResonantDemoLibrary.makeMusic().first?.url.path, "/container/audio/a01-01.wav")
    }

    func testDirectPlaybackRequiresDebugDemoLibraryAndContainedMedia() {
        unsetenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY")
        unsetenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY")
        defer {
            unsetenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY")
            unsetenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY")
        }
        let demoURL = URL(fileURLWithPath: "/container/audio/a01-01.wav")
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(of: demoURL))

        setenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY", "/container/audio", 1)
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(of: demoURL))
        setenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY", "0", 1)
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(of: demoURL))

        setenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY", "1", 1)
        #if DEBUG
        XCTAssertTrue(ResonantDemoLibrary.allowsDirectPlayback(of: demoURL))
        #else
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(of: demoURL))
        #endif
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(
            of: URL(fileURLWithPath: "/container/other/a01-01.wav")))
        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(
            of: URL(fileURLWithPath: "/container/audio-other/a01-01.wav")))
    }

    func testDirectPlaybackRejectsOrdinaryLibraryWithoutMediaOverride() {
        unsetenv("REBORN_ZUNE_DEBUG_MEDIA_DIRECTORY")
        setenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY", "1", 1)
        defer { unsetenv("REBORN_ZUNE_DEBUG_DEMO_LIBRARY") }

        XCTAssertFalse(ResonantDemoLibrary.allowsDirectPlayback(
            of: URL(fileURLWithPath: "/Users/example/Music/ordinary.mp3")))
    }

    @MainActor
    func testEveryDemoTrackHasDecodableArtwork() {
        let tracks = ResonantDemoLibrary.makeMusic()
        XCTAssertEqual(tracks.count, 139)
        for track in tracks {
            XCTAssertNotNil(track.artworkData, "\(track.id) has no artwork")
            XCTAssertNotNil(
                MusicTileBuilder.decodeArtwork(track.artworkData),
                "\(track.id) artwork does not decode"
            )
        }
    }

    @MainActor
    func testDemoLibraryProducesNoBlackTiles() {
        let tiles = MusicTileBuilder.tiles(from: ResonantDemoLibrary.makeMusic())
        XCTAssertFalse(tiles.isEmpty)
        for tile in tiles {
            XCTAssertNotNil(tile.images.first ?? nil, "tile would render solid black")
        }
    }

    func testSynthesizedArtworkVariesPerAlbum() {
        let a = ResonantDemoLibrary.synthesizedArtwork(albumIndex: 0)
        let b = ResonantDemoLibrary.synthesizedArtwork(albumIndex: 1)
        XCTAssertNotNil(a)
        XCTAssertNotNil(b)
        XCTAssertNotEqual(a, b)
    }
}
