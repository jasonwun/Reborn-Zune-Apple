import SwiftUI

public struct SearchScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let router: ResonantRouter
    let onOpen: (Album) -> Void
    let onPlay: (Album) -> Void
    let totalTrackCount: Int?
    let hasMoreTracks: Bool
    let loadedTrackCount: Int
    let usesStoreBrowsing: Bool
    let onLoadMore: () -> Void
    let onSearch: (String) async -> Void

    @State private var query: String = ""
    @FocusState private var focused: Bool
    @Environment(\.resonantLayout) private var layout

    public init(
        library: ResonantLibrary,
        spacing: ResonantSpacing,
        router: ResonantRouter,
        totalTrackCount: Int? = nil,
        hasMoreTracks: Bool = false,
        loadedTrackCount: Int = 0,
        usesStoreBrowsing: Bool = false,
        onLoadMore: @escaping () -> Void = {},
        onSearch: @escaping (String) async -> Void = { _ in },
        onOpen: @escaping (Album) -> Void,
        onPlay: @escaping (Album) -> Void
    ) {
        self.library = library
        self.spacing = spacing
        self.onPlay = onPlay
        self.totalTrackCount = totalTrackCount
        self.hasMoreTracks = hasMoreTracks
        self.loadedTrackCount = loadedTrackCount
        self.usesStoreBrowsing = usesStoreBrowsing
        self.onLoadMore = onLoadMore
        self.onSearch = onSearch
        self.router = router
        self.onOpen = onOpen
    }

    private var matches: [Album] {
        if usesStoreBrowsing { return library.albums }
        return RealLibraryPresentation.albums(matching: query, in: library)
    }

    private var genrePool: [String] { RealLibraryPresentation.genres(in: library) }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResonantText(query.isEmpty
                 ? "TYPE TO SEARCH ALBUMS · ARTISTS · GENRES"
                 : "\(usesStoreBrowsing ? (totalTrackCount ?? 0) : matches.count) RESULTS",
                 style: .labelS,
                 color: ResonantColors.ink2)
                .padding(.bottom, 14)

            TextField("search…", text: $query)
                .textFieldStyle(.plain)
                .resonantText(.display3, text: query)
                .focused($focused)
                .onAppear { focused = true }
                .onChange(of: router.searchFocusRequestID) { _, _ in focused = true }
                .task(id: query) {
                    guard usesStoreBrowsing else { return }
                    try? await Task.sleep(nanoseconds: 200_000_000)
                    guard !Task.isCancelled else { return }
                    await onSearch(query)
                }

            ScrollViewReader { proxy in
                ScrollView {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 180 * layout.windowScale), spacing: 12)],
                            spacing: 12
                        ) {
                            ForEach(Array(genrePool.enumerated()), id: \.offset) { index, genre in
                                GenreTile(name: genre, idx: index, onTap: { query = genre })
                            }
                        }
                        .padding(.top, 8)
                    } else if matches.isEmpty {
                        ResonantText("No matches. Try a different word.", style: .display4, color: ResonantColors.ink2)
                            .padding(.top, 8)
                    } else {
                        LazyVGrid(
                            columns: AlbumGridLayout.cardColumns(
                                minimum: 200 * layout.windowScale,
                                spacing: spacing.gap
                            ),
                            spacing: 48
                        ) {
                            ForEach(matches) { album in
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
                            if hasMoreTracks {
                                StoreLoadMoreSentinel(loadedTrackCount: loadedTrackCount, onLoadMore: onLoadMore)
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 68 * layout.windowScale)
            }
        }
        .padding(.top, 12)
        .padding(.horizontal, spacing.padX)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

private struct GenreTile: View {
    let name: String
    let idx: Int
    let onTap: () -> Void
    @State private var hovering = false

    private static let hues: [UInt32] = [
        0x15140F, 0xFF0080, 0x2A4D5E, 0xA52A2A, 0x3D2C5E, 0x4A1A6D, 0x243240,
        0x0F2A40, 0x1A1A1A, 0xC7A364, 0x2C1810, 0x4A3826, 0x1F0033, 0x000000, 0x3A6B8E
    ]

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                ResonantText(name, style: .display5, color: ResonantColors.OnArt.v100)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                ResonantText("GENRE · \(String(format: "%02d", idx + 1))", style: .labelS, color: ResonantColors.OnArt.v72)
                    .padding(.top, 8)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aspectRatio(1.2, contentMode: .fit)
            .background(Color(rgb: Self.hues[idx % Self.hues.count]))
            .offset(y: hovering ? -3 : 0)
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.14), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .resonantFocusable()
        .onKeyPress(.return) {
            onTap()
            return .handled
        }
        .padding(ResonantFocusTokens.layoutClearance)
    }
}
