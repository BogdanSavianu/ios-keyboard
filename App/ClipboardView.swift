import KeyboardModel
import SwiftUI

/// What the keyboard keeps of what is copied.
struct ClipboardView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var clipboard: Clipboard?
    @State private var asks = false

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                Toggle("Clipboard history", isOn: $model.settings.clipboard.isOn)
                if model.settings.clipboard.isOn {
                    Picker("Keep for", selection: $model.settings.clipboard.keeping) {
                        ForEach(ClipboardChoice.Keeping.allCases, id: \.self) { Text($0.title) }
                    }
                    Toggle("Skip passwords and codes", isOn: $model.settings.clipboard.skipsSecrets)
                }
            } footer: {
                Text("It stays on this phone. A password made of plain words can’t be told from other text.")
            }
            if model.settings.clipboard.isOn {
                Section {
                    Button("Open Settings") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                } footer: {
                    Text("Allow Full Access under Keyboards, and set Paste from Other Apps to Allow, or iOS asks each time.")
                }
                let items = clipboard?.items ?? []
                if !items.isEmpty {
                    Section("Copied") {
                        ForEach(items) { item in
                            HStack {
                                Text(item.content.preview ?? "").lineLimit(2)
                                Spacer()
                                if item.pinned { Image(systemName: "pin.fill").foregroundStyle(.secondary).accessibilityLabel("Pinned") }
                            }
                        }
                        .onDelete { places in
                            clipboard = Kept.clipboard.delete(places.map { Clipboard.part(items[$0]) }, after: model.settings.clipboard.clears)
                        }
                    }
                }
            }
        }
        .navigationTitle("Clipboard history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Delete all", role: .destructive) { asks = true }.disabled(clipboard?.items.isEmpty ?? true)
        }
        .confirmationDialog("Delete everything that was kept?", isPresented: $asks, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { deleteAll() }
        }
        // Switched off, nothing stays.
        .onChange(of: model.settings.clipboard.isOn) { _, isOn in if !isOn { deleteAll() } }
        .onChange(of: phase, initial: true) { clipboard = Kept.clipboard.read(after: model.settings.clipboard.clears) }
    }

    private func deleteAll() {
        // The keyboard may have a copy in its hands: it begins anew when this goes up.
        let isAllowed = Kept.clipboard.read()?.isAllowed ?? false
        model.settings.clipboard.clears = Settings.nextClear(after: model.settings.clipboard.clears)
        Kept.clipboard.delete()
        clipboard = nil
        guard model.settings.clipboard.isOn else { return }
        // The last text is still on the phone's clipboard and must not come back. Whether iOS asks first is worth knowing still.
        var empty = Clipboard()
        (empty.seen, empty.isAllowed) = (UIPasteboard.general.changeCount, isAllowed)
        Kept.clipboard.write(.init(clears: model.settings.clipboard.clears, empty))
    }
}
