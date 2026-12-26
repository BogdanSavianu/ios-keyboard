import KeyboardModel
import SwiftUI

/// The light around a keyboard: a little of its color.
struct Stage: View {
    var style: Style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Color(.systemBackground)
            RadialGradient(colors: [color.opacity(scheme == .dark ? 0.42 : 0.3), .clear], center: UnitPoint(x: 0.5, y: 0.28), startRadius: 0, endRadius: 420)
        }
        .animation(.smooth(duration: 0.5), value: style.id)
        .ignoresSafeArea()
    }

    private var color: Color {
        if let housing = style.housing { return Color(housing.color) }
        let stops = style.light.palette.stops(custom: style.light.color)
        return Color(stops[stops.count * 5 / 8])
    }
}
