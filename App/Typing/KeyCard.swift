import KeyboardCore
import KeyboardModel
import SwiftUI

/// What is changed in a sheet over the Typing page.
enum KeyEdit: Identifiable {
    case hotkey(String)
    case shortcut(Shortcut)
    case newShortcut(String)

    var id: String {
        switch self {
        case .hotkey(let key): "hotkey \(key)"
        case .shortcut(let shortcut): "shortcut \(shortcut.id)"
        case .newShortcut(let beginning): "new \(beginning)"
        }
    }
}

/// All that one key does, right under the keyboard, and what of it can be changed.
struct KeyCard: View {
    /// As a look names it.
    var key: String
    var uses: KeyUses
    var edit: (KeyEdit) -> Void
    var close: () -> Void
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                // As it is on the key: a capital I would be a bar.
                Text(key.count == 1 ? key : ColorTarget.title(of: key)).font(.title3.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button("Close", systemImage: "xmark", action: close).labelStyle(.iconOnly).buttonStyle(SmallKeyStyle())
            }
            .padding(.horizontal, 8)
            Plate(columns: 1) {
                if uses.number != nil || !uses.held.isEmpty || uses.hold != nil || fixed != nil {
                    Display {
                        if let number = uses.number {
                            UseRow(title: "Pull down") { KeyChip(text: number) }
                        }
                        if !uses.held.isEmpty {
                            UseRow(title: "Hold") {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 30), spacing: 7)], alignment: .leading, spacing: 7) {
                                    ForEach(uses.held, id: \.self) { HeldChip(held: $0) }
                                }
                            }
                        }
                        if let hold = uses.hold { UseRow(title: "Hold", text: hold.title) }
                        if let fixed { UseRow(title: fixed.0, text: fixed.1) }
                    }
                }
                if key == "space" {
                    KeySwitch(title: "Two spaces for a period", symbol: "space", isOn: $model.settings.doubleSpacePeriod, share: 0.74, isLow: true)
                    SpaceTextRow()
                }
                if key.hasSuffix(" tool") {
                    KeyLink(title: "Choose the action keys", symbol: "slider.horizontal.3", isLow: true) { ToolsView() }
                }
                if Hotkey.keys.contains(key) {
                    use("Hotkey", opens: .hotkey(key)) { Text(model.settings.hotkeys[key]?.title ?? String(localized: "None")).lineLimit(1) }
                }
                ForEach(uses.shortcuts) { shortcut in
                    use("Shortcut", opens: .shortcut(shortcut)) {
                        HStack(spacing: 9) {
                            KeyChip(text: shortcut.typed).layoutPriority(1)
                            Text(shortcut.text).lineLimit(1)
                        }
                    }
                }
                if key.count == 1 || key == "layer" {
                    KeyButton(title: "Add a shortcut", symbol: "plus") { edit(.newShortcut(key.count == 1 ? key : "")) }
                }
            }
        }
    }

    private func use(_ title: LocalizedStringKey, opens: KeyEdit, @ViewBuilder _ content: @escaping () -> some View) -> some View {
        Button { edit(opens) } label: { UseRow(title: title, leads: true, content: content) }.buttonStyle(KeyStyle(size: .low))
    }

    /// What it always does.
    private var fixed: (LocalizedStringKey, String)? {
        switch key {
        case "shift": ("Two taps", String(localized: "Caps lock"))
        case "delete": ("Tap", String(localized: "Also takes back a correction"))
        case "return": ("Tap", String(localized: "A new line, or what the app asks for"))
        case "emoji": ("Tap", String(localized: "Emoji, and a search for them"))
        case "layer": ("Slide", String(localized: "One sign, then the letters"))
        default: nil
        }
    }
}

/// What a key is called and does, one under the other where the text is very large.
private struct UseRow<Content: View>: View {
    var title: LocalizedStringKey
    /// It opens something.
    var leads = false
    @ViewBuilder var content: Content
    @ScaledMetric private var width = 88.0
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let isLarge = size.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        HStack(spacing: 12) {
            layout {
                Text(title).font(.footnote).foregroundStyle(.secondary).frame(width: isLarge ? nil : width, alignment: .leading)
                content.font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
            if leads { Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(.secondary).accessibilityHidden(true) }
        }
        .foregroundStyle(Color.primary)
        .accessibilityElement(children: .combine)
    }
}

extension UseRow where Content == Text {
    init(title: LocalizedStringKey, text: String) { self.init(title: title) { Text(text) } }
}

/// One thing a held key offers. A hotkey stands out, as it comes first.
private struct HeldChip: View {
    var held: Held
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        switch held {
        case .letter(let letter): KeyChip(text: letter)
        case .tool(let tool): sign(tool.symbol, named: tool.title)
        case .phrase(let text): sign(held.symbol ?? "", named: text)
        }
    }

    private func sign(_ symbol: String, named name: String) -> some View {
        Image(systemName: symbol)
            .font(.footnote.bold())
            .foregroundStyle(scheme == .dark ? .black : .white)
            // In the dark, the smile has another drawing.
            .environment(\.colorScheme, .light)
            .frame(minWidth: 30, minHeight: 30)
            .background(Color.primary, in: .rect(cornerRadius: 8))
            .accessibilityLabel(name)
    }
}

/// A sign as it is on a key.
struct KeyChip: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(.callout, design: .rounded, weight: .semibold))
            .lineLimit(1)
            .padding(.horizontal, 7)
            .frame(minWidth: 30, minHeight: 30)
            .background(.fill.tertiary, in: .rect(cornerRadius: 8))
    }
}

/// A word of one's own on the space bar.
struct SpaceTextRow: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Entry(title: "Space bar text") {
            TextField("Space bar text", text: $model.settings.spaceText, prompt: Text("None"))
                .autocorrectionDisabled()
                .onChange(of: model.settings.spaceText) { _, text in
                    let longest = KeyboardModel.Settings.spaceTextLength
                    if text.count > longest { model.settings.spaceText = String(text.prefix(longest)) }
                }
        }
    }
}
