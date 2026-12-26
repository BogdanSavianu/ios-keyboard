import SwiftUI

struct SetupView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        Panels {
            Plate(columns: 1) {
                Display {
                    ForEach(Array(steps.enumerated()), id: \.offset) { number, step in
                        Label { Text(step) } icon: { Text(number + 1, format: .number).font(.system(.subheadline, design: .monospaced, weight: .bold)) }
                            .font(.subheadline)
                            .foregroundStyle(.white)
                    }
                }
                KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Note("Nothing you type leaves your phone. The keyboard has no code that uses the internet.")
            Note("Full Access is optional. It turns on haptics, and lets this app show what the keyboard learned.")
        }
        .onStage()
        .navigationTitle("Turn on the keyboard")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var steps: [LocalizedStringKey] {
        ["Open the iPhone's Settings, then Keyboards", "Turn on Firefly", "In any app, hold the globe and pick Firefly"]
    }
}
