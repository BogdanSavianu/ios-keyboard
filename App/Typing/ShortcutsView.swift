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
