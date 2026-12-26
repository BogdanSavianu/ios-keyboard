import KeyboardModel
import KeyboardViews
import SwiftUI

struct HomeView: View {
    @Environment(SettingsModel.self) private var model
    @State private var trial = ""
    @State private var hasCleared = false
    @State private var haptics = KeyHaptics()
    @State private var felt: Settings?
    /// The keyboard can write here only with Full Access, and does so when it opens.
    @State private var hasFullAccess = true
    @FocusState private var isTrying: Bool
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Try it") {
                    TextField("Type here", text: $trial, axis: .vertical)
                        .lineLimit(1...4)
                        .focused($isTrying)
                        .accessibilityIdentifier("try")
                }
                Section {
                    NavigationLink("Turn on the keyboard") { SetupView() }
                }
                if !model.isShared {
                    Section { Label("These settings can't reach the keyboard.", systemImage: "exclamationmark.triangle") }
                }
                Section("Above the letters") {
                    Toggle("Action keys", isOn: $model.settings.showsTools)
                    if model.settings.showsTools {
                        NavigationLink { ToolsView() } label: { LabeledContent("Choose them", value: model.settings.tools.count, format: .number) }
                    }
                    Toggle("Number row", isOn: $model.settings.showsNumberRow)
                    if !model.settings.showsNumberRow {
                        Toggle("Small numbers on the letters", isOn: $model.settings.showsNumbersOnLetters)
                    }
                }
                Section {
                    NavigationLink { HotkeysView() } label: { LabeledContent("Hotkeys", value: model.settings.hotkeys.count, format: .number) }
                    NavigationLink { ClipboardView() } label: {
                        LabeledContent("Clipboard history") { Text(model.settings.clipboard.isOn ? "On" : "Off") }
                    }
                }
                Section {
                    Toggle("Circus", isOn: $model.settings.isCircus)
                    Picker("Look", selection: $model.settings.look) {
                        ForEach(model.settings.gallery) { Text($0.name).tag($0.id) }
                    }
                    Picker("In light mode", selection: $model.settings.lightLook) {
                        Text("The same").tag(String?.none)
                        ForEach(model.settings.gallery) { Text($0.name).tag(String?.some($0.id)) }
                    }
                } header: {
                    Text("Look")
                } footer: {
                    Text("Circus shows another look each time the keyboard opens.")
                }
                LightSection(light: light)
                Section("Keys") {
                    LabeledContent("Space bar text") {
                        TextField("None", text: $model.settings.spaceText)
                            .multilineTextAlignment(.trailing)
                            .autocorrectionDisabled()
                            .onChange(of: model.settings.spaceText) { _, text in
                                if text.count > Settings.spaceTextLength { model.settings.spaceText = String(text.prefix(Settings.spaceTextLength)) }
                            }
                    }
                    LabeledSlider(title: "Margin", value: $model.settings.spacing.margin, range: Spacing.margins)
                    LabeledSlider(title: "Key spacing", value: $model.settings.spacing.gaps, range: Spacing.allGaps)
                    Picker("Split for two thumbs", selection: $model.settings.split) {
                        ForEach(Settings.Split.allCases, id: \.self) { Text($0.title) }
                    }
                    Toggle("Key clicks", isOn: $model.settings.sound)
                }
                Section {
                    Picker("Feel", selection: $model.settings.feel) {
                        ForEach(Settings.Feel.allCases, id: \.self) { Text($0.title) }
                    }
                    if model.settings.feel != .off {
                        LabeledSlider(title: "Strength", value: $model.settings.feelStrength, range: 0.1...1)
                        if !hasFullAccess {
                            Button("Allow Full Access") {
                                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                            }
                        }
                    }
                } header: {
                    Text("Haptics")
                } footer: {
                    if model.settings.feel != .off, !hasFullAccess { Text("Without it, the keyboard can’t play haptics.") }
                }
                .task(id: [model.settings.feel.rawValue, String(model.settings.feelStrength)]) {
                    // Not when the screen opens, and once a slider rests.
                    let settings = model.settings
                    guard let before = felt else { return felt = settings }
                    guard before.feel != settings.feel || before.feelStrength != settings.feelStrength,
                        (try? await Task.sleep(for: .seconds(0.15))) != nil
                    else { return }
                    felt = settings
                    haptics.sample(settings)
                }
                Section("Typing") {
                    Toggle("Autocorrect", isOn: $model.settings.corrects)
                    Toggle("Suggestions", isOn: $model.settings.suggests)
                    Toggle("Capital at the start of a sentence", isOn: $model.settings.capitalizes)
                    Toggle("Two spaces for a period", isOn: $model.settings.doubleSpacePeriod)
                    Toggle("Curly quotes", isOn: $model.settings.smartPunctuation)
                    Button(hasCleared ? "Recent emoji cleared" : "Clear recent emoji") {
                        model.settings.emojiClears += 1
                        hasCleared = model.isShared
                    }
                    .disabled(hasCleared)
                    .task(id: hasCleared) {
                        guard hasCleared, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
                        hasCleared = false
                    }
                }
                Section {
                    NavigationLink("Learned words") { LearnedView() }
                    NavigationLink("Where you tap") { TapsView() }
                    NavigationLink("Correction log") { LogView() }
                    NavigationLink("Keyboard health") { HealthView() }
                    NavigationLink("Licenses") { LicensesView() }
                }
            }
            .navigationTitle("Firefly")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            // The real keyboard is up while trying it, and needs the room.
            .safeAreaInset(edge: .top) { if !isTrying { preview } }
            .onChange(of: phase, initial: true) { hasFullAccess = Kept.health.written != nil }
        }
    }

    private var light: Binding<LightSettings> {
        Binding {
            model.settings.style(dark: isDark).light
        } set: {
            var style = model.settings.style(dark: isDark)
            style.light = $0
            model.settings.keep(style)
        }
    }

    private var isDark: Bool { scheme == .dark }

    private var preview: some View {
        KeyboardPreview(settings: model.settings)
            .frame(maxWidth: 820)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
    }
}
