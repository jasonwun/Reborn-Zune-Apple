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
        let hosting = NSHostingView(rootView: view)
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
        let font = NSFont(name: "BarlowCondensed-Regular", size: size) ?? .systemFont(ofSize: size)
        return NSAttributedString(string: text, attributes: [.font: font]).size().width
    }

    private func halfPointUp(_ value: CGFloat) -> CGFloat { (value * 2).rounded(.up) / 2 }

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

    private func makeHeaderPlan(size: CGSize) -> AlbumHeaderPlan {
        AlbumDetailLayout.headerPlan(
            title: "Long Island City", artist: "Wayne Holloway", hasPlaylistActions: true,
            windowSize: size,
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
            let play = frames[0], shuffle = frames[1], queue = frames[2], playlist = frames[3]
            XCTAssertEqual(playlist.width, plan.playlistButtonWidth, accuracy: 0.5, "rendered playlist button width at \(size)")
            XCTAssertEqual(playlist.height, plan.actionHeight, accuracy: 0.5, "rendered playlist button height at \(size)")
            let expectedShuffleW = halfPointUp(regularFontWidth("shuffle", size: plan.secondaryFontSize))
            let expectedQueueW = halfPointUp(regularFontWidth("add to queue", size: plan.secondaryFontSize))
            XCTAssertEqual(shuffle.width, expectedShuffleW, accuracy: 1.0, "rendered shuffle width matches secondary font size at \(size)")
            XCTAssertEqual(queue.width, expectedQueueW, accuracy: 1.0, "rendered queue width matches secondary font size at \(size)")
            let expectedPlayW = halfPointUp(NSAttributedString(string: "play album", attributes: [.font: NSFont(name: "BarlowCondensed-Medium", size: plan.actionHeight == 36 ? 17 : 18)!]).size().width) + (plan.actionHeight == 36 ? 32 : 40)
            XCTAssertEqual(play.width, expectedPlayW, accuracy: 1.0, "rendered play button width at \(size)")
            XCTAssertLessThanOrEqual(shuffle.maxX, queue.minX + 0.5, "shuffle and queue do not overlap at \(size)")
            XCTAssertLessThanOrEqual(queue.maxX, playlist.minX + 0.5, "queue and playlist do not overlap at \(size)")
            XCTAssertEqual(plan.actionRowWidth, playlist.maxX - play.minX, accuracy: 1.0, "plan actionRowWidth equals rendered span (same-source measurement) at \(size)")
            // Font size independence check: rendered label width matches plan.secondaryFontSize, not actionHeight
            let wrongFont: CGFloat = plan.secondaryFontSize == 21 ? 19 : 21
            XCTAssertNotEqual(shuffle.width, halfPointUp(regularFontWidth("shuffle", size: wrongFont)), accuracy: 1.0)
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

    func testRightClickAndShiftF10ExposeSameMenuWithFocusRestorationAndEsc() throws {
        let track = Music(
            id: "menu-t", url: URL(fileURLWithPath: "/tmp/menu-t.m4a"), title: "Low Tide",
            artist: "Marisol", albumArtist: "Marisol", albumTitle: "Low Tide", year: nil,
            duration: 219, artworkData: nil)
        var plays = 0
        var titleFocused = false
        let trigger = FocusTrigger()
        let win = host(
            RowFocusHost(
                track: track, trigger: trigger,
                onPlay: { plays += 1 },
                onRowFocusChange: { titleFocused = $0 },
                onOptionsFocusChange: { _ in })
            .environment(\.resonantWindowSize, CGSize(width: 900, height: 600)),
            size: CGSize(width: 900, height: 56))
        win.makeKey()
        trigger.focusRow()
        pump(0.2)
        XCTAssertTrue(titleFocused, "row title focused before menu shortcuts")
        guard let cv = win.contentView, let tf = titleKVPFrame(in: win) else { return XCTFail("missing title frame") }
        guard installMenuGuard() else { return XCTFail("menu guard failed") }
        defer { AlbumMenuPresentationState.shared.isOpen = false }

        // Right-click via real hit view rightMouseDown dispatch
        let rcPoint = CGPoint(x: max(tf.maxX + 30, 200), y: tf.midY)
        let rcHit = cv.hitTest(rcPoint)
        XCTAssertNotNil(rcHit)
        let rcEvent = NSEvent.mouseEvent(
            with: .rightMouseDown, location: cv.convert(rcPoint, to: nil), modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
            context: nil, eventNumber: eventSeq + 1, clickCount: 1, pressure: 1)!
        eventSeq &+= 1
        menuPopupCount = 0
        rcHit?.rightMouseDown(with: rcEvent)
        pump(0.1)
        XCTAssertEqual(menuPopupCount, 1, "right-click presents menu once")
        XCTAssertEqual(plays, 0, "right-click does not play")
        let rightTitles = lastMenuTitles, rightEnabled = lastMenuEnabled
        XCTAssertTrue(rightTitles.contains("Play Now") && rightTitles.contains("Play Next") && rightTitles.contains("Add to Queue"), "contextual playback/queue items present")
        XCTAssertFalse(rightTitles.contains("Remove from Playlist"), "no Playlist-only removal on Album")
        AlbumMenuPresentationState.shared.isOpen = false

        // Shift+F10 on focused row via key event dispatch (runs local key monitors)
        menuPopupCount = 0
        for type in [NSEvent.EventType.keyDown, .keyUp] {
            let ev = NSEvent.keyEvent(
                with: type, location: .zero, modifierFlags: [.shift],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
                context: nil, characters: type == .keyDown ? "\u{F710}" : "", charactersIgnoringModifiers: "\u{F710}",
                isARepeat: false, keyCode: 109)!
            NSApp.sendEvent(ev)
            pump(0.05)
        }
        pump(0.2)
        XCTAssertEqual(menuPopupCount, 1, "Shift+F10 on focused row presents menu once; got \(menuPopupCount)")
        XCTAssertEqual(plays, 0, "Shift+F10 never plays")
        if menuPopupCount == 1 {
            XCTAssertEqual(lastMenuTitles, rightTitles, "Shift+F10 menu items identical to right-click menu")
            XCTAssertEqual(lastMenuEnabled, rightEnabled, "Shift+F10 enabled states match right-click menu")
        }
        AlbumMenuPresentationState.shared.isOpen = false
    }

}
