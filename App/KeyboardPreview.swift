import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboard itself, typing into nothing. It is laid out as wide as the real one and then made smaller, so that keys and
/// margins look as they will.
struct KeyboardPreview: UIViewRepresentable {
    var settings: Settings
    /// What VoiceOver says, where it is one picture.
    var label = String(localized: "Keyboard preview")
    /// With words above the keys, where the settings have them.
    var showsBar = false
    /// Smaller than there is room for, to be no higher than this.
    var highest = Double.infinity
    /// A tap chooses one of these keys, and no key types.
    var picking: KeyboardView.Picking?
    var picked: (String, CGPoint) -> Void = { _, _ in }

    func makeUIView(context: Context) -> Scaled { Scaled(KeyboardView(document: Nowhere(), settings: settings)) }

    func updateUIView(_ view: Scaled, context: Context) {
        view.keyboard.board.settings = settings
        view.keyboard.picking = picking
        view.keyboard.picked = picked
        view.keyboard.allowsBar = showsBar
        view.keyboard.accessibilityLabel = label
        // As one picture it is described at once. Keys to choose from are found one by one.
        view.keyboard.isAccessibilityElement = picking == nil
        // More rows make it higher.
        view.setNeedsLayout()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Scaled, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let real = uiView.real(within: width)
        let scale = min(width / real.width, highest / real.height, 1)
        return CGSize(width: real.width * scale, height: real.height * scale)
    }

    final class Scaled: UIView {
        let keyboard: KeyboardView

        init(_ keyboard: KeyboardView) {
            self.keyboard = keyboard
            super.init(frame: .zero)
            keyboard.drawsBoard = true
            keyboard.allowsBar = false
            keyboard.samples = ["Salut", "Hello", "Bună"]
            // Under a sheet iOS turns the tint gray, and the rings with it.
            keyboard.tintAdjustmentMode = .normal
            addSubview(keyboard)
        }

        required init?(coder: NSCoder) { nil }

        /// How large it really is.
        func real(within width: Double) -> CGSize {
            KeyboardPreview.size(
                keyboard.board.settings, inWindow: window.map { Double($0.bounds.width) } ?? width,
                isShort: traitCollection.verticalSizeClass == .compact, isDark: traitCollection.userInterfaceStyle == .dark, hasBar: keyboard.allowsBar)
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let real = real(within: bounds.width)
            let scale = min(bounds.width / real.width, 1)
            keyboard.transform = .identity
            keyboard.bounds = CGRect(origin: .zero, size: real)
            keyboard.center = CGPoint(x: bounds.midX, y: bounds.midY)
            keyboard.transform = CGAffineTransform(scaleX: scale, y: scale)
        }
    }

    /// What iOS gives a keyboard of ours in this window: all but 7 points on each side, and five sixths of the open Duo turned.
    static func size(_ settings: Settings, inWindow window: Double, isShort: Bool, isDark: Bool, hasBar: Bool = false) -> CGSize {
        let real = max(window > 760 && !isShort ? window * 0.842 : window - 14, 200)
        let posture = Posture(width: real, isShort: isShort)
        let rows = (settings.tools(in: posture).isEmpty ? 0 : 1) + (settings.showsNumberRow ? 1 : 0)
        let metrics = Metrics(posture, split: false, shortRows: rows)
        return CGSize(width: real, height: KeyboardView.height(settings, isDark: isDark, metrics: metrics, hasBar: hasBar && settings.suggests))
    }

    private final class Nowhere: TextDocument {
        var textBeforeInput: String? { "" }
        var textAfterInput: String? { "" }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }
}
