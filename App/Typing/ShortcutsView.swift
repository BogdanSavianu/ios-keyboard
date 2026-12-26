import KeyboardCore
import KeyboardModel
import SwiftUI

/// A few signs that become a longer text while typing.
struct ShortcutsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var edited: Edited?
    @State private var asks = false

    /// A shortcut that is changed, or a new one.
    struct Edited: Identifiable {
        var old: Shortcut?
        var id: String { old?.id ?? "" }
    }

    var body: some View {
        @Bindable var model = model
        Panels {
            VStack(spacing: 8) {
                Plate(columns: 1) {
                    ForEach(shortcuts) { shortcut in
                        Button { edited = Edited(old: shortcut) } label: { KeyRow(typed: shortcut.typed, text: shortcut.text) }.buttonStyle(KeyStyle(size: .low))
                    }
                    KeyButton(title: "Add a shortcut", symbol: "plus") { edited = Edited() }
                }
                Note("One that ends with a sign, like @@, is replaced at once. The others wait for the end of the word.")
            }
            VStack(spacing: 8) {
                Plate(columns: 1) {
                    KeySwitch(title: "Text replacements of iOS", symbol: "text.append", isOn: $model.settings.usesSystemShortcuts, isLow: true)
                }
                Note("They are in the iPhone's Settings, under General, Keyboard.")
            }
        }
        .onStage()
        .navigationTitle("Shortcuts")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Reset", systemImage: "arrow.counterclockwise") { if shortcuts.isEmpty { reset() } else { asks = true } }
                .disabled(model.settings.isUsual(.shortcuts))
                .confirmationDialog("Reset and remove all your shortcuts?", isPresented: $asks, titleVisibility: .visible) {
                    Button("Reset", role: .destructive, action: reset)
                }
        }
        .sheet(item: $edited) { ShortcutEditor(old: $0.old).presentationDetents([.medium, .large]) }
    }

    private func reset() { withAnimation { model.settings.reset(.shortcuts) } }

    private var shortcuts: [Shortcut] { model.settings.shortcuts.sorted { $0.id < $1.id } }
}
