import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboard itself, typing into nothing. It is the one of the closed phone, whatever the phone is now: the open one is wide and low, and was
/// too small beside settings. It is laid out as wide as the real one and then made smaller, so that keys and margins look as they will.
struct KeyboardPreview: UIViewRepresentable {
    var settings: Settings
    /// What VoiceOver says, where it is one picture.
    var label = String(localized: "Keyboard preview")
    /// With words above the keys, where the settings have them.
    var showsBar = false
    /// The words. One that autocorrect puts in has a ground.
    var words = ["Salut", "Hello", "Bună"].map { Suggestion($0, .candidate) }
    var showsGlobe = false
    /// Only down to the first letters, fading away under them: for what changes nothing below.
    var isCut = false
    /// Smaller than there is room for, to be no higher than this.
    var highest = Double.infinity
    /// A tap chooses one of these keys, and no key types.
    var picking: KeyboardView.Picking?
    var picked: (String, CGPoint) -> Void = { _, _ in }

    func makeUIView(context: Context) -> Scaled { Scaled(KeyboardView(document: Nowhere(), settings: settings)) }

    func updateUIView(_ view: Scaled, context: Context) {
        view.isCut = isCut
        view.keyboard.board.settings = settings
        view.keyboard.picking = picking
        view.keyboard.picked = picked
        (view.keyboard.allowsBar, view.keyboard.samples, view.keyboard.showsGlobe) = (showsBar, words, showsGlobe)
        view.keyboard.accessibilityLabel = label
        // As one picture it is described at once. Keys to choose from are found one by one.
        view.keyboard.isAccessibilityElement = picking == nil
        // More rows make it higher.
        view.setNeedsLayout()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Scaled, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0 else { return nil }
        let real = uiView.real
        let scale = min(width / real.width, highest / real.height, 1)
        return CGSize(width: real.width * scale, height: (isCut ? uiView.cut : real.height) * scale)
    }

    final class Scaled: UIView {
        let keyboard: KeyboardView
        var isCut = false { didSet { if isCut != oldValue { setNeedsLayout() } } }
        private let fade = CAGradientLayer()

        init(_ keyboard: KeyboardView) {
            self.keyboard = keyboard
            super.init(frame: .zero)
            keyboard.drawsBoard = true
            keyboard.allowsBar = false
            // Turned, the closed phone has another keyboard.
            keyboard.traitOverrides.verticalSizeClass = .regular
            // Under a sheet iOS turns the tint gray, and the rings with it.
            keyboard.tintAdjustmentMode = .normal
            (fade.colors, fade.locations) = ([UIColor.black.cgColor, UIColor.clear.cgColor], [0.62, 1])
            addSubview(keyboard)
        }

        required init?(coder: NSCoder) { nil }

        private var isDark: Bool { traitCollection.userInterfaceStyle == .dark }

        /// How large it really is.
        var real: CGSize { KeyboardPreview.size(keyboard.board.settings, isDark: isDark, hasBar: keyboard.allowsBar) }

        /// How much of it is seen where it is cut: the rows above the letters, their first row, and some of the next, which fades.
        var cut: Double {
            let metrics = KeyboardPreview.metrics(keyboard.board.settings, isDark: isDark)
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
            let real = real
            let scale = min(bounds.width / real.width, 1)
            keyboard.transform = .identity
            keyboard.bounds = CGRect(origin: .zero, size: real)
            keyboard.center = CGPoint(x: bounds.midX, y: isCut ? real.height * scale / 2 : bounds.midY)
            keyboard.transform = CGAffineTransform(scaleX: scale, y: scale)
            fade.frame = bounds
            layer.mask = isCut ? fade : nil
        }
    }

    static func size(_ settings: Settings, isDark: Bool, hasBar: Bool = false) -> CGSize {
        let metrics = metrics(settings, isDark: isDark)
        // Without a case, iOS goes on below the plate. Here there is as much of that as beside it.
        let foot = settings.style(dark: isDark).housing == nil ? max(metrics.sideInset - 4, 0) : 0
        return CGSize(
            width: Posture.folded.usualWidth,
            height: KeyboardView.height(settings, isDark: isDark, metrics: metrics, hasBar: hasBar && settings.suggests) + foot)
    }

    private static func metrics(_ settings: Settings, isDark: Bool) -> Metrics {
        let rows = (settings.tools(in: .folded).isEmpty ? 0 : 1) + (settings.showsNumberRow ? 1 : 0)
        return Metrics(.folded, split: false, spacing: settings.style(dark: isDark).room, width: Posture.folded.usualWidth, shortRows: rows)
    }

    private final class Nowhere: TextDocument {
        var textBeforeInput: String? { "" }
        var textAfterInput: String? { "" }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }
}
