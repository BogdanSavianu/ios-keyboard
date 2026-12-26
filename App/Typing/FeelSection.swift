import KeyboardModel
import KeyboardViews
import SwiftUI

/// What a key sounds and feels like.
struct FeelSection: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase
    @State private var haptics = KeyHaptics()
    @State private var felt: KeyboardModel.Settings?
    /// The keyboard can write into our folder only with Full Access, and does so when it opens.
    @State private var hasFullAccess = true

    var body: some View {
        @Bindable var model = model
        Section {
            Toggle("Key clicks", isOn: $model.settings.sound)
            Picker("Haptics", selection: $model.settings.feel) {
                ForEach(KeyboardModel.Settings.Feel.allCases, id: \.self) { Text($0.title) }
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
            SectionHeader(title: "Sound and haptics", isChanged: !model.settings.isUsual(.feel)) { withAnimation { model.settings.reset(.feel) } }
        } footer: {
            if model.settings.feel != .off, !hasFullAccess { Text("Without it, the keyboard can’t play haptics.") }
        }
        .task(id: [model.settings.feel.rawValue, String(model.settings.feelStrength)], play)
        .onChange(of: phase, initial: true) { hasFullAccess = Kept.health.written != nil }
    }

    /// Not when the screen opens, and once a slider rests.
    private func play() async {
        let settings = model.settings
        guard let before = felt else { return felt = settings }
        guard before.feel != settings.feel || before.feelStrength != settings.feelStrength,
            (try? await Task.sleep(for: .seconds(0.15))) != nil
        else { return }
        felt = settings
        haptics.sample(settings)
    }
}
