import KeyboardCore
import KeyboardModel
import UIKit

/// In place of the suggestions while a panel is open: what the calculator has so far, or what the panel is, and a way out.
final class PanelBar: UIView {
    var close: () -> Void = {}
    /// The result was tapped.
    var pick: (String) -> Void = { _ in }

    private let title = UILabel()
    let result = UIButton(type: .custom)
    let back = UIButton(type: .system)
    private var answer: String?

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        // The end of a long sum is what matters.
        title.lineBreakMode = .byTruncatingHead
        title.accessibilityIdentifier = "panel-title"
        result.titleLabel?.adjustsFontSizeToFitWidth = true
        result.titleLabel?.minimumScaleFactor = 0.5
        result.layer.cornerCurve = .continuous
        result.accessibilityIdentifier = "result"
        result.addAction(UIAction { [weak self] _ in self?.answer.map { self?.pick($0) } }, for: .touchUpInside)
        back.setImage(UIImage(systemName: "xmark.circle.fill"), for: .normal)
        back.accessibilityLabel = String(localized: "Back to the letters")
        back.accessibilityIdentifier = "close-panel"
        back.addAction(UIAction { [weak self] _ in self?.close() }, for: .touchUpInside)
        for part in [title, result, back] { addSubview(part) }
    }

    required init?(coder: NSCoder) { fatalError() }

    func show(_ panel: ToolPanel, _ calculator: Calculator, theme: Theme, metrics: Metrics) {
        let ink = theme.letters.legend.ui
        let isEmpty = panel == .calculator && calculator.written.isEmpty
        switch panel {
        case .calculator: (title.text, answer) = (isEmpty ? "0" : calculator.written, calculator.result)
        case .clipboard: (title.text, answer) = (String(localized: "Clipboard"), nil)
        }
        title.font = .monospacedDigitSystemFont(ofSize: metrics.labelSize + 3, weight: .regular)
        title.textColor = ink.withAlphaComponent(answer == nil && !isEmpty ? 1 : 0.6)
        back.tintColor = ink.withAlphaComponent(0.55)
        result.isHidden = answer == nil
        result.titleLabel?.font = .monospacedDigitSystemFont(ofSize: metrics.labelSize + 5, weight: .semibold)
        result.setTitle(answer, for: .normal)
        result.setTitleColor(ink, for: .normal)
        result.backgroundColor = ink.withAlphaComponent(0.1)
        result.accessibilityLabel = answer.map { String(localized: "Insert \($0)") }
        let side = metrics.sideInset
        back.frame = CGRect(x: bounds.width - side - 38, y: 0, width: 44, height: bounds.height)
        let room = back.frame.minX - side - 10
        let wide = answer == nil ? 0 : min(max(result.intrinsicContentSize.width + 24, 56), room * 0.6)
        result.frame = CGRect(x: back.frame.minX - 4 - wide, y: 4, width: wide, height: bounds.height - 8)
        result.layer.cornerRadius = min(10, result.bounds.height / 2)
        title.frame = CGRect(x: side + 8, y: 0, width: room - wide - 8, height: bounds.height)
    }

    /// The lowest points belong to the keys.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        bounds.contains(point) && point.y <= bounds.height - SuggestionBar.lowEdge && [result, back].contains { !$0.isHidden && $0.frame.contains(point) }
    }
}
