import XCTest
@testable import RebornZuneCore

final class Wave2TrackInteractionTests: XCTestCase {
    func testSingleClickSelectsWithoutPlayingAndActivationPlays() {
        var interaction = ResonantTrackInteractionState()

        XCTAssertEqual(interaction.handle(.singleClick, trackID: "track-1"), .select)
        XCTAssertEqual(interaction.selectedTrackID, "track-1")

        XCTAssertEqual(interaction.handle(.doubleClick, trackID: "track-1"), .play)
        XCTAssertEqual(interaction.selectedTrackID, "track-1")

        XCTAssertEqual(interaction.handle(.returnKey, trackID: "track-2"), .play)
        XCTAssertEqual(interaction.selectedTrackID, "track-2")
    }
}
