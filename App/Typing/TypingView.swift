import KeyboardModel
import KeyboardViews
import SwiftUI

/// How it types. The first switches are in the order of the keyboard's rows, which are above them.
struct TypingView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        NavigationStack {
            KeyboardPage { isBeside in
                KeyboardPreview(settings: model.settings, showsBar: true, isClosed: isBeside, isCut: !isBeside)
            } settings: { keyboard in
                Form {
                    keyboard
                    RowsSection()
                    Section {
                        NavigationLink { HotkeysView() } label: { LabeledContent("Hotkeys", value: model.settings.hotkeys.count, format: .number) }
                        NavigationLink { ShortcutsView() } label: { LabeledContent("Shortcuts", value: model.settings.shortcuts.count, format: .number) }
                        NavigationLink { ClipboardView() } label: {
                            LabeledContent("Clipboard history") { Text(model.settings.clipboard.isOn ? "On" : "Off") }
                        }
                    }
                    TextSection()
                    KeysSection()
                    FeelSection()
                    Section {
                        NavigationLink("Turn on the keyboard") { SetupView() }
                        NavigationLink("Licenses") { LicensesView() }
                    }
                }
            }
            .navigationTitle("Typing")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
