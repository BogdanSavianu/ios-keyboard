import KeyboardModel
import KeyboardViews
import SwiftUI

/// What a key sounds and feels like.
struct FeelSection: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var size
    @Environment(\.scenePhase) private var phase
    @State private var haptics = KeyHaptics()
    @State private var felt: KeyboardModel.Settings?
    /// The keyboard can write into our folder only with Full Access, and does so when it opens.
    @State private var hasFullAccess = true

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 8) {
            Panel(title: "Sound and haptics", columns: 1, isChanged: !model.settings.isUsual(.feel)) { withAnimation { model.settings.reset(.feel) } } content: {
                let layout = size.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 4)) : AnyLayout(HStackLayout(spacing: 4))
                layout {
                    KnobChoice(title: "Haptics", values: KeyboardModel.Settings.Feel.allCases, chosen: $model.settings.feel) { $0.title }
                    Text(model.settings.feel.title)
                        .font(.headline)
                        .contentTransition(.opacity)
                        .animation(.smooth(duration: 0.15), value: model.settings.feel)
                        .frame(maxWidth: .infinity, alignment: size.isAccessibilitySize ? .center : .leading)
                        // The knob says it.
                        .accessibilityHidden(true)
                    Knob(title: "Strength", value: $model.settings.feelStrength, range: 0.1...1, clicks: false)
                        .frame(maxWidth: size.isAccessibilitySize ? .infinity : 110)
                        .disabled(model.settings.feel == .off)
                }
                KeySwitch(title: "Key clicks", symbol: "speaker.wave.2", isOn: $model.settings.sound, share: 0.95, isLow: true)
                if needsAccess {
                    KeyButton(title: "Allow Full Access", symbol: "lock.open") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    }
                }
            }
            if needsAccess { Note("Without it, the keyboard can’t play haptics.") }
        }
        .task(id: [model.settings.feel.rawValue, String(model.settings.feelStrength)], play)
        .onChange(of: phase, initial: true) { hasFullAccess = Kept.health.written != nil }
    }

    private var needsAccess: Bool { model.settings.feel != .off && !hasFullAccess }

    /// Not when the screen opens, and once a knob rests.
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
