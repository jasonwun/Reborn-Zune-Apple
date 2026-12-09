import SwiftUI

struct MacArtistScreen: View {
    let artist: Artist
    let library: ResonantLibrary
    let spacing: ResonantSpacing
    let engine: PlaybackEngine
    let onAlbum: (Album) -> Void
    let onArtist: (Artist) -> Void
    let playlistActions: PlaylistActions?

    @Environment(\.resonantLayout) private var layout
    @Environment(\.resonantWindowSize) private var windowSize

    private var tracks: [Music] { artist.albums.flatMap(\.tracks) }
    private var similar: [Artist] { RealLibraryPresentation.similarArtists(to: artist, in: library) }
    private var stackHero: Bool { layout.arrangementDriven && windowSize.width < 1000 }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                topTracks
                discography
                if !similar.isEmpty { similarArtists }
            }
            .padding(.top, 8)
            .padding(.horizontal, spacing.padX)
            .padding(.bottom, 68 * layout.windowScale)
        }
    }

    private var hero: some View {
        HStack(alignment: .bottom, spacing: 48) {
            VStack(alignment: .leading, spacing: 0) {
                ResonantText("ARTIST · \(artist.albums.count) ALBUMS", style: .labelS, color: ResonantColors.ink2)
                    .padding(.bottom, 14)
                ResonantText(artist.name, style: .detailTitle(for: windowSize))
                    .lineLimit(2)
                    .help(artist.name)
                if let genre = artist.genre {
                    ResonantText(genre, style: .labelS, color: ResonantColors.ink2)
                        .padding(.top, 18)
                }
                HStack {
                    Button("▶ Shuffle artist") { engine.shuffleArtist(tracks) }
                        .buttonStyle(.resonant(.primary, size: .m))
                        .disabled(tracks.isEmpty)
                }
                .padding(.top, 22)
                if stackHero { monogram.padding(.top, 24) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !stackHero { monogram }
        }
        .padding(.top, 12)
        .padding(.bottom, 24)
    }

    private var monogram: some View {
        VStack(alignment: stackHero ? .leading : .trailing, spacing: 10) {
            ArtistMonogram(entry: artist.monogramEntry)
                .frame(width: 240 * layout.windowScale, height: 240 * layout.windowScale)
            ResonantText("AR-\(String(artist.id.suffix(2)))", style: .labelS, color: ResonantColors.accent)
        }
    }

    private var topTracks: some View {
        VStack(alignment: .leading, spacing: 0) {
            ResonantText("TOP TRACKS", style: .labelS, color: ResonantColors.ink2)
                .padding(.bottom, 12)
            ForEach(Array(tracks.prefix(5).enumerated()), id: \.offset) { index, track in
                ResonantTrackRow(
                    variant: .artist,
                    number: index + 1,
                    track: track,
                    coverEntry: artist.albums.first(where: { $0.tracks.contains(where: { $0.id == track.id }) })?.coverEntry,
                    playing: engine.currentItem?.id == track.id,
                    playlistActions: playlistActions,
                    onPlay: {
                        engine.setQueue(tracks, startingAt: index)
                        engine.play()
                    },
                    onPlayNext: { engine.playNext(track) },
                    onPlayLater: { engine.playLater(track) }
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 24)
        .overlay(Rectangle().fill(ResonantColors.ink4).frame(height: 0.5), alignment: .bottom)
    }

    private var discography: some View {
        VStack(alignment: .leading, spacing: 16) {
            ResonantText("DISCOGRAPHY", style: .labelS, color: ResonantColors.ink2)
                .padding(.top, 24)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 24) {
                    ForEach(artist.albums.prefix(8)) { album in
                        Button(action: { onAlbum(album) }) {
                            VStack(alignment: .leading, spacing: 12) {
                                CoverArt(entry: album.coverEntry)
                                    .frame(width: 160 * layout.windowScale, height: 160 * layout.windowScale)
                                ResonantText(album.title, style: .title1)
                                    .lineLimit(1)
                                    .frame(width: 160 * layout.windowScale, alignment: .leading)
                                    .help(album.title)
                                ResonantText(album.year.map(String.init) ?? "—", style: .numeric, color: ResonantColors.ink2)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 4)
            }
        }
    }

    private var similarArtists: some View {
        VStack(alignment: .leading, spacing: 16) {
            ResonantText("SIMILAR ARTISTS · \(artist.genre ?? "")", style: .labelS, color: ResonantColors.ink2)
                .padding(.top, 36)
            HStack(spacing: 24) {
                ForEach(similar) { similarArtist in
                    Button(action: { onArtist(similarArtist) }) {
                        HStack(spacing: 14) {
                            ArtistMonogram(entry: similarArtist.monogramEntry)
                                .frame(width: 88, height: 88)
                            VStack(alignment: .leading, spacing: 4) {
                                ResonantText(similarArtist.name, style: .title1)
                                    .lineLimit(1)
                                    .help(similarArtist.name)
                                ResonantText("\(similarArtist.albums.count) ALBUMS", style: .labelS, color: ResonantColors.ink2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .overlay(Rectangle().fill(ResonantColors.ink4).frame(height: 0.5).offset(y: 24), alignment: .top)
    }
}
