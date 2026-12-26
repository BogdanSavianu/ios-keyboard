import KeyboardModel
import SwiftUI

/// What letters do when they are held.
struct HotkeysView: View {
    @Environment(SettingsModel.self) private var model
    @State private var edited: Edited?

    private struct Edited: Identifiable { var id: String }

    var body: some View {
        let free = Hotkey.keys.filter { model.settings.hotkeys[$0] == nil }
        List {
            ForEach(used, id: \.self) { key in
                Button { edited = Edited(id: key) } label: {
                    HStack(spacing: 14) {
                        KeyLetter(key: key)
                        Text(model.settings.hotkeys[key]?.title ?? "").lineLimit(1).foregroundStyle(Color.primary)
                    }
                }
            }
            .onDelete { places in places.map { used[$0] }.forEach { model.settings.hotkeys[$0] = nil } }
            Section {
                Menu("New hotkey", systemImage: "plus") {
                    ForEach(free.sorted(), id: \.self) { key in
                        Button(key.uppercased()) { edited = Edited(id: key) }
                    }
                }
                .disabled(free.isEmpty)
            } footer: {
                Text("Hold the key, and its hotkey is the first choice.")
            }
        }
        .navigationTitle("Hotkeys")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $edited) { HotkeyEditor(key: $0.id) }
    }

    private var used: [String] { model.settings.hotkeys.keys.sorted() }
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

/// Chooses what one letter does: an action, or a text of one's own.
private struct HotkeyEditor: View {
    var key: String
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var phrase = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("Type a text") {
                    TextField("On my way", text: $phrase, axis: .vertical).lineLimit(1...4)
                    Button("Use this text") { use(.phrase(String(phrase.prefix(Hotkey.phraseLength)))) }
                        .disabled(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Section("Or do this") {
                    ForEach(KeyTool.allCases, id: \.self) { tool in
                        Button { use(.tool(tool)) } label: {
                            HStack {
                                Label(tool.title, systemImage: tool.symbol).foregroundStyle(Color.primary)
                                Spacer()
                                if model.settings.hotkeys[key] == .tool(tool) { Image(systemName: "checkmark") }
                            }
                        }
                        .accessibilityAddTraits(model.settings.hotkeys[key] == .tool(tool) ? .isSelected : [])
                    }
                }
            }
            .navigationTitle("Hold \(key.uppercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Cancel", role: .cancel) { dismiss() } }
            .onAppear { if case .phrase(let text) = model.settings.hotkeys[key] { phrase = text } }
        }
    }

    private func use(_ hotkey: Hotkey) {
        model.settings.hotkeys[key] = hotkey
        dismiss()
    }
}
