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
        List {
            Section {
                ForEach(shortcuts) { shortcut in
                    Button { edited = Edited(old: shortcut) } label: { ShortcutRow(shortcut: shortcut) }
                }
                .onDelete { places in
                    let gone = places.map { shortcuts[$0].id }
                    model.settings.shortcuts.removeAll { gone.contains($0.id) }
                }
                Button("Add a shortcut", systemImage: "plus") { edited = Edited() }
            } footer: {
                Text("One that ends with a sign, like @@, is replaced at once. The others wait for the end of the word.")
            }
            Section {
                Toggle("Text replacements of iOS", isOn: $model.settings.usesSystemShortcuts)
            } footer: {
                Text("They are in Settings, under General, Keyboard.")
            }
        }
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

private struct ShortcutRow: View {
    var shortcut: Shortcut

    var body: some View {
        HStack(spacing: 14) {
            Text(shortcut.typed)
                .font(.system(.headline, design: .rounded))
                .lineLimit(1)
                .padding(.horizontal, 10)
                .frame(minWidth: 34, minHeight: 34)
                .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 9))
            Text(shortcut.text).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
        }
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .combine)
    }
}

private struct ShortcutEditor: View {
    var old: Shortcut?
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
                    Field(title: "When I type") {
                        TextField("When I type", text: $typed, prompt: Text(verbatim: "@@"))
                            .focused($isTyping)
                            // The keyboard leaves codes as they are typed. Else one that exists could not be typed here.
                            .textContentType(.oneTimeCode)
                            .onChange(of: typed) { _, new in
                                let fitting = String(new.filter { !$0.isWhitespace }.prefix(Shortcut.typedLength))
                                if fitting != new { typed = fitting }
                            }
                    }
                    Field(title: "Write") {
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
                (typed, text) = (old?.typed ?? "", old?.text ?? "")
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

/// A name on the left and what is typed beside it, or under it where the text is very large.
private struct Field<Content: View>: View {
    var title: String
    @ViewBuilder var content: Content
    @ScaledMetric private var width = 104.0
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let isLarge = size.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Text(title).foregroundStyle(.secondary).frame(width: isLarge ? nil : width, alignment: .leading).accessibilityHidden(true)
            content
        }
    }
}
