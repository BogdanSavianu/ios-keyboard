import KeyboardModel
import KeyboardViews
import SwiftUI

/// The switches in the order of the keyboard's rows, and under them the keyboard, where it always is.
struct TypingView: View {
    @Environment(SettingsModel.self) private var model
    @State private var height = 0.0

    var body: some View {
        NavigationStack {
            Form {
                RowsSection()
                Section {
                    NavigationLink { HotkeysView() } label: { LabeledContent("Hotkeys", value: model.settings.hotkeys.count, format: .number) }
                    NavigationLink { ClipboardView() } label: {
                        LabeledContent("Clipboard history") { Text(model.settings.clipboard.isOn ? "On" : "Off") }
                    }
                }
                TextSection()
                KeysSection()
                FeelSection()
                Section {
                    NavigationLink("Turn on the keyboard") { SetupView() }
                    NavigationLink("Licenses") { LicensesView() }
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                KeyboardPreview(settings: model.settings, showsBar: true, highest: height * 0.38)
                    .padding(8)
                    .frame(maxWidth: .infinity)
                    .background(.bar)
            }
            // With what the title takes, which goes away while scrolling: the keyboard keeps its size.
            .onGeometryChange(for: Double.self) { $0.size.height + $0.safeAreaInsets.top } action: { height = $0 }
            .navigationTitle("Typing")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
