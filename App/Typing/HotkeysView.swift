import KeyboardModel
import SwiftUI

/// What letters do when they are held. The keyboard itself is where they are chosen.
struct HotkeysView: View {
    @Environment(SettingsModel.self) private var model
    @State private var edited: Edited?
    @State private var asks = false

    private struct Edited: Identifiable { var id: String }

    var body: some View {
        KeyboardPage { _ in
            KeyboardPreview(
                settings: letters,
                picking: .init(offered: Set(Hotkey.keys), marked: model.settings.hotkeys.mapValues(\.title), chosen: edited?.id)
            ) { key, _ in edited = Edited(id: key) }
        } settings: { keyboard in
            Panels {
                keyboard.keyboard
                Note("Tap a key to choose what holding it does.")
                if !used.isEmpty {
                    Plate(columns: 1) {
                        ForEach(used, id: \.self) { key in
                            Button { edited = Edited(id: key) } label: { KeyRow(typed: key.uppercased(), text: model.settings.hotkeys[key]?.title ?? "") }
                                .buttonStyle(KeyStyle(size: .low))
                        }
                    }
                }
            }
        }
        .onStage()
        .navigationTitle("Hotkeys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Reset", systemImage: "arrow.counterclockwise") { asks = true }
                .disabled(model.settings.isUsual(.hotkeys))
                .confirmationDialog("Remove all hotkeys?", isPresented: $asks, titleVisibility: .visible) {
                    Button("Remove all", role: .destructive) { withAnimation { model.settings.reset(.hotkeys) } }
                }
        }
        .sheet(item: $edited) { HotkeyEditor(key: $0.id).presentationDetents([.medium, .large]) }
    }

    private var used: [String] { model.settings.hotkeys.keys.sorted() }

    /// The rows above the letters have no hotkeys.
    private var letters: Settings {
        var settings = model.settings
        (settings.showsTools, settings.showsNumberRow, settings.showsNumbersOnLetters) = (false, false, false)
        return settings
    }
}

/// What is typed or held, and what comes of it.
struct KeyRow: View {
    var typed: String
    var text: String

    var body: some View {
        HStack(spacing: 13) {
            KeyChip(text: typed)
            Text(text).font(.subheadline).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}
