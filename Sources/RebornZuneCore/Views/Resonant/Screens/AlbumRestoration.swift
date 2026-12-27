import AppKit
import SwiftUI

@MainActor
final class AlbumFocusTargetNSView: NSView {
    var target: DetailFocusTarget

    init(target: DetailFocusTarget) {
        self.target = target
        super.init(frame: .zero)
        setAccessibilityElement(false)
        postsFrameChangedNotifications = false
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { false }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {}
}

struct AlbumFocusTargetView: NSViewRepresentable {
    let target: DetailFocusTarget

    func makeNSView(context: Context) -> NSView {
        AlbumFocusTargetNSView(target: target)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        (nsView as? AlbumFocusTargetNSView)?.target = target
    }
}

@MainActor
enum AlbumFocusTargetLookup {
    static func allAnchors(in root: NSView) -> [AlbumFocusTargetNSView] {
        var out: [AlbumFocusTargetNSView] = []
        func walk(_ v: NSView) {
            if v.isHiddenOrHasHiddenAncestor { return }
            if let anchor = v as? AlbumFocusTargetNSView, anchor.bounds.width > 0.5, anchor.bounds.height > 0.5 {
                out.append(anchor)
            }
            for sub in v.subviews { walk(sub) }
        }
        walk(root)
        return out
    }

    static func preferredAnchorIndex(frames: [CGRect], visibleClipRect: CGRect?) -> Int? {
        guard !frames.isEmpty else { return nil }
        guard let clip = visibleClipRect, !clip.isEmpty else { return 0 }
        for (idx, f) in frames.enumerated() {
            let center = CGPoint(x: f.midX, y: f.midY)
            if clip.insetBy(dx: -1, dy: -1).contains(center) { return idx }
        }
        return 0
    }

    static func anchor(for target: DetailFocusTarget, in root: NSView) -> AlbumFocusTargetNSView? {
        let matches = allAnchors(in: root).filter { $0.target == target }
        guard matches.count > 1 else { return matches.first }
        let frames = matches.compactMap { $0.convert($0.bounds, to: root) }
        guard frames.count == matches.count else { return matches.first }
        let clipRect: CGRect? = matches.first?.enclosingScrollView.flatMap { sv in
            sv.contentView.convert(sv.contentView.bounds, to: root)
        } ?? root.bounds
        let pick = preferredAnchorIndex(frames: frames, visibleClipRect: clipRect) ?? 0
        return matches[pick]
    }

    static func rectInContent(_ view: NSView, _ window: NSWindow) -> CGRect? {
        guard let content = window.contentView else { return nil }
        return view.convert(view.bounds, to: content)
    }

    static func rectsMatch(_ a: CGRect, _ b: CGRect, tolerance: CGFloat = 0.5) -> Bool {
        abs(a.minX - b.minX) <= tolerance
            && abs(a.minY - b.minY) <= tolerance
            && abs(a.width - b.width) <= tolerance
            && abs(a.height - b.height) <= tolerance
    }

    static func targetFromFirstResponder(in window: NSWindow) -> DetailFocusTarget? {
        guard let content = window.contentView,
              let responder = window.firstResponder as? NSView else { return nil }
        var candidates: [CGRect] = []
        if let r = rectInContent(responder, window) { candidates.append(r) }
        var superview = responder.superview
        for _ in 0..<3 {
            guard let s = superview else { break }
            if let r = rectInContent(s, window), s.acceptsFirstResponder { candidates.append(r) }
            superview = s.superview
        }
        for anchor in allAnchors(in: content) {
            guard let ar = rectInContent(anchor, window) else { continue }
            if candidates.contains(where: { rectsMatch($0, ar) }) {
                return anchor.target
            }
        }
        return nil
    }

    static func firstResponderMatches(anchorRect: CGRect, in window: NSWindow) -> Bool {
        guard let responder = window.firstResponder as? NSView,
              let frRect = rectInContent(responder, window) else { return false }
        if rectsMatch(frRect, anchorRect) { return true }
        if let s = responder.superview, s.acceptsFirstResponder,
           let sr = rectInContent(s, window) {
            return rectsMatch(sr, anchorRect)
        }
        return false
    }
}

@MainActor
final class AlbumRestorationController {
    private(set) var isRestoring = true
    private(set) var didHitAbortTimeout = false
    weak var hostWindow: NSWindow?
    private var targetScrollY: CGFloat?
    private var targetFocus: DetailFocusTarget?
    private var remainingEventSteps: Int
    private let retryDeadline: Date
    private var lastClipY: CGFloat = 0
    var onUncommittedEnd: ((CGFloat) -> Void)?
    private var confirmTurnPending = false
    private var focusReachedTargetOnce = false
    private var stepping = false
    private var abortScheduled = false

    init(restored: AlbumDetailState, maxEventSteps: Int = 4000, retrySeconds: TimeInterval = 3.5) {
        self.targetScrollY = restored.scrollOffset
        self.targetFocus = restored.focusedTarget
        self.remainingEventSteps = maxEventSteps
        self.retryDeadline = Date(timeIntervalSinceNow: retrySeconds)
        if restored.scrollOffset == 0, restored.focusedTarget == nil {
            self.isRestoring = false
        }
    }

    func scheduleAbortGuardIfNeeded() {
        guard isRestoring, !abortScheduled else { return }
        abortScheduled = true
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard let self, self.isRestoring else { return }
            self.didHitAbortTimeout = true
            self.terminateWithoutCommit()
        }
    }

    /// Returns true when a follow-up main-queue turn step should be scheduled (only after real mutations/confirm, never timed sleeps).
    func step(
        scrollView: NSScrollView,
        contentView: NSView,
        window: NSWindow,
        onProgress: (CGFloat) -> Void,
        onFinished: (CGFloat, DetailFocusTarget?) -> Void
    ) -> Bool {
        guard isRestoring, !stepping else { return false }
        stepping = true
        defer { stepping = false }

        let clip = scrollView.contentView
        lastClipY = clip.bounds.origin.y

        // Always enforce target scroll first so an offscreen LazyVStack row's anchor can materialize.
        if let targetY = targetScrollY, abs(clip.bounds.origin.y - targetY) > 0.5 {
            clip.scroll(to: NSPoint(x: 0, y: targetY))
            scrollView.reflectScrolledClipView(clip)
            lastClipY = clip.bounds.origin.y
        }

        if let focus = targetFocus {
            guard let anchor = AlbumFocusTargetLookup.anchor(for: focus, in: contentView),
                  let ar = AlbumFocusTargetLookup.rectInContent(anchor, window),
                  ar.width > 1, ar.height > 1 else {
                confirmTurnPending = false
                return consumeBudget(clipY: lastClipY)
            }
            let matchesBefore = AlbumFocusTargetLookup.firstResponderMatches(anchorRect: ar, in: window)
            if focusReachedTargetOnce, !matchesBefore {
                // Focus moved elsewhere after reaching target: stop without overwriting snapshot or stealing focus.
                terminateWithoutCommit()
                return false
            } else if !matchesBefore {
                _ = restoreAppKitFocus(in: window, matching: ar)
            }
        }

        let scrollOK = targetScrollY.map { abs(clip.bounds.origin.y - $0) <= 0.5 } ?? true
        let focusOK: Bool
        if let focus = targetFocus,
           let anchor = AlbumFocusTargetLookup.anchor(for: focus, in: contentView),
           let freshAr = AlbumFocusTargetLookup.rectInContent(anchor, window) {
            focusOK = AlbumFocusTargetLookup.firstResponderMatches(anchorRect: freshAr, in: window)
        } else {
            focusOK = targetFocus == nil
        }
        if focusOK, targetFocus != nil { focusReachedTargetOnce = true }

        guard focusOK, scrollOK else {
            confirmTurnPending = false
            return consumeBudget(clipY: clip.bounds.origin.y)
        }

        if confirmTurnPending {
            let verifiedTarget = targetFocus
            let verifiedClipY = clip.bounds.origin.y
            isRestoring = false
            targetScrollY = nil
            targetFocus = nil
            onFinished(verifiedClipY, verifiedTarget)
            return false
        }
        confirmTurnPending = true
        onProgress(clip.bounds.origin.y)
        return true
    }

    private func consumeBudget(clipY: CGFloat) -> Bool {
        lastClipY = clipY
        remainingEventSteps -= 1
        if remainingEventSteps <= 0 || Date() >= retryDeadline {
            didHitAbortTimeout = true
            terminateWithoutCommit()
            return false
        }
        return true
    }

    func terminateWithoutCommit() {
        isRestoring = false
        targetScrollY = nil
        targetFocus = nil
        onUncommittedEnd?(lastClipY)
    }

    func cancelForUserInput(clipY: CGFloat) {
        guard isRestoring else { return }
        lastClipY = clipY
        terminateWithoutCommit()
    }

    func abortForTeardown() {
        isRestoring = false
        targetScrollY = nil
        targetFocus = nil
        remainingEventSteps = 0
    }
}

@MainActor
final class AlbumRestorationBridgeNSView: NSView {
    var controller: AlbumRestorationController
    var onScrollOffsetChange: ((CGFloat) -> Void)?
    var onRestorationFinished: ((CGFloat, DetailFocusTarget?) -> Void)?
    var onRestorationEndedWithoutCommit: ((CGFloat) -> Void)?
    var onUserFocusEvent: (() -> Void)?
    var isRouteActive: (() -> Bool)?

    private weak var observedWindow: NSWindow?
    private weak var observedScrollView: NSScrollView?
    private weak var observedDocView: NSView?
    private var observers: [NSObjectProtocol] = []
    private var docObservers: [NSObjectProtocol] = []
    private var localMonitor: Any?
    private var stepScheduled = false
    private var focusSyncTask: Task<Void, Never>?
    private var aborted = false

    init(
        controller: AlbumRestorationController,
        onScrollOffsetChange: @escaping (CGFloat) -> Void,
        onRestorationFinished: @escaping (CGFloat, DetailFocusTarget?) -> Void,
        onRestorationEndedWithoutCommit: @escaping (CGFloat) -> Void,
        onUserFocusEvent: @escaping () -> Void,
        isRouteActive: @escaping () -> Bool
    ) {
        self.controller = controller
        self.onScrollOffsetChange = onScrollOffsetChange
        self.onRestorationFinished = onRestorationFinished
        self.onRestorationEndedWithoutCommit = onRestorationEndedWithoutCommit
        self.onUserFocusEvent = onUserFocusEvent
        self.isRouteActive = isRouteActive
        super.init(frame: .zero)
        setAccessibilityElement(false)
        controller.onUncommittedEnd = { [weak self] clipY in
            self?.emitEndedWithoutCommit(clipY)
        }
    }

    required init?(coder: NSCoder) { nil }

    override var acceptsFirstResponder: Bool { false }
    override var isOpaque: Bool { false }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func draw(_ dirtyRect: NSRect) {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            tearDown()
            return
        }
        rebindObservers()
        scheduleStep()
    }

    override func layout() {
        super.layout()
        rebindObservers()
        scheduleStep()
    }

    func configure(
        controller: AlbumRestorationController,
        onScrollOffsetChange: @escaping (CGFloat) -> Void,
        onRestorationFinished: @escaping (CGFloat, DetailFocusTarget?) -> Void,
        onRestorationEndedWithoutCommit: @escaping (CGFloat) -> Void,
        onUserFocusEvent: @escaping () -> Void,
        isRouteActive: @escaping () -> Bool
    ) {
        if self.controller !== controller {
            self.controller.abortForTeardown()
            self.controller = controller
            aborted = false
        }
        self.onScrollOffsetChange = onScrollOffsetChange
        self.onRestorationFinished = onRestorationFinished
        self.onRestorationEndedWithoutCommit = onRestorationEndedWithoutCommit
        self.onUserFocusEvent = onUserFocusEvent
        self.isRouteActive = isRouteActive
        controller.onUncommittedEnd = { [weak self] clipY in
            self?.emitEndedWithoutCommit(clipY)
        }
        self.aborted = false
        controller.hostWindow = window
        controller.scheduleAbortGuardIfNeeded()
        rebindObservers()
        if controller.isRestoring { scheduleStep() }
    }

    private func currentScrollView() -> NSScrollView? {
        if let enclosing = enclosingScrollView { return enclosing }
        guard let content = window?.contentView else { return nil }
        var best: NSScrollView?
        var bestArea: CGFloat = 0
        func walk(_ v: NSView) {
            if let sv = v as? NSScrollView, !sv.isHiddenOrHasHiddenAncestor {
                let area = sv.bounds.width * sv.bounds.height
                if area > bestArea { bestArea = area; best = sv }
            }
            for sub in v.subviews { walk(sub) }
        }
        walk(content)
        return best
    }

    private func rebindObservers() {
        let win = window
        let sv = currentScrollView()
        if win !== observedWindow || sv !== observedScrollView {
            for o in observers { NotificationCenter.default.removeObserver(o) }
            observers.removeAll()
            if let m = localMonitor { NSEvent.removeMonitor(m); localMonitor = nil }
            observedWindow = win
            observedScrollView = sv

            if let win {
                let center = NotificationCenter.default
                for name in [NSWindow.didResizeNotification, NSWindow.didBecomeKeyNotification, NSWindow.didBecomeMainNotification, NSWindow.didChangeOcclusionStateNotification] {
                    observers.append(center.addObserver(forName: name, object: win, queue: nil) { [weak self] _ in
                        guard Thread.isMainThread else { return }
                        MainActor.assumeIsolated { self?.scheduleStep() }
                    })
                }
            }
            if let sv {
                sv.contentView.postsBoundsChangedNotifications = true
                observers.append(NotificationCenter.default.addObserver(
                    forName: NSView.boundsDidChangeNotification, object: sv.contentView, queue: nil
                ) { [weak self] _ in
                    guard Thread.isMainThread else { return }
                    MainActor.assumeIsolated { self?.clipBoundsChanged() }
                })
            }
            installEventMonitor(in: win)
        }

        let doc = sv?.documentView
        if doc !== observedDocView {
            for o in docObservers { NotificationCenter.default.removeObserver(o) }
            docObservers.removeAll()
            observedDocView = doc
            if let doc {
                doc.postsFrameChangedNotifications = true
                docObservers.append(NotificationCenter.default.addObserver(
                    forName: NSView.frameDidChangeNotification, object: doc, queue: nil
                ) { [weak self] _ in
                    guard Thread.isMainThread else { return }
                    MainActor.assumeIsolated { self?.scheduleStep() }
                })
            }
        }
    }

    private func installEventMonitor(in win: NSWindow?) {
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .leftMouseDown, .rightMouseDown, .keyDown]) { [weak self] event in
            guard let self, !self.aborted, let currentWindow = self.window, currentWindow === win, event.window === currentWindow else {
                return event
            }
            MainActor.assumeIsolated {
                if self.controller.isRestoring {
                    if let sv = self.currentScrollView() {
                        self.controller.cancelForUserInput(clipY: sv.contentView.bounds.origin.y)
                    }
                }
                if event.type == .leftMouseDown || event.type == .keyDown {
                    self.scheduleFocusSyncAfterEvent()
                }
            }
            return event
        }
    }

    private func clipBoundsChanged() {
        guard !aborted, let sv = currentScrollView(), window != nil else { return }
        onScrollOffsetChange?(sv.contentView.bounds.origin.y)
        scheduleStep()
    }

    private func scheduleStep() {
        guard !aborted, controller.isRestoring, !stepScheduled else { return }
        stepScheduled = true
        DispatchQueue.main.async { [weak self] in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.stepScheduled = false
                self.performStep()
            }
        }
    }

    private func performStep() {
        guard !aborted, controller.isRestoring, let win = window, let content = win.contentView, let sv = currentScrollView() else { return }
        controller.hostWindow = win
        let needsFollowUp = controller.step(
            scrollView: sv, contentView: content, window: win,
            onProgress: { [weak self] y in
                self?.onScrollOffsetChange?(y)
            },
            onFinished: { [weak self] clipY, focus in
                self?.emitFinished(clipY: clipY, focus: focus)
            })
        if needsFollowUp, controller.isRestoring { scheduleStep() }
    }

    private func emitFinished(clipY: CGFloat, focus: DetailFocusTarget?) {
        guard !aborted else { return }
        onRestorationFinished?(clipY, focus)
    }

    private func emitEndedWithoutCommit(_ clipY: CGFloat) {
        guard !aborted else { return }
        onRestorationEndedWithoutCommit?(clipY)
    }

    private func scheduleFocusSyncAfterEvent() {
        guard focusSyncTask == nil else { return }
        focusSyncTask = Task { @MainActor [weak self] in
            self?.focusSyncTask = nil
            guard let self, !self.aborted, self.isRouteActive?() ?? true else { return }
            self.onUserFocusEvent?()
        }
    }

    func tearDown() {
        aborted = true
        stepScheduled = false
        focusSyncTask?.cancel(); focusSyncTask = nil
        for o in observers { NotificationCenter.default.removeObserver(o) }
        observers.removeAll()
        for o in docObservers { NotificationCenter.default.removeObserver(o) }
        docObservers.removeAll()
        if let m = localMonitor { NSEvent.removeMonitor(m); localMonitor = nil }
        observedWindow = nil
        observedScrollView = nil
        observedDocView = nil
    }

}

struct AlbumRestorationBridgeView: NSViewRepresentable {
    let controller: AlbumRestorationController
    let onScrollOffsetChange: (CGFloat) -> Void
    let onRestorationFinished: (CGFloat, DetailFocusTarget?) -> Void
    let onRestorationEndedWithoutCommit: (CGFloat) -> Void
    let onUserFocusEvent: () -> Void
    let isRouteActive: () -> Bool

    func makeNSView(context: Context) -> NSView {
        AlbumRestorationBridgeNSView(
            controller: controller,
            onScrollOffsetChange: onScrollOffsetChange,
            onRestorationFinished: onRestorationFinished,
            onRestorationEndedWithoutCommit: onRestorationEndedWithoutCommit,
            onUserFocusEvent: onUserFocusEvent,
            isRouteActive: isRouteActive)
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let bridge = nsView as? AlbumRestorationBridgeNSView else { return }
        bridge.configure(
            controller: controller,
            onScrollOffsetChange: onScrollOffsetChange,
            onRestorationFinished: onRestorationFinished,
            onRestorationEndedWithoutCommit: onRestorationEndedWithoutCommit,
            onUserFocusEvent: onUserFocusEvent,
            isRouteActive: isRouteActive)
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? AlbumRestorationBridgeNSView)?.tearDown()
    }
}

@MainActor
final class AlbumFocusSyncBox {
    private var task: Task<Void, Never>?

    func schedule(_ work: @escaping @MainActor () -> Void) {
        task?.cancel()
        task = Task { @MainActor in
            if Task.isCancelled { return }
            work()
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}
