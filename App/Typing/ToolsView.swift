import KeyboardModel
import SwiftUI

/// Which actions are in the row above the letters, and in what order. The keyboard shows them as they are chosen.
struct ToolsView: View {
    @Environment(SettingsModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let hidden = KeyTool.allCases.filter { !model.settings.tools.contains($0) }
        KeyboardPage { isBeside in
            KeyboardPreview(settings: model.settings, showsBar: true, isCut: !isBeside)
        } settings: { keyboard in
            List {
                keyboard
                Section {
                    ForEach(model.settings.tools, id: \.self) { Label($0.title, systemImage: $0.symbol) }
                        .onMove { model.settings.tools.move(fromOffsets: $0, toOffset: $1) }
                        .onDelete { model.settings.tools.remove(atOffsets: $0) }
                } footer: {
                    if model.settings.tools.count == KeyTool.most { Text("There is room for \(KeyTool.most).") }
                }
                .stageRow()
                if !hidden.isEmpty {
                    Section("Hidden") {
                        ForEach(hidden, id: \.self) { tool in
                            Button {
                                withAnimation { model.settings.tools.append(tool) }
                            } label: {
                                LabeledContent {
                                    Image(systemName: "plus.circle.fill").foregroundStyle(.green)
                                } label: {
                                    Label(tool.title, systemImage: tool.symbol).foregroundStyle(Color.primary)
                                }
                            }
                            .accessibilityLabel("Add \(tool.title)")
                        }
                        .disabled(model.settings.tools.count == KeyTool.most)
                    }
                    .stageRow()
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .onStage()
        .navigationTitle("Action keys")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Reset", systemImage: "arrow.counterclockwise") { withAnimation { model.settings.reset(.tools) } }
                .disabled(model.settings.isUsual(.tools))
        }
    }
}
