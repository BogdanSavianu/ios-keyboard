import KeyboardCore
import KeyboardModel
import UIKit

/// What a held key offers: letters, its number, and first its hotkey.
final class ChoicesView {
    let layer = CALayer()
    private var texts: [CATextLayer] = []
    /// The sign of a tool.
    private let sign = CALayer()
    private let marker = CALayer()

    init() {
        layer.cornerCurve = .continuous
        marker.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 3)
        layer.addSublayer(marker)
        sign.contentsGravity = .center
        sign.zPosition = 1
        layer.addSublayer(sign)
        layer.isHidden = true
    }

    /// - Parameter top: how far the keys are below the top edge of the keyboard.
    func show(_ choices: Choices?, theme: Theme, metrics: Metrics, top: Double, scale: Double) {
        guard let choices else {
            layer.isHidden = true
            return
        }
        let frames = choices.frames.map(CGRect.init)
        let whole = frames.dropFirst().reduce(frames[0]) { $0.union($1) }.insetBy(dx: -4, dy: -4)
        layer.frame = whole.offsetBy(dx: 0, dy: top)
        layer.cornerRadius = metrics.cornerRadius + 3
        let ground = theme.letters.cap.mixed(with: .white, 0.1)
        layer.backgroundColor = ground.cg
        layer.shadowPath = UIBezierPath(roundedRect: layer.bounds, cornerRadius: layer.cornerRadius).cgPath
        while texts.count < choices.options.count {
            let text = CATextLayer()
            text.alignmentMode = .center
            texts.append(text)
            layer.addSublayer(text)
        }
        let accent = theme.keys["space"] ?? KeyColors(cap: theme.letters.legend, legend: theme.letters.cap)
        sign.isHidden = true
        for (place, text) in texts.enumerated() {
            text.isHidden = place >= choices.options.count
            guard !text.isHidden else { continue }
            let frame = frames[place].offsetBy(dx: -whole.minX, dy: -whole.minY)
            let isPicked = place == choices.selected
            let ink = isPicked ? accent.legend : Theme.ink(on: ground, usual: theme.sides.legend)
            switch choices.options[place] {
            case .letter(let letter): write(letter, letter.count > 1 ? metrics.labelSize : metrics.letterSize, ink, in: frame, on: text, scale)
            case .phrase(let phrase): write(phrase, metrics.labelSize - 1, ink, in: frame.insetBy(dx: 8, dy: 0), on: text, scale)
            case .tool(let tool):
                text.isHidden = true
                sign.isHidden = false
                sign.frame = frame
                sign.contentsScale = scale
                sign.contents = Self.sign(tool, metrics.labelSize + 3, ink)
            }
            if isPicked {
                marker.frame = frame
                marker.cornerRadius = metrics.cornerRadius
                marker.backgroundColor = accent.cap.cg
            }
        }
        layer.isHidden = false
    }

    private func write(_ string: String, _ size: Double, _ ink: Tint, in frame: CGRect, on text: CATextLayer, _ scale: Double) {
        let font = Print.font(size)
        text.contentsScale = scale
        text.font = font
        text.fontSize = font.pointSize
        text.truncationMode = .end
        // Its first line says enough.
        text.string = string.split(whereSeparator: \.isNewline).first.map(String.init) ?? string
        text.foregroundColor = ink.cg
        text.frame = CGRect(x: frame.minX, y: frame.midY - font.lineHeight / 2, width: frame.width, height: font.lineHeight)
    }

    private static func sign(_ tool: KeyTool, _ size: Double, _ ink: Tint) -> CGImage? {
        guard let symbol = UIImage(systemName: tool.symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: .medium))
        else { return nil }
        let image = symbol.withTintColor(ink.ui, renderingMode: .alwaysOriginal)
        return UIGraphicsImageRenderer(size: image.size).image { _ in image.draw(at: .zero) }.cgImage
    }
}
