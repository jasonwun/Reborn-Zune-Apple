import SwiftUI

public enum AlbumGridLayout {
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
        let scale = layout.displayFontScale
        let compactHeight = windowSize.height <= 600
        return VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                ResonantText(usesStoreOrdering
                     ? "COLLECTION · \(totalTrackCount ?? 0) TRACKS · \(sortLabel)"
                     : "COLLECTION · \(library.albums.count) ALBUMS · \(sortLabel)",
                     style: .labelS,
                     color: ResonantColors.ink2)
                    .padding(.leading, 12)
                    .padding(.bottom, 12)
                ResonantText("albums", style: .pageTitle(for: windowSize))
                    .lineLimit(1)
                    .offset(x: -4)
            }
            .padding(.top, 12 * scale)
            .padding(.bottom, (compactHeight ? 0 : 12) * scale)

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
            .padding(.leading, 12)
            .padding(.top, 4 * scale)
            .padding(.bottom, (compactHeight ? 0 : 20) * scale)

            ScrollViewReader { proxy in
                ScrollView {
                    // Adaptive floor scales with `windowScale` (= display
                    // scale on Mac, 1.0 on the unwired layout) so tiles stay
                    // readable at the 900pt window floor instead of
                    // squeezing to a hard 200pt minimum.
                    LazyVStack {
                        LazyVGrid(
                            columns: AlbumGridLayout.cardColumns(
                                minimum: 200 * layout.windowScale,
                                maximum: 280 * layout.windowScale,
                                spacing: spacing.gap
                            ),
                            spacing: 48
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
                    .padding(.top, 4)
                    .padding(.horizontal, 8)
                    // See MacArtistScreen: end-of-scroll clearance ≈
                    // MiniPlayer height on macOS (M15 R2).
                    .padding(.bottom, 68 * layout.windowScale)
                }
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
        .padding(.top, (compactHeight ? 0 : 8) * scale)
        .padding(.horizontal, spacing.padX)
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
                .padding(ResonantFocusTokens.layoutClearance)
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
        .padding(ResonantFocusTokens.layoutClearance)
    }
}
