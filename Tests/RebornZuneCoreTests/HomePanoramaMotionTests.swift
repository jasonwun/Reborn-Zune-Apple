import CoreGraphics
import XCTest
@testable import RebornZuneCore

final class HomePanoramaMotionTests: XCTestCase {
    func testCriticalSpringMatchesDesignProgressAndSettlesByNineHundredMilliseconds() {
        var motion = HomePanoramaMotion()
        motion.retarget(to: 1, at: 100)

        motion.advance(to: 100.150, panelCount: 28)
        XCTAssertEqual(motion.position, 0.41, accuracy: 0.01)

        motion.advance(to: 100.300, panelCount: 28)
        XCTAssertEqual(motion.position, 0.77, accuracy: 0.01)

        motion.advance(to: 100.600, panelCount: 28)
        XCTAssertEqual(motion.position, 0.98, accuracy: 0.01)
        XCTAssertTrue(motion.isAnimating)

        motion.advance(to: 100.900, panelCount: 28)
        XCTAssertEqual(motion.position, 1)
        XCTAssertEqual(motion.velocity, 0)
        XCTAssertFalse(motion.isAnimating)
    }

    func testRetargetPreservesCurrentPositionAndVelocity() {
        var motion = HomePanoramaMotion()
        motion.retarget(to: 1, at: 0)
        motion.advance(to: 0.300, panelCount: 28)
        let position = motion.position
        let velocity = motion.velocity
        XCTAssertGreaterThan(velocity, 0)

        motion.retarget(to: 0, at: 0.300)
        motion.advance(to: 0.300, panelCount: 28)

        XCTAssertEqual(motion.position, position)
        XCTAssertEqual(motion.velocity, velocity, accuracy: 0.000_000_001)
        XCTAssertEqual(motion.target, 0)
    }

    func testReducedMotionKeepsGestureAtBaseThenCommitsImmediately() {
        var motion = HomePanoramaMotion()
        motion.beginGesture(at: 0)
        motion.updateGesture(offset: 0.5, at: 0.020, followsPointer: false)
        XCTAssertEqual(motion.position, 0)

        motion.endGesture(at: 0.020, animated: false)

        XCTAssertEqual(motion.target, 1)
        XCTAssertEqual(motion.position, 1)
        XCTAssertFalse(motion.isAnimating)
    }

    func testGestureReleaseUsesDistanceVelocityAndSettledTime() {
        var short = HomePanoramaMotion()
        short.beginGesture(at: 0)
        short.updateGesture(offset: 0.18, at: 0.016)
        short.endGesture(at: 0.200)
        XCTAssertEqual(short.target, 0)

        var distance = HomePanoramaMotion()
        distance.beginGesture(at: 0)
        distance.updateGesture(offset: 0.181, at: 0.016)
        distance.endGesture(at: 0.200)
        XCTAssertEqual(distance.target, 1)

        var velocity = HomePanoramaMotion()
        velocity.beginGesture(at: 0)
        velocity.updateGesture(offset: 0, at: 0)
        velocity.updateGesture(offset: 0.05, at: 0.020)
        velocity.endGesture(at: 0.020)
        XCTAssertEqual(velocity.target, 1)

        var stopped = HomePanoramaMotion()
        stopped.beginGesture(at: 0)
        stopped.updateGesture(offset: 0, at: 0)
        stopped.updateGesture(offset: 0.05, at: 0.020)
        stopped.endGesture(at: 0.166)
        XCTAssertEqual(stopped.target, 0)

        var cancelled = HomePanoramaMotion()
        cancelled.beginGesture(at: 0)
        cancelled.updateGesture(offset: 0.5, at: 0.020)
        cancelled.cancelGesture(at: 0.020)
        XCTAssertEqual(cancelled.target, 0)
        cancelled.advance(to: 0.920, panelCount: 28)
        XCTAssertEqual(cancelled.position, 0)
    }

    func testRepeatedReleaseSamplePreservesVelocityButStationaryTimeoutStillWins() {
        var moving = HomePanoramaMotion()
        moving.beginGesture(at: 0)
        moving.updateGesture(offset: 0, at: 0)
        moving.updateGesture(offset: 0.055, at: 0.040)
        moving.updateGesture(offset: 0.09, at: 0.060)
        moving.updateGesture(offset: 0.09, at: 0.066)
        moving.endGesture(at: 0.066)
        XCTAssertEqual(moving.target, 1)

        var stopped = HomePanoramaMotion()
        stopped.beginGesture(at: 0)
        stopped.updateGesture(offset: 0, at: 0)
        stopped.updateGesture(offset: 0.055, at: 0.040)
        stopped.updateGesture(offset: 0.09, at: 0.060)
        stopped.updateGesture(offset: 0.09, at: 0.210)
        stopped.endGesture(at: 0.210)
        XCTAssertEqual(stopped.target, 0)
    }

    func testCancelledMouseDragDoesNotRestartBeforeRelease() {
        var mouse = HomePanoramaMouseState()
        mouse.begin()
        mouse.cancel()
        XCTAssertTrue(mouse.isActive)
        XCTAssertTrue(mouse.isCancelled)

        mouse.end()
        mouse.begin()
        XCTAssertTrue(mouse.isActive)
        XCTAssertFalse(mouse.isCancelled)
    }

    func testTerminalMovementIsStillSampled() {
        var motion = HomePanoramaMotion()
        motion.beginGesture(at: 0)
        motion.updateGesture(offset: 0, at: 0)
        motion.updateGesture(offset: 0.055, at: 0.040)
        motion.updateGesture(offset: 0.09, at: 0.066)
        motion.endGesture(at: 0.066)

        XCTAssertEqual(motion.target, 1)
    }

    func testTrackpadScrollRequiresHorizontalDominanceAndUsesPointSixTwoPanelDistance() {
        XCTAssertTrue(HomePanoramaScrollPolicy.isHorizontal(horizontal: 121, vertical: 100))
        XCTAssertFalse(HomePanoramaScrollPolicy.isHorizontal(horizontal: 120, vertical: 100))
        XCTAssertFalse(HomePanoramaScrollPolicy.isHorizontal(horizontal: 0, vertical: 100))
        XCTAssertEqual(
            HomePanoramaScrollPolicy.pageOffset(horizontalDelta: 796 * 0.62, panelWidth: 796),
            1, accuracy: 0.000_001)
        XCTAssertEqual(
            HomePanoramaScrollPolicy.pageOffset(
                horizontalDelta: 1, panelWidth: 796,
                hasPreciseScrollingDeltas: false, lineHeight: 26),
            26 / (796 * 0.62), accuracy: 0.000_001)
    }

    func testScrollStatePassesVerticalAndFiltersMomentumTail() {
        var state = HomePanoramaScrollState()
        XCTAssertEqual(state.process(horizontal: 24, vertical: 0, phase: .began), .begin)
        XCTAssertEqual(state.process(horizontal: 24, vertical: 0, phase: .changed), .change)
        XCTAssertEqual(state.process(horizontal: 1, vertical: 10, phase: .changed), .cancelAndPass)
        XCTAssertFalse(state.isTracking)
        XCTAssertEqual(state.process(horizontal: 20, vertical: 0, phase: .changed), .passThrough)
        XCTAssertEqual(state.process(horizontal: 0, vertical: 0, phase: .ended), .passThrough)

        XCTAssertEqual(state.process(horizontal: 24, vertical: 0, phase: .began), .begin)
        XCTAssertEqual(state.process(horizontal: 0, vertical: 0, phase: .ended), .end)
        XCTAssertEqual(
            state.process(horizontal: 10, vertical: 0, phase: .changed, momentum: .changed),
            .ignore)
        XCTAssertEqual(
            state.process(horizontal: 0, vertical: 0, phase: .changed, momentum: .ended),
            .ignore)
        XCTAssertEqual(state.process(horizontal: 24, vertical: 0, phase: .began), .begin)
        XCTAssertEqual(state.process(horizontal: 0, vertical: 0, phase: .cancelled), .cancel)
    }
}
