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
        let isOn = model.settings.clipboard.isOn
        Panels {
            VStack(spacing: 8) {
                Panel(title: "Choices", columns: 1, isChanged: !model.settings.isUsual(.clipboard)) { withAnimation { model.settings.reset(.clipboard) } } content: {
                    KeySwitch(title: "Clipboard history", symbol: "clipboard", isOn: $model.settings.clipboard.isOn, share: 0.2, isLow: true)
                    KeySwitch(title: "Skip passwords and codes", symbol: "key", isOn: $model.settings.clipboard.skipsSecrets, share: 0.5, isLow: true).disabled(!isOn)
                }
                Note("It stays on this phone. A password made of plain words can’t be told from other text.")
            }
            Panel(title: "Keep for", columns: ClipboardChoice.Keeping.allCases.count) {
                KeyChoices(values: ClipboardChoice.Keeping.allCases, chosen: $model.settings.clipboard.keeping) { $0.title }
            }
            .disabled(!isOn)
            if isOn {
                VStack(spacing: 8) {
                    Plate(columns: 1) {
                        KeyButton(title: "Open iPhone Settings", symbol: "gear") {
                            if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                        }
                    }
                    Note("Allow Full Access under Keyboards, and set Paste from Other Apps to Allow, or iOS asks each time.")
                }
                let items = clipboard?.items ?? []
                if !items.isEmpty {
                    Panel(title: "Copied", columns: 1) {
                        ForEach(items) { item in
                            Display {
                                HStack(spacing: 12) {
                                    if item.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(.secondary).accessibilityLabel("Pinned") }
                                    Text(item.content.preview ?? "").font(.subheadline).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                                    Button("Delete", systemImage: "xmark") {
                                        withAnimation { clipboard = Kept.clipboard.delete([Clipboard.part(item)], after: model.settings.clipboard.clears) }
                                    }
                                    .labelStyle(.iconOnly)
                                    .buttonStyle(SmallKeyStyle())
                                }
                            }
                        }
                    }
                }
            }
        }
        .onStage()
        .navigationTitle("Clipboard history")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Delete all", systemImage: "trash", role: .destructive) { asks = true }.disabled(clipboard?.items.isEmpty ?? true)
        }
        .confirmationDialog("Delete everything that was kept?", isPresented: $asks, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { deleteAll() }
        }
        // Switched off, nothing stays.
        .onChange(of: model.settings.clipboard.isOn) { _, isOn in if !isOn { deleteAll() } }
        .onChange(of: phase, initial: true) { clipboard = Kept.clipboard.read(after: model.settings.clipboard.clears) }
    }

    private func deleteAll() {
        model.emptyClipboard()
        clipboard = nil
    }
}
