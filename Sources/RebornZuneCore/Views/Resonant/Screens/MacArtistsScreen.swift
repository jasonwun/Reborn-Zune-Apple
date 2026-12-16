import SwiftUI

enum MacArtistsPresentation {
    static let avatarSize: CGFloat = 72
    static let coverSize: CGFloat = 56
    static let maximumCoverCount = 4
    static let railWidth: CGFloat = 20
    static let railGap: CGFloat = 24
    static let indexLetters = (UnicodeScalar("A").value...UnicodeScalar("Z").value)
        .map { String(UnicodeScalar($0)!) } + ["#"]

    static func collectionTitle(artistCount: Int) -> String {
        "COLLECTION · \(artistCount) \(artistCount == 1 ? "ARTIST" : "ARTISTS")"
    }

    static func indexLetter(for name: String) -> String {
        guard let first = name.trimmingCharacters(in: .whitespacesAndNewlines).first else { return "#" }
        let letter = String(first).uppercased()
        return ("A"..."Z").contains(letter) ? letter : "#"
    }

    static func activeIndexLetters(artists: [Artist]) -> [String] {
        let active = Set(artists.map { indexLetter(for: $0.name) })
        return indexLetters.filter(active.contains)
    }

    static func indexTargetID(for letter: String, artists: [Artist]) -> String? {
        artists.first { indexLetter(for: $0.name) == letter }?.id
    }

    static func coverAlbums(for artist: Artist) -> [Album] {
        Array(artist.albums.prefix(maximumCoverCount))
    }

    static func subtitle(for artist: Artist) -> String {
        let albumCount = artist.albums.count
        let trackCount = artist.albums.flatMap(\.tracks).count
        return [
            artist.genre,
            "\(albumCount) \(albumCount == 1 ? "ALBUM" : "ALBUMS")",
            "\(trackCount) \(trackCount == 1 ? "TRACK" : "TRACKS")",
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

struct MacArtistsScreen: View {
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let onOpen: (Artist) -> Void
    let hasMoreTracks: Bool
    let loadedTrackCount: Int
    let onLoadMore: () -> Void

    @State private var sort: ArtistSort = .az
    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    enum ArtistSort: Hashable { case az, albums }

    init(
        library: ResonantLibrary,
        spacing: ResonantSpacing,
        hasMoreTracks: Bool = false,
        loadedTrackCount: Int = 0,
        onLoadMore: @escaping () -> Void = {},
        onOpen: @escaping (Artist) -> Void
    ) {
        self.library = library
        self.spacing = spacing
        self.hasMoreTracks = hasMoreTracks
        self.loadedTrackCount = loadedTrackCount
        self.onLoadMore = onLoadMore
        self.onOpen = onOpen
    }

    private var sorted: [Artist] {
        library.artists.sorted { lhs, rhs in
            switch sort {
            case .az:
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .albums:
                if lhs.albums.count != rhs.albums.count { return lhs.albums.count > rhs.albums.count }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center, spacing: 32) {
                ResonantText(
                    MacArtistsPresentation.collectionTitle(artistCount: library.artists.count),
                    style: .labelS,
                    color: ResonantColors.ink2
                )
                .lineLimit(1)
                Spacer(minLength: 32)
                FilterChipRow(
                    label: "SORT",
                    value: sort,
                    options: [(.az, "A → Z"), (.albums, "Most albums")],
                    onChange: { sort = $0 }
                )
            }
            .frame(minHeight: 52)
            .padding(.top, 16)
            .padding(.bottom, windowSize.height <= 600 ? 16 : 12)

            ScrollViewReader { proxy in
                HStack(spacing: MacArtistsPresentation.railGap) {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(sorted) { artist in
                                MacArtistRow(artist: artist, onClick: { onOpen(artist) })
                                    .id(artist.id)
                            }
                            if hasMoreTracks {
                                StoreLoadMoreSentinel(loadedTrackCount: loadedTrackCount, onLoadMore: onLoadMore)
                            }
                        }
                        .padding(.top, ResonantFocusTokens.layoutClearance)
                        .padding(.horizontal, ResonantFocusTokens.layoutClearance)
                        .padding(.bottom, 68 * layout.windowScale)
                    }
                    .padding(.horizontal, -ResonantFocusTokens.layoutClearance)
                    indexRail(proxy: proxy)
                }
            }
        }
        .padding(.horizontal, ResonantWindowTokens.gutter(windowWidth: windowSize.width))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private func indexRail(proxy: ScrollViewProxy) -> some View {
        let active = Set(MacArtistsPresentation.activeIndexLetters(artists: sorted))
        return VStack(spacing: windowSize.height < 720 ? 0 : 4) {
            ForEach(MacArtistsPresentation.indexLetters, id: \.self) { letter in
                Button {
                    guard let id = MacArtistsPresentation.indexTargetID(for: letter, artists: sorted) else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                } label: {
                    ResonantText(
                        letter,
                        style: .labelS,
                        color: active.contains(letter) ? ResonantColors.ink : ResonantColors.ink3
                    )
                    .frame(width: MacArtistsPresentation.railWidth, height: windowSize.height < 720 ? 12 : 18)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!active.contains(letter))
                .resonantFocusable()
                .resonantKeyboardActivation {
                    guard let id = MacArtistsPresentation.indexTargetID(for: letter, artists: sorted) else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                }
                .accessibilityLabel("Jump to artists beginning with \(letter)")
                .accessibilityIdentifier("artist-index-\(letter)")
            }
        }
        .padding(.top, 8)
        .frame(width: MacArtistsPresentation.railWidth, alignment: .top)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("artists-index-rail")
    }
}

private struct MacArtistRow: View {
    let artist: Artist
    let onClick: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: onClick) {
            HStack(spacing: 24) {
                ArtistInitialsAvatar(name: artist.name, size: MacArtistsPresentation.avatarSize)
                VStack(alignment: .leading, spacing: 8) {
                    ResonantText(artist.name, style: .display5, color: hover ? ResonantColors.accent : ResonantColors.ink)
                        .lineLimit(1)
                        .help(artist.name)
                    ResonantText(MacArtistsPresentation.subtitle(for: artist), style: .labelS, color: ResonantColors.ink2)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                AlbumStripOverflow(
                    artist: artist,
                    size: MacArtistsPresentation.coverSize,
                    hover: hover
                )
            }
            .frame(minHeight: 96)
            .background(hover ? ResonantColors.surfaceHover : .clear)
            .overlay(Rectangle().fill(ResonantColors.ink4).frame(height: 0.5), alignment: .bottom)
            .contentShape(Rectangle())
            .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.28), value: hover)
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .resonantFocusable()
        .resonantKeyboardActivation(action: onClick)
        .accessibilityIdentifier("artist-row-\(artist.id)")
    }
}
