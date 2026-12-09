import SwiftUI

struct AlbumStripOverflow: View {
    let artist: Artist
    let size: CGFloat
    let maxVisible: Int
    let hover: Bool

    var body: some View {
        let shown = Array(artist.albums.prefix(maxVisible))
        let remaining = max(0, artist.albums.count - shown.count)
        HStack(spacing: 8) {
            ForEach(shown, id: \.id) { album in
                CoverArt(entry: album.coverEntry, bordered: true)
                    .frame(width: size, height: size)
            }
            if remaining > 0, let base = shown.last ?? artist.albums.first {
                FadeOverflowTile(base: base, count: remaining, size: size, hover: hover)
            }
        }
    }
}

private struct FadeOverflowTile: View {
    let base: Album
    let count: Int
    let size: CGFloat
    let hover: Bool

    var body: some View {
        ZStack(alignment: .trailing) {
            CoverArt(entry: base.coverEntry, bordered: false)
                .frame(width: size, height: size)
                .mask(
                    LinearGradient(
                        stops: [
                            .init(color: .black, location: 0),
                            .init(color: .black, location: 0.35),
                            .init(color: .clear, location: 0.95),
                        ],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
            Text("+\(count)")
                .font(.system(size: max(11, size * 0.28), weight: .semibold, design: .monospaced))
                .foregroundColor(hover ? ResonantColors.magenta : ResonantColors.ink2)
                .padding(.trailing, max(4, size * 0.08))
        }
        .frame(width: size + size * 0.6, height: size)
    }
}
