import KeyboardModel
import SwiftUI

/// What is above the letters, from the top. A key that can do nothing now is pale, and keeps its place.
struct RowsSection: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Panel(title: "Rows", isChanged: !model.settings.isUsual(.rows)) { withAnimation { model.settings.reset(.rows) } } content: {
            KeySwitch(title: "Suggestions", symbol: "text.bubble", isOn: $model.settings.suggests, share: 0)
            KeySwitch(title: "Action keys", symbol: "arrow.uturn.backward.square", isOn: $model.settings.showsTools, share: 0.14)
            KeySwitch(title: "Number row", symbol: "textformat.123", isOn: $model.settings.showsNumberRow, share: 0.28)
            KeySwitch(title: "Numbers on letters", symbol: "character.textbox", isOn: $model.settings.showsNumbersOnLetters, share: 0.42)
                .disabled(model.settings.showsNumberRow)
            KeyLink(title: "Choose the action keys", symbol: "slider.horizontal.3", value: model.settings.tools.count.formatted(), isLow: true) { ToolsView() }
                .disabled(!model.settings.showsTools)
                .wholeRow()
        }
    }
}
