import KeyboardModel
import SwiftUI

/// Chooses what one letter does: an action, or a text of one's own.
struct HotkeyEditor: View {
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
                if model.settings.hotkeys[key] != nil {
                    Button("Remove hotkey", role: .destructive) {
                        model.settings.hotkeys[key] = nil
                        dismiss()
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
