import KeyboardCore
import KeyboardModel
import UIKit

/// The letters a held key offers, above it.
final class ChoicesView {
    let layer = CALayer()
    private var texts: [CATextLayer] = []
    private let marker = CALayer()

    init() {
        layer.cornerCurve = .continuous
        marker.cornerCurve = .continuous
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.35
        layer.shadowRadius = 8
        layer.shadowOffset = CGSize(width: 0, height: 3)
        layer.addSublayer(marker)
        layer.isHidden = true
    }

    /// - Parameter top: how far the keys are below the top edge of the keyboard. Nothing can be drawn above it.
    func show(_ choices: Choices?, theme: Theme, metrics: Metrics, top: Double, scale: Double) {
        guard let choices else {
            layer.isHidden = true
            return
        }
        let frames = choices.frames.map(CGRect.init)
        let whole = frames.dropFirst().reduce(frames[0]) { $0.union($1) }.insetBy(dx: -4, dy: -4)
        let up = max(whole.minY, 2 - top)
        layer.frame = whole.offsetBy(dx: 0, dy: up - whole.minY)
        layer.cornerRadius = metrics.cornerRadius + 3
        layer.backgroundColor = theme.sides.cap.cg
        layer.shadowPath = UIBezierPath(roundedRect: layer.bounds, cornerRadius: layer.cornerRadius).cgPath
        while texts.count < choices.options.count {
            let text = CATextLayer()
            text.alignmentMode = .center
            texts.append(text)
            layer.addSublayer(text)
        }
        let accent = theme.keys["space"] ?? KeyColors(cap: theme.letters.legend, legend: theme.letters.cap)
        for (place, text) in texts.enumerated() {
            text.isHidden = place >= choices.options.count
            guard !text.isHidden else { continue }
            let frame = frames[place].offsetBy(dx: -whole.minX, dy: -whole.minY)
            let isPicked = place == choices.selected
            let option = choices.options[place]
            let font = Caps.font(option.count > 1 ? metrics.labelSize : metrics.letterSize)
            text.contentsScale = scale
            text.font = font
            text.fontSize = font.pointSize
            text.string = option
            text.foregroundColor = (isPicked ? accent.legend : theme.sides.legend).cg
            text.frame = CGRect(
                x: frame.minX, y: frame.midY - font.lineHeight / 2, width: frame.width, height: font.lineHeight)
            if isPicked {
                marker.frame = frame
                marker.cornerRadius = metrics.cornerRadius
                marker.backgroundColor = accent.cap.cg
            }
        }
        layer.isHidden = false
    }
}
