import KeyboardModel
import SwiftUI

/// What the keyboard changes in the text.
struct TextSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Panel(title: "Text", isChanged: !model.settings.isUsual(.text)) { withAnimation { model.settings.reset(.text) } } content: {
            KeySwitch(title: "Autocorrect", symbol: "text.badge.checkmark", isOn: $model.settings.corrects, share: 0.5)
            KeySwitch(title: "Capital after a period", symbol: "textformat.size.larger", isOn: $model.settings.capitalizes, share: 0.62)
            KeySwitch(title: "Two spaces for a period", symbol: "space", isOn: $model.settings.doubleSpacePeriod, share: 0.74)
            KeySwitch(title: "Curly quotes", symbol: "quote.opening", isOn: $model.settings.smartPunctuation, share: 0.86)
        }
    }
}
