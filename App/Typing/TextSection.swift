import KeyboardModel
import SwiftUI

/// What the keyboard changes in the text.
struct TextSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Toggle("Autocorrect", isOn: $model.settings.corrects)
            Toggle("Capital at the start of a sentence", isOn: $model.settings.capitalizes)
            Toggle("Two spaces for a period", isOn: $model.settings.doubleSpacePeriod)
            Toggle("Curly quotes", isOn: $model.settings.smartPunctuation)
        } header: {
            SectionHeader(title: "Text", isChanged: !model.settings.isUsual(.text)) { withAnimation { model.settings.reset(.text) } }
        }
    }
}
