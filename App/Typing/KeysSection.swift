import KeyboardModel
import SwiftUI

/// Where the keys are.
struct KeysSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Picker("Split for two thumbs", selection: $model.settings.split) {
                ForEach(KeyboardModel.Settings.Split.allCases, id: \.self) { Text($0.title) }
            }
            SpaceTextRow()
        } header: {
            SectionHeader(title: "Keys", isChanged: !model.settings.isUsual(.keys)) { withAnimation { model.settings.reset(.keys) } }
        }
    }
}
