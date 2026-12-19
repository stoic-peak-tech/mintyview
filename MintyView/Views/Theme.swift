import SwiftUI

enum Theme {
    static let mint = Color(red: 0.36, green: 0.86, blue: 0.70)
    static let warm = Color(red: 1.0, green: 0.78, blue: 0.35)
    static let alert = Color(red: 1.0, green: 0.55, blue: 0.40)
    static let gridSpacing: CGFloat = 48

    /// Calm, dark backdrop for every screen: near-black with a faint cool tint, brightest at the top.
    static let backdrop = LinearGradient(
        colors: [Color(red: 0.07, green: 0.11, blue: 0.13), Color(red: 0.03, green: 0.05, blue: 0.07)],
        startPoint: .top, endPoint: .bottom)
}

extension View {
    /// Puts the app's dark backdrop behind a screen, replacing the system's colored blur.
    func mintyBackdrop() -> some View {
        background { Theme.backdrop.ignoresSafeArea() }
    }
}

/// Small, quiet section label used throughout the app.
struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.caption.weight(.semibold))
            .tracking(3)
            .foregroundStyle(.secondary)
    }
}
