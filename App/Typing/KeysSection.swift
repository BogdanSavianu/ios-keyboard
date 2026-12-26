import KeyboardModel
import SwiftUI

/// Where the keys are.
struct KeysSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Panel(title: "Split for two thumbs", columns: 3, isChanged: !model.settings.isUsual(.keys)) { withAnimation { model.settings.reset(.keys) } } content: {
            KeyChoices(values: KeyboardModel.Settings.Split.allCases, chosen: $model.settings.split) { $0.title }
            Knob(title: "Compact halves", value: $model.settings.compact)
                .disabled(model.settings.split == .never)
                .wholeRow()
            SpaceTextRow().wholeRow()
        }
    }
}
