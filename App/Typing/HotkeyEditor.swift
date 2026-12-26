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
            Panels {
                Panel(title: "Type a text", columns: 1) {
                    Entry(title: "Text") { TextField("Text", text: $phrase, prompt: Text("On my way"), axis: .vertical).lineLimit(1...4) }
                    KeyButton(title: "Use this text", symbol: "checkmark") { use(.phrase(String(phrase.prefix(Hotkey.phraseLength)))) }
                        .disabled(phrase.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Panel(title: "Or do this") {
                    ForEach(KeyTool.allCases, id: \.self) { tool in
                        let isChosen = model.settings.hotkeys[key] == .tool(tool)
                        Button { use(.tool(tool)) } label: { KeyFace(title: Text(tool.title), symbol: tool.symbol, corner: .light(isOn: isChosen, share: 0.4)) }
                            .buttonStyle(KeyStyle(isOn: isChosen, share: 0.4))
                            .accessibilityAddTraits(isChosen ? .isSelected : [])
                    }
                }
                if model.settings.hotkeys[key] != nil {
                    Plate(columns: 1) {
                        KeyButton(title: "Remove hotkey", symbol: "trash", isDestructive: true) {
                            model.settings.hotkeys[key] = nil
                            dismiss()
                        }
                    }
                }
            }
            .onStage()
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
