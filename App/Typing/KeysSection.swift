import KeyboardModel
import SwiftUI

/// Where the keys are.
struct KeysSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            LabeledSlider(title: "Margin", value: $model.settings.spacing.margin, range: Spacing.margins)
            LabeledSlider(title: "Key spacing", value: $model.settings.spacing.gaps, range: Spacing.allGaps)
            Picker("Split for two thumbs", selection: $model.settings.split) {
                ForEach(KeyboardModel.Settings.Split.allCases, id: \.self) { Text($0.title) }
            }
            LabeledContent("Space bar text") {
                TextField("None", text: $model.settings.spaceText)
                    .multilineTextAlignment(.trailing)
                    .autocorrectionDisabled()
                    .onChange(of: model.settings.spaceText) { _, text in
                        let longest = KeyboardModel.Settings.spaceTextLength
                        if text.count > longest { model.settings.spaceText = String(text.prefix(longest)) }
                    }
            }
        } header: {
            SectionHeader(title: "Keys", isChanged: !model.settings.isUsual(.keys)) { withAnimation { model.settings.reset(.keys) } }
        }
    }
}
