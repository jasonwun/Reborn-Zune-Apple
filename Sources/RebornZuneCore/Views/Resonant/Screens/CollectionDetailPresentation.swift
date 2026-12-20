import AppKit
import Foundation

@MainActor
public enum CollectionDetailPresentation {
    public static let emptyPlaylistSentence = "Choose the first song for this playlist."

    public static func usableCover(for album: Album) -> CoverArt.Entry? {
        guard let artworkData = album.artworkData, NSImage(data: artworkData) != nil else { return nil }
        let entry = album.coverEntry
        return CoverArt.Entry(
            seed: entry.seed,
            palette: entry.palette,
            monogram: entry.monogram,
            catalogTag: nil,
            artworkData: artworkData
        )
    }

    public static func newestArtistCover(for artist: Artist) -> CoverArt.Entry? {
        artist.albums
            .sorted { ($0.year ?? Int.min) > ($1.year ?? Int.min) }
            .lazy
            .compactMap(usableCover)
            .first
    }

    public static func releaseAndSongCounts(releases: Int, songs: Int) -> String {
        "\(releases) \(releases == 1 ? "album" : "albums") · \(songs) \(songs == 1 ? "song" : "songs")"
    }

    public static func artistMetadata(artist: Artist) -> String {
        releaseAndSongCounts(
            releases: artist.albums.count,
            songs: artist.albums.reduce(0) { $0 + $1.tracks.count }
        )
    }

    public static func playlistMetadata(durations: [TimeInterval]) -> String? {
        guard !durations.isEmpty else { return nil }
        let count = "\(durations.count) \(durations.count == 1 ? "song" : "songs")"
        guard durations.allSatisfy({ $0.isFinite && $0 > 0 }) else { return count }
        let minutes = Int((durations.reduce(0, +) / 60).rounded())
        let runtime: String
        if minutes >= 60 {
            let hours = minutes / 60
            let remainder = minutes % 60
            runtime = remainder == 0 ? "\(hours) hr" : "\(hours) hr \(remainder) min"
        } else {
            runtime = "\(minutes) min"
        }
        return "\(count) · \(runtime)"
    }

    public static func playlistCovers(tracks: [Music], albums: [Album]) -> [CoverArt.Entry] {
        var seen = Set<String>()
        return tracks.compactMap { track in
            guard let album = albums.first(where: { $0.tracks.contains(where: { $0.id == track.id }) }),
                  seen.insert(album.id).inserted else { return nil }
            return usableCover(for: album)
        }.prefix(CoverMosaicLayout.maximumCoverCount).map { $0 }
    }
}
