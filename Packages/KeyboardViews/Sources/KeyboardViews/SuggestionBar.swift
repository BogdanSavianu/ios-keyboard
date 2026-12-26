import KeyboardCore
import KeyboardModel
import UIKit

/// Up to three words above the keys. What was typed comes first, in quotes; the one the space bar will put in has a ground.
/// While a correction can be taken back, a small button in front of them does that.
final class SuggestionBar: UIView {
    enum Choice: Equatable {
        case word(Suggestion)
        /// The last correction is taken back, to this.
        case undo(String)
    }

    /// A finger went down on a word, and lifted on it.
    var pressed: () -> Void = {}
    var pick: (Choice, _ time: Double) -> Void = { _, _ in }

    static let places = 3
    private(set) var slots: [Slot] = []
    let undo = Slot()
    static let undoWidth = 44.0
    private var lines: [CALayer] = []
    private var shown: (suggestions: [Suggestion], undo: String?, theme: Theme, size: CGSize)?
    /// The waves of a case made of layers are over the words, never behind them.
    private var above = 0.0
    private var held: (touch: UITouch, choice: Choice, time: Double)?

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        for place in 0..<Self.places {
            let slot = Slot()
            slot.accessibilityIdentifier = "suggestion-\(place)"
            slot.activate = { [weak self] in self?.pick($0, .infinity) }
            slots.append(slot)
            addSubview(slot)
        }
        undo.accessibilityIdentifier = "undo"
        undo.activate = { [weak self] in self?.pick($0, .infinity) }
        addSubview(undo)
        for _ in 1..<Self.places {
            let line = CALayer()
            lines.append(line)
            layer.addSublayer(line)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    /// - Parameters undo: what the undo button brings back, nil without one; above: how much of it is not for words.
    func show(_ suggestions: [Suggestion], undo original: String? = nil, theme: Theme, metrics: Metrics, above: Double = 0) {
        let suggestions = Array(suggestions.prefix(Self.places))
        if let shown, shown == (suggestions, original, theme, bounds.size), above == self.above { return }
        let isNew = above != self.above || shown.map { $0.theme != theme || $0.size != bounds.size || ($0.undo == nil) != (original == nil) } ?? true
        shown = (suggestions, original, theme, bounds.size)
        if isNew {
            let (inset, width) = (metrics.sideInset, (bounds.width - 2 * metrics.sideInset) / Double(Self.places))
            // It takes its room from the first word only: the others stay where they are.
            let taken = original == nil ? 0 : Self.undoWidth
            self.above = above
            func room(_ x: Double, _ width: Double) -> CGRect {
                CGRect(x: x + 3, y: above + 4, width: width - 6, height: bounds.height - above - 8)
            }
            undo.frame = room(inset, Self.undoWidth)
            undo.use(theme, size: metrics.labelSize)
            for (place, slot) in slots.enumerated() {
                slot.frame = place == 0 ? room(inset + taken, width - taken) : room(inset + width * Double(place), width)
                slot.use(theme, size: metrics.labelSize + 1)
            }
            for (place, line) in lines.enumerated() {
                line.backgroundColor = theme.letters.legend.ui.withAlphaComponent(0.16).cgColor
                line.frame = CGRect(x: inset + width * Double(place + 1) - 0.5, y: (above + bounds.height) / 2 - 10, width: 1, height: 20)
            }
        }
        for (place, slot) in slots.enumerated() { slot.choice = place < suggestions.count ? .word(suggestions[place]) : nil }
        undo.choice = original.map { .undo($0) }
        for (place, line) in lines.enumerated() { line.isHidden = suggestions.count <= place + 1 }
    }

    /// How much of the bar's lower edge belongs to the letters under it: thumbs land a little high. A tool there gets less, since
    /// opening one by mistake costs more.
    static let (highEdge, lowEdge) = (8.0, 3.0)
    var edge = SuggestionBar.highEdge

    /// Only words take touches. Between and below them, and while there are none, a tap was meant for a key.
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        // Where the words are lower, so is their end, a little: thumbs land as high as anywhere.
        let edge = max(edge - above / 4, 2.5)
        return bounds.contains(point) && point.y <= bounds.height - edge && slot(near: point.x)?.choice != nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard held == nil, let touch = touches.first, let slot = slot(at: touch), let choice = slot.choice else { return }
        held = (touch, choice, touch.timestamp)
        slot.isPressed = true
        pressed()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        for slot in slots + [undo] { slot.isPressed = slot === self.slot(at: held.touch) && slot.choice == held.choice }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        let isOn = slot(at: held.touch).map { $0.choice == held.choice } ?? false
        letGo()
        if isOn { pick(held.choice, held.time) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let held, touches.contains(held.touch) { letGo() }
    }

    func letGo() {
        held = nil
        for slot in slots + [undo] { slot.isPressed = false }
    }

    private func slot(at touch: UITouch) -> Slot? {
        let at = touch.location(in: self)
        guard bounds.insetBy(dx: 0, dy: -12).contains(at) else { return nil }
        return slot(near: at.x)
    }

    private func slot(near x: Double) -> Slot? {
        func distance(_ slot: Slot) -> Double { max(slot.frame.minX - x, x - slot.frame.maxX, 0) }
        return (undo.choice == nil ? slots : [undo] + slots).min { distance($0) < distance($1) }
    }

    /// One word, or the undo button.
    final class Slot: UIView {
        var activate: (Choice) -> Void = { _ in }
        private let label = UILabel()
        private let arrow = UIImageView()
        private var colors = KeyColors(cap: .white, legend: .black)

        var suggestion: Suggestion? { if case .word(let suggestion) = choice { suggestion } else { nil } }
        var choice: Choice? {
            didSet {
                guard choice != oldValue else { return }
                label.text = suggestion.map { $0.kind == .literal ? "“\($0.text)”" : $0.text.replacing("\n", with: " ") }
                if case .undo = choice { arrow.isHidden = false } else { arrow.isHidden = true }
                ground()
            }
        }
        var isPressed = false { didSet { if isPressed != oldValue { ground() } } }

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
            layer.cornerCurve = .continuous
            label.textAlignment = .center
            label.adjustsFontSizeToFitWidth = true
            label.minimumScaleFactor = 0.65
            label.lineBreakMode = .byTruncatingMiddle
            addSubview(label)
            arrow.contentMode = .center
            arrow.isHidden = true
            addSubview(arrow)
            isAccessibilityElement = true
            accessibilityTraits = .button
        }

        required init?(coder: NSCoder) { fatalError() }

        func use(_ theme: Theme, size: Double) {
            colors = theme.letters
            label.font = .systemFont(ofSize: size)
            label.textColor = colors.legend.ui
            layer.cornerRadius = min(10, bounds.height / 2)
            label.frame = bounds.insetBy(dx: 5, dy: 0)
            arrow.image = UIImage(systemName: "arrow.uturn.backward", withConfiguration: UIImage.SymbolConfiguration(pointSize: size))
            arrow.tintColor = colors.legend.ui
            arrow.frame = bounds
            ground()
        }

        private func ground() {
            let strength = isPressed ? 0.2 : [.correction, .shortcut].contains(suggestion?.kind) ? 0.09 : 0
            layer.backgroundColor = colors.legend.ui.withAlphaComponent(strength).cgColor
        }

        override var accessibilityLabel: String? {
            get { if case .undo(let original) = choice { "Undo, back to \(original)" } else { suggestion?.text } }
            set {}
        }

        override func accessibilityActivate() -> Bool {
            guard let choice else { return false }
            activate(choice)
            return true
        }
    }
}
