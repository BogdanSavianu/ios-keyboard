import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// How it types. Each key of the keyboard shows what it does, and opens it when it is tapped. All settings follow as a list.
struct TypingView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reducesMotion
    @State private var chosen: String?
    @State private var edited: KeyEdit?
    @State private var showsGlobe = true

    var body: some View {
        let uses = model.settings.keyUses
        // It is gone with its row.
        let shown = chosen.flatMap { uses[$0] == nil ? nil : $0 }
        NavigationStack {
            KeyboardPage { isBeside in
                VStack(spacing: 14) {
                    KeyboardPreview(
                        settings: model.settings, showsBar: true, words: words, showsGlobe: showsGlobe, picking: .init(chosen: shown, uses: uses)
                    ) { key, _ in choose(key == shown ? nil : key) }
                    // Beside the settings its place stays, so that the keyboard does too.
                    if isBeside || shown == nil {
                        Text("Tap a key to see and change what it does.")
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                            .textCase(nil)
                            .multilineTextAlignment(.center)
                            .opacity(shown == nil ? 1 : 0)
                            .accessibilityHidden(shown != nil)
                    }
                }
            } settings: { keyboard in
                Form {
                    keyboard
                    if let shown, let use = uses[shown] {
                        KeyCard(key: shown, uses: use) { edited = $0 } close: { choose(nil) }
                    }
                    Group {
                        Section {
                            NavigationLink { ShortcutsView() } label: { LabeledContent("Shortcuts", value: model.settings.shortcuts.count, format: .number) }
                            NavigationLink { HotkeysView() } label: { LabeledContent("Hotkeys", value: model.settings.hotkeys.count, format: .number) }
                            NavigationLink { ClipboardView() } label: {
                                LabeledContent("Clipboard history") { Text(model.settings.clipboard.isOn ? "On" : "Off") }
                            }
                        }
                        RowsSection()
                        TextSection()
                        KeysSection()
                        FeelSection()
                        Section {
                            NavigationLink("Turn on the keyboard") { SetupView() }
                            NavigationLink("Licenses") { LicensesView() }
                        }
                    }
                    .stageRow()
                }
            }
            .onStage()
            .navigationTitle("Typing")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $edited) { edit in
                Group {
                    switch edit {
                    case .hotkey(let key): HotkeyEditor(key: key)
                    case .shortcut(let old): ShortcutEditor(old: old)
                    case .newShortcut(let beginning): ShortcutEditor(beginning: beginning)
                    }
                }
                .presentationDetents([.medium, .large])
            }
            .task { showsGlobe = Kept.health.read()?.showsGlobe ?? true }
        }
    }

    private func choose(_ key: String?) { withAnimation(reducesMotion ? nil : .smooth(duration: 0.3)) { chosen = key } }

    /// What autocorrect does, in the bar.
    private var words: [Suggestion] {
        [Suggestion("teh", .literal), Suggestion("the", model.settings.corrects ? .correction : .candidate), Suggestion("then", .candidate)]
    }
}
