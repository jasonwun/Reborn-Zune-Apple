import CoreGraphics
import Foundation

public struct HomePanoramaMotion: Equatable, Sendable {
    public static let angularFrequency: CGFloat = 9.4
    public static let maximumDuration: TimeInterval = 0.9

    private struct Spring: Equatable, Sendable {
        let startedAt: TimeInterval
        let origin: CGFloat
        let velocity: CGFloat
        let target: Int
    }

    public private(set) var position: CGFloat
    public private(set) var velocity: CGFloat
    public private(set) var target: Int
    private struct Gesture: Equatable, Sendable {
        let base: Int
        let start: CGFloat
        var offset: CGFloat
        var updatedAt: TimeInterval
        var velocity: CGFloat
    }

    private var spring: Spring?
    private var gesture: Gesture?

    public var isAnimating: Bool { spring != nil }
    public var isInteracting: Bool { gesture != nil }
    public var interactionOffset: CGFloat { gesture?.offset ?? 0 }

    public init(position: Int = 0) {
        self.position = CGFloat(position)
        velocity = 0
        target = position
    }

    public mutating func retarget(
        to target: Int,
        at time: TimeInterval,
        animated: Bool = true
    ) {
        gesture = nil
        guard animated else {
            snap(to: target)
            return
        }
        self.target = target
        spring = Spring(
            startedAt: time, origin: position, velocity: velocity, target: target)
    }

    public mutating func snap(to target: Int) {
        position = CGFloat(target)
        velocity = 0
        self.target = target
        spring = nil
        gesture = nil
    }

    public mutating func beginGesture(at time: TimeInterval) {
        let base = Int(position.rounded())
        spring = nil
        velocity = 0
        target = base
        gesture = Gesture(
            base: base, start: position, offset: 0, updatedAt: time, velocity: 0)
    }

    public mutating func updateGesture(
        offset: CGFloat,
        at time: TimeInterval,
        followsPointer: Bool = true
    ) {
        guard var gesture else { return }
        let offset = min(max(offset, -1), 1)
        guard offset != gesture.offset else { return }
        let elapsed = max(0.008, time - gesture.updatedAt)
        gesture.velocity = min(max((offset - gesture.offset) / CGFloat(elapsed), -5), 5)
        gesture.offset = offset
        gesture.updatedAt = time
        self.gesture = gesture
        velocity = gesture.velocity
        position = followsPointer ? gesture.start + offset : CGFloat(gesture.base)
    }

    public mutating func endGesture(at time: TimeInterval, animated: Bool = true) {
        guard let gesture else { return }
        let stopped = time - gesture.updatedAt > 0.145
        let releaseVelocity = stopped ? 0 : gesture.velocity
        let difference = gesture.start + gesture.offset - CGFloat(gesture.base)
        let direction = difference == 0 ? 0 : Int(difference.sign == .plus ? 1 : -1)
        let flip = abs(difference) > 0.18
            || (abs(difference) > 0.04 && releaseVelocity * CGFloat(direction) > 1)
        self.gesture = nil
        velocity = releaseVelocity
        retarget(to: gesture.base + (flip ? direction : 0), at: time, animated: animated)
    }

    public mutating func cancelGesture(at time: TimeInterval, animated: Bool = true) {
        guard let gesture else { return }
        self.gesture = nil
        retarget(to: gesture.base, at: time, animated: animated)
    }

    public mutating func advance(to time: TimeInterval, panelCount: Int) {
        guard let spring else { return }
        let elapsed = min(max(0, time - spring.startedAt), Self.maximumDuration)
        let elapsedTime = CGFloat(elapsed)
        let initialDisplacement = spring.origin - CGFloat(spring.target)
        let velocityTerm = spring.velocity + Self.angularFrequency * initialDisplacement
        let decay = exp(-Self.angularFrequency * elapsedTime)
        let displacement = initialDisplacement + velocityTerm * elapsedTime
        position = CGFloat(spring.target) + displacement * decay
        velocity = (velocityTerm - Self.angularFrequency * displacement) * decay

        if elapsed >= Self.maximumDuration {
            snap(to: ResonantPanoramaState.wrappedIndex(spring.target, panelCount: panelCount))
        }
    }
}

struct HomePanoramaMouseState {
    private(set) var isActive = false
    private(set) var isCancelled = false

    mutating func begin() {
        isActive = true
        isCancelled = false
    }

    mutating func cancel() {
        if isActive { isCancelled = true }
    }

    mutating func end() {
        isActive = false
        isCancelled = false
    }
}

enum HomePanoramaScrollPolicy {
    static func isHorizontal(horizontal: CGFloat, vertical: CGFloat) -> Bool {
        abs(horizontal) > 1.2 * abs(vertical)
    }

    static func pageOffset(
        horizontalDelta: CGFloat,
        panelWidth: CGFloat,
        hasPreciseScrollingDeltas: Bool = true,
        lineHeight: CGFloat = 26
    ) -> CGFloat {
        guard panelWidth > 0 else { return 0 }
        let points = pointDelta(
            horizontalDelta: horizontalDelta,
            hasPreciseScrollingDeltas: hasPreciseScrollingDeltas,
            lineHeight: lineHeight)
        return points / (panelWidth * 0.62)
    }

    static func pointDelta(
        horizontalDelta: CGFloat,
        hasPreciseScrollingDeltas: Bool,
        lineHeight: CGFloat
    ) -> CGFloat {
        hasPreciseScrollingDeltas ? horizontalDelta : horizontalDelta * lineHeight
    }
}

enum HomePanoramaScrollPhase {
    case began
    case changed
    case ended
    case cancelled
    case stationary
}

enum HomePanoramaScrollAction: Equatable {
    case passThrough
    case begin
    case change
    case end
    case cancel
    case cancelAndPass
    case ignore
}

struct HomePanoramaScrollState {
    private(set) var isTracking = false
    private var ignoreMomentum = false
    private var suppressUntilEnd = false

    mutating func process(
        horizontal: CGFloat,
        vertical: CGFloat,
        phase: HomePanoramaScrollPhase,
        momentum: HomePanoramaScrollPhase? = nil
    ) -> HomePanoramaScrollAction {
        if let momentum {
            if ignoreMomentum {
                if momentum == .ended { ignoreMomentum = false }
                return .ignore
            }
            return .passThrough
        }
        if phase == .began {
            suppressUntilEnd = false
            ignoreMomentum = false
        }
        if suppressUntilEnd {
            if phase == .ended || phase == .cancelled { suppressUntilEnd = false }
            return .passThrough
        }
        if phase == .cancelled {
            guard isTracking else { return .passThrough }
            isTracking = false
            ignoreMomentum = true
            return .cancel
        }
        if phase == .ended {
            guard isTracking else { return .passThrough }
            isTracking = false
            ignoreMomentum = true
            return .end
        }
        if phase == .stationary { return isTracking ? .change : .passThrough }
        let isHorizontal = HomePanoramaScrollPolicy.isHorizontal(
            horizontal: horizontal, vertical: vertical)
        if isTracking && !isHorizontal {
            isTracking = false
            suppressUntilEnd = true
            ignoreMomentum = true
            return .cancelAndPass
        }
        if !isTracking {
            guard isHorizontal else { return .passThrough }
            isTracking = true
            return .begin
        }
        return .change
    }

    mutating func endPhaseless() {
        isTracking = false
        ignoreMomentum = false
        suppressUntilEnd = false
    }
}
