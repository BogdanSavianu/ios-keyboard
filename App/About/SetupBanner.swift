import SwiftUI

/// Until the keyboard is turned on, this is the first thing to do.
struct SetupBanner: View {
    var body: some View {
        Plate(columns: 1) { KeyLink(title: "Turn on the keyboard", symbol: "power", isLow: true) { SetupView() } }
        .frame(maxWidth: 560)
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }
}
