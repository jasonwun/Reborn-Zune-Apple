import AppKit
import CoreText
import SwiftUI

public enum CollectionTrackRowLayout {
    public static let titleSize: CGFloat = 22
    public static let titleLineHeight: CGFloat = 25
    public static let albumTitleSize = ResonantTextStyle.title1.size
    public static let albumTitleLineHeight = (albumTitleSize * ResonantTextStyle.title1.lineHeight).rounded()
    public static let bylineSize: CGFloat = 16
    public static let bylineLineHeight: CGFloat = 19
    public static let albumSize: CGFloat = 18
    public static let albumLineHeight: CGFloat = 22
    public static let optionsWidth: CGFloat = 84

    fileprivate static func measuredTitleWidth(_ title: String, size: CGFloat) -> CGFloat {
        ResonantFontRegistrar.ensureRegistered()
        let font = NSFont(name: "BarlowCondensed-Regular", size: size) ?? .systemFont(ofSize: size)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: title, attributes: [.font: font]))
        return CTLineGetTypographicBounds(line, nil, nil, nil)
    }
    public static let secondaryColor = ResonantColorValue(rgb: 0xBDB8B1)
}

public struct ResonantTrackInteractionState: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case singleClick
        case commandClick
        case shiftClick
        case doubleClick
        case returnKey
    }

    public enum Action: Equatable, Sendable {
        case select
        case play
    }

    public private(set) var selectedTrackID: String?
    public private(set) var selectedTrackIDs: Set<String>
    private var selectionAnchorID: String?

    public init(selectedTrackID: String? = nil) {
        self.selectedTrackID = selectedTrackID
        selectedTrackIDs = selectedTrackID.map { [$0] } ?? []
        selectionAnchorID = selectedTrackID
    }

    public static func clickEvent(modifiers: NSEvent.ModifierFlags) -> Event {
        if modifiers.contains(.command) { return .commandClick }
        if modifiers.contains(.shift) { return .shiftClick }
        return .singleClick
    }

    @discardableResult
    public mutating func handle(
        _ event: Event,
        trackID: String,
        orderedTrackIDs: [String] = []
    ) -> Action {
        switch event {
        case .singleClick:
            selectedTrackID = trackID
            selectedTrackIDs = [trackID]
            selectionAnchorID = trackID
            return .select
        case .commandClick:
            if selectedTrackIDs.contains(trackID) {
                selectedTrackIDs.remove(trackID)
            } else {
                selectedTrackIDs.insert(trackID)
            }
            selectedTrackID = trackID
            return .select
        case .shiftClick:
            let selected = Set(orderedTrackIDs).contains(trackID) ? orderedTrackIDs : [trackID]
            if let anchor = selectionAnchorID,
               let start = selected.firstIndex(of: anchor),
               let end = selected.firstIndex(of: trackID) {
                selectedTrackIDs = Set(selected[min(start, end)...max(start, end)])
            } else {
                selectedTrackIDs.insert(trackID)
            }
            selectedTrackID = trackID
            return .select
        case .doubleClick, .returnKey:
            if !selectedTrackIDs.contains(trackID) { selectedTrackIDs = [trackID] }
            selectedTrackID = trackID
            return .play
        }
    }
}

struct TrackTitleInteractionState {
    private(set) var isDragging = false
    private(set) var handledClick = false
    var allowsClick: Bool { !isDragging }
    var allowsRowSelection: Bool { allowsClick && !handledClick }

    mutating func update(translation: CGSize) {
        if hypot(translation.width, translation.height) >= 5 { isDragging = true }
    }

    mutating func markClickHandled() { handledClick = true }

    mutating func reset() {
        isDragging = false
        handledClick = false
    }
}

public struct ResonantTrackRow: View {
    public enum TrailingMetadata: Sendable, Equatable {
        case album
    }

    public enum Variant: Sendable {
        case album
        case playlist
        case artist
        case search
        case upNext

        public var rowHeight: CGFloat {
            self == .upNext ? 44 : 56
        }

        public func rowHeight(windowWidth: CGFloat) -> CGFloat {
            rowHeight
        }

        public var coverSize: CGFloat? {
            switch self {
            case .playlist, .upNext: 40
            case .artist: 40
            case .search: 48
            case .album: nil
            }
        }

        var titleStyle: ResonantTextStyle {
            self == .upNext ? .title3 : .title2
        }

        var showsDragHandle: Bool {
            self == .upNext
        }

        public var showsArtistByline: Bool {
            self == .playlist || self == .search || self == .upNext
        }

        public var trailingMetadata: TrailingMetadata? {
            switch self {
            case .playlist, .artist: .album
            case .album, .search, .upNext: nil
            }
        }
    }

    public enum Palette: Sendable {
        case standard
        case onArt

        func title(playing: Bool, disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            if playing { return .accent }
            return self == .onArt ? ResonantColorTokens.OnArt.v100 : .ink
        }

        func secondary(disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            return self == .onArt ? ResonantColorTokens.OnArt.v72 : .ink2
        }

        func duration(disabled: Bool) -> ResonantColorValue {
            if disabled { return disabledColor }
            return self == .onArt ? ResonantColorTokens.OnArt.v55 : .ink3
        }

        var disabledColor: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v40 : .ink3
        }

        var divider: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v12 : .ink4
        }

        var hoverBackground: ResonantColorValue {
            self == .onArt ? ResonantColorTokens.OnArt.v05 : .surfaceHover
        }
    }

    let variant: Variant
    let palette: Palette
    let number: Int?
    let inlineDiscNumber: Int?
    let track: Music
    let interactionID: String?
    let coverEntry: CoverArt.Entry?
    let playing: Bool
    let selected: Bool
    let disabled: Bool
    let playbackDisabled: Bool
    let allowsPendingPlayIntent: Bool
    let playlistActions: PlaylistActions?
    let onPlay: (() -> Void)?
    let onSelect: (() -> Void)?
    let onSelectModifiers: ((NSEvent.ModifierFlags) -> Void)?
    let onPlayNext: () -> Void
    let onPlayLater: () -> Void
    let onRemove: (() -> Void)?
    let onOpenAlbum: (() -> Void)?
    let onOpenArtist: (() -> Void)?
    let optionsFocusRequest: UInt
    let onOptionsFocusChange: (Bool) -> Void
    let rowFocusRequest: UInt
    let onRowFocusChange: (Bool) -> Void
    let revealsActions: Bool

    @State private var hovering = false
    @State private var rowFocusVisible = false
    @State private var optionsFocused = false
    @State private var titleInteraction = TrackTitleInteractionState()
    @State private var rowContextMenuAnchor = AlbumMenuAnchor()
    @State private var rowContextMonitorRef = RowContextMonitorRef()
    @State private var localOptionsFocusRequest: UInt = 0
    @FocusState private var focused: Bool
    @FocusState private var removeFocused: Bool
    @Environment(\.resonantWindowSize) private var windowSize

    private var resolvedRowHeight: CGFloat {
        variant.rowHeight(windowWidth: windowSize.width)
    }

    public init(
        variant: Variant,
        palette: Palette = .standard,
        number: Int? = nil,
        inlineDiscNumber: Int? = nil,
        track: Music,
        interactionID: String? = nil,
        coverEntry: CoverArt.Entry? = nil,
        playing: Bool = false,
        selected: Bool = false,
        disabled: Bool = false,
        playbackDisabled: Bool = false,
        allowsPendingPlayIntent: Bool = false,
        playlistActions: PlaylistActions? = nil,
        onPlay: (() -> Void)? = nil,
        onSelect: (() -> Void)? = nil,
        onSelectModifiers: ((NSEvent.ModifierFlags) -> Void)? = nil,
        onPlayNext: @escaping () -> Void = {},
        onPlayLater: @escaping () -> Void = {},
        onRemove: (() -> Void)? = nil,
        onOpenAlbum: (() -> Void)? = nil,
        onOpenArtist: (() -> Void)? = nil,
        optionsFocusRequest: UInt = 0,
        onOptionsFocusChange: @escaping (Bool) -> Void = { _ in },
        rowFocusRequest: UInt = 0,
        onRowFocusChange: @escaping (Bool) -> Void = { _ in },
        revealsActions: Bool = false
    ) {
        self.variant = variant
        self.palette = palette
        self.number = number
        self.inlineDiscNumber = inlineDiscNumber
        self.track = track
        self.interactionID = interactionID
        self.coverEntry = coverEntry
        self.playing = playing
        self.selected = selected
        self.disabled = disabled
        self.playbackDisabled = playbackDisabled
        self.allowsPendingPlayIntent = allowsPendingPlayIntent
        self.playlistActions = playlistActions
        self.onPlay = onPlay
        self.onSelect = onSelect
        self.onSelectModifiers = onSelectModifiers
        self.onPlayNext = onPlayNext
        self.onPlayLater = onPlayLater
        self.onRemove = onRemove
        self.onOpenAlbum = onOpenAlbum
        self.onOpenArtist = onOpenArtist
        self.optionsFocusRequest = optionsFocusRequest
        self.onOptionsFocusChange = onOptionsFocusChange
        self.rowFocusRequest = rowFocusRequest
        self.onRowFocusChange = onRowFocusChange
        self.revealsActions = revealsActions
    }

    public static func horizontalInset(hovering: Bool) -> CGFloat { 0 }
    public static let contentLeadingInset: CGFloat = 8
    static let trackNumberInteractionHint = "Click to select, double-click to play."

    static func accessibilityHint(
        for variant: Variant,
        hasPlayAction: Bool,
        disabled: Bool
    ) -> String? {
        var hints: [String] = []
        if hasPlayAction && !disabled { hints.append("Return to play.") }
        if variant == .album || variant == .artist || variant == .playlist {
            hints.append("Shift F10 for song options.")
        }
        if variant == .playlist { hints.append("Option Up or Down to reorder.") }
        return hints.isEmpty ? nil : hints.joined(separator: " ")
    }

    private var isCollection: Bool { variant == .album || variant == .artist || variant == .playlist }
    private var isPlaybackDisabled: Bool { disabled || playbackDisabled }
    static func blocksDirectPlay(disabled: Bool, playbackDisabled: Bool, allowsPendingPlayIntent: Bool) -> Bool {
        disabled || (playbackDisabled && !allowsPendingPlayIntent)
    }
    private var blocksDirectPlayback: Bool {
        Self.blocksDirectPlay(disabled: disabled, playbackDisabled: playbackDisabled, allowsPendingPlayIntent: allowsPendingPlayIntent)
    }
    private var rowInteractionID: String { interactionID ?? track.id }
    private var accessibilityPrefix: String {
        switch variant {
        case .album: "album"
        case .artist: "artist"
        default: "playlist"
        }
    }
    static func collectionActionsVisible(baseVisibility: Bool, optionsFocusRequest: UInt) -> Bool {
        baseVisibility || optionsFocusRequest > 0
    }

    private var showsActions: Bool {
        Self.collectionActionsVisible(
            baseVisibility: hovering || selected || focused || optionsFocused || removeFocused || revealsActions,
            optionsFocusRequest: optionsFocusRequest)
    }
    private var titleColor: Color {
        palette.title(playing: playing, disabled: disabled).color
    }
    private var collectionSecondaryColor: Color {
        disabled ? palette.disabledColor.color : CollectionTrackRowLayout.secondaryColor.color
    }

    public var body: some View {
        HStack(spacing: 12) {
            leading
                .allowsHitTesting(false)
            if let coverSize = variant.coverSize {
                artwork
                    .frame(width: coverSize, height: coverSize)
            }
            VStack(alignment: .leading, spacing: isCollection ? 0 : 2) {
                if isCollection {
                    if variant == .album {
                        albumTitlePlayLine
                    } else {
                        collectionTitleButton
                    }
                } else {
                    ResonantText(track.title, style: variant.titleStyle, color: titleColor)
                        .lineLimit(1)
                }
                if variant.showsArtistByline {
                    if isCollection {
                        Text(artistLine)
                            .font(ResonantFont.display(CollectionTrackRowLayout.bylineSize, weight: .regular))
                            .foregroundColor(collectionSecondaryColor)
                            .lineLimit(1)
                            .frame(height: CollectionTrackRowLayout.bylineLineHeight, alignment: .leading)
                            .help(artistLine)
                    } else {
                        ResonantText(artistLine, style: .labelS, color: palette.secondary(disabled: disabled).color)
                            .lineLimit(1)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if variant.trailingMetadata == .album {
                Group {
                    if isCollection {
                        Text(track.albumTitle ?? "—")
                            .font(ResonantFont.display(CollectionTrackRowLayout.albumSize, weight: .regular))
                    } else {
                        ResonantText(track.albumTitle ?? "—", style: .labelS, color: palette.secondary(disabled: disabled).color)
                    }
                }
                .foregroundColor(isCollection ? collectionSecondaryColor : palette.secondary(disabled: disabled).color)
                .lineLimit(1)
                .frame(maxWidth: 180, alignment: .leading)
                .frame(height: isCollection ? CollectionTrackRowLayout.albumLineHeight : nil)
                .help(track.albumTitle ?? "Unknown Album")
                .allowsHitTesting(false)
            }
            if disabled {
                ResonantText("MISSING", style: .labelS, color: palette.disabledColor.color)
                    .allowsHitTesting(false)
            }
            if isCollection { actions }
            ResonantText(ResonantSynth.runtime(seconds: track.duration), style: .numeric, color: palette.duration(disabled: disabled).color)
                .fixedSize()
                .frame(minWidth: isCollection ? 40 : 0, alignment: .trailing)
                .allowsHitTesting(false)
            if !isCollection { actions }
        }
        .padding(.horizontal, Self.horizontalInset(hovering: hovering))
        .padding(.leading, isCollection || variant == .search ? 0 : Self.contentLeadingInset)
        .frame(minHeight: resolvedRowHeight)
        .background {
            ZStack {
                selected ? ResonantColors.surfaceElevated : hovering ? palette.hoverBackground.color : Color.clear
                if variant == .album {
                    albumRowBodyPointerLayer
                    RowContextMenuMonitor(ref: rowContextMonitorRef, onRightMouseDown: handleRowRightMouseDown)
                }
            }
        }
        .overlay(alignment: .leading) {
            if selected {
                Rectangle().fill(ResonantColors.accent).frame(width: 2)
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(palette.divider.color).frame(height: 0.5)
        }
        .contentShape(Rectangle())
        .modifier(AlbumConditionalTapModifier(variant: variant, disabled: isPlaybackDisabled, onPlay: onPlay, onSelect: onSelect, titleInteraction: titleInteraction))
        .onHover { hovering = $0 }
        .modifier(ResonantTrackRowFocus(
            enabled: variant != .upNext && !isCollection, focused: $focused))
        .resonantFocusRing(visible: isCollection && rowFocusVisible)
        .task(id: rowFocusRequest) { await restoreRowFocus(rowFocusRequest) }
        .onChange(of: focused) { _, value in onRowFocusChange(value) }
        .resonantKeyboardActivation(
            keys: [.return], action: isCollection || blocksDirectPlayback ? nil : onPlay)
        .modifier(AlbumConditionalContextMenuModifier(variant: variant, menuItems: { AnyView(menuItems) }))
        .accessibilityElement(children: isCollection || (variant == .upNext && onRemove != nil) ? .contain : .combine)
        .accessibilityLabel("\(track.title), \(artistLine), \(ResonantSynth.runtime(seconds: track.duration))")
        .accessibilityHint(Self.accessibilityHint(
            for: variant, hasPlayAction: onPlay != nil, disabled: isPlaybackDisabled) ?? "")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .help("\(track.title) — \(artistLine)")
        .animation(.easeInOut(duration: 0.14), value: hovering)
    }

    private func restoreRowFocus(_ request: UInt) async {
        guard request > 0 else { return }
        if variant != .album {
            await Task.yield()
            guard !Task.isCancelled else { return }
            focused = true
            return
        }
        for _ in 0..<40 {
            if Task.isCancelled { return }
            focused = true
            if let rowView = rowContextMonitorRef.view, let window = rowView.window {
                if let rect = rowKeyViewRect(in: rowView, height: CollectionTrackRowLayout.albumTitleLineHeight),
                   restoreAppKitFocus(in: window, matching: rect) {
                    return
                }
            }
            try? await Task.sleep(for: .milliseconds(25))
        }
    }

    @ViewBuilder
    private var leading: some View {
        if variant.showsDragHandle {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 12))
                .foregroundColor(palette.duration(disabled: disabled).color)
                .frame(width: 20)
        } else if variant != .search {
            ZStack {
                if playing {
                    ResonantPlayingIndicator()
                } else if let number {
                    let label = inlineDiscNumber.map { "D\($0).\(number)" }
                        ?? String(format: "%02d", number)
                    ResonantText(label, style: .numeric, color: palette.duration(disabled: disabled).color)
                        .help(Self.trackNumberInteractionHint)
                        .accessibilityHint(Self.trackNumberInteractionHint)
                }
            }
            .frame(width: inlineDiscNumber == nil ? 28 : 48, alignment: .leading)
        }
    }

    private var collectionTitleButton: some View {
        Button(action: selectOrPlay) {
            Text(track.title)
                .font(ResonantFont.display(
                    variant == .album ? CollectionTrackRowLayout.albumTitleSize : CollectionTrackRowLayout.titleSize,
                    weight: .regular))
                .foregroundColor(titleColor)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: variant == .album
                    ? CollectionTrackRowLayout.albumTitleLineHeight
                    : CollectionTrackRowLayout.titleLineHeight, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .artistGestureExcluded()
        .resonantFocusable(focused: $focused, focusVisible: $rowFocusVisible)
        .resonantKeyboardActivation(keys: [.return], action: blocksDirectPlayback ? nil : onPlay)
        .onKeyPress(keys: [.space]) { _ in .handled }
        .background(TrackTitleMouseUpReset { titleInteraction.reset() })
        .simultaneousGesture(
            DragGesture(minimumDistance: 5)
                .onChanged { titleInteraction.update(translation: $0.translation) }
        )
        .accessibilityLabel("Play \(track.title)")
        .accessibilityIdentifier("\(accessibilityPrefix)-track-title-\(rowInteractionID)")
        .help(track.title)
    }

    private var albumTitlePlayLine: some View {
        let fontSize = CollectionTrackRowLayout.albumTitleSize
        let lineHeight = CollectionTrackRowLayout.albumTitleLineHeight
        return GeometryReader { geo in
            let fullWidth = CollectionTrackRowLayout.measuredTitleWidth(track.title, size: fontSize)
            let visibleWidth = max(1, min(ceil(fullWidth), geo.size.width))
            albumTitleButton(width: visibleWidth, height: lineHeight)
        }
        .frame(height: lineHeight)
    }

    private func selectWithPointerModifiers(_ modifiers: NSEvent.ModifierFlags) {
        if let onSelectModifiers {
            onSelectModifiers(modifiers)
        } else {
            onSelect?()
        }
    }

    private var albumTitleButtonAction: () -> Void {
        {
            let event = ResonantTrackInteractionState.clickEvent(
                modifiers: NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
            if event == .commandClick || event == .shiftClick {
                onSelect?()
            } else if !blocksDirectPlayback {
                onPlay?()
            } else {
                onSelect?()
            }
        }
    }

    private func albumTitleButton(width: CGFloat, height: CGFloat) -> some View {
        Button(action: albumTitleButtonAction) {
            Text(track.title)
                .font(ResonantFont.display(CollectionTrackRowLayout.albumTitleSize, weight: .regular))
                .foregroundColor(titleColor)
                .lineLimit(1)
                .frame(width: width, height: height, alignment: .leading)
        }
        .buttonStyle(.plain)
        .frame(width: width, height: height, alignment: .leading)
        .background(AlbumFocusTargetView(target: .track(track.id)))
        .artistGestureExcluded()
        .resonantFocusable(focused: $focused, focusVisible: $rowFocusVisible)
        .resonantKeyboardActivation(keys: [.return], action: blocksDirectPlayback ? nil : onPlay)
        .onKeyPress(keys: [.space]) { _ in .handled }
        .accessibilityLabel("Play \(track.title)")
        .accessibilityIdentifier("\(accessibilityPrefix)-track-title-\(rowInteractionID)")
        .help(track.title)
        .overlay {
            TrackRowPointerLayer(
                role: .title,
                onSingleClick: { modifiers in
                    if modifiers.contains(.command) || modifiers.contains(.shift) {
                        selectWithPointerModifiers(modifiers)
                    } else if !blocksDirectPlayback {
                        onPlay?()
                    } else {
                        selectWithPointerModifiers(modifiers)
                    }
                },
                onDoubleClick: nil,
                onFocusRow: { focused = true })
        }
    }

    private var albumRowBodyPointerLayer: some View {
        TrackRowPointerLayer(
            role: .rowBody,
            onSingleClick: { modifiers in selectWithPointerModifiers(modifiers) },
            onDoubleClick: { if !blocksDirectPlayback { onPlay?() } },
            onFocusRow: { focused = true })
    }

    private var rowMenuHandler: (() -> Void)? {
        variant == .album ? { presentContextMenuFromRowKey() } : nil
    }

    private func presentContextMenuFromRowKey() {
        guard let rowView = rowContextMonitorRef.view else { return }
        let localPoint = titleMenuPoint(in: rowView)
        presentRowContextMenu(in: rowView, localPoint: localPoint, origin: .title, restorePriorResponder: true)
    }

    private func titleMenuPoint(in rowView: NSView) -> NSPoint {
        guard let rect = rowKeyViewRect(in: rowView, height: CollectionTrackRowLayout.albumTitleLineHeight),
              let content = rowView.window?.contentView else { return NSPoint(x: 40, y: 28) }
        let local = rowView.convert(rect, from: content)
        return NSPoint(x: local.minX, y: local.minY - 4)
    }

    private func rowKeyViewRect(in rowView: NSView, height: CGFloat, width: CGFloat? = nil) -> CGRect? {
        guard let window = rowView.window, let content = window.contentView else { return nil }
        let rowRect = rowView.convert(rowView.bounds, to: content)
        func find(_ v: NSView) -> CGRect? {
            if v.acceptsFirstResponder, String(describing: type(of: v)) == "KeyViewProxy" {
                let f = v.convert(v.bounds, to: content)
                let center = NSPoint(x: f.midX, y: f.midY)
                if abs(f.height - height) < 1.0, rowRect.contains(center),
                   (width.map { abs(f.width - $0) < 1.0 } ?? true) { return f }
            }
            for sub in v.subviews { if let m = find(sub) { return m } }
            return nil
        }
        return find(content)
    }

    private func handleRowRightMouseDown(_ rowView: NSView, _ localPoint: NSPoint) {
        var origin: RowMenuFocusOrigin = .title
        if let optionsView = rowContextMonitorRef.optionsView, optionsView.window === rowView.window {
            let optLocal = rowView.convert(optionsView.bounds, from: optionsView)
            if optLocal.contains(localPoint) { origin = .options }
        }
        presentRowContextMenu(in: rowView, localPoint: localPoint, origin: origin)
    }

    private func presentRowContextMenu(
        in view: NSView, localPoint: NSPoint, origin: RowMenuFocusOrigin, restorePriorResponder: Bool = false
    ) {
        let entries = collectionMenuEntries
        let priorResponder = restorePriorResponder ? view.window?.firstResponder as? NSView : nil
        DispatchQueue.main.async { [rowContextMenuAnchor, weak view, weak priorResponder] in
            rowContextMenuAnchor.present(
                title: "options", entries: entries, at: localPoint, in: view,
                onDismiss: { [weak view, weak priorResponder] in
                    self.restoreContextMenuFocus(origin: origin, rowView: view, priorResponder: priorResponder)
                })
        }
    }

    private func restoreContextMenuFocus(origin: RowMenuFocusOrigin, rowView: NSView?, priorResponder: NSView? = nil) {
        switch origin {
        case .title:
            focused = true
            guard let window = (priorResponder ?? rowView)?.window else { return }
            if let priorResponder {
                let applyPrior = {
                    if window.firstResponder !== priorResponder { window.makeFirstResponder(priorResponder) }
                }
                applyPrior()
                Task { @MainActor in applyPrior() }
                return
            }
            if let rowView, let rect = rowKeyViewRect(in: rowView, height: CollectionTrackRowLayout.albumTitleLineHeight) {
                restoreAppKitFocus(in: window, matching: rect)
                DispatchQueue.main.async { restoreAppKitFocus(in: window, matching: rect) }
            }
        case .options:
            localOptionsFocusRequest &+= 1
            guard let rowView, let window = rowView.window else { return }
            let rect: CGRect?
            if let optionsView = rowContextMonitorRef.optionsView, optionsView.window === window {
                rect = optionsView.convert(optionsView.bounds, to: window.contentView)
            } else {
                rect = rowKeyViewRect(
                    in: rowView, height: resolvedRowHeight, width: CollectionTrackRowLayout.optionsWidth)
            }
            if let rect {
                restoreAppKitFocus(in: window, matching: rect)
                DispatchQueue.main.async { restoreAppKitFocus(in: window, matching: rect) }
            }
        }
    }

    private func selectOrPlay() {
        guard titleInteraction.allowsClick else { return }
        titleInteraction.markClickHandled()
        let event = ResonantTrackInteractionState.clickEvent(
            modifiers: NSApp.currentEvent?.modifierFlags.union(NSEvent.modifierFlags) ?? NSEvent.modifierFlags)
        if event == .commandClick || event == .shiftClick {
            onSelect?()
        } else if !isPlaybackDisabled {
            onPlay?()
        } else {
            onSelect?()
        }
    }

    @ViewBuilder
    private var artwork: some View {
        if let data = track.artworkData, let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .clipped()
        } else {
            CoverArt(entry: coverEntry ?? CoverArt.Entry(
                seed: track.albumTitle ?? track.title,
                palette: ResonantSynth.palette(for: track.albumTitle ?? track.title),
                monogram: ResonantSynth.monogram(for: track.albumTitle ?? track.title),
                catalogTag: nil
            ))
        }
    }

    @ViewBuilder
    private var actions: some View {
        if isCollection {
            AlbumTextMenu(
                title: "options",
                accessibilityLabel: "Song options for \(track.title)",
                accessibilityID: "\(accessibilityPrefix)-song-options-\(rowInteractionID)",
                fontSize: windowSize.width < 1280 ? 19 : 21,
                width: CollectionTrackRowLayout.optionsWidth,
                height: resolvedRowHeight,
                entries: collectionMenuEntries,
                rowFocused: focused,
                focusRequest: optionsFocusRequest + localOptionsFocusRequest,
                onFocusChange: { focused in
                    optionsFocused = focused
                    onOptionsFocusChange(focused)
                },
                onRowMenu: rowMenuHandler
            )
            .background {
                if variant == .album {
                    AlbumFocusTargetView(target: .options(track.id))
                }
            }
            .background(OptionsFrameRefView(ref: rowContextMonitorRef))
            .artistGestureExcluded()
            .opacity(showsActions ? 1 : 0)
            .allowsHitTesting(showsActions)
            .environment(\.resonantFocusEnabled, showsActions)
            .accessibilityHidden(!showsActions)
        } else if variant == .upNext, let onRemove {
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(palette.secondary(disabled: disabled).color)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .resonantFocusable(focused: $removeFocused)
            .resonantKeyboardActivation(action: onRemove)
            .opacity(showsActions ? 1 : 0)
            .allowsHitTesting(showsActions)
            .accessibilityLabel("Remove \(track.title) from Up Next")
            .accessibilityIdentifier("up-next-remove-\(track.id)")
        } else if variant == .playlist {
            Menu { menuItems } label: {
                Text("⋯")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundColor(ResonantColors.ink2)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .opacity(showsActions ? 1 : 0)
            .allowsHitTesting(showsActions)
            .accessibilityIdentifier("playlist-entry-actions-menu")
        } else if let playlistActions {
            TrackPlaylistMenu(
                actions: playlistActions,
                tracks: [track],
                hover: showsActions,
                onPlayNext: onPlayNext,
                onPlayLater: onPlayLater
            )
        } else if variant != .upNext {
            QueueHoverMenu(onPlayNext: onPlayNext, onPlayLater: onPlayLater)
                .opacity(showsActions ? 1 : 0)
                .allowsHitTesting(showsActions)
        }
    }

    @ViewBuilder
    private var menuItems: some View {
        if isCollection {
            collectionContextMenuItems
        } else {
            QueueActionButtons(onPlayNext: onPlayNext, onPlayLater: onPlayLater)
            if playlistActions != nil || onRemove != nil { Divider() }
            if let playlistActions {
                AddToPlaylistMenu(actions: playlistActions, tracks: [track])
            }
            if let onRemove {
                if playlistActions != nil { Divider() }
                Button("Remove from Playlist", action: onRemove)
            }
        }
    }

    @ViewBuilder
    private var collectionContextMenuItems: some View {
        ForEach(Array(contextMenuEntries.enumerated()), id: \.offset) { _, entry in
            if entry.isDivider {
                Divider()
            } else if entry.children.isEmpty {
                Button(entry.title) { entry.action?() }.disabled(!entry.isEnabled)
            } else {
                Menu(entry.title) {
                    ForEach(Array(entry.children.enumerated()), id: \.offset) { _, child in
                        Button(child.title) { child.action?() }.disabled(!child.isEnabled)
                    }
                }
            }
        }
    }

    var contextMenuEntries: [AlbumMenuEntry] { collectionMenuEntries }

    var collectionMenuEntries: [AlbumMenuEntry] {
        var entries = [
            AlbumMenuEntry(title: "Play Now", action: { onPlay?() }, isEnabled: !isPlaybackDisabled),
            AlbumMenuEntry(title: "Play Next", action: onPlayNext, isEnabled: !isPlaybackDisabled),
            AlbumMenuEntry(title: "Add to Queue", action: onPlayLater, isEnabled: !isPlaybackDisabled),
        ]
        if let playlistActions {
            entries.append(AlbumMenuEntry(
                title: "Add to Playlist",
                children: AlbumMenuEntry.playlistItems(actions: playlistActions, tracks: [track])))
        }
        if let onOpenAlbum { entries.append(AlbumMenuEntry(title: "Go to Album", action: onOpenAlbum)) }
        if let onOpenArtist { entries.append(AlbumMenuEntry(title: "Go to Artist", action: onOpenArtist)) }
        if let onRemove {
            entries.append(.divider())
            entries.append(AlbumMenuEntry(title: "Remove from Playlist", action: onRemove))
        }
        return entries
    }

    private var artistLine: String {
        switch variant {
        case .search:
            [track.artist, track.albumTitle].compactMap { $0 }.joined(separator: " · ")
        default:
            track.albumArtist ?? track.artist ?? "Unknown Artist"
        }
    }
}

private struct TrackTitleMouseUpReset: NSViewRepresentable {
    let onMouseUp: () -> Void

    final class Coordinator {
        var monitor: Any?
        var onMouseUp: (() -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        context.coordinator.onMouseUp = onMouseUp
        context.coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .leftMouseUp) { event in
            guard event.window == view.window else { return event }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { context.coordinator.onMouseUp?() }
            }
            return event
        }
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.onMouseUp = onMouseUp
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}

private struct ResonantTrackRowFocus: ViewModifier {
    let enabled: Bool
    let focused: FocusState<Bool>.Binding

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.resonantFocusable(focused: focused)
        } else {
            content
        }
    }
}

private struct ResonantTrackRowTapBehavior: ViewModifier {
    let onPlay: (() -> Void)?
    let onSelect: (() -> Void)?
    let disabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        content
            .onTapGesture(count: 2) { if !disabled { onPlay?() } }
            .simultaneousGesture(TapGesture().onEnded { onSelect?() })
    }
}


private enum RowMenuFocusOrigin {
    case title
    case options
}

private final class RowContextMonitorRef {
    weak var view: NSView?
    weak var optionsView: NSView?
}

private struct OptionsFrameRefView: NSViewRepresentable {
    let ref: RowContextMonitorRef

    func makeNSView(context: Context) -> NSView {
        let view = RightClickMonitorNSView()
        ref.optionsView = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        ref.optionsView = view
    }
}

private final class RightClickMonitorNSView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

private struct RowContextMenuMonitor: NSViewRepresentable {
    let ref: RowContextMonitorRef
    let onRightMouseDown: (NSView, NSPoint) -> Void

    final class Coordinator {
        var monitor: Any?
        weak var view: NSView?
        var onRightMouseDown: ((NSView, NSPoint) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        let view = RightClickMonitorNSView()
        context.coordinator.view = view
        context.coordinator.onRightMouseDown = onRightMouseDown
        ref.view = view
        install(context.coordinator)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        context.coordinator.view = view
        context.coordinator.onRightMouseDown = onRightMouseDown
        ref.view = view
    }

    private func install(_ coordinator: Coordinator) {
        coordinator.monitor = NSEvent.addLocalMonitorForEvents(matching: .rightMouseDown) { event in
            guard let view = coordinator.view, let window = view.window,
                  event.window == window, !view.isHiddenOrHasHiddenAncestor else { return event }
            let local = view.convert(event.locationInWindow, from: nil)
            guard view.bounds.contains(local) else { return event }
            MainActor.assumeIsolated { coordinator.onRightMouseDown?(view, local) }
            return nil
        }
    }

    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) {
        if let monitor = coordinator.monitor { NSEvent.removeMonitor(monitor) }
    }
}

enum TrackRowPointerRole {
    case title
    case rowBody
}

final class TrackRowPointerNSView: NSView {
    var role: TrackRowPointerRole = .title
    fileprivate var onSingleClick: ((NSEvent.ModifierFlags) -> Void)?
    fileprivate var onDoubleClick: (() -> Void)?
    fileprivate var onFocusRow: (() -> Void)?

    private var downPoint: NSPoint?
    private var hasDragged = false

    override var acceptsFirstResponder: Bool { false }
    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {}

    override func mouseDown(with event: NSEvent) {
        downPoint = convert(event.locationInWindow, from: nil)
        hasDragged = false
        onFocusRow?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let downPoint else { return }
        let point = convert(event.locationInWindow, from: nil)
        if hypot(point.x - downPoint.x, point.y - downPoint.y) >= 5 { hasDragged = true }
    }

    override func mouseUp(with event: NSEvent) {
        let dragged = hasDragged
        defer { downPoint = nil; hasDragged = false }
        guard !dragged else { return }
        if event.clickCount == 2 {
            onDoubleClick?()
        } else if event.clickCount <= 1 {
            onSingleClick?(event.modifierFlags)
        }
    }
}

private struct TrackRowPointerLayer: NSViewRepresentable {
    let role: TrackRowPointerRole
    let onSingleClick: (NSEvent.ModifierFlags) -> Void
    let onDoubleClick: (() -> Void)?
    let onFocusRow: () -> Void

    func makeNSView(context: Context) -> NSView {
        let view = TrackRowPointerNSView()
        view.setAccessibilityElement(false)
        apply(view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        guard let view = nsView as? TrackRowPointerNSView else { return }
        apply(view)
    }

    private func apply(_ view: TrackRowPointerNSView) {
        view.role = role
        view.onSingleClick = onSingleClick
        view.onDoubleClick = onDoubleClick
        view.onFocusRow = onFocusRow
    }
}

private struct AlbumConditionalTapModifier: ViewModifier {
    let variant: ResonantTrackRow.Variant
    let disabled: Bool
    let onPlay: (() -> Void)?
    let onSelect: (() -> Void)?
    let titleInteraction: TrackTitleInteractionState

    func body(content: Content) -> some View {
        if variant == .album {
            content
        } else {
            content.modifier(ResonantTrackRowTapBehavior(
                onPlay: { if titleInteraction.allowsClick { onPlay?() } },
                onSelect: { if titleInteraction.allowsRowSelection { onSelect?() } },
                disabled: disabled))
        }
    }
}

private struct AlbumConditionalContextMenuModifier: ViewModifier {
    let variant: ResonantTrackRow.Variant
    let menuItems: () -> AnyView

    func body(content: Content) -> some View {
        if variant == .album {
            content
        } else {
            content.contextMenu { menuItems() }
        }
    }
}
