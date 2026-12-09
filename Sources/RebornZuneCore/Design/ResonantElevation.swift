import SwiftUI

public extension View {
    func resonantArtShadow(enabled: Bool = true) -> some View {
        shadow(color: .black.opacity(enabled ? 0.45 : 0), radius: enabled ? 32 : 0, x: 0, y: enabled ? 12 : 0)
    }

    func resonantElevatedShadow() -> some View {
        shadow(color: .black.opacity(0.55), radius: 64, x: 0, y: 24)
    }
}
