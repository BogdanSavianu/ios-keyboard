import KeyboardModel
import SwiftUI

struct HomeView: View {
    @Environment(SettingsModel.self) private var model
    @State private var trial = ""
    @State private var hasCleared = false
    @FocusState private var isTrying: Bool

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
                LightSection(settings: $model.settings)
                Section("Keys") {
                    Picker("Appearance", selection: $model.settings.appearance) {
                        ForEach(Settings.Appearance.allCases, id: \.self) { Text($0.title) }
                    }
                    Picker("Material", selection: $model.settings.material) {
                        ForEach(Settings.Material.allCases, id: \.self) { Text($0.title) }
                    }
                    Toggle("Colored space, return and 123", isOn: $model.settings.accentKeys)
                    LabeledSlider(title: "Margin", value: $model.settings.spacing.margin, range: Spacing.margins)
                    LabeledSlider(title: "Key spacing", value: $model.settings.spacing.gaps, range: Spacing.allGaps)
                    Picker("Split for two thumbs", selection: $model.settings.split) {
                        ForEach(Settings.Split.allCases, id: \.self) { Text($0.title) }
                    }
                    Toggle("Key clicks", isOn: $model.settings.sound)
                }
                Section("Typing") {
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
            }
            .navigationTitle("Keyboard")
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            // The real keyboard is up while trying it, and needs the room.
            .safeAreaInset(edge: .top) { if !isTrying { preview } }
        }
    }

    private var preview: some View {
        KeyboardPreview(settings: model.settings)
            .frame(maxWidth: 820)
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity)
            .background(Color(.systemGroupedBackground))
    }
}
