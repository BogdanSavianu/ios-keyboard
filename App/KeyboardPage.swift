import SwiftUI

/// Settings with the keyboard they change. Where the window is wide, as on the open Duo turned, it is on the left and they are on the right.
/// Elsewhere it is the first thing in their list, and scrolls away with them.
struct KeyboardPage<Keyboard: View, Settings: View>: View {
    /// - Parameter isBeside: whether it is beside them, where it has all the height.
    @ViewBuilder var keyboard: (_ isBeside: Bool) -> Keyboard
    /// A list that begins with what it is given.
    @ViewBuilder var settings: (KeyboardAbove<Keyboard>) -> Settings
    @State private var width = 0.0

    var body: some View {
        let isBeside = width > 700
        HStack(spacing: 0) {
            if isBeside {
                keyboard(true)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: width * 0.54, maxHeight: .infinity)
            }
            settings(KeyboardAbove(keyboard: isBeside ? nil : keyboard(false)))
                .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground))
        .onGeometryChange(for: Double.self) { $0.size.width } action: { width = $0 }
    }
}

/// Not a row of the list: those have their corners cut.
struct KeyboardAbove<Keyboard: View>: View {
    var keyboard: Keyboard?

    var body: some View {
        if let keyboard {
            Section {} header: {
                keyboard
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
            }
        }
    }
}
