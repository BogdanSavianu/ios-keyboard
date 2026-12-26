import SwiftUI

/// Until the keyboard is turned on, this is the first thing to do.
struct SetupBanner: View {
    var body: some View {
        NavigationLink {
            SetupView()
        } label: {
            Label("Turn on the keyboard", systemImage: "arrow.right.circle.fill")
                .font(.headline)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
        .frame(maxWidth: 560)
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }
}
