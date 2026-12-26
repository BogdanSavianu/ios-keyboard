import KeyboardModel
import SwiftUI

/// What is above the letters, from the top.
struct RowsSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Section {
            Toggle("Suggestions", isOn: $model.settings.suggests)
            Toggle("Action keys", isOn: $model.settings.showsTools)
            if model.settings.showsTools {
                NavigationLink { ToolsView() } label: { LabeledContent("Choose them", value: model.settings.tools.count, format: .number) }
            }
            Toggle("Number row", isOn: $model.settings.showsNumberRow)
            if !model.settings.showsNumberRow { Toggle("Numbers on letters", isOn: $model.settings.showsNumbersOnLetters) }
        } header: {
            SectionHeader(title: "Rows", isChanged: !model.settings.isUsual(.rows)) { withAnimation { model.settings.reset(.rows) } }
        }
    }
}
