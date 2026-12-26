import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboards, one beside the other like watch faces. The one in the middle is worn.
struct LookView: View {
    @Environment(SettingsModel.self) private var model
    @State private var shown: String?
    @State private var customized: Customized?
    @State private var trial = ""
    @Namespace private var space

    /// What is being changed, and whether it is only being made.
    private struct Customized: Identifiable {
        var style: Style
        var isNew = false
        var id: String { style.id }
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if !Setup.isDone { SetupBanner() }
                    if !model.isShared { Label("These settings can't reach the keyboard.", systemImage: "exclamationmark.triangle").font(.footnote) }
                    LookPager(settings: model.settings, shown: $shown)
                    LookTitle(gallery: model.settings.gallery, shown: worn)
                    Button { customized = Customized(style: worn) } label: {
                        Text("Customize").font(.headline).foregroundStyle(Color(.systemBackground)).frame(minWidth: 180)
                    }
                        .buttonStyle(.borderedProminent)
                        .tint(.primary)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 10) { choices }
                        VStack(spacing: 10) { choices }
                    }
                    if model.settings.isCircus {
                        Text("Circus shows another look each time the keyboard opens.").font(.footnote).foregroundStyle(.secondary)
                    }
                    TextField("Try it here", text: $trial, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 14)
                        .background(.fill.tertiary, in: .rect(cornerRadius: 25))
                        .frame(maxWidth: 560)
                        .padding(.horizontal, 24)
                        .accessibilityIdentifier("try")
                }
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { Stage(style: worn) }
            .navigationTitle("Firefly")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("New look", systemImage: "plus") {
                        customized = Customized(style: worn.copy(named: String(localized: "My \(worn.name)")), isNew: true)
                    }
                }
            }
        }
        .onChange(of: shown) { _, id in if let id { model.settings.wear(id) } }
        // Also when the worn one was deleted.
        .onChange(of: model.settings.look, initial: true) { _, look in if shown != look { shown = look } }
        .fullScreenCover(item: $customized) { CustomizeView(style: $0.style, isNew: $0.isNew) }
    }

    @ViewBuilder private var choices: some View {
        @Bindable var model = model
        LightModeMenu(settings: $model.settings).tint(.primary)
        Toggle("Circus", systemImage: "shuffle", isOn: $model.settings.isCircus).toggleStyle(ChipToggleStyle())
    }

    private var worn: Style { model.settings.style(model.settings.look) ?? .night }
}
