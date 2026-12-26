import KeyboardCore
import KeyboardModel
import SwiftUI

struct ShortcutEditor: View {
    var old: Shortcut?
    /// What a new one begins with, where a key was chosen for it.
    var beginning = ""
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typed = ""
    @State private var text = ""
    @FocusState private var isTyping: Bool

    var body: some View {
        NavigationStack {
            Form {
                // In one section, so that both stay in sight above the keyboard on the closed phone.
                Section {
                    FieldRow(title: "When I type") {
                        TextField("When I type", text: $typed, prompt: Text(verbatim: "@@"))
                            .focused($isTyping)
                            // The keyboard leaves codes as they are typed. Else one that exists could not be typed here.
                            .textContentType(.oneTimeCode)
                            .onChange(of: typed) { _, new in
                                let fitting = String(new.filter { !$0.isWhitespace }.prefix(Shortcut.typedLength))
                                if fitting != new { typed = fitting }
                            }
                    }
                    FieldRow(title: "Write") {
                        TextField("Write", text: $text, prompt: Text(verbatim: "name@example.com"), axis: .vertical)
                            .lineLimit(1...6)
                            .onChange(of: text) { _, new in if new.count > Shortcut.textLength { text = String(new.prefix(Shortcut.textLength)) } }
                    }
                } footer: {
                    if isTaken {
                        Text("There is already a shortcut for this.").foregroundStyle(.red)
                    } else if typed.isEmpty {
                        Text("Up to \(Shortcut.typedLength) signs, without spaces.")
                    } else {
                        Text(new.isAtOnce(among: model.settings.shortcuts) ? "Replaced at once." : "Replaced at the end of the word.")
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if let old {
                    Button("Delete shortcut", role: .destructive) {
                        withAnimation { model.settings.shortcuts.removeAll { $0.id == old.id } }
                        dismiss()
                    }
                }
            }
            .navigationTitle(old == nil ? "New shortcut" : "Shortcut")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", systemImage: "xmark", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", systemImage: "checkmark", action: save).disabled(!new.isUsable || isTaken)
                }
            }
            .onAppear {
                (typed, text) = (old?.typed ?? beginning, old?.text ?? "")
                isTyping = old == nil
            }
        }
    }

    private var new: Shortcut { Shortcut(typed: typed, text: text) }
    private var isTaken: Bool { new.id != old?.id && model.settings.shortcuts.contains { $0.id == new.id } }

    private func save() {
        withAnimation {
            if let place = model.settings.shortcuts.firstIndex(where: { $0.id == old?.id }) {
                model.settings.shortcuts[place] = new
            } else {
                model.settings.shortcuts.append(new)
            }
        }
        dismiss()
    }
}
