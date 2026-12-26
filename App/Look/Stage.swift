import KeyboardModel
import SwiftUI

/// The light around a keyboard: a little of its color.
struct Stage: View {
    var style: Style
    @State private var size = CGSize.zero
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(.systemBackground)
            RadialGradient(colors: [color.opacity(scheme == .dark ? 0.42 : 0.3), .clear], center: size.isWide(height) ? UnitPoint(x: 0.24, y: 0.46) : UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: 420)
        }
        .animation(.smooth(duration: 0.5), value: style.id)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .ignoresSafeArea()
    }

    private var color: Color {
        if let housing = style.seen(inDark: scheme == .dark).housing { return Color(housing.color) }
        let stops = style.light.palette.stops(custom: style.light.color)
        return Color(stops[stops.count * 5 / 8])
    }
}
