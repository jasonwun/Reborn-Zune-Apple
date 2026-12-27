import AppKit
import SwiftUI
import XCTest
@testable import RebornZuneCore

@MainActor
final class AlbumActionAndTitleHitTests: XCTestCase {
    private var window: NSWindow?
    private var eventSeq = 0
    private var originalMenuPopupImplementation: IMP?
    private var replacementMenuPopupImplementation: IMP?
    private var menuPopupCount = 0
    private var lastMenuTitles: [String] = []
    private var lastMenuEnabled: [Bool] = []

    override func tearDown() async throws {
        restoreMenuPopup()
        AlbumMenuPresentationState.shared.isOpen = false
        window?.orderOut(nil)
        window?.contentView = nil
        window = nil
    }

    private func pump(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    private func host<V: View>(_ view: V, size: CGSize) -> NSWindow {
        if let old = window { old.orderOut(nil); old.contentView = nil }
        let hosting = NSHostingView(rootView: view)
        hosting.sizingOptions = []
        let w = NSWindow(
            contentRect: NSRect(origin: NSPoint(x: 160, y: 160), size: size),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        w.contentView = hosting
        w.setContentSize(size)
        w.setFrameOrigin(NSPoint(x: 160, y: 160))
        w.orderFrontRegardless()
        hosting.layoutSubtreeIfNeeded()
        pump(0.2)
        window = w
        return w
    }

    private func regularFontWidth(_ text: String, size: CGFloat) -> CGFloat {
        ResonantFontRegistrar.ensureRegistered()
        let font = NSFont(name: "BarlowCondensed-Regular", size: size) ?? .systemFont(ofSize: size)
        return NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    private func makeAlbum(title: String = "Long Island City", trackTitles: [String]? = nil) -> Album {
        let names = trackTitles ?? (0..<11).map { $0 == 0 ? "Undertow" : "Track \($0)" }
        let tracks = names.enumerated().map { index, name in
            Music(
                id: "t\(index)", url: URL(fileURLWithPath: "/tmp/t\(index).m4a"), title: name,
                artist: "Wayne Holloway", albumArtist: "Wayne Holloway", albumTitle: title, year: 2024,
                trackNumber: index + 1, discNumber: 1, duration: 231, artworkData: nil)
        }
        return Album(id: "a01", title: title, albumArtist: "Wayne Holloway", year: 2024, tracks: tracks)
    }

    private func makeHeaderPlan(size: CGSize, pixelScale: CGFloat = NSScreen.main?.backingScaleFactor ?? 2) -> AlbumHeaderPlan {
        AlbumDetailLayout.headerPlan(
            title: "Long Island City", artist: "Wayne Holloway", hasPlaylistActions: true,
            windowSize: size, pixelScale: pixelScale,
            measureTitle: { HomeTitleTypography.width($0, size: $1, isCJK: $2, light: true) },
            measureUI: { self.regularFontWidth($0, size: $1) })
    }

    // MARK: - AC2

    func testSecondaryFontHeightAndPlaylistWidthUseIndependentRules() {
        let cases: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat, Bool)] = [
            // w, h, secondaryFont, actionHeight, playlistWidth, isCompact
            (1000, 800, 19, 36, 100, false),
            (1279, 799, 19, 36, 100, true),
            (1279, 800, 19, 36, 100, false),
            (1280, 799, 21, 36, 100, true),
            (1440, 700, 21, 36, 100, true),
            (1280, 800, 21, 44, 110, false),
            (1440, 800, 21, 44, 110, false),
        ]
        for (w, h, font, height, playlistWidth, compact) in cases {
            let size = CGSize(width: w, height: h)
            let plan = makeHeaderPlan(size: size)
            XCTAssertEqual(plan.isCompact, compact, "isCompact at \(size)")
            XCTAssertEqual(plan.secondaryFontSize, font, "secondaryFontSize at \(size)")
            XCTAssertEqual(plan.actionHeight, height, "actionHeight at \(size)")
            XCTAssertEqual(plan.playlistButtonWidth, playlistWidth, "playlistButtonWidth at \(size)")
        }
    }

    func testActionRowWidthUsesBackingPixelGridCeilingNotHardcodedHalfPoint() {
        let synthetic: (String, CGFloat) -> CGFloat = { _, _ in 50.25 }
        let scale1 = AlbumDetailLayout.actionRowWidth(
            windowSize: CGSize(width: 1280, height: 799), hasPlaylistActions: true,
            pixelScale: 1, measure: synthetic)
        let scale2 = AlbumDetailLayout.actionRowWidth(
            windowSize: CGSize(width: 1280, height: 799), hasPlaylistActions: true,
            pixelScale: 2, measure: synthetic)
        XCTAssertEqual(scale1, CGFloat(51 * 3 + 32 + 100 + 54), "1x rounds each label width up to whole points plus integer play padding")
        XCTAssertEqual(scale2, CGFloat(50.5 * 3 + 32 + 100 + 54), "2x rounds each label width up to half points plus integer play padding")

        for size in [CGSize(width: 1280, height: 799), CGSize(width: 1440, height: 700)] {
            let oneX = makeHeaderPlan(size: size, pixelScale: 1).actionRowWidth
            let twoX = makeHeaderPlan(size: size, pixelScale: 2).actionRowWidth
            XCTAssertEqual(oneX, 395.0, "1x rendered span at \(size) is 97 + 50 + 94 + 100 + 54")
            XCTAssertEqual(twoX, 393.5, "2x rendered span at \(size) is 96.5 + 49.5 + 93.5 + 100 + 54")
        }
    }

    func testActionRowWidthMeasuresAtRenderedSecondaryFontSizeAndMatchesRealButtons() {
        let sizes = [
            CGSize(width: 1000, height: 800), CGSize(width: 1279, height: 799),
            CGSize(width: 1279, height: 800), CGSize(width: 1280, height: 799),
            CGSize(width: 1440, height: 700), CGSize(width: 1280, height: 800),
            CGSize(width: 1440, height: 800),
        ]
        for size in sizes {
            let plan = makeHeaderPlan(size: size)
            var measuredSizes: [String: CGFloat] = [:]
            _ = AlbumDetailLayout.actionRowWidth(
                windowSize: size, hasPlaylistActions: true
            ) { text, fontSize in
                measuredSizes[text] = fontSize
                return self.regularFontWidth(text, size: fontSize)
            }
            XCTAssertEqual(measuredSizes["shuffle"], plan.secondaryFontSize, "shuffle measured at rendered size at \(size)")
            XCTAssertEqual(measuredSizes["add to queue"], plan.secondaryFontSize, "queue measured at rendered size at \(size)")

            window?.orderOut(nil)
            // Render the same four action components and HStack spacing used by AlbumScreen.actionButtons
            let actionsRow = HStack(spacing: AlbumDetailActionLayout.actionSpacing) {
                ResonantHeroButton(title: "play album", primary: true, height: plan.actionHeight) {}
                CollectionActionWord("shuffle", height: plan.actionHeight, fontSize: plan.secondaryFontSize) {}
                CollectionActionWord("add to queue", height: plan.actionHeight, fontSize: plan.secondaryFontSize) {}
                AlbumTextMenu(
                    title: "add to playlist", accessibilityLabel: "Add album to playlist",
                    accessibilityID: "album-add-to-playlist-button",
                    fontSize: plan.secondaryFontSize, width: plan.playlistButtonWidth,
                    height: plan.actionHeight, entries: [], rowFocused: false)
            }
            .fixedSize(horizontal: true, vertical: false)
            let boxW: CGFloat = 1300, boxH: CGFloat = 100
            let w = host(actionsRow.frame(width: boxW, height: boxH, alignment: .leading), size: CGSize(width: boxW, height: boxH))
            pump(0.15)
            guard let cv = w.contentView else { XCTFail("missing contentView"); continue }
            cv.layoutSubtreeIfNeeded()
            var frames: [CGRect] = []
            func collect(_ v: NSView) {
                if String(describing: type(of: v)) == "KeyViewProxy" {
                    let f = v.convert(v.bounds, to: cv)
                    if abs(f.height - plan.actionHeight) < 0.6 {
                        if !frames.contains(where: { abs($0.minX - f.minX) < 0.5 && abs($0.minY - f.minY) < 0.5 && abs($0.width - f.width) < 0.5 }) {
                            frames.append(f)
                        }
                    }
                }
                for s in v.subviews { collect(s) }
            }
            collect(cv)
            frames.sort { $0.minX < $1.minX }
            guard frames.count == 4 else {
                XCTFail("expected exactly 4 deduplicated action outer frames at \(size), got \(frames)")
                continue
            }
            let scale = w.backingScaleFactor
            let scaledPlan = makeHeaderPlan(size: size, pixelScale: scale)
            let play = frames[0], shuffle = frames[1], queue = frames[2], playlist = frames[3]
            XCTAssertEqual(playlist.width, plan.playlistButtonWidth, accuracy: 0.5, "rendered playlist button width at \(size)")
            XCTAssertEqual(playlist.height, plan.actionHeight, accuracy: 0.5, "rendered playlist button height at \(size)")
            let expectedShuffleW = AlbumDetailLayout.pixelCeil(regularFontWidth("shuffle", size: plan.secondaryFontSize), scale: scale)
            let expectedQueueW = AlbumDetailLayout.pixelCeil(regularFontWidth("add to queue", size: plan.secondaryFontSize), scale: scale)
            XCTAssertEqual(shuffle.width, expectedShuffleW, "rendered shuffle width matches secondary font size at \(size)")
            XCTAssertEqual(queue.width, expectedQueueW, "rendered queue width matches secondary font size at \(size)")
            let expectedPlayW = AlbumDetailLayout.pixelCeil(NSAttributedString(string: "play album", attributes: [.font: NSFont(name: "BarlowCondensed-Medium", size: ResonantHeroButton.fontSize(forHeight: plan.actionHeight))!]).size().width, scale: scale) + (plan.actionHeight == 36 ? 32 : 40)
            XCTAssertEqual(play.width, expectedPlayW, "rendered play button width at \(size)")
            XCTAssertLessThanOrEqual(shuffle.maxX, queue.minX + 0.5, "shuffle and queue do not overlap at \(size)")
            XCTAssertLessThanOrEqual(queue.maxX, playlist.minX + 0.5, "queue and playlist do not overlap at \(size)")
            XCTAssertEqual(scaledPlan.actionRowWidth, playlist.maxX - play.minX, "plan actionRowWidth equals rendered span (same-source measurement) at \(size)")
            // Font size independence check: rendered label width matches plan.secondaryFontSize, not actionHeight
            let wrongFont: CGFloat = plan.secondaryFontSize == 21 ? 19 : 21
            XCTAssertNotEqual(shuffle.width, AlbumDetailLayout.pixelCeil(regularFontWidth("shuffle", size: wrongFont), scale: scale), accuracy: 1.0)
        }
    }

    // MARK: - Real view dispatch helpers (AppKit hitTest + mouse delivery, never state machine calls)

    private var lastMouseTarget: NSView?

    private func click(
        on w: NSWindow, cvPoint: CGPoint, clickCount: Int = 1, modifiers: NSEvent.ModifierFlags = [],
        dragTo: CGPoint? = nil, pumpAfter: TimeInterval = 0.04
    ) {
        guard let cv = w.contentView else { return }
        let windowLoc = cv.convert(cvPoint, to: nil)
        eventSeq &+= 1
        let down = NSEvent.mouseEvent(
            with: .leftMouseDown, location: windowLoc, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
            context: nil, eventNumber: eventSeq, clickCount: clickCount, pressure: 1)!
        let hit = cv.hitTest(cvPoint)
        let hitType = hit.map { String(describing: type(of: $0)) } ?? "nil"
        let useDirect = hit != nil && hit !== cv && !(hitType.contains("NSHostingView")) && !hitType.contains("KeyViewProxy")
        lastMouseTarget = useDirect ? hit : nil
        if let hit, useDirect {
            hit.mouseDown(with: down)
        } else {
            w.sendEvent(down)
        }
        pump(0.02)
        if let end = dragTo {
            eventSeq &+= 1
            let drag = NSEvent.mouseEvent(
                with: .leftMouseDragged, location: cv.convert(end, to: nil), modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                context: nil, eventNumber: eventSeq, clickCount: clickCount, pressure: 1)!
            if let target = lastMouseTarget {
                target.mouseDragged(with: drag)
            } else {
                w.sendEvent(drag)
            }
            pump(0.02)
        }
        let upPoint = dragTo ?? cvPoint
        eventSeq &+= 1
        let up = NSEvent.mouseEvent(
            with: .leftMouseUp, location: cv.convert(upPoint, to: nil), modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
            context: nil, eventNumber: eventSeq, clickCount: clickCount, pressure: 0)!
        if let target = lastMouseTarget {
            target.mouseUp(with: up)
        } else {
            w.sendEvent(up)
        }
        pump(pumpAfter)
        lastMouseTarget = nil
    }


    private func sendKey(window w: NSWindow, keyCode: UInt16, characters: String, modifiers: NSEvent.ModifierFlags = []) {
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let ev = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: modifiers,
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
                context: nil, characters: type == .keyUp ? "" : characters, charactersIgnoringModifiers: characters,
                isARepeat: false, keyCode: keyCode)!
            NSApp.sendEvent(ev)
            pump(0.04)
        }
        pump(0.08)
    }

    @discardableResult
    private func installMenuGuard() -> Bool {
        restoreMenuPopup()
        menuPopupCount = 0
        let selector = NSSelectorFromString("popUpMenuPositioningItem:atLocation:inView:")
        guard let method = class_getInstanceMethod(NSMenu.self, selector) else { return false }
        let replacement: @convention(block) (NSMenu, NSMenuItem?, CGPoint, NSView?) -> Bool = { menu, _, _, _ in
            MainActor.assumeIsolated {
                self.menuPopupCount += 1
                self.lastMenuTitles = menu.items.filter { !$0.isSeparatorItem }.map(\.title)
                self.lastMenuEnabled = menu.items.filter { !$0.isSeparatorItem }.map(\.isEnabled)
            }
            menu.cancelTracking()
            return false
        }
        let replacementImp = imp_implementationWithBlock(replacement)
        replacementMenuPopupImplementation = replacementImp
        originalMenuPopupImplementation = method_setImplementation(method, replacementImp)
        return true
    }

    private func restoreMenuPopup() {
        guard let original = originalMenuPopupImplementation else { return }
        let selector = NSSelectorFromString("popUpMenuPositioningItem:atLocation:inView:")
        if let method = class_getInstanceMethod(NSMenu.self, selector) {
            method_setImplementation(method, original)
        }
        if let replacement = replacementMenuPopupImplementation {
            imp_removeBlock(replacement)
        }
        originalMenuPopupImplementation = nil
        replacementMenuPopupImplementation = nil
    }

    private func titleKVPFrame(in w: NSWindow) -> CGRect? {
        guard let cv = w.contentView else { return nil }
        var frames: [CGRect] = []
        func walk(_ v: NSView) {
            if String(describing: type(of: v)) == "KeyViewProxy" {
                let f = v.convert(v.bounds, to: cv)
                if f.width > 20, f.height < 50, f.minX < 400 { frames.append(f) }
            }
            for s in v.subviews { walk(s) }
        }
        walk(cv)
        return frames.sorted { $0.minX < $1.minX }.first
    }

    // MARK: - AC3 real view dispatch tests

    func testShortTitleSameYTextVsBlankNumberAndWhitespaceDispatch() {
        let w = CGSize(width: 900, height: 56)
        let shortTitle = "Undertow"
        let track = Music(
            id: "s1", url: URL(fileURLWithPath: "/tmp/s1.m4a"), title: shortTitle,
            artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
            duration: 252, artworkData: nil)
        var plays = 0
        var selectCalls = 0
        let row = ResonantTrackRow(
            variant: .album, number: 1, track: track,
            onPlay: { plays += 1 }, onSelect: { selectCalls += 1 }
        )
        let win = host(row.frame(width: w.width, height: w.height).environment(\.resonantWindowSize, CGSize(width: 900, height: 600)), size: w)
        _ = installMenuGuard()
        guard let tf = titleKVPFrame(in: win) else { return XCTFail("no title KVP frame") }
        let textW = regularFontWidth(shortTitle, size: 24)
        XCTAssertLessThan(tf.width, textW + 6, "title play frame hugs visible text width; got \(tf.width) vs text \(textW)")
        XCTAssertEqual(tf.height, 26, accuracy: 1.0, "title play frame height is title line box")

        let y = tf.midY
        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: tf.minX + min(12, textW / 2), y: y))
        XCTAssertEqual(plays, 1, "single click inside short title plays once")
        XCTAssertEqual(selectCalls, 0, "title click does not also fire row-body select")

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: min(max(tf.maxX + 40, 260), 680), y: y))
        XCTAssertEqual(plays, 0, "short title right blank must have zero playback requests")
        XCTAssertEqual(selectCalls, 1, "short title right blank selects once")

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: 14, y: y))
        XCTAssertEqual(plays, 0, "track number click must have zero playback requests")
        XCTAssertEqual(selectCalls, 1, "track number click selects")

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: 34, y: y))
        XCTAssertEqual(plays, 0, "12pt HStack whitespace gap must have zero playback requests")
        XCTAssertEqual(selectCalls, 1, "non-control gap whitespace selects")

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: max(3, tf.minY - 8)))
        XCTAssertEqual(plays, 0, "row whitespace above title line box must have zero playback requests")
        XCTAssertEqual(selectCalls, 1, "row whitespace outside line box selects")
    }

    func testTitleAndBodyDoubleClickDragModifiersAndLongTitleTruncation() {
        let track = Music(
            id: "m1", url: URL(fileURLWithPath: "/tmp/m1.m4a"), title: "Neap",
            artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
            duration: 177, artworkData: nil)
        let w = CGSize(width: 900, height: 56)
        var plays = 0
        var selectCalls = 0
        var currentMods: NSEvent.ModifierFlags = []
        var interaction = ResonantTrackInteractionState()
        let row = ResonantTrackRow(
            variant: .album, number: 1, track: track,
            onPlay: { plays += 1 },
            onSelect: {
                selectCalls += 1
                interaction.handle(ResonantTrackInteractionState.clickEvent(modifiers: currentMods), trackID: track.id, orderedTrackIDs: [track.id])
            }
        )
        let win = host(row.frame(width: w.width, height: w.height).environment(\.resonantWindowSize, CGSize(width: 900, height: 600)), size: w)
        _ = installMenuGuard()
        guard let tf = titleKVPFrame(in: win) else { return XCTFail("no title KVP") }

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: tf.minX + 8, y: tf.midY), clickCount: 1)
        click(on: win, cvPoint: CGPoint(x: tf.minX + 8, y: tf.midY), clickCount: 2)
        XCTAssertEqual(plays, 1, "title double-click plays exactly once")

        plays = 0; selectCalls = 0
        let blankX = min(max(tf.maxX + 80, 300), 680)
        click(on: win, cvPoint: CGPoint(x: blankX, y: tf.midY), clickCount: 1)
        click(on: win, cvPoint: CGPoint(x: blankX, y: tf.midY), clickCount: 2)
        XCTAssertEqual(plays, 1, "row-body double-click plays exactly once")

        plays = 0; selectCalls = 0
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY), dragTo: CGPoint(x: tf.minX + 80, y: tf.midY + 4))
        XCTAssertEqual(plays, 0, "drag on title never plays")
        XCTAssertEqual(selectCalls, 0, "drag on title does not select on release")

        plays = 0; selectCalls = 0; currentMods = .command
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY), modifiers: .command)
        XCTAssertEqual(plays, 0, "command-click on title never plays")
        XCTAssertEqual(selectCalls, 1, "command-click on title selects")

        plays = 0; selectCalls = 0; currentMods = .shift
        click(on: win, cvPoint: CGPoint(x: blankX, y: tf.midY), modifiers: .shift)
        XCTAssertEqual(plays, 0, "shift-click on row body never plays")
        XCTAssertEqual(selectCalls, 1, "shift-click on row body selects")
        currentMods = []

        // Long title truncation and hit rect at ellipsis
        window?.orderOut(nil)
        let longTitle = "Harbour Lights at Dusk Over the Northern Estuary and the Longer Bridge of Fog"
        let longTrack = Music(
            id: "l1", url: URL(fileURLWithPath: "/tmp/l1.m4a"), title: longTitle,
            artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
            duration: 374, artworkData: nil)
        var longPlays = 0
        var longSelects = 0
        let longRow = ResonantTrackRow(
            variant: .album, number: 7, track: longTrack,
            onPlay: { longPlays += 1 }, onSelect: { longSelects += 1 }
        )
        let longWin = host(longRow.frame(width: 560, height: 56).environment(\.resonantWindowSize, CGSize(width: 560, height: 600)), size: CGSize(width: 560, height: 56))
        guard let ltf = titleKVPFrame(in: longWin) else { return XCTFail("no long title KVP") }
        let fullLongW = regularFontWidth(longTitle, size: 24)
        XCTAssertLessThan(ltf.width, fullLongW, "long title truncates instead of overflowing")
        XCTAssertEqual(ltf.height, 26, accuracy: 0.5, "long title hit height is title line box")
        XCTAssertEqual(ltf.width, 372, accuracy: 2.0, "long title hit box fills visible truncated line width in 560pt row")
        longPlays = 0; longSelects = 0
        click(on: longWin, cvPoint: CGPoint(x: ltf.maxX - 4, y: ltf.midY))
        XCTAssertEqual(longPlays, 1, "click near ellipsis inside visible title rect plays once")
        longPlays = 0; longSelects = 0
        click(on: longWin, cvPoint: CGPoint(x: ltf.maxX + 6, y: ltf.midY))
        XCTAssertEqual(longPlays, 0, "gap right after truncated title rect has zero playback requests")
        XCTAssertEqual(longSelects, 1, "gap right after truncated title rect selects row")
    }

    func testModifierMultiSelectAcrossTwoRealRows() {
        let tracks = ["t1", "t2"].map {
            Music(id: $0, url: URL(fileURLWithPath: "/tmp/\($0).m4a"), title: $0 == "t1" ? "Undertow" : "Neap",
                  artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
                  duration: 252, artworkData: nil)
        }
        final class Box { var plays = 0; var interaction = ResonantTrackInteractionState(); var mods: NSEvent.ModifierFlags = [] }
        let box = Box()
        var views: [AnyView] = []
        for t in tracks {
            let id = t.id
            views.append(AnyView(ResonantTrackRow(
                variant: .album, number: id == "t1" ? 1 : 2, track: t,
                selected: false,
                onPlay: {
                    box.plays += 1
                    box.interaction.handle(.returnKey, trackID: id, orderedTrackIDs: tracks.map(\.id))
                },
                onSelect: {
                    box.interaction.handle(
                        ResonantTrackInteractionState.clickEvent(modifiers: box.mods),
                        trackID: id, orderedTrackIDs: tracks.map(\.id))
                }
            ).frame(height: 56).environment(\.resonantWindowSize, CGSize(width: 900, height: 600))))
        }
        let win = host(VStack(spacing: 0) { ForEach(0..<views.count, id: \.self) { views[$0] } }.frame(width: 900), size: CGSize(width: 900, height: 112))
        guard let cv = win.contentView else { return XCTFail("no cv") }
        var kvpByY: [CGRect] = []
        func collect(_ v: NSView) {
            if let pv = v as? TrackRowPointerNSView, pv.role == .title {
                kvpByY.append(v.convert(v.bounds, to: cv))
            }
            for s in v.subviews { collect(s) }
        }
        collect(cv)
        kvpByY.sort { $0.minY > $1.minY } // top row first in bottom-left coords
        guard kvpByY.count >= 2 else { return XCTFail("expected two row title frames, got \(kvpByY)") }
        box.mods = []
        click(on: win, cvPoint: CGPoint(x: kvpByY[0].minX + 6, y: kvpByY[0].midY))
        XCTAssertEqual(box.interaction.selectedTrackIDs, ["t1"])
        box.mods = .command
        click(on: win, cvPoint: CGPoint(x: kvpByY[1].minX + 6, y: kvpByY[1].midY), modifiers: .command)
        XCTAssertEqual(box.plays, 1, "only the first plain title click requested playback")
        XCTAssertEqual(box.interaction.selectedTrackIDs, ["t1", "t2"], "command-click on second row title adds to multi-selection")
    }

    private final class FocusTrigger {
        var focusRow: () -> Void = {}
        var focusOptions: () -> Void = {}
    }

    private struct RowFocusHost: View {
        let track: Music
        let trigger: FocusTrigger
        let onPlay: () -> Void
        let onRowFocusChange: (Bool) -> Void
        let onOptionsFocusChange: (Bool) -> Void
        @State private var rowReq: UInt = 0
        @State private var optReq: UInt = 0

        var body: some View {
            ResonantTrackRow(
                variant: .album, number: 1, track: track,
                onPlay: onPlay,
                optionsFocusRequest: optReq,
                onOptionsFocusChange: onOptionsFocusChange,
                rowFocusRequest: rowReq,
                onRowFocusChange: onRowFocusChange
            )
            .frame(width: 900, height: 56)
            .onAppear {
                trigger.focusRow = { rowReq &+= 1 }
                trigger.focusOptions = { optReq &+= 1 }
            }
        }
    }

    func testRowReturnAndOptionsReturnRealKeyDispatch() throws {
        let track = Music(
            id: "k1", url: URL(fileURLWithPath: "/tmp/k1.m4a"), title: "Cadence",
            artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
            duration: 200, artworkData: nil)
        var plays = 0
        var titleFocused = false
        var optionsFocused = false
        let trigger = FocusTrigger()
        let win = host(
            RowFocusHost(
                track: track, trigger: trigger,
                onPlay: { plays += 1 },
                onRowFocusChange: { titleFocused = $0 },
                onOptionsFocusChange: { optionsFocused = $0 })
            .environment(\.resonantWindowSize, CGSize(width: 900, height: 600)),
            size: CGSize(width: 900, height: 56))
        win.makeKey()
        trigger.focusRow()
        pump(0.2)
        XCTAssertTrue(titleFocused, "rowFocusRequest focuses the track title")
        XCTAssertNotNil(win.firstResponder, "title is actual focused first responder before Return")
        guard installMenuGuard() else { return XCTFail("no menu guard") }
        plays = 0; menuPopupCount = 0
        sendKey(window: win, keyCode: 36, characters: "\r")
        XCTAssertEqual(plays, 1, "row Return on focused row plays once")
        XCTAssertEqual(menuPopupCount, 0, "row Return does not open menu")

        trigger.focusOptions()
        pump(0.25)
        XCTAssertTrue(optionsFocused, "optionsFocusRequest focuses options")
        plays = 0; menuPopupCount = 0
        sendKey(window: win, keyCode: 36, characters: "\r")
        pump(0.15)
        XCTAssertEqual(plays, 0, "options Return never plays the track")
        XCTAssertEqual(menuPopupCount, 1, "options Return opens the menu exactly once")
    }

    // MARK: - Shared Artist / Playlist row regression

    func testArtistAndPlaylistRowsKeepMultiSelectAndReorderHintsAndEntries() {
        let track = Music(
            id: "r1", url: URL(fileURLWithPath: "/tmp/r1.m4a"), title: "Row Song",
            artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
            duration: 120, artworkData: nil)
        for variant in [ResonantTrackRow.Variant.artist, .playlist] {
            var plays = 0, selects = 0
            let row = ResonantTrackRow(
                variant: variant, number: 2, track: track,
                onPlay: { plays += 1 }, onSelect: { selects += 1 },
                onRemove: variant == .playlist ? {} : nil,
                onOpenAlbum: { }, onOpenArtist: { })
            let w = host(row.frame(width: 1000, height: 56).environment(\.resonantWindowSize, CGSize(width: 1000, height: 700)), size: CGSize(width: 1000, height: 56))
            XCTAssertEqual(row.contextMenuEntries.filter { !$0.isDivider }.map(\.title), ["Play Now", "Play Next", "Add to Queue", "Go to Album", "Go to Artist"] + (variant == .playlist ? ["Remove from Playlist"] : []))
            guard let tf = titleKVPFrame(in: w) else { return XCTFail("missing title KVP") }
            // Legacy title click plays once via Button action
            click(on: w, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY))
            XCTAssertEqual(plays + selects, 1)
            XCTAssertEqual(ResonantTrackRow.accessibilityHint(for: variant, hasPlayAction: true, disabled: false),
                           variant == .playlist ? "Return to play. Shift F10 for song options. Option Up or Down to reorder." : "Return to play. Shift F10 for song options.")
        }
        var state = ResonantTrackInteractionState()
        state.handle(.singleClick, trackID: "a", orderedTrackIDs: ["a", "b", "c"])
        state.handle(.shiftClick, trackID: "c", orderedTrackIDs: ["a", "b", "c"])
        XCTAssertEqual(state.selectedTrackIDs, ["a", "b", "c"])
    }

    func testDisabledTrackTitleAndBodyClicksNeverPlay() {
        let track = Music(
            id: "miss", url: URL(fileURLWithPath: "/tmp/miss.m4a"), title: "After Hours",
            artist: "Kove", albumArtist: "Kove", albumTitle: "Missing Album", year: nil,
            duration: 240, artworkData: nil)
        var plays = 0, selects = 0
        let row = ResonantTrackRow(
            variant: .album, number: 3, track: track, disabled: true,
            onPlay: { plays += 1 }, onSelect: { selects += 1 })
        let win = host(row.frame(width: 900, height: 56).environment(\.resonantWindowSize, CGSize(width: 900, height: 600)), size: CGSize(width: 900, height: 56))
        guard let tf = titleKVPFrame(in: win) else { return XCTFail("missing title KVP") }
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY))
        XCTAssertEqual(plays, 0, "missing track title click never plays")
        XCTAssertEqual(selects, 1, "missing track title click still selects")
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY), clickCount: 1)
        click(on: win, cvPoint: CGPoint(x: tf.minX + 10, y: tf.midY), clickCount: 2)
        XCTAssertEqual(plays, 0, "missing track title double-click never plays")
        plays = 0
        click(on: win, cvPoint: CGPoint(x: 300, y: tf.midY), clickCount: 1)
        click(on: win, cvPoint: CGPoint(x: 300, y: tf.midY), clickCount: 2)
        XCTAssertEqual(plays, 0, "missing track body double-click never plays")
    }

    private var menuPopUpCancelled: [Bool] = []

    func testArtistAndPlaylistTitleShiftF10StillOpensOptionsMenu() throws {
        let track = Music(id: "ap-sh", url: URL(fileURLWithPath: "/tmp/ap.m4a"), title: "Row Song",
                          artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                          duration: 120, artworkData: nil)
        for variant in [ResonantTrackRow.Variant.artist, .playlist] {
            window?.orderOut(nil)
            var plays = 0
            let row = ResonantTrackRow(
                variant: variant, number: 1, track: track, onPlay: { plays += 1 }, revealsActions: true)
            let win = host(
                row.frame(width: 1000, height: 56).environment(\.resonantWindowSize, CGSize(width: 1000, height: 700)),
                size: CGSize(width: 1000, height: 56))
            win.makeKey()
            pump(0.15)
            guard let titleK = focusableKVPs(in: win).first(where: { abs(rectInContent($0, win).height - 25) < 2 }) else {
                return XCTFail("missing title KVP for \(variant)")
            }
            win.makeFirstResponder(titleK)
            pump(0.1)
            guard installMenuGuard() else { return XCTFail("menu guard failed") }
            defer { restoreMenuPopup(); AlbumMenuPresentationState.shared.isOpen = false }
            menuPopupCount = 0
            NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
            pump(0.3)
            XCTAssertEqual(menuPopupCount, 1, "\(variant) title Shift+F10 opens options menu once; got \(menuPopupCount)")
            XCTAssertEqual(plays, 0, "Shift+F10 never plays on \(variant)")
            XCTAssertTrue(lastMenuTitles.contains("Play Now"), "contextual menu items shown")
            restoreMenuPopup()
            AlbumMenuPresentationState.shared.isOpen = false
        }
    }

    private func installRealMenuSpy(driver: RealMenuEventDriver) -> Bool {
        restoreMenuPopup()
        menuPopupCount = 0
        lastMenuTitles = []
        lastMenuEnabled = []
        let selector = NSSelectorFromString("popUpMenuPositioningItem:atLocation:inView:")
        guard let method = class_getInstanceMethod(NSMenu.self, selector) else { return false }
        let originalIMP = method_getImplementation(method)
        typealias PopUpFn = @convention(c) (NSMenu, Selector, NSMenuItem?, CGPoint, NSView?) -> Bool
        let originalFn = unsafeBitCast(originalIMP, to: PopUpFn.self)
        let replacement: @convention(block) (NSMenu, NSMenuItem?, CGPoint, NSView?) -> Bool = { menu, item, loc, view in
            let originalDelegate = menu.delegate
            let proxy = RealMenuDelegateProxy(original: originalDelegate, driver: driver)
            MainActor.assumeIsolated {
                self.menuPopupCount += 1
                let items = menu.items.filter { !$0.isSeparatorItem }
                self.lastMenuTitles = items.map(\.title)
                self.lastMenuEnabled = items.map(\.isEnabled)
                driver.setMenuItems(self.lastMenuTitles, self.lastMenuEnabled)
                menu.delegate = proxy
                driver.retainedProxy = proxy
                driver.beginWatchdogTimer(for: menu)
            }
            let result = originalFn(menu, selector, item, loc, view)
            MainActor.assumeIsolated {
                driver.invalidateTimers()
                driver.popUpReturned = result
            }
            return result
        }
        let replacementImp = imp_implementationWithBlock(replacement)
        replacementMenuPopupImplementation = replacementImp
        originalMenuPopupImplementation = originalIMP
        method_setImplementation(method, replacementImp)
        return true
    }

    private func focusableKVPs(in w: NSWindow) -> [NSView] {
        var out: [NSView] = []
        func walk(_ v: NSView) {
            if v.acceptsFirstResponder, String(describing: type(of: v)) == "KeyViewProxy" {
                out.append(v)
            }
            for s in v.subviews { walk(s) }
        }
        if let cv = w.contentView { walk(cv) }
        return out
    }

    private func rectInContent(_ v: NSView, _ w: NSWindow) -> CGRect {
        v.convert(v.bounds, to: w.contentView)
    }

    private func assertFirstResponderFrame(
        _ w: NSWindow, equals target: NSView, file: StaticString = #filePath, line: UInt = #line
    ) {
        guard let fr = w.firstResponder as? NSView else {
            XCTFail("window.firstResponder is not an NSView: \(String(describing: w.firstResponder))", file: file, line: line)
            return
        }
        let f = rectInContent(fr, w), t = rectInContent(target, w)
        XCTAssertEqual(f.minX, t.minX, accuracy: 0.5, "firstResponder minX", file: file, line: line)
        XCTAssertEqual(f.minY, t.minY, accuracy: 0.5, "firstResponder minY", file: file, line: line)
        XCTAssertEqual(f.width, t.width, accuracy: 0.5, "firstResponder width", file: file, line: line)
        XCTAssertEqual(f.height, t.height, accuracy: 0.5, "firstResponder height", file: file, line: line)
    }

    private final class TwoRowMenuBox: @unchecked Sendable {
        var plays = 0
        var selects = 0
        var playNexts = 0
        var playLaters = 0
        var newPlaylists = 0
        var artists = 0
        var titleFocus = [false, false]
        var optionsFocus = [false, false]
    }

    private struct TwoRowMenuHost: View {
        let tracks: [Music]
        let box: TwoRowMenuBox
        var body: some View {
            VStack(spacing: 0) {
                ForEach(Array(tracks.enumerated()), id: \.offset) { idx, track in
                    ResonantTrackRow(
                        variant: .album, number: idx + 1, track: track,
                        playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in box.newPlaylists += 1 }),
                        onPlay: { box.plays += 1 },
                        onSelect: { box.selects += 1 },
                        onPlayNext: { box.playNexts += 1 },
                        onPlayLater: { box.playLaters += 1 },
                        onOpenArtist: { box.artists += 1 },
                        onOptionsFocusChange: { box.optionsFocus[idx] = $0 },
                        onRowFocusChange: { box.titleFocus[idx] = $0 },
                        revealsActions: true
                    )
                    .frame(width: 900, height: 56)
                    .environment(\.resonantWindowSize, CGSize(width: 900, height: 600))
                }
            }
            .frame(width: 900, height: 112)
        }
    }

    private func awaitCondition(
        _ timeout: TimeInterval = 3, _ predicate: () -> Bool
    ) -> Bool {
        if predicate() { return true }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            while let ev = NSApp.nextEvent(matching: .any, until: Date(timeIntervalSinceNow: 0.002), inMode: .default, dequeue: true) {
                NSApp.sendEvent(ev)
            }
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.004))
            if predicate() { return true }
        }
        return predicate()
    }

    private func setupTwoRowWindow() -> (NSWindow, TwoRowMenuBox, [NSView], [NSView])? {
        let tracks = ["First Song", "Second Tune"].enumerated().map { i, name in
            Music(id: "fr\(i)", url: URL(fileURLWithPath: "/tmp/fr\(i).m4a"), title: name,
                  artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
                  duration: 200, artworkData: nil)
        }
        let box = TwoRowMenuBox()
        let win = host(
            TwoRowMenuHost(tracks: tracks, box: box),
            size: CGSize(width: 900, height: 112))
        win.orderFrontRegardless()
        win.makeKey()
        var found: ([NSView], [NSView])?
        _ = awaitCondition {
            let kvps = self.focusableKVPs(in: win)
            let titles = kvps.filter { abs(self.rectInContent($0, win).height - 26) < 1 }
                .sorted { self.rectInContent($0, win).minY < self.rectInContent($1, win).minY }
            guard titles.count == 2 else { return false }
            var options: [NSView] = []
            for t in titles {
                let ty = self.rectInContent(t, win).midY
                guard let opt = kvps.first(where: {
                    let f = self.rectInContent($0, win)
                    return abs(f.width - 84) < 1 && abs(f.height - 56) < 1 && abs(f.midY - ty) < 3
                }) else { return false }
                options.append(opt)
            }
            found = (titles, options)
            return true
        }
        guard let (titles, options) = found else {
            XCTFail("expected 2 title KVPs and matching options, got \(self.focusableKVPs(in: win).map { rectInContent($0, win) })")
            return nil
        }
        return (win, box, titles, options)
    }

    private func focusRowControl(
        row: Int, options: Bool, in win: NSWindow, box: TwoRowMenuBox, candidates: [NSView]
    ) -> NSView? {
        for c in candidates {
            win.makeFirstResponder(c)
            let ok = awaitCondition(1.5) {
                options ? (box.optionsFocus[row] && !box.titleFocus.contains(true))
                        : (box.titleFocus[row] && !box.optionsFocus.contains(true))
            } && (win.firstResponder as? NSView).map {
                abs(rectInContent($0, win).minX - rectInContent(c, win).minX) < 0.5
                    && abs(rectInContent($0, win).midY - rectInContent(c, win).midY) < 1
            } ?? false
            if ok { return c }
        }
        return nil
    }

    private func keyEvent(
        _ w: NSWindow, type: NSEvent.EventType, keyCode: UInt16,
        chars: String, modifiers: NSEvent.ModifierFlags = [], isARepeat: Bool = false
    ) -> NSEvent {
        NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: w.windowNumber,
            context: nil, characters: type == .keyDown ? chars : "",
            charactersIgnoringModifiers: chars, isARepeat: isARepeat, keyCode: keyCode)!
    }

    private func screenFrameFallback(_ w: NSWindow) -> NSRect {
        w.screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    }

    private func performRealMenuTest(
        _ name: String,
        mode: RealMenuEventDriver.Mode,
        start: () -> Void,
        file: StaticString = #filePath,
        line: UInt = #line
    ) -> RealMenuEventDriver {
        guard let activeWindow = window else {
            XCTFail("\(name): host window missing", file: file, line: line)
            return RealMenuEventDriver(window: NSWindow(), mode: mode)
        }
        // Keep the test window/menu clear of the current pointer without warping or moving it.
        let mouseLoc = NSEvent.mouseLocation
        let sf = activeWindow.frame
        if abs(mouseLoc.x - (sf.minX + 450)) < 650 && abs(mouseLoc.y - (sf.minY + 80)) < 400 {
            let vis = activeWindow.screen?.visibleFrame ?? screenFrameFallback(activeWindow)
            let rightOriginX = max(sf.minX, vis.maxX - sf.width - 24)
            activeWindow.setFrameOrigin(NSPoint(x: rightOriginX, y: min(max(vis.minY + 80, sf.minY), vis.maxY - sf.height - 24)))
        }

        let driver = RealMenuEventDriver(window: activeWindow, mode: mode)
        guard installRealMenuSpy(driver: driver) else {
            XCTFail("spy failed", file: file, line: line)
            return driver
        }
        defer { restoreMenuPopup() }
        start()
        let finished = awaitCondition(7) { driver.popUpReturned != nil }
        let isOpenCleared = awaitCondition(2) { !AlbumMenuPresentationState.shared.isOpen }
        XCTAssertTrue(finished, "\(name): popUp completed", file: file, line: line)
        XCTAssertFalse(driver.watchdogFired, "\(name): emergency watchdog never fired (menu closed by tested input itself)", file: file, line: line)
        if !finished || driver.watchdogFired || driver.closedBeforeEsc || !driver.escPosted && modeIsEsc(mode) || !isOpenCleared {
            print("REAL_MENU_DEBUG \(name): \(driver.debugSummary)")
        }
        XCTAssertTrue(isOpenCleared && !AlbumMenuPresentationState.shared.isOpen,
                      "\(name): menu lifecycle closed isOpen", file: file, line: line)
        return driver
    }

    func testTitleShiftF10RealMenuSurvivesKeyUpAndEscRestoresTitleFocus() throws {
        guard let (win, box, titles, options) = setupTwoRowWindow() else { return }
        guard let focusedTitle = focusRowControl(row: 1, options: false, in: win, box: box, candidates: titles) else {
            return XCTFail("could not focus row 2 title before Shift+F10")
        }
        XCTAssertTrue(box.titleFocus[1] && !box.optionsFocus[1])
        assertFirstResponderFrame(win, equals: focusedTitle)

        let result = performRealMenuTest(
            "title Shift+F10",
            mode: .keyUpTypeaheadEsc(keyCode: 109, chars: "\u{F710}", modifiers: [.shift]),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
            })

        XCTAssertEqual(result.openCount, 1)
        XCTAssertTrue(result.escPosted && !result.closedBeforeEsc, "menu stayed open until Esc was posted")
        XCTAssertTrue(result.aliveAfterKeyUp, "menu stays open after Shift+F10 keyUp")
        XCTAssertTrue(result.typeaheadHighlightObserved, "typeahead character g highlights Go to Artist (index 4)")
        XCTAssertTrue(result.menuAliveAfterFullTypeahead, "menu survives full typeahead g keyDown+keyUp before Esc")
        XCTAssertEqual(result.closeCount, 1, "exactly one menuDidClose after Esc")
        XCTAssertEqual(result.popUpReturned, false, "Esc cancelled menu tracking (popUp returned false)")
        XCTAssertEqual(menuPopupCount, 1)
        XCTAssertEqual(result.menuTitles, ["Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Artist"])
        XCTAssertFalse(result.menuTitles.contains("Remove from Playlist"))
        XCTAssertEqual(box.plays, 0, "Shift+F10 + Esc plays nothing")
        XCTAssertTrue(awaitCondition { box.titleFocus[1] && !box.optionsFocus[1] },
                      "after Esc row 2 title focus flags restored; got title=\(box.titleFocus) options=\(box.optionsFocus)")
        XCTAssertFalse(box.titleFocus[0])
        assertFirstResponderFrame(win, equals: titles[1])
        XCTAssertFalse(win.firstResponder === options[1])
    }

    func testOptionsReturnAndShiftF10RealMenuSurvivesKeyUpAndEscRestoresOptionsFocus() throws {
        guard let (win, box, _, options) = setupTwoRowWindow() else { return }
        guard let focusedOpt = focusRowControl(row: 1, options: true, in: win, box: box, candidates: options) else {
            return XCTFail("could not focus row 2 options before Return")
        }
        assertFirstResponderFrame(win, equals: focusedOpt)

        let returnResult = performRealMenuTest(
            "options Return",
            mode: .keyUpTypeaheadEsc(keyCode: 36, chars: "\r"),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 36, chars: "\r"))
            })
        XCTAssertTrue(returnResult.escPosted && !returnResult.closedBeforeEsc)
        XCTAssertTrue(returnResult.aliveAfterKeyUp, "options menu survived Return keyUp while open")
        XCTAssertEqual(returnResult.closeCount, 1)
        XCTAssertEqual(returnResult.popUpReturned, false)
        XCTAssertEqual(box.plays, 0)
        XCTAssertTrue(awaitCondition { box.optionsFocus[1] && !box.titleFocus[1] && !box.titleFocus[0] })
        assertFirstResponderFrame(win, equals: options[1])

        let shiftResult = performRealMenuTest(
            "options Shift+F10",
            mode: .keyUpTypeaheadEsc(keyCode: 109, chars: "\u{F710}", modifiers: [.shift]),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
            })
        XCTAssertTrue(shiftResult.escPosted && !shiftResult.closedBeforeEsc)
        XCTAssertTrue(shiftResult.aliveAfterKeyUp, "options menu survived Shift+F10 keyUp while open")
        XCTAssertTrue(shiftResult.typeaheadHighlightObserved && shiftResult.menuAliveAfterFullTypeahead,
                      "options menu survived full typeahead g keyDown+keyUp and highlighted item 4")
        XCTAssertEqual(shiftResult.closeCount, 1)
        XCTAssertEqual(shiftResult.popUpReturned, false)
        XCTAssertEqual(box.plays, 0)
        XCTAssertTrue(awaitCondition { box.optionsFocus[1] && !box.titleFocus[1] })
        assertFirstResponderFrame(win, equals: options[1])
        XCTAssertEqual(box.playNexts, 0)
    }

    func testRightClickOnTitleBlankAndOptionsOpensMenuAndRestoresActualEntryFocus() throws {
        guard let (win, box, titles, options) = setupTwoRowWindow() else { return }
        guard let cv = win.contentView else { return XCTFail("no contentView") }

        func rightClickMenu(at cvPoint: CGPoint) -> RealMenuEventDriver {
            let loc = cv.convert(cvPoint, to: nil)
            return performRealMenuTest(
                "right-click at \(cvPoint)",
                mode: .typeaheadEsc,
                start: {
                    self.eventSeq &+= 1
                    let down = NSEvent.mouseEvent(
                        with: .rightMouseDown, location: loc, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                        context: nil, eventNumber: self.eventSeq, clickCount: 1, pressure: 1)!
                    self.eventSeq &+= 1
                    let up = NSEvent.mouseEvent(
                        with: .rightMouseUp, location: loc, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                        context: nil, eventNumber: self.eventSeq, clickCount: 1, pressure: 0)!
                    NSApp.postEvent(down, atStart: false)
                    NSApp.postEvent(up, atStart: false)
                })
        }

        XCTAssertNotNil(focusRowControl(row: 0, options: false, in: win, box: box, candidates: titles))
        XCTAssertTrue(box.titleFocus[0])
        var expectedTitles: [String]?

        let tFrame = rectInContent(titles[1], win)
        let titleRes = rightClickMenu(at: CGPoint(x: tFrame.minX + 12, y: tFrame.midY))
        XCTAssertTrue(titleRes.escPosted && !titleRes.closedBeforeEsc)
        XCTAssertTrue(titleRes.typeaheadHighlightObserved, "right-click menu g typeahead highlights item index 4")
        XCTAssertEqual(titleRes.popUpReturned, false)
        XCTAssertEqual(titleRes.closeCount, 1)
        XCTAssertTrue(resultHasRowMenu(titleRes))
        XCTAssertEqual(box.plays, 0)
        XCTAssertEqual(box.selects, 0)
        XCTAssertTrue(awaitCondition { box.titleFocus[1] && !box.optionsFocus[1] }, "right-click title Esc restores row 2 title focus")
        assertFirstResponderFrame(win, equals: titles[1])
        expectedTitles = lastMenuTitles

        XCTAssertNotNil(focusRowControl(row: 0, options: false, in: win, box: box, candidates: titles))
        let blankRes = rightClickMenu(at: CGPoint(x: tFrame.maxX + 90, y: tFrame.midY))
        XCTAssertTrue(blankRes.escPosted && !blankRes.closedBeforeEsc)
        XCTAssertEqual(blankRes.popUpReturned, false)
        XCTAssertEqual(blankRes.menuTitles, expectedTitles ?? [])
        XCTAssertEqual(box.plays, 0)
        XCTAssertTrue(awaitCondition { box.titleFocus[1] && !box.optionsFocus[1] })
        assertFirstResponderFrame(win, equals: titles[1])

        XCTAssertNotNil(focusRowControl(row: 0, options: false, in: win, box: box, candidates: titles))
        let oFrame = rectInContent(options[1], win)
        let optRes = rightClickMenu(at: CGPoint(x: oFrame.midX, y: oFrame.midY))
        XCTAssertTrue(optRes.escPosted && !optRes.closedBeforeEsc)
        XCTAssertEqual(optRes.popUpReturned, false)
        XCTAssertEqual(optRes.menuTitles, expectedTitles ?? [])
        XCTAssertEqual(box.plays, 0)
        XCTAssertTrue(awaitCondition { box.optionsFocus[1] && !box.titleFocus[1] })
        assertFirstResponderFrame(win, equals: options[1])
    }

    private func modeIsEsc(_ mode: RealMenuEventDriver.Mode) -> Bool {
        if modeReturnsSelection(mode) { return false }
        return true
    }

    private func resultHasRowMenu(_ d: RealMenuEventDriver) -> Bool {
        d.menuTitles.contains("Play Now") && d.menuTitles.contains("Play Next")
            && d.menuTitles.contains("Add to Queue") && !d.menuTitles.contains("Remove from Playlist")
    }

    func testOptionsFocusMovedToSameRowTitleClearsOldOptionsFocusFlag() throws {
        guard let (win, box, titles, options) = setupTwoRowWindow() else { return }
        guard let focusedOpt = focusRowControl(row: 1, options: true, in: win, box: box, candidates: options) else {
            return XCTFail("could not focus row 2 options")
        }
        XCTAssertTrue(box.optionsFocus[1])
        assertFirstResponderFrame(win, equals: focusedOpt)
        guard let focusedTitle = focusRowControl(row: 1, options: false, in: win, box: box, candidates: titles) else {
            return XCTFail("could not move focus from options to same row title")
        }
        XCTAssertTrue(awaitCondition { box.titleFocus[1] && !box.optionsFocus.contains(true) },
                      "after focus moves to same row title, old options focus flag is false (no residual options focus)")
        XCTAssertFalse(box.optionsFocus[1])
        assertFirstResponderFrame(win, equals: focusedTitle)
    }

    func testRealMenuArrowAndReturnSelectsItemOnce() throws {
        guard let (win, box, titles, _) = setupTwoRowWindow() else { return }
        guard let focusedTitle = focusRowControl(row: 0, options: false, in: win, box: box, candidates: titles) else {
            return XCTFail("could not focus title")
        }
        let result = performRealMenuTest(
            "Shift+F10 full arrows + Return keyDown/keyUp",
            mode: .arrowsAndReturn,
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
            })
        XCTAssertTrue(result.arrowHighlightObserved, "real ArrowDown/ArrowUp moved highlight through menu items: \(result.highlightedIndices)")
        XCTAssertTrue(result.fullArrowAndReturnKeySequencePosted)
        XCTAssertEqual(result.popUpReturned, true, "Return after arrow highlight selects menu item (popUp returns true); \(result.debugSummary) selected=\(String(describing: result.selectedMenuIndex)) hi=\(result.highlightedIndices)")
        XCTAssertEqual(result.closeCount, 1)
        let totalItemActions = box.plays + box.playNexts + box.playLaters + box.newPlaylists + box.artists
        XCTAssertEqual(totalItemActions, 1, "highlighted menu item action invoked exactly once (plays=\(box.plays) next=\(box.playNexts) later=\(box.playLaters) newpl=\(box.newPlaylists) artists=\(box.artists))")
        if let selected = result.selectedMenuIndex, selected >= 0, selected < result.menuTitles.count {
            let title = result.menuTitles[selected]
            let perItemCount: Int
            switch title {
            case "Play Now": perItemCount = box.plays
            case "Play Next": perItemCount = box.playNexts
            case "Add to Queue": perItemCount = box.playLaters
            case "Go to Artist": perItemCount = box.artists
            default: perItemCount = totalItemActions
            }
            XCTAssertEqual(perItemCount, 1, "action invoked for highlighted item '\(title)' at index \(selected), got \(perItemCount)")
        } else {
            XCTFail("selected menu index missing/out-of-range at Return post: selected=\(String(describing: result.selectedMenuIndex)) count=\(result.menuTitles.count) hi=\(result.highlightedIndices)")
        }
        XCTAssertTrue(awaitCondition(3) { box.titleFocus[0] && !box.optionsFocus.contains(true) },
                      "after menu Return item selection, origin row title focus flag restored (not any arbitrary responder); titleFocus=\(box.titleFocus) optionsFocus=\(box.optionsFocus)")
        assertFirstResponderFrame(win, equals: focusedTitle)
    }

    func testRealMenuItemSelectionSkipsDismissFocusRestoreCallback() throws {
        let win = NSWindow(
            contentRect: NSRect(x: 220, y: 220, width: 700, height: 200),
            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        win.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 700, height: 200))
        win.makeKeyAndOrderFront(nil)
        self.window = win
        let anchorView = NSView(frame: NSRect(x: 40, y: 40, width: 200, height: 40))
        win.contentView!.addSubview(anchorView)
        let anchor = AlbumMenuAnchor()
        let driver = RealMenuEventDriver(window: win, mode: .returnFirstItem)
        guard installRealMenuSpy(driver: driver) else { return XCTFail("spy failed") }
        defer { restoreMenuPopup() }
        var actionCalls = 0
        var dismissCalls = 0
        anchor.present(
            title: "options",
            entries: [AlbumMenuEntry(title: "Play Now") { actionCalls += 1 }],
            at: NSPoint(x: 10, y: -4), in: anchorView,
            onDismiss: { dismissCalls += 1 })
        _ = awaitCondition(2) { !AlbumMenuPresentationState.shared.isOpen }
        XCTAssertFalse(driver.watchdogFired, "menu closed by Return, not emergency watchdog")
        XCTAssertEqual(driver.popUpReturned, true, "Return selects menu item")
        XCTAssertEqual(actionCalls, 1, "menu item action runs exactly once")
        XCTAssertEqual(dismissCalls, 0, "menu item selection must not run Esc-dismiss focus restoration callback; got \(dismissCalls)")
        XCTAssertFalse(AlbumMenuPresentationState.shared.isOpen)
    }

    func testShiftF10AutoRepeatIgnoredAndMenuPresentGuardedWhileOpen() throws {
        guard let (win, box, _, options) = setupTwoRowWindow() else { return }
        guard focusRowControl(row: 0, options: true, in: win, box: box, candidates: options) != nil else {
            return XCTFail("could not focus options")
        }
        XCTAssertTrue(installMenuGuard())
        defer { restoreMenuPopup(); AlbumMenuPresentationState.shared.isOpen = false }
        let s = AlbumMenuPresentationState.shared
        s.isOpen = false
        menuPopupCount = 0
        // Initial Shift+F10 keyDown plus two auto-repeat keyDowns before async present blocks run.
        NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift], isARepeat: false))
        NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift], isARepeat: true))
        NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift], isARepeat: true))
        pump(0.3)
        XCTAssertEqual(menuPopupCount, 1, "auto-repeat Shift+F10 must not queue extra menu presentations; got \(menuPopupCount)")
        s.isOpen = false
        restoreMenuPopup()

        // Direct present guard while isOpen is true:
        XCTAssertTrue(installMenuGuard())
        defer { restoreMenuPopup() }
        let anchor = AlbumMenuAnchor()
        s.isOpen = true
        menuPopupCount = 0
        anchor.present(title: "options", entries: [AlbumMenuEntry(title: "A") {}], in: options[0])
        XCTAssertEqual(menuPopupCount, 0, "present must not start a second modal menu while one is already open")
        s.isOpen = false
    }


    func testShiftF10MonitorPredicateRejectsAutoRepeatAndForeignWindow() throws {
        func ev(_ repeatFlag: Bool, shift: Bool = true, code: UInt16 = 109, winNum: Int) -> NSEvent {
            NSEvent.keyEvent(
                with: .keyDown, location: .zero, modifierFlags: shift ? [.shift] : [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: winNum,
                context: nil, characters: "\u{F710}", charactersIgnoringModifiers: "\u{F710}",
                isARepeat: repeatFlag, keyCode: code)!
        }
        XCTAssertTrue(AlbumTextMenuKeyMonitor.shouldInterceptShiftF10(
            event: ev(false, winNum: 4101), monitorWindowNumber: 4101, rowFocused: true))
        XCTAssertFalse(AlbumTextMenuKeyMonitor.shouldInterceptShiftF10(
            event: ev(true, winNum: 4101), monitorWindowNumber: 4101, rowFocused: true),
            "isARepeat Shift+F10 must be ignored")
        XCTAssertFalse(AlbumTextMenuKeyMonitor.shouldInterceptShiftF10(
            event: ev(false, winNum: 4202), monitorWindowNumber: 4101, rowFocused: true),
            "Shift+F10 from another window number must not trigger this monitor")
        XCTAssertFalse(AlbumTextMenuKeyMonitor.shouldInterceptShiftF10(
            event: ev(false, shift: false, winNum: 4101), monitorWindowNumber: 4101, rowFocused: true))
        XCTAssertFalse(AlbumTextMenuKeyMonitor.shouldInterceptShiftF10(
            event: ev(false, winNum: 4101), monitorWindowNumber: 0, rowFocused: true),
            "zero/unattached monitor window number never matches")
    }

    func testMenuTargetInvokeMarksItemSelectionForCloseDelegate() {
        let delegate = AlbumMenuCloseDelegate()
        var targetCalls = 0
        let target = AlbumMenuTarget(action: { targetCalls += 1 }, onInvoke: { delegate.didSelectItem = true })
        target.invoke()
        XCTAssertEqual(targetCalls, 1)
        XCTAssertTrue(delegate.didSelectItem)
        AlbumMenuPresentationState.shared.isOpen = true
        delegate.menuDidClose(NSMenu())
        XCTAssertFalse(delegate.externalClickClose, "no external click recorded for menu close without mouse event")
        AlbumMenuPresentationState.shared.isOpen = false
    }
}

private struct WeakMenuBox: @unchecked Sendable { weak var menu: NSMenu? }

@MainActor
private final class RealMenuEventDriver {
    enum Mode {
        case keyUpTypeaheadEsc(keyCode: UInt16, chars: String, modifiers: NSEvent.ModifierFlags = [])
        case typeaheadEsc
        case arrowsAndReturn
        case returnFirstItem
    }

    let window: NSWindow
    let mode: Mode
    weak var menu: NSMenu?
    var retainedProxy: AnyObject?
    var popUpReturned: Bool?
    var openCount = 0
    var closeCount = 0
    var closeCountAtEscPost = 0
    var highlightedIndices: [Int] = []
    var aliveAfterKeyUp = false
    var typeaheadHighlightObserved = false
    var menuAliveAfterFullTypeahead = false
    var arrowHighlightObserved = false
    var fullArrowAndReturnKeySequencePosted = false
    var selectedMenuIndex: Int? = nil
    var escPosted = false
    var closedBeforeEsc = false
    var watchdogFired = false
    var menuTitles: [String] = []
    var menuEnabled: [Bool] = []
    private var timers: [Timer] = []
    private var phase = 0
    private var typeaheadSent = false
    private var arrowDownIndex: Int?
    private var indexBeforeArrowDown: Int?
    var debugSummary: String {
        "phase=\(phase) open=\(openCount) close=\(closeCount) hi=\(highlightedIndices) escPosted=\(escPosted) closedBeforeEsc=\(closedBeforeEsc) popRet=\(String(describing: popUpReturned)) wd=\(watchdogFired) alive=\(aliveAfterKeyUp) fullTA=\(menuAliveAfterFullTypeahead)"
    }

    init(window: NSWindow, mode: Mode) {
        self.window = window
        self.mode = mode
    }

    func setMenuItems(_ titles: [String], _ enabled: [Bool]) {
        menuTitles = titles
        menuEnabled = enabled
    }

    func beginWatchdogTimer(for menu: NSMenu) {
        self.menu = menu
        let box = WeakMenuBox(menu: menu)
        let t = Timer(timeInterval: 5.0, repeats: false) { [weak self, box] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.watchdogFired = true
                box.menu?.cancelTracking()
            }
        }
        timers.append(t)
        RunLoop.main.add(t, forMode: .common)
    }

    func invalidateTimers() {
        for t in timers { t.invalidate() }
        timers.removeAll()
    }

    func menuWillOpenCallback() {
        openCount += 1
        schedule(after: 0.01) { [weak self] in self?.postOpeningInput() }
    }

    private func schedule(after interval: TimeInterval, _ body: @escaping @MainActor () -> Void) {
        let t = Timer(timeInterval: interval, repeats: false) { _ in
            MainActor.assumeIsolated { body() }
        }
        timers.append(t)
        RunLoop.main.add(t, forMode: .common)
    }

    private func postOpeningInput() {
        guard popUpReturned == nil, closeCount == 0 else { return }
        switch mode {
        case .keyUpTypeaheadEsc(let keyCode, let chars, let modifiers):
            postKey(.keyUp, keyCode: keyCode, chars: chars, modifiers: modifiers)
            phase = 1
            schedule(after: 0.04) { [weak self] in
                guard let self, self.popUpReturned == nil, self.closeCount == 0 else { return }
                self.typeaheadSent = true
                self.postKey(.keyDown, keyCode: 5, chars: "g")
            }
        case .typeaheadEsc:
            typeaheadSent = true
            phase = 1
            postKey(.keyDown, keyCode: 5, chars: "g")
        case .arrowsAndReturn:
            indexBeforeArrowDown = highlightedIndices.last
            phase = 10
            postKey(.keyDown, keyCode: 125, chars: "\u{F701}")
        case .returnFirstItem:
            selectedMenuIndex = highlightedIndices.last
            phase = 20
            postKey(.keyDown, keyCode: 36, chars: "\r")
            schedule(after: 0.04) { [weak self] in
                self?.postKey(.keyUp, keyCode: 36, chars: "\r")
            }
        }
    }

    func willHighlightCallback(index: Int, title: String? = nil) {
        highlightedIndices.append(index)
        switch mode {
        case .keyUpTypeaheadEsc, .typeaheadEsc:
            guard typeaheadSent, phase == 1, title == "Go to Artist" || (title == nil && index == 4) else { return }
            typeaheadHighlightObserved = true
            aliveAfterKeyUp = true
            phase = 2
            schedule(after: 0.03) { [weak self] in
                guard let self, self.closeCount == 0 else { return }
                self.postKey(.keyUp, keyCode: 5, chars: "g")
                self.schedule(after: 0.04) { [weak self] in
                    guard let self else { return }
                    self.menuAliveAfterFullTypeahead = self.closeCount == 0 && self.popUpReturned == nil
                    if self.menuAliveAfterFullTypeahead { self.postEscape() }
                }
            }
        case .arrowsAndReturn:
            guard index >= 0 else { return }
            if phase == 10, index != indexBeforeArrowDown {
                arrowDownIndex = index
                phase = 11
                schedule(after: 0.03) { [weak self] in
                    guard let self, self.closeCount == 0 else { return }
                    self.postKey(.keyUp, keyCode: 125, chars: "\u{F701}")
                    self.schedule(after: 0.03) { [weak self] in
                        guard let self, self.closeCount == 0 else { return }
                        self.phase = 12
                        self.postKey(.keyDown, keyCode: 126, chars: "\u{F700}")
                    }
                }
            } else if phase == 12, let down = arrowDownIndex, index != down {
                phase = 13
                schedule(after: 0.03) { [weak self] in
                    guard let self, self.closeCount == 0 else { return }
                    self.postKey(.keyUp, keyCode: 126, chars: "\u{F700}")
                    self.schedule(after: 0.03) { [weak self] in
                        guard let self, self.closeCount == 0 else { return }
                        let liveIndex = self.menu.flatMap { m in m.highlightedItem.map { m.index(of: $0) } } ?? -1
                        guard liveIndex >= 0 else {
                            // Live highlight dropped transiently: re-apply ArrowDown and let callbacks drive next step.
                            self.indexBeforeArrowDown = liveIndex
                            self.phase = 10
                            self.postKey(.keyDown, keyCode: 125, chars: "\u{F701}")
                            return
                        }
                        self.selectedMenuIndex = liveIndex
                        self.arrowHighlightObserved = (self.arrowDownIndex != liveIndex)
                        self.fullArrowAndReturnKeySequencePosted = true
                        self.postKey(.keyDown, keyCode: 36, chars: "\r")
                        self.schedule(after: 0.04) { [weak self] in
                            self?.postKey(.keyUp, keyCode: 36, chars: "\r")
                        }
                    }
                }
            }
        case .returnFirstItem:
            break
        }
    }

    func menuDidCloseCallback() {
        closeCount += 1
        if !escPosted && !modeReturnsSelection(mode) { closedBeforeEsc = true }
    }

    private func postEscape() {
        guard closeCount == 0 else { return }
        closeCountAtEscPost = closeCount
        escPosted = true
        postKey(.keyDown, keyCode: 53, chars: "\u{1b}")
        postKey(.keyUp, keyCode: 53, chars: "\u{1b}")
    }

    private func postKey(
        _ type: NSEvent.EventType, keyCode: UInt16, chars: String,
        modifiers: NSEvent.ModifierFlags = []
    ) {
        guard let ev = NSEvent.keyEvent(
            with: type, location: .zero, modifierFlags: modifiers,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
            context: nil, characters: chars,
            charactersIgnoringModifiers: chars, isARepeat: false, keyCode: keyCode) else { return }
        NSApp.postEvent(ev, atStart: false)
    }
}

private func modeReturnsSelection(_ mode: RealMenuEventDriver.Mode) -> Bool {
    switch mode {
    case .arrowsAndReturn, .returnFirstItem: return true
    default: return false
    }
}

private final class RealMenuDelegateProxy: NSObject, NSMenuDelegate {
    private let original: NSMenuDelegate?
    private let driver: RealMenuEventDriver

    init(original: NSMenuDelegate?, driver: RealMenuEventDriver) {
        self.original = original
        self.driver = driver
        super.init()
    }

    @objc func menuWillOpen(_ menu: NSMenu) {
        original?.menuWillOpen?(menu)
        MainActor.assumeIsolated { driver.menuWillOpenCallback() }
    }

    @objc func menuDidClose(_ menu: NSMenu) {
        original?.menuDidClose?(menu)
        MainActor.assumeIsolated { driver.menuDidCloseCallback() }
    }

    @objc func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        let idx = item.flatMap { menu.index(of: $0) } ?? -1
        let title = item?.title
        original?.menu?(menu, willHighlight: item)
        MainActor.assumeIsolated { driver.willHighlightCallback(index: idx, title: title) }
    }
}

@MainActor
private final class AlbumFakeQueuePlayer: QueuePlayer {
    var volume: Double = 1
    var currentTime: TimeInterval = 0
    var onTimeUpdate: ((TimeInterval, TimeInterval?) -> Void)?
    var onPlaybackStatusChange: ((QueuePlaybackStatus) -> Void)?
    var onItemEnd: (() -> Void)?
    var playCalls = 0
    func replaceItems(with urls: [URL]) {}
    func play() { playCalls += 1 }
    func pause() {}
    func seek(to seconds: TimeInterval) {}
    func invalidate() {}
}

@MainActor
private final class AlbumFakeNowPlayingCenter: NowPlayingCentering {
    func registerCommands(_ handlers: RemoteCommandHandlers) {}
    func update(item: Music?, currentTime: TimeInterval, duration: TimeInterval, rate: Double) {}
}

private final class PendingAvailabilityGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<TrackAvailability, Never>?
    private var gateTrackID: String
    private(set) var requestedTrackIDs: [String] = []

    init(gateTrackID: String) { self.gateTrackID = gateTrackID }

    private func sync<T>(_ body: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        return body()
    }

    func check(_ track: Music) async -> TrackAvailability {
        if track.id == gateTrackID {
            return await withCheckedContinuation { cont in
                sync {
                    continuation = cont
                    requestedTrackIDs.append(track.id)
                }
            }
        }
        sync { requestedTrackIDs.append(track.id) }
        return .available
    }

    var hasPendingRequest: Bool {
        sync { continuation != nil }
    }

    func resolveGate(_ value: TrackAvailability) {
        let c = sync { () -> CheckedContinuation<TrackAvailability, Never>? in
            let current = continuation
            continuation = nil
            return current
        }
        c?.resume(returning: value)
    }
}

private struct AlbumScreenIntegrationHost: View {
    let album: Album
    let router: ResonantRouter
    let engine: PlaybackEngine
    var trackAvailability: ((Music) async -> TrackAvailability)? = nil
    var onArtistCallback: ((String) -> Void)? = nil
    var windowSize: CGSize = CGSize(width: 900, height: 600)

    var body: some View {
        Group {
            if case .album = router.route {
                AlbumScreen(
                    album: album, spacing: .cozy, engine: engine, router: router,
                    onBack: {
                        if router.canGoBack { router.back() } else { router.go(.albums) }
                    },
                    onArtist: { name in
                        onArtistCallback?(name)
                        router.go(.artist(name))
                    },
                    playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
                    trackAvailability: trackAvailability)
            } else {
                ResonantText("route: \(router.route.label)", style: .body)
                    .accessibilityIdentifier("non-album-route-marker")
            }
        }
        .background(ResonantEscapeKeyMonitor(
            isActive: ResonantDetailEscapePolicy.allowsEscape(
                route: router.route, isPresentingSheet: false),
            isSuppressed: { ts in AlbumMenuPresentationState.shared.shouldSuppressEscape(eventTimestamp: ts) },
            onEscape: {
                guard ResonantDetailEscapePolicy.allowsEscape(
                    route: router.route, isPresentingSheet: false,
                    isPresentingMenu: AlbumMenuPresentationState.shared.isOpen) else { return }
                if router.canGoBack { router.back() } else { router.go(.albums) }
            }))
        .environment(\.resonantWindowSize, windowSize)
    }
}

extension AlbumActionAndTitleHitTests {
    private func makeAlbumHostWindow(
        _ album: Album,
        router: ResonantRouter,
        engine: PlaybackEngine,
        trackAvailability: ((Music) async -> TrackAvailability)? = nil,
        windowSize: CGSize = CGSize(width: 900, height: 600)
    ) -> NSWindow {
        let size = windowSize
        let win = host(
            AlbumScreenIntegrationHost(
                album: album, router: router, engine: engine,
                trackAvailability: trackAvailability, windowSize: size)
            .frame(width: size.width, height: size.height),
            size: size)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        _ = awaitCondition {
            self.focusableKVPs(in: win).contains {
                abs(self.rectInContent($0, win).width - 84) < 1
                    && abs(self.rectInContent($0, win).height - 56) < 1
            }
        }
        return win
    }

    private func titleKVPs(in win: NSWindow) -> [NSView] {
        focusableKVPs(in: win)
            .filter { abs(rectInContent($0, win).height - 26) < 1 }
            .sorted { rectInContent($0, win).minY < rectInContent($1, win).minY }
    }

    private func optionKVP(matchingTitle title: NSView, in win: NSWindow) -> NSView? {
        let tf = rectInContent(title, win)
        return focusableKVPs(in: win).first {
            let f = rectInContent($0, win)
            return abs(f.width - 84) < 2 && abs(f.midY - tf.midY) < 10
        }
    }

    private func scrollDown(_ win: NSWindow, pixels: Int32) {
        guard let cv = win.contentView else { return }
        func findScroll(_ v: NSView) -> NSScrollView? {
            if let sv = v as? NSScrollView { return sv }
            for sub in v.subviews { if let found = findScroll(sub) { return found } }
            return nil
        }
        guard let scroll = findScroll(cv), let doc = scroll.documentView else {
            XCTFail("no NSScrollView found in AlbumScreen host")
            return
        }
        let maxY = max(0, doc.bounds.height - scroll.contentView.bounds.height)
        let targetY = min(maxY, CGFloat(pixels))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: targetY))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func focusView(
        _ target: NSView, in win: NSWindow, until predicate: @escaping () -> Bool
    ) -> Bool {
        win.makeFirstResponder(target)
        return awaitCondition(2) { predicate() }
    }

    private func makeTestEngine() -> (PlaybackEngine, AlbumFakeQueuePlayer) {
        let player = AlbumFakeQueuePlayer()
        let engine = PlaybackEngine(
            playerFactory: { player }, timeSource: { 0 },
            nowPlaying: AlbumFakeNowPlayingCenter())
        return (engine, player)
    }

    func testAlbumScreenOptionsToSameRowTitleLeavesNoStaleOptionsAndPersistsTrack() throws {
        let album = makeAlbum()
        let targetID = album.tracks[1].id
        let router = ResonantRouter(initial: .album(album.id))
        router.updateAlbumDetailState(for: album.id) { $0.focusedTarget = .options(targetID) }
        let (engine, _) = makeTestEngine()
        let win = makeAlbumHostWindow(album, router: router, engine: engine)
        guard let cv = win.contentView,
              let optAnchor = AlbumFocusTargetLookup.anchor(for: .options(targetID), in: cv),
              let optRect = AlbumFocusTargetLookup.rectInContent(optAnchor, win) else {
            return XCTFail("missing options anchor for target row")
        }
        let initialOptionsFocused = awaitCondition(3) {
            guard win.firstResponder as? NSView != nil,
                  let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), optRect)
                && router.albumDetailState(for: album.id).focusedTarget == .options(targetID)
        }
        XCTAssertTrue(initialOptionsFocused, "initial options restore reaches real firstResponder on the target row's options frame")

        let titles = titleKVPs(in: win)
        guard titles.count > 1 else { return XCTFail("no title KVPs") }
        let sameRowTitle = titles[1]
        let titleRect = rectInContent(sameRowTitle, win)
        XCTAssertTrue(focusView(sameRowTitle, in: win) {
            guard let fr = win.firstResponder as? NSView else { return false }
            return router.albumDetailState(for: album.id).focusedTarget == .track(targetID)
                && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), titleRect)
        }, "title focus after options moves real firstResponder to target title and updates router to .track")

        // Disappear without intermediate blur: stale local options state must not overwrite .track.
        win.contentView = NSView(frame: win.contentView?.bounds ?? .zero)
        XCTAssertEqual(router.albumDetailState(for: album.id).focusedTarget, .track(targetID),
                       "persistState on disappear keeps .track, not stale .options")
    }

    func testAlbumScreenRealShiftF10ThroughAlbumScreenAndConsecutiveEscape() throws {
        let album = makeAlbum()
        let router = ResonantRouter(initial: .albums)
        router.go(.album(album.id))
        XCTAssertTrue(router.canGoBack)
        let (engine, player) = makeTestEngine()
        let win = makeAlbumHostWindow(album, router: router, engine: engine)
        let titles = titleKVPs(in: win)
        guard titles.count > 2 else { return XCTFail("need at least 3 title KVPs") }
        guard focusView(titles[2], in: win, until: {
            router.albumDetailState(for: album.id).focusedTarget == .track(album.tracks[2].id)
        }) else { return XCTFail("could not focus row 3 title in AlbumScreen") }

        let result = performRealMenuTest(
            "AlbumScreen title Shift+F10 consecutive Esc",
            mode: .keyUpTypeaheadEsc(keyCode: 109, chars: "\u{F710}", modifiers: [.shift]),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
            })

        XCTAssertTrue(result.aliveAfterKeyUp, "AlbumScreen menu survived Shift+F10 keyUp")
        XCTAssertTrue(result.escPosted && !result.closedBeforeEsc)
        XCTAssertEqual(result.popUpReturned, false, "menu dismissed by first Esc")
        XCTAssertEqual(result.menuTitles, ["Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Artist"])
        XCTAssertEqual(player.playCalls, 0, "menu + Esc never plays track")

        XCTAssertTrue(router.route == .album(album.id), "first Esc only closed menu and stayed on Album before second Esc")
        NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 53, chars: "\u{1b}"))
        NSApp.sendEvent(self.keyEvent(win, type: .keyUp, keyCode: 53, chars: "\u{1b}"))
        let backedOut = awaitCondition(3) { router.route == .albums }
        XCTAssertTrue(backedOut, "second consecutive Esc goes Back instead of being swallowed by stale suppression; route=\(router.route) isOpen=\(AlbumMenuPresentationState.shared.isOpen)")
        if router.route != .albums {
            router.go(.albums)
        }
        XCTAssertFalse(AlbumMenuPresentationState.shared.isOpen)
    }

    func testAlbumScreenRealArrowDownMovesFocusAndSelectionThroughScreenHandlers() throws {
        let album = makeAlbum()
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeTestEngine()
        let win = makeAlbumHostWindow(album, router: router, engine: engine)
        let titles = titleKVPs(in: win)
        guard titles.count >= 3 else { return XCTFail("missing titles") }
        XCTAssertTrue(focusView(titles[0], in: win) {
            router.albumDetailState(for: album.id).focusedTarget == .track(album.tracks[0].id)
        })
        NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 125, chars: "\u{F701}"))
        let moved = awaitCondition(2) {
            router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs == [album.tracks[1].id]
        }
        XCTAssertTrue(moved, "ArrowDown through AlbumScreen .onKeyPress moves focus/selection to next track; got \(router.albumDetailState(for: album.id).trackInteraction.selectedTrackIDs)")
        XCTAssertEqual(player.playCalls, 0)
    }

    func testAlbumScreenCollapsedHeaderAppearsOnDeepScroll() throws {
        let album = makeAlbum(title: "Long Island City", trackTitles: (0..<20).map { "Track \($0) With A Longer Name" })
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, _) = makeTestEngine()
        let win = makeAlbumHostWindow(album, router: router, engine: engine)
        guard let cv = win.contentView else { return XCTFail("no contentView") }
        func findScroll(_ v: NSView) -> NSScrollView? {
            if let sv = v as? NSScrollView { return sv }
            for sub in v.subviews { if let f = findScroll(sub) { return f } }
            return nil
        }
        guard let scroll = findScroll(cv) else { return XCTFail("no NSScrollView") }
        let initialScrollTop = rectInContent(scroll, win).minY
        scrollDown(win, pixels: 900)
        let scrolledDeep = awaitCondition(3) {
            scroll.contentView.bounds.origin.y > 200
                && router.albumDetailState(for: album.id).scrollOffset > 200
        }
        XCTAssertTrue(scrolledDeep, "deep scroll updates clip origin and persisted scrollOffset (scrollOffset=\(router.albumDetailState(for: album.id).scrollOffset), clipOriginY=\(scroll.contentView.bounds.origin.y))")
        XCTAssertEqual(rectInContent(scroll, win).minY, initialScrollTop, accuracy: 0.5,
                       "sticky compact header overlays ScrollView without pushing its frame origin by \(ResonantDetailLayout.compactHeaderHeight) pt")
    }

    func testAlbumScreenPendingMissingTrackDisablesUnsafeActionsUntilResolved() throws {
        let album = makeAlbum()
        let gate = PendingAvailabilityGate(gateTrackID: album.tracks[0].id)
        let router = ResonantRouter(initial: .album(album.id))
        let (engine, player) = makeTestEngine()
        let win = makeAlbumHostWindow(album, router: router, engine: engine, trackAvailability: { track in
            await gate.check(track)
        })
        XCTAssertTrue(awaitCondition { gate.hasPendingRequest }, "track 0 availability check is in flight")

        let titles = titleKVPs(in: win)
        guard let t0Title = titles.first else { return XCTFail("no title KVP") }

        // Pending track Return must not play.
        XCTAssertTrue(focusView(t0Title, in: win) {
            router.albumDetailState(for: album.id).focusedTarget == .track(album.tracks[0].id)
                && abs(self.rectInContent(win.firstResponder as? NSView ?? t0Title, win).minX - self.rectInContent(t0Title, win).minX) < 0.5
        })
        NSApp.sendEvent(keyEvent(win, type: .keyDown, keyCode: 36, chars: "\r"))
        NSApp.sendEvent(keyEvent(win, type: .keyUp, keyCode: 36, chars: "\r"))
        XCTAssertFalse(awaitCondition(0.2) { player.playCalls > 0 }, "Return on pending track does not play before availability resolves")

        // Pending track Shift+F10 menu disables unsafe playback items, keeps metadata actions.
        func openMenuAndEscOnRow0() -> RealMenuEventDriver {
            _ = self.focusView(t0Title, in: win) {
                router.albumDetailState(for: album.id).focusedTarget == .track(album.tracks[0].id)
            }
            return self.performRealMenuTest(
                "pending row 0 menu",
                mode: .keyUpTypeaheadEsc(keyCode: 109, chars: "\u{F710}", modifiers: [.shift]),
                start: {
                    NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 109, chars: "\u{F710}", modifiers: [.shift]))
                })
        }

        let pendingMenu = openMenuAndEscOnRow0()
        XCTAssertEqual(pendingMenu.menuTitles.count, 5)
        XCTAssertEqual(pendingMenu.menuEnabled.count, 5)
        XCTAssertTrue(pendingMenu.escPosted && !pendingMenu.closedBeforeEsc)
        XCTAssertEqual(pendingMenu.menuEnabled, [false, false, false, true, true],
                       "pending track disables Play Now/Next/Add to Queue, keeps Add to Playlist and Go to Artist enabled")

        // Resolve as missing -> stays disabled and never played.
        gate.resolveGate(.missing)
        let resolvedMenu = openMenuAndEscOnRow0()
        XCTAssertEqual(resolvedMenu.menuEnabled, [false, false, false, true, true])
        XCTAssertEqual(player.playCalls, 0)
        XCTAssertEqual(router.route, .album(album.id))
    }
    private func albumRowTitleKVP(rowIndex: Int, in win: NSWindow) -> NSView? {
        guard let cv = win.contentView else { return nil }
        var bodies: [CGRect] = []
        func walk(_ v: NSView) {
            if v is TrackRowPointerNSView {
                let r = rectInContent(v, win)
                if r.width > 500 && abs(r.height - 56) < 1 { bodies.append(r) }
            }
            for s in v.subviews { walk(s) }
        }
        walk(cv)
        let sorted = bodies.sorted { $0.minY < $1.minY }
        guard rowIndex < sorted.count else { return nil }
        let body = sorted[rowIndex]
        return focusableKVPs(in: win).first { c in
            let f = rectInContent(c, win)
            return abs(f.height - CollectionTrackRowLayout.albumTitleLineHeight) < 1.5
                && abs(f.midY - body.midY) < 16
        }
    }

    private func albumArtistCreditKVP(in win: NSWindow) -> NSView? {
        guard let cv = win.contentView,
              let anchor = AlbumFocusTargetLookup.anchor(for: .artistCredit, in: cv),
              let ar = AlbumFocusTargetLookup.rectInContent(anchor, win) else { return nil }
        return focusableKVPs(in: win).first {
            AlbumFocusTargetLookup.rectsMatch(rectInContent($0, win), ar)
        }
    }

    @discardableResult
    private func focusControlForTarget(_ target: DetailFocusTarget, in win: NSWindow, router: ResonantRouter) -> NSView? {
        guard let cv = win.contentView, let anchor = AlbumFocusTargetLookup.anchor(for: target, in: cv),
              let ar = AlbumFocusTargetLookup.rectInContent(anchor, win) else { return nil }
        let ok = awaitCondition(3) {
            let _ = restoreAppKitFocus(in: win, matching: ar)
            guard let fr = win.firstResponder as? NSView else { return false }
            return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), ar)
                && router.albumDetailState(for: self.albumIDForRouter(router)).focusedTarget == target
        }
        return ok ? win.firstResponder as? NSView : nil
    }

    private func albumIDForRouter(_ router: ResonantRouter) -> String {
        if case .album(let id) = router.route { return id }
        return ""
    }

    func testAlbumScreenArtistRoundTripRestoresTrackOptionsAndArtistCreditAcrossSpecSizes() throws {
        // Non-pre-seeded user baseline: scroll real clip and focus real controls, then navigate Artist and back.
        let sizes: [CGSize] = [
            CGSize(width: 900, height: 600),
            CGSize(width: 1100, height: 700),
            CGSize(width: 1440, height: 900),
        ]
        for size in sizes {
            let names = (0..<30).map { "Track \($0) for Round Trip" }
            let album = makeAlbum(title: "Long Island City", trackTitles: names)
            for targetKind in ["track", "options", "artistCredit"] {
                window?.orderOut(nil)
                window?.contentView = nil
                let router = ResonantRouter(initial: .album(album.id))
                let (engine, _) = makeTestEngine()
                let scrollY: CGFloat = targetKind == "artistCredit" ? 0 : 140
                let targetRowIndex = 4
                let targetID = album.tracks[targetRowIndex].id
                let expectedFocus: DetailFocusTarget = targetKind == "track" ? .track(targetID)
                    : targetKind == "options" ? .options(targetID) : .artistCredit
                let win = makeAlbumHostWindow(album, router: router, engine: engine, windowSize: size)
                guard let scroll = findScrollViewInContent(win.contentView!) else {
                    return XCTFail("no NSScrollView found in AlbumScreen host")
                }
                // User-like scroll to baseline offset without pre-seeding router state:
                scroll.contentView.scroll(to: NSPoint(x: 0, y: scrollY))
                scroll.reflectScrolledClipView(scroll.contentView)
                guard let titleKVP = awaitOptional(3, { self.albumRowTitleKVP(rowIndex: targetRowIndex, in: win) }) else {
                    return XCTFail("row 4 title KVP not found")
                }
                win.makeFirstResponder(titleKVP)
                if targetKind != "track" {
                    let destFocus: DetailFocusTarget = targetKind == "options" ? .options(targetID) : .artistCredit
                    _ = focusControlForTarget(destFocus, in: win, router: router)
                }
                let focusReadyBeforeLeave = awaitCondition(2) {
                    guard let fr = win.firstResponder as? NSView else { return false }
                    return router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                        && self.rectInContent(fr, win).height > 10
                }
                guard focusReadyBeforeLeave, let focusedNow = win.firstResponder as? NSView else {
                    return XCTFail("target control not focused before departure for \(targetKind); routerFocus=\(String(describing: router.albumDetailState(for: album.id).focusedTarget))")
                }
                let expectedRect = rectInContent(focusedNow, win)

                let initialReady = awaitCondition(3) {
                    let realY = scroll.contentView.bounds.origin.y
                    guard abs(realY - scrollY) <= 0.5,
                          abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5,
                          router.albumDetailState(for: album.id).focusedTarget == expectedFocus,
                          let fr = win.firstResponder as? NSView else { return false }
                    return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), expectedRect)
                }
                XCTAssertTrue(initialReady, "\(Int(size.width))x\(Int(size.height)) \(targetKind) real user baseline clip=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset) fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) expected=\(expectedRect)")
                guard initialReady else { continue }
                let beforeFrame = rectInContent(win.firstResponder as! NSView, win)

                router.go(.artist(album.albumArtist))
                XCTAssertTrue(awaitCondition(3) { if case .artist = router.route { return true }; return false })
                router.back()

                let restored = awaitCondition(4) {
                    guard let liveScroll = self.findScrollViewInContent(win.contentView!) else { return false }
                    let liveY = liveScroll.contentView.bounds.origin.y
                    return router.route == .album(album.id)
                          && abs(liveY - scrollY) <= 0.5
                          && abs(router.albumDetailState(for: album.id).scrollOffset - scrollY) <= 0.5
                          && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                          && (win.firstResponder as? NSView).map {
                              AlbumFocusTargetLookup.rectsMatch(self.rectInContent($0, win), beforeFrame)
                          } == true
                }
                let liveAfter = findScrollViewInContent(win.contentView!)?.contentView.bounds.origin.y ?? -1
                XCTAssertTrue(restored, "\(Int(size.width))x\(Int(size.height)) \(targetKind) exact round-trip failed on live NSScrollView: clipY=\(liveAfter) routerY=\(router.albumDetailState(for: album.id).scrollOffset) fr=\(String(describing: (win.firstResponder as? NSView).map { self.rectInContent($0, win) })) before=\(beforeFrame)")
                if targetKind != "artistCredit", let liveScrollAfter = findScrollViewInContent(win.contentView!) {
                    XCTAssertEqual(liveScrollAfter.contentView.bounds.origin.y, scrollY, accuracy: 0.5)
                    XCTAssertEqual(router.albumDetailState(for: album.id).scrollOffset, scrollY, accuracy: 0.5)
                }
            }
        }
    }

    private func findScrollViewInContent(_ v: NSView) -> NSScrollView? {
        if let sv = v as? NSScrollView { return sv }
        for sub in v.subviews { if let f = findScrollViewInContent(sub) { return f } }
        return nil
    }

    private func awaitOptional<T>(_ timeout: TimeInterval, _ body: () -> T?) -> T? {
        if let v = body() { return v }
        let deadline = Date(timeIntervalSinceNow: timeout)
        while Date() < deadline {
            _ = awaitCondition(0.05) { body() != nil }
            if let v = body() { return v }
        }
        return body()
    }

    func testAlbumScreenArtistRoundTripKeepsExactScrollAndFrameAtHighOffsets() throws {
        let names = (0..<30).map { "Track \($0) Scroll Race Probe" }
        let album = makeAlbum(title: "Long Island City", trackTitles: names)
        let scrollTargets: [CGFloat] = [300, 520, 680, 820]
        for scrollY in scrollTargets {
            let rowIndex = min(album.trackPresentation.count - 1, max(0, Int(scrollY / 56) + 2))
            let targetID = album.trackPresentation[rowIndex].track.id
            for kind in ["track", "options"] {
                window?.orderOut(nil)
                window?.contentView = nil
                let router = ResonantRouter(initial: .album(album.id))
                let (engine, _) = makeTestEngine()
                router.updateAlbumDetailState(for: album.id) { st in
                    st.scrollOffset = scrollY
                    st.focusedTarget = kind == "track" ? .track(targetID) : .options(targetID)
                }
                let win = makeAlbumHostWindow(album, router: router, engine: engine, windowSize: CGSize(width: 900, height: 600))
                guard let scroll = findScrollViewInContent(win.contentView!) else { return XCTFail("no NSScrollView") }
                let expectedFocus: DetailFocusTarget = kind == "track" ? .track(targetID) : .options(targetID)
                let initialSettled = awaitCondition(3) {
                    guard let fr = win.firstResponder as? NSView,
                          let cv = win.contentView,
                          let anchor = AlbumFocusTargetLookup.anchor(for: expectedFocus, in: cv),
                          let ar = AlbumFocusTargetLookup.rectInContent(anchor, win) else { return false }
                    let realY = scroll.contentView.bounds.origin.y
                    return AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), ar)
                        && abs(realY - scrollY) <= 0.5
                        && abs(router.albumDetailState(for: album.id).scrollOffset - realY) <= 0.5
                }
                XCTAssertTrue(initialSettled, "initial focus/scroll settled at scrollY \(scrollY) \(kind); clipY=\(scroll.contentView.bounds.origin.y) routerY=\(router.albumDetailState(for: album.id).scrollOffset)")
                guard initialSettled else { continue }
                let frB = win.firstResponder as! NSView
                let frameBefore = rectInContent(frB, win)
                let scrollBefore = scroll.contentView.bounds.origin.y

                router.go(.artist(album.albumArtist))
                XCTAssertTrue(awaitCondition(3) { if case .artist = router.route { return true }; return false })
                router.back()

                let settledAfter = awaitCondition(4) {
                    guard let liveScroll = self.findScrollViewInContent(win.contentView!), let fr = win.firstResponder as? NSView else { return false }
                    return router.route == .album(album.id)
                        && router.albumDetailState(for: album.id).focusedTarget == expectedFocus
                        && AlbumFocusTargetLookup.rectsMatch(self.rectInContent(fr, win), frameBefore)
                        && abs(liveScroll.contentView.bounds.origin.y - scrollBefore) <= 0.5
                }
                XCTAssertTrue(settledAfter, "\(kind) scrollY \(scrollY): exact frame/scroll restored after Artist return on live NSScrollView")
                guard let frA = win.firstResponder as? NSView,
                      let liveScrollAfter = findScrollViewInContent(win.contentView!) else { XCTFail("missing responder/live scroll after return"); continue }
                let frameAfter = rectInContent(frA, win)
                let scrollAfter = liveScrollAfter.contentView.bounds.origin.y
                XCTAssertEqual(frameAfter.minX, frameBefore.minX, accuracy: 0.5)
                XCTAssertEqual(frameAfter.midY, frameBefore.midY, accuracy: 0.5)
                XCTAssertEqual(scrollAfter, scrollBefore, accuracy: 0.5)
            }
        }
    }

    func testTitleLightWeightRuleMatchesRenderedFontWeight() {
        XCTAssertTrue(AlbumDetailLayout.usesLightTitleWeight(size: 64, isCJK: false, compact: true))
        XCTAssertFalse(AlbumDetailLayout.usesLightTitleWeight(size: 68, isCJK: false, compact: true))
        XCTAssertTrue(AlbumDetailLayout.usesLightTitleWeight(size: 104, isCJK: false, compact: false))
        XCTAssertFalse(AlbumDetailLayout.usesLightTitleWeight(size: 132, isCJK: false, compact: false))
        XCTAssertTrue(AlbumDetailLayout.usesLightTitleWeight(size: 112, isCJK: true, compact: false))

        let fontLight = HomeTitleTypography.font(size: 64, isCJK: false, light: true)
        let fontExtraLight = HomeTitleTypography.font(size: 132, isCJK: false, light: false)
        XCTAssertNotEqual(fontLight.fontName, fontExtraLight.fontName,
                          "BarlowCondensed-Light and ExtraLight resolve distinct font faces")

        let plan = AlbumDetailLayout.headerPlan(
            title: "A Reasonably Long Album Title With Several Words (Deluxe Edition)",
            artist: "Wayne Holloway", hasPlaylistActions: true,
            windowSize: CGSize(width: 1440, height: 900), pixelScale: 2,
            measureTitle: { text, size, isCJK in
                HomeTitleTypography.width(
                    text, size: size, isCJK: isCJK,
                    light: AlbumDetailLayout.usesLightTitleWeight(size: size, isCJK: isCJK, compact: false))
            },
            measureUI: { text, size in
                NSAttributedString(string: text, attributes: [
                    .font: NSFont(name: "BarlowCondensed-Regular", size: size) ?? .systemFont(ofSize: size)
                ]).size().width
            })
        let layout = plan.titleLayout
        XCTAssertEqual(layout.usesLightWeight, AlbumDetailLayout.usesLightTitleWeight(size: layout.fontSize, isCJK: layout.isCJK, compact: plan.isCompact))
        for line in layout.lines {
            let w = HomeTitleTypography.width(line, size: layout.fontSize, isCJK: layout.isCJK, light: layout.usesLightWeight)
            XCTAssertLessThanOrEqual(w, plan.titleWidth + 2.5)
        }
    }
    func testAlbumCompactHeaderContainsWorkingArtistLink() {
        let album = makeAlbum(title: "Long Island City")
        var visited: [String] = []
        let view = AlbumCompactHeader(album: album, gutter: 32, onArtist: { visited.append($0) }, onPlay: {})
        var buttons: [ResonantArtistButton] = []
        func walk(_ mirror: Mirror, depth: Int) {
            if depth > 20 { return }
            for child in mirror.children {
                if let b = child.value as? ResonantArtistButton { buttons.append(b) }
                walk(Mirror(reflecting: child.value), depth: depth + 1)
            }
        }
        walk(Mirror(reflecting: view.body), depth: 0)
        XCTAssertTrue(buttons.contains(where: { $0.name == album.albumArtist }),
                      "collapsed compact header body contains Artist link button for \(album.albumArtist)")
        if let target = buttons.first(where: { $0.name == album.albumArtist }) {
            target.action()
        }
        XCTAssertEqual(visited, [album.albumArtist], "compact Artist link invokes album Artist navigation")
    }

    func testArtistRowRealMenuEscRestoresOptionsFocusWithoutPlayback() throws {
        let track = Music(id: "ar1", url: URL(fileURLWithPath: "/tmp/ar1.m4a"), title: "Artist Song",
                          artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                          duration: 120, artworkData: nil)
        let box = TwoRowMenuBox()
        let row = ResonantTrackRow(
            variant: .artist, number: 1, track: track,
            playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
            onPlay: { box.plays += 1 },
            onOpenArtist: { },
            onOptionsFocusChange: { box.optionsFocus[0] = $0 },
            revealsActions: true)
            .frame(width: 1000, height: 56)
            .environment(\.resonantWindowSize, CGSize(width: 1000, height: 700))
        let win = host(row, size: CGSize(width: 1000, height: 56))
        win.makeKeyAndOrderFront(nil)
        pump(0.1)
        guard let optKVP = focusableKVPs(in: win).first(where: { abs(self.rectInContent($0, win).width - 84) < 2 }) else {
            return XCTFail("artist options KVP missing")
        }
        win.makeFirstResponder(optKVP)
        XCTAssertTrue(awaitCondition(2) { box.optionsFocus[0] }, "artist options control focused before Return")
        let result = performRealMenuTest(
            "artist options Return Esc",
            mode: .keyUpTypeaheadEsc(keyCode: 36, chars: "\r"),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 36, chars: "\r"))
            })
        XCTAssertTrue(result.escPosted && !result.closedBeforeEsc)
        XCTAssertEqual(result.popUpReturned, false)
        XCTAssertEqual(box.plays, 0, "Artist options menu + Esc never plays")
        XCTAssertTrue(result.menuTitles == ["Play Now", "Play Next", "Add to Queue", "Add to Playlist", "Go to Artist"] && !result.menuTitles.contains("Remove from Playlist"),
                      "Artist menu items populated without Playlist removal; got \(result.menuTitles)")
        XCTAssertTrue(awaitCondition { box.optionsFocus[0] }, "Artist options focus flag restored after menu Esc")
        assertFirstResponderFrame(win, equals: optKVP)
    }

    func testPlaylistRowRealMenuEscKeepsRemovalActionAndRestoresFocusWithoutExecuting() throws {
        let track = Music(id: "pl1", url: URL(fileURLWithPath: "/tmp/pl1.m4a"), title: "Playlist Song",
                          artist: "Artist", albumArtist: "Artist", albumTitle: "Album", year: nil,
                          duration: 120, artworkData: nil)
        let box = TwoRowMenuBox()
        var removes = 0
        let row = ResonantTrackRow(
            variant: .playlist, number: 1, track: track,
            playlistActions: PlaylistActions(playlists: [], onAdd: { _, _ in }, onNew: { _ in }),
            onPlay: { box.plays += 1 },
            onRemove: { removes += 1 },
            onOpenArtist: { },
            onOptionsFocusChange: { box.optionsFocus[0] = $0 },
            revealsActions: true)
            .frame(width: 1000, height: 56)
            .environment(\.resonantWindowSize, CGSize(width: 1000, height: 700))
        let win = host(row, size: CGSize(width: 1000, height: 56))
        win.makeKeyAndOrderFront(nil)
        pump(0.1)
        guard let optKVP = focusableKVPs(in: win).first(where: { abs(self.rectInContent($0, win).width - 84) < 2 }) else {
            return XCTFail("playlist options KVP missing")
        }
        win.makeFirstResponder(optKVP)
        XCTAssertTrue(awaitCondition(2) { box.optionsFocus[0] })
        let result = performRealMenuTest(
            "playlist options Return Esc",
            mode: .keyUpTypeaheadEsc(keyCode: 36, chars: "\r"),
            start: {
                NSApp.sendEvent(self.keyEvent(win, type: .keyDown, keyCode: 36, chars: "\r"))
            })
        XCTAssertTrue(result.escPosted && !result.closedBeforeEsc)
        XCTAssertEqual(result.popUpReturned, false)
        XCTAssertEqual(box.plays, 0)
        XCTAssertEqual(removes, 0, "Playlist Esc must not execute Remove from Playlist")
        XCTAssertTrue(result.menuTitles.contains("Remove from Playlist"),
                      "Playlist menu retains Remove from Playlist (pre-existing Playlist behavior); got \(result.menuTitles)")
        XCTAssertTrue(awaitCondition { box.optionsFocus[0] })
        assertFirstResponderFrame(win, equals: optKVP)
    }

    func testTrackNumberSelectAndDoublePlayHintPresent() {
        XCTAssertTrue(ResonantTrackRow.trackNumberInteractionHint.contains("select"), "number hint states select on click")
        XCTAssertTrue(ResonantTrackRow.trackNumberInteractionHint.lowercased().contains("double-click"), "number hint states double-click to play")
    }
}
