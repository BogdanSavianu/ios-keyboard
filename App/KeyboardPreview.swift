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
    /// As it is on the closed phone, whatever the phone is now: beside settings the open one, wide and low, was too small.
    var isClosed = false
    /// Only down to the first letters, fading away under them: for what changes nothing below.
    var isCut = false
    /// Smaller than there is room for, to be no higher than this.
    var highest = Double.infinity
    /// A tap chooses one of these keys, and no key types.
    var picking: KeyboardView.Picking?
    var picked: (String, CGPoint) -> Void = { _, _ in }

    func makeUIView(context: Context) -> Scaled { Scaled(KeyboardView(document: Nowhere(), settings: settings)) }

    func updateUIView(_ view: Scaled, context: Context) {
        (view.isCut, view.isClosed) = (isCut, isClosed)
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
        return CGSize(width: real.width * scale, height: (isCut ? uiView.cut(within: width) : real.height) * scale)
    }

    final class Scaled: UIView {
        let keyboard: KeyboardView
        var isCut = false { didSet { if isCut != oldValue { setNeedsLayout() } } }
        var isClosed = false { didSet { if isClosed != oldValue { setNeedsLayout() } } }
        private let fade = CAGradientLayer()

        init(_ keyboard: KeyboardView) {
            self.keyboard = keyboard
            super.init(frame: .zero)
            keyboard.drawsBoard = true
            keyboard.allowsBar = false
            keyboard.samples = ["Salut", "Hello", "Bună"]
            // Under a sheet iOS turns the tint gray, and the rings with it.
            keyboard.tintAdjustmentMode = .normal
            (fade.colors, fade.locations) = ([UIColor.black.cgColor, UIColor.clear.cgColor], [0.62, 1])
            addSubview(keyboard)
        }

        required init?(coder: NSCoder) { nil }

        /// How large it really is.
        func real(within width: Double) -> CGSize {
            KeyboardPreview.size(
                keyboard.board.settings, inWindow: isClosed ? Posture.folded.usualWidth + 14 : window.map { Double($0.bounds.width) } ?? width,
                isShort: !isClosed && traitCollection.verticalSizeClass == .compact, isDark: traitCollection.userInterfaceStyle == .dark,
                hasBar: keyboard.allowsBar)
        }

        /// How much of it is seen where it is cut: the rows above the letters, their first row, and some of the next, which fades.
        func cut(within width: Double) -> Double {
            let metrics = KeyboardPreview.metrics(
                keyboard.board.settings, width: real(within: width).width, isShort: traitCollection.verticalSizeClass == .compact,
                isDark: traitCollection.userInterfaceStyle == .dark)
            let hasBar = keyboard.allowsBar && keyboard.board.settings.suggests
            return (hasBar ? metrics.barHeight : 0) + metrics.topInset + metrics.shortRowsHeight + 1.7 * (metrics.keyHeight + metrics.rowGap)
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
            keyboard.center = CGPoint(x: bounds.midX, y: isCut ? real.height * scale / 2 : bounds.midY)
            keyboard.transform = CGAffineTransform(scaleX: scale, y: scale)
            fade.frame = bounds
            layer.mask = isCut ? fade : nil
        }
    }

    /// What iOS gives a keyboard of ours in this window: all but 7 points on each side, and five sixths of the open Duo turned.
    static func size(_ settings: Settings, inWindow window: Double, isShort: Bool, isDark: Bool, hasBar: Bool = false) -> CGSize {
        let real = max(window > 760 && !isShort ? window * 0.842 : window - 14, 200)
        let metrics = metrics(settings, width: real, isShort: isShort, isDark: isDark)
        return CGSize(width: real, height: KeyboardView.height(settings, isDark: isDark, metrics: metrics, hasBar: hasBar && settings.suggests))
    }

    private static func metrics(_ settings: Settings, width: Double, isShort: Bool, isDark: Bool) -> Metrics {
        let posture = Posture(width: width, isShort: isShort)
        let rows = (settings.tools(in: posture).isEmpty ? 0 : 1) + (settings.showsNumberRow ? 1 : 0)
        return Metrics(posture, split: false, spacing: settings.style(dark: isDark).spacing, shortRows: rows)
    }

    private final class Nowhere: TextDocument {
        var textBeforeInput: String? { "" }
        var textAfterInput: String? { "" }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }
}
