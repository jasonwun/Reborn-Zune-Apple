import SwiftUI

public enum CoverMosaicLayout {
    public static let maximumCoverCount = 4
    public static let emptyIconMinimumSize: CGFloat = ResonantSpaceTokens.space4
    public static let emptyIconScale: CGFloat = 0.12
    public static let emptyBorderDash: [CGFloat] = [6, 4]
    public static let emptyBorderColor = ResonantColorTokens.ink3

    public static func frames(count: Int, size: CGSize) -> [CGRect] {
        let side = min(size.width, size.height)
        let half = side / 2
        switch min(max(count, 0), maximumCoverCount) {
        case 0:
            return []
        case 1:
            return [CGRect(x: 0, y: 0, width: side, height: side)]
        case 2:
            return [
                CGRect(x: 0, y: 0, width: half, height: side),
                CGRect(x: half, y: 0, width: half, height: side),
            ]
        case 3:
            return [
                CGRect(x: 0, y: 0, width: half, height: side),
                CGRect(x: half, y: 0, width: half, height: half),
                CGRect(x: half, y: half, width: half, height: half),
            ]
        default:
            return [
                CGRect(x: 0, y: 0, width: half, height: half),
                CGRect(x: half, y: 0, width: half, height: half),
                CGRect(x: 0, y: half, width: half, height: half),
                CGRect(x: half, y: half, width: half, height: half),
            ]
        }
    }
}

public enum PlaylistArtwork {
    public static func entries(tracks: [Music], albums: [Album]) -> [CoverArt.Entry] {
        var seen = Set<String>()
        return tracks.compactMap { track in
            guard let album = albums.first(where: { $0.tracks.contains(where: { $0.id == track.id }) }),
                  seen.insert(album.id).inserted else { return nil }
            return album.coverEntry
        }.prefix(CoverMosaicLayout.maximumCoverCount).map { $0 }
    }
}

/// Up to four covers belonging to the Playlist, with no unrelated backfill.
public struct CoverMosaic: View {
    public let entries: [CoverArt.Entry]
    public let isDashedPlaceholder: Bool

    public init(entries: [CoverArt.Entry], isDashedPlaceholder: Bool = false) {
        self.entries = entries
        self.isDashedPlaceholder = isDashedPlaceholder
    }

    public var body: some View {
        GeometryReader { geometry in
            let side = min(geometry.size.width, geometry.size.height)
            let size = CGSize(width: side, height: side)
            let frames = CoverMosaicLayout.frames(count: entries.count, size: size)
            ZStack(alignment: .topLeading) {
                if entries.isEmpty {
                    Rectangle()
                        .fill(isDashedPlaceholder ? .clear : ResonantColors.surfaceElevated)
                        .overlay {
                            if isDashedPlaceholder {
                                Rectangle().strokeBorder(
                                    CoverMosaicLayout.emptyBorderColor.color,
                                    style: StrokeStyle(
                                        lineWidth: ResonantStrokeTokens.hairline,
                                        dash: CoverMosaicLayout.emptyBorderDash
                                    )
                                )
                            } else {
                                Rectangle().strokeBorder(ResonantColors.ink4, lineWidth: ResonantStrokeTokens.hairline)
                            }
                        }
                        .overlay {
                            Image(systemName: "plus")
                                .font(.system(size: max(CoverMosaicLayout.emptyIconMinimumSize, side * CoverMosaicLayout.emptyIconScale), weight: .light))
                                .foregroundColor(ResonantColors.ink3)
                        }
                        .accessibilityLabel("Empty Playlist")
                } else {
                    ForEach(Array(entries.prefix(CoverMosaicLayout.maximumCoverCount).enumerated()), id: \.offset) { index, entry in
                        CoverArt(entry: entry, castsShadow: false, preservesSquareAspectRatio: false)
                            .frame(width: frames[index].width, height: frames[index].height)
                            .clipped()
                            .offset(x: frames[index].minX, y: frames[index].minY)
                    }
                }
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .resonantArtShadow()
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

extension CoverArt {
    public struct Entry: Equatable, Sendable {
        public let seed: String
        public let palette: [Color]
        public let monogram: String
        public let catalogTag: String?
        public let artworkData: Data?

        public init(
            seed: String,
            palette: [Color],
            monogram: String,
            catalogTag: String? = nil,
            artworkData: Data? = nil
        ) {
            self.seed = seed
            self.palette = palette
            self.monogram = monogram
            self.catalogTag = catalogTag
            self.artworkData = artworkData
        }

        public static let placeholder = Entry(
            seed: "placeholder",
            palette: [ResonantColors.ink, ResonantColors.surfaceElevated, ResonantColors.accent],
            monogram: "—"
        )
    }

    public init(entry: Entry, castsShadow: Bool = true, preservesSquareAspectRatio: Bool = true) {
        self.init(seed: entry.seed,
                  palette: entry.palette,
                  monogram: entry.monogram,
                  catalogTag: entry.catalogTag,
                  artworkData: entry.artworkData,
                  castsShadow: castsShadow,
                  preservesSquareAspectRatio: preservesSquareAspectRatio)
    }
}
