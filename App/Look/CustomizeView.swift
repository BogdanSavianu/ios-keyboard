import KeyboardModel
import KeyboardViews
import SwiftUI

/// One look, changed part by part under the keyboard itself. Nothing is kept until Done.
struct CustomizeView: View {
    @Environment(SettingsModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var style: Style
    @State private var part = Style.Part.colors
    @State private var target = ColorTarget.letters
    /// The key that gets an artisan.
    @State private var place: String?
    @State private var size = CGSize.zero
    @Environment(\.verticalSizeClass) private var height
    @State private var asks: Question?
    @State private var newName = ""
    private let before: Style
    private let isNew: Bool

    private enum Question { case discard, reset, delete, rename }

    init(style: Style, isNew: Bool = false) {
        (before, self.isNew) = (style, isNew)
        _style = State(initialValue: style)
    }

    var body: some View {
        NavigationStack {
            // Side by side where there is room, as on the open phone.
            let isWide = size.isWide(height)
            let layout = isWide ? AnyLayout(HStackLayout(alignment: .top, spacing: 20)) : AnyLayout(VStackLayout(spacing: 12))
            layout {
                KeyboardPreview(
                    settings: settings, showsBar: true, highest: isWide ? .infinity : size.height * 0.52, picking: picking, picked: pick)
                    .frame(maxWidth: isWide ? size.width * 0.56 : .infinity)
                    .padding(isWide ? .leading : .horizontal, isWide ? 20 : 8)
                VStack(spacing: 12) {
                    Plate(columns: style.parts.count) { KeyChoices(values: style.parts, chosen: $part) { $0.title } }
                        .padding(.horizontal, 16)
                        // They don't scroll: larger, they left no room for the rest.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            switch part {
                            case .housing: HousingPart(style: $style)
                            case .keys: KeysPart(style: $style)
                            case .colors: ColorsPart(style: $style, target: $target)
                            case .artisans: ArtisansPart(style: $style, place: place)
                            case .light: LightPart(light: $style.light)
                            }
                            if !style.isOriginal(part) {
                                Button("Reset \(part.title.lowercased())") { withAnimation { style.reset(part) } }
                                    .buttonStyle(SmallKeyStyle())
                                    .frame(maxWidth: .infinity)
                            }
                        }
                        // Inside: the light around a key reaches over its edge, and was cut off.
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .padding(.bottom, 16)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    // Each part begins at its top.
                    .id(part)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 4)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .background { Stage(style: style) }
            .environment(\.glow, style.light)
            .navigationTitle(style.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark", role: .cancel) { if isChanged { asks = .discard } else { dismiss() } }
                        .confirmationDialog("Discard your changes?", isPresented: asking(.discard), titleVisibility: .visible) {
                            Button("Discard", role: .destructive) { dismiss() }
                        }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done", systemImage: "checkmark", action: finish) }
                ToolbarItem(placement: .secondaryAction) {
                    if style.isOwn {
                        Button("Rename", systemImage: "pencil") { (newName, asks) = (style.name, .rename) }
                    }
                }
                ToolbarItem(placement: .secondaryAction) {
                    Button("Reset look", systemImage: "arrow.counterclockwise") { asks = .reset }
                        .disabled(Style.Part.allCases.allSatisfy(style.isOriginal))
                }
                ToolbarItem(placement: .secondaryAction) {
                    if style.isOwn, !isNew {
                        Button("Delete look", systemImage: "trash", role: .destructive) { asks = .delete }
                    }
                }
            }
            .confirmationDialog("Reset the whole look?", isPresented: asking(.reset), titleVisibility: .visible) {
                Button("Reset", role: .destructive) { withAnimation { reset() } }
            }
            .confirmationDialog("Delete \(before.name)?", isPresented: asking(.delete), titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.settings.remove(before.id)
                    dismiss()
                }
            }
            .alert("Name", isPresented: asking(.rename)) {
                TextField("Name", text: $newName)
                Button("Rename") {
                    let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !name.isEmpty { style.name = String(name.prefix(24)) }
                }
                Button("Cancel", role: .cancel) {}
            }
        }
    }

    private var isChanged: Bool { isNew || style != before }

    private func finish() {
        model.settings.keep(style)
        if isNew { model.settings.look = style.id }
        dismiss()
    }

    private func reset() {
        for part in Style.Part.allCases { style.reset(part) }
        if !style.parts.contains(part) { part = .colors }
    }

    private func asking(_ question: Question) -> Binding<Bool> {
        Binding { asks == question } set: { if !$0, asks == question { asks = nil } }
    }

    // MARK: The keyboard on top

    /// As it will be, whichever look is worn now.
    private var settings: KeyboardModel.Settings {
        var settings = model.settings
        settings.keep(style)
        (settings.look, settings.lightLook) = (style.id, nil)
        return settings
    }

    private var picking: KeyboardView.Picking? {
        switch part {
        case .colors: .init(chosen: target.key)
        case .artisans: .init(allBut: Artisan.refused, chosen: place)
        // Its keys are pressed, to see the light.
        default: nil
        }
    }

    private func pick(_ key: String, at place: CGPoint) {
        if part != .artisans { target = .key(key, at: place) }
        // It stays chosen when one goes on to the artisans.
        if !Artisan.refused.contains(key) { self.place = key }
    }
}
