import SwiftUI

public enum AlbumGridLayout {
    public static let minimumCardWidth: CGFloat = 180
    public static let maximumCardWidth: CGFloat = 240
    public static let columnGap: CGFloat = 24
    public static let rowGap: CGFloat = 40
    public static let focusClearance: CGFloat = ResonantFocusTokens.layoutClearance

    public static func gridWidth(windowWidth: CGFloat) -> CGFloat {
        max(0, windowWidth - ResonantWindowTokens.gutter(windowWidth: windowWidth) * 2)
    }

    public static func columnCount(windowWidth: CGFloat) -> Int {
        columnCount(availableWidth: gridWidth(windowWidth: windowWidth))
    }

    public static func columnCount(availableWidth: CGFloat) -> Int {
        max(1, Int((availableWidth + columnGap) / (minimumCardWidth + columnGap)))
    }

    public static func cardColumns(
        minimum: CGFloat,
        maximum: CGFloat = .infinity,
        spacing: CGFloat
    ) -> [GridItem] {
        [GridItem(
            .adaptive(minimum: minimum, maximum: maximum),
            spacing: spacing,
            alignment: .top
        )]
    }
}

public struct AlbumsScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let router: ResonantRouter
    let onOpen: (Album) -> Void
    let onPlay: (Album) -> Void
    let totalTrackCount: Int?
    let hasMoreTracks: Bool
    let loadedTrackCount: Int
    let usesStoreOrdering: Bool
    let onLoadMore: () -> Void
    let onSort: (AlbumSort) async -> Void

    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    public enum AlbumSort: Hashable, Sendable {
        case title, artist, year

        var trackSort: LibraryTrackSort {
            switch self {
            case .title: return .albumTitle
            case .artist: return .artist
            case .year: return .year
            }
        }
    }

    public init(
        library: ResonantLibrary,
        spacing: ResonantSpacing,
        router: ResonantRouter,
        totalTrackCount: Int? = nil,
        hasMoreTracks: Bool = false,
        loadedTrackCount: Int = 0,
        usesStoreOrdering: Bool = false,
        onLoadMore: @escaping () -> Void = {},
        onSort: @escaping (AlbumSort) async -> Void = { _ in },
        onOpen: @escaping (Album) -> Void,
        onPlay: @escaping (Album) -> Void
    ) {
        self.library = library
        self.spacing = spacing
        self.router = router
        self.onPlay = onPlay
        self.totalTrackCount = totalTrackCount
        self.hasMoreTracks = hasMoreTracks
        self.loadedTrackCount = loadedTrackCount
        self.usesStoreOrdering = usesStoreOrdering
        self.onLoadMore = onLoadMore
        self.onSort = onSort
        self.onOpen = onOpen
    }

    private var sort: AlbumSort { router.albumsSort }

    private var sorted: [Album] {
        if usesStoreOrdering { return library.albums }
        switch sort {
        case .title:
            return library.albums.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return library.albums.sorted { $0.albumArtist.localizedCaseInsensitiveCompare($1.albumArtist) == .orderedAscending }
        case .year:
            return library.albums.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        }
    }

    private var sortLabel: String {
        switch sort {
        case .title:  return "A → Z"
        case .artist: return "BY ARTIST"
        case .year:   return "BY YEAR"
        }
    }

    public var body: some View {
        @Bindable var router = router
        let compactHeight = windowSize.height <= 600
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 32) {
                ResonantText(usesStoreOrdering
                     ? "COLLECTION · \(totalTrackCount ?? 0) TRACKS · \(sortLabel)"
                     : "COLLECTION · \(library.albums.count) ALBUMS · \(sortLabel)",
                     style: .labelS,
                     color: ResonantColors.ink2)
                    .lineLimit(1)
                Spacer(minLength: 32)
                FilterChipRow(
                    label: "SORT",
                    value: sort,
                    options: [(.title, "A → Z"), (.artist, "Artist"), (.year, "Year")],
                    onChange: { newSort in
                        router.albumsSort = newSort
                        if usesStoreOrdering {
                            Task { await onSort(newSort) }
                        }
                    }
                )
            }
            .frame(minHeight: 52)
            .padding(.top, 16)
            .padding(.bottom, compactHeight ? 16 : 24)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack {
                        LazyVGrid(
                            columns: AlbumGridLayout.cardColumns(
                                minimum: AlbumGridLayout.minimumCardWidth,
                                maximum: AlbumGridLayout.maximumCardWidth,
                                spacing: AlbumGridLayout.columnGap
                            ),
                            spacing: AlbumGridLayout.rowGap
                        ) {
                            ForEach(sorted) { album in
                                AlbumTile(
                                    album: album,
                                    onClick: { onOpen(album) },
                                    onPlay: { onPlay(album) },
                                    onFocus: { focused in
                                        guard focused else { return }
                                        withAnimation { proxy.scrollTo(album.id, anchor: .center) }
                                    })
                                    .id(album.id)
                            }
                        }
                        if hasMoreTracks {
                            StoreLoadMoreSentinel(loadedTrackCount: loadedTrackCount, onLoadMore: onLoadMore)
                        }
                    }
                    .padding(.top, AlbumGridLayout.focusClearance)
                    .padding(.horizontal, AlbumGridLayout.focusClearance)
                    // See MacArtistScreen: end-of-scroll clearance ≈
                    // MiniPlayer height on macOS (M15 R2).
                    .padding(.bottom, 68 * layout.windowScale)
                }
                .padding(.horizontal, -AlbumGridLayout.focusClearance)
                .scrollPosition($router.albumsScrollPosition)
                .onAppear {
                    guard let offset = router.consumeAlbumsRestorationOffset() else { return }
                    DispatchQueue.main.async {
                        router.albumsScrollPosition.scrollTo(y: offset)
                    }
                }
                .onDisappear(perform: router.preserveAlbumsScrollPosition)
                .onScrollGeometryChange(for: CGFloat.self, of: { $0.contentOffset.y }) { _, offset in
                    router.albumsScrollOffset = offset
                }
            }
        }
        .padding(.horizontal, ResonantWindowTokens.gutter(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

struct StoreLoadMoreSentinel: View {
    let loadedTrackCount: Int
    let onLoadMore: () -> Void

    var body: some View {
        ProgressView()
            .controlSize(.small)
            .frame(maxWidth: .infinity, minHeight: 44)
            .task(id: loadedTrackCount) { onLoadMore() }
    }
}

struct AlbumTile: View {
    let album: Album
    let onClick: () -> Void
    let onPlay: () -> Void
    var onFocus: (Bool) -> Void = { _ in }
    @State private var hover = false
    @State private var focusVisible = false
    @FocusState private var focused: Bool

    var body: some View {
        Button(action: onClick) {
            VStack(alignment: .leading, spacing: 14) {
                ZStack(alignment: .bottomTrailing) {
                    CoverArt(entry: album.coverEntry)
                        .aspectRatio(1, contentMode: .fit)
                    if hover {
                        ResonantPlayDisc(title: "Play \(album.title)", action: onPlay)
                            .padding(12)
                    }
                }
                .resonantFocusRing(visible: focusVisible)
                VStack(alignment: .leading, spacing: 4) {
                    ResonantText(album.title, style: .title1, color: hover ? ResonantColors.accent : ResonantColors.ink)
                        .lineLimit(2)
                        .help(album.title)
                    ResonantText("\(album.albumArtist) · \(album.year.map(String.init) ?? "—")", style: .labelS, color: ResonantColors.ink2)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .offset(y: hover ? -3 : 0)
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.28), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .resonantFocusable(focused: $focused, focusVisible: $focusVisible)
        .onChange(of: focused) { _, newValue in
            onFocus(newValue)
        }
        .onKeyPress(.return) {
            onClick()
            return .handled
        }
    }
}
