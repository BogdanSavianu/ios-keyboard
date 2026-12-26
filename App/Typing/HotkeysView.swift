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
            List {
                keyboard
                Section {
                    ForEach(used, id: \.self) { key in
                        Button { edited = Edited(id: key) } label: { HotkeyRow(key: key, title: model.settings.hotkeys[key]?.title ?? "") }
                    }
                    .onDelete { places in places.map { used[$0] }.forEach { model.settings.hotkeys[$0] = nil } }
                } footer: {
                    Text("Tap a key to choose what holding it does.")
                }
                .stageRow()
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

private struct HotkeyRow: View {
    var key: String
    var title: String

    var body: some View {
        HStack(spacing: 14) {
            KeyLetter(key: key)
            Text(title).lineLimit(1).foregroundStyle(Color.primary)
            Spacer()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
    }
}

private struct KeyLetter: View {
    var key: String

    var body: some View {
        Text(key.uppercased())
            .font(.system(.headline, design: .rounded))
            .frame(width: 34, height: 34)
            .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 9))
    }
}
