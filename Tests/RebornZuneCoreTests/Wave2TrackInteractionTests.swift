import AppKit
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

    func testModifierClickMappingPreservesMultipleSelection() {
        XCTAssertEqual(
            ResonantTrackInteractionState.clickEvent(modifiers: .command), .commandClick)
        XCTAssertEqual(
            ResonantTrackInteractionState.clickEvent(modifiers: .shift), .shiftClick)
        XCTAssertEqual(ResonantTrackInteractionState.clickEvent(modifiers: []), .singleClick)

        var interaction = ResonantTrackInteractionState()
        interaction.handle(.singleClick, trackID: "first")
        interaction.handle(.commandClick, trackID: "second")
        XCTAssertEqual(interaction.selectedTrackIDs, ["first", "second"])
        interaction.handle(
            .shiftClick, trackID: "third", orderedTrackIDs: ["first", "second", "third"])
        XCTAssertEqual(interaction.selectedTrackIDs, ["first", "second", "third"])
    }
}
