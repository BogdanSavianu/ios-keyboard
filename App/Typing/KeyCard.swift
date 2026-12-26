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
        Section {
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
            switch key {
            case "space":
                Toggle("Two taps for a period", isOn: $model.settings.doubleSpacePeriod)
                SpaceTextRow()
            case "shift": UseRow(title: "Two taps", text: "Caps lock")
            case "delete": UseRow(title: "Tap", text: "Also takes back a correction")
            case "return": UseRow(title: "Tap", text: "A new line, or what the app asks for")
            case "emoji": UseRow(title: "Tap", text: "Emoji, and a search for them")
            case "layer": UseRow(title: "Slide", text: "One sign, then the letters")
            case _ where key.hasSuffix(" tool"):
                NavigationLink("Choose the action keys") { ToolsView() }
            default: EmptyView()
            }
            if Hotkey.keys.contains(key) {
                Button { edit(.hotkey(key)) } label: {
                    UseRow(title: "Hotkey", leads: true) {
                        Text(model.settings.hotkeys[key]?.title ?? String(localized: "None")).lineLimit(1)
                    }
                }
            }
            ForEach(uses.shortcuts) { shortcut in
                Button { edit(.shortcut(shortcut)) } label: {
                    UseRow(title: "Shortcut", leads: true) {
                        HStack(spacing: 9) {
                            KeyChip(text: shortcut.typed).layoutPriority(1)
                            Text(shortcut.text).lineLimit(1)
                        }
                    }
                }
            }
            if key.count == 1 || key == "layer" {
                Button("Add a shortcut") { edit(.newShortcut(key.count == 1 ? key : "")) }
            }
        } header: {
            HStack {
                // As it is on the key: a capital I would be a bar.
                Text(key.count == 1 ? key : ColorTarget.title(of: key)).font(.title3.bold()).foregroundStyle(Color.primary)
                Spacer()
                Button("Close", systemImage: "xmark", action: close)
                    .labelStyle(.iconOnly)
                    .font(.footnote.bold())
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 30)
                    .background(.fill.tertiary, in: .circle)
                    .contentShape(.circle.inset(by: -7))
                    .buttonStyle(.plain)
            }
            .textCase(nil)
        }
        .stageRow()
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
                Text(title).foregroundStyle(.secondary).frame(width: isLarge ? nil : width, alignment: .leading)
                content.frame(maxWidth: .infinity, alignment: .leading)
            }
            if leads { Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true) }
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
        LabeledContent("Space bar text") {
            TextField("None", text: $model.settings.spaceText)
                .multilineTextAlignment(.trailing)
                .autocorrectionDisabled()
                .onChange(of: model.settings.spaceText) { _, text in
                    let longest = KeyboardModel.Settings.spaceTextLength
                    if text.count > longest { model.settings.spaceText = String(text.prefix(longest)) }
                }
        }
    }
}
