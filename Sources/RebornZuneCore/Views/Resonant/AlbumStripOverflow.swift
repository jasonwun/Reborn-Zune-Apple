import SwiftUI

struct AlbumStripOverflow: View {
    let artist: Artist
    let size: CGFloat
    let hover: Bool

    var body: some View {
        let shown = MacArtistsPresentation.coverAlbums(for: artist)
        let remaining = max(0, artist.albums.count - shown.count)
        HStack(spacing: 8) {
            ForEach(shown, id: \.id) { album in
                CoverArt(entry: album.coverEntry)
                    .frame(width: size, height: size)
            }
            if remaining > 0 {
                ResonantText("+\(remaining)", style: .labelS, color: hover ? ResonantColors.accent : ResonantColors.ink2)
                    .padding(.leading, 4)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(artist.albums.count) albums by \(artist.name)")
    }
}
