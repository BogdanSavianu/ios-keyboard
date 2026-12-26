import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboard itself, typing into nothing. It is laid out as wide as the real one and then made smaller, so that keys and
/// margins look as they will.
struct KeyboardPreview: UIViewRepresentable {
    var settings: Settings
    /// A tap chooses one of these keys, and no key types.
    var picking: KeyboardView.Picking?
    var picked: (String) -> Void = { _ in }

    func makeUIView(context: Context) -> Scaled { Scaled(KeyboardView(document: Nowhere(), settings: settings)) }

    func updateUIView(_ view: Scaled, context: Context) {
        view.keyboard.board.settings = settings
        view.keyboard.picking = picking
        view.keyboard.picked = picked
        // As one picture it is described at once. Keys to choose from are found one by one.
        view.keyboard.isAccessibilityElement = picking == nil
        // More rows make it higher.
        view.setNeedsLayout()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Scaled, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        return uiView.size(within: width)
    }

    final class Scaled: UIView {
        let keyboard: KeyboardView

        init(_ keyboard: KeyboardView) {
            self.keyboard = keyboard
            super.init(frame: .zero)
            keyboard.drawsBoard = true
            keyboard.allowsBar = false
            // Under a sheet iOS turns the tint gray, and the rings with it.
            keyboard.tintAdjustmentMode = .normal
            keyboard.accessibilityLabel = String(localized: "Keyboard preview")
            addSubview(keyboard)
        }

        required init?(coder: NSCoder) { nil }

        /// What iOS gives a keyboard of ours in this window: all but 7 points on each side, and five sixths of the open Duo turned.
        private func real(within width: Double) -> CGSize {
            let window = window.map { Double($0.bounds.width) } ?? width
            let isShort = traitCollection.verticalSizeClass == .compact
            let real = window > 760 && !isShort ? window * 0.842 : window - 14
            let (posture, settings) = (Posture(width: real, isShort: isShort), keyboard.board.settings)
            let rows = (settings.tools(in: posture).isEmpty ? 0 : 1) + (settings.showsNumberRow ? 1 : 0)
            let metrics = Metrics(posture, split: false, shortRows: rows)
            return CGSize(width: real, height: KeyboardView.height(settings, isDark: traitCollection.userInterfaceStyle == .dark, metrics: metrics))
        }

        func size(within width: Double) -> CGSize {
            let real = real(within: width)
            let scale = min(width / real.width, 1)
            return CGSize(width: width, height: real.height * scale)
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

    private final class Nowhere: TextDocument {
        var textBeforeInput: String? { "" }
        var textAfterInput: String? { "" }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }
}
