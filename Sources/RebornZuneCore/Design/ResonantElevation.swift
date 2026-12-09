import SwiftUI

public extension View {
    func resonantArtShadow() -> some View {
        shadow(color: .black.opacity(0.45), radius: 32, x: 0, y: 12)
    }

    func resonantElevatedShadow() -> some View {
        shadow(color: .black.opacity(0.55), radius: 64, x: 0, y: 24)
    }
}
