import KeyboardModel
import SwiftUI

/// Settings with the keyboard they change. Where the window is wide, as on a Duo that is turned, it is on the left and they are on the right.
/// Elsewhere it is the first thing in their list, and scrolls away with them.
struct KeyboardPage<Keyboard: View, Settings: View>: View {
    /// - Parameter isBeside: whether it is beside them, where it has all the height.
    @ViewBuilder var keyboard: (_ isBeside: Bool) -> Keyboard
    /// What follows it: `Panels`, or a list. It begins with what it is given.
    @ViewBuilder var settings: (KeyboardAbove<Keyboard>) -> Settings
    @State private var size = CGSize.zero
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let isBeside = size.isWide(height)
        HStack(spacing: 0) {
            if isBeside {
                keyboard(true)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: size.width * 0.54, maxHeight: .infinity)
                    // The real one covers its lower half, and must not push it.
                    .ignoresSafeArea(.keyboard)
            }
            settings(KeyboardAbove(keyboard: isBeside ? nil : keyboard(false)))
                .frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
    }
}

extension CGSize {
    /// Whether a keyboard and its settings fit beside each other: on the open phone turned, and on the closed one turned, where there is no height
    /// for one above the other. The height itself says little, as it changes when the keyboard opens.
    func isWide(_ height: UserInterfaceSizeClass?) -> Bool { width > (height == .compact ? 560 : 700) }
}

/// Not a row of the list: those have their corners cut.
struct KeyboardAbove<Keyboard: View>: View {
    var keyboard: Keyboard?

    var body: some View {
        if let keyboard {
            Section {} header: {
                keyboard
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
            }
            .listSectionSpacing(12)
        }
    }
}

/// Plates with keys, under the keyboard they change or beside it.
struct Panels<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 18) { content }
                .frame(maxWidth: 620)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}

extension View {
    /// The look's color shines behind a list, and through its rows.
    func onStage() -> some View { modifier(OnStage()) }
    func stageRow() -> some View {
        listRowBackground(Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(white: 1, alpha: 0.08) : UIColor(white: 0, alpha: 0.05) }))
    }
}

private struct OnStage: ViewModifier {
    @Environment(SettingsModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let style = model.settings.style(dark: scheme == .dark)
        content.scrollContentBackground(.hidden).background { Stage(style: style) }.environment(\.glow, style.light)
    }
}
