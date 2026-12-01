import SwiftUI

enum Theme {
    static let accent = Color(red: 0.05, green: 0.65, blue: 0.55)
    static let accentLight = Color(red: 0.20, green: 0.83, blue: 0.60)
    static let warm = Color(red: 0.96, green: 0.45, blue: 0.35)

    static let gradient = LinearGradient(
        colors: [accentLight, accent],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static var background: some View {
        LinearGradient(
            colors: [accentLight.opacity(0.18), Color(.systemBackground)],
            startPoint: .top,
            endPoint: .center
        )
        .ignoresSafeArea()
    }
}

struct CardStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(color: Color.black.opacity(0.06), radius: 8, x: 0, y: 3)
    }
}

extension View {
    func card() -> some View { modifier(CardStyle()) }
}

func regionName(_ r: String) -> String {
    r == "cn" ? "中国区" : "美国区"
}
