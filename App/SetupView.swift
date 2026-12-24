import SwiftUI

struct SetupView: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        List {
            Section {
                Label("Open Settings, then Keyboards", systemImage: "1.circle.fill")
                Label("Turn on Keyboard", systemImage: "2.circle.fill")
                Label("In any app, hold the globe and pick Keyboard", systemImage: "3.circle.fill")
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Section {
                Text("Nothing you type leaves your phone. The keyboard does not ask for Full Access.")
            }
        }
        .navigationTitle("Turn on the keyboard")
        .navigationBarTitleDisplayMode(.inline)
    }
}
