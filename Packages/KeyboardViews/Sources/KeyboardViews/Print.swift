import KeyboardCore
import KeyboardModel
import UIKit

/// What is printed on a key. The light needs its shape as much as the key's picture does.
nonisolated struct Print: Hashable, Sendable {
    var content: KeyFace.Content
    var letterSize: Double
    var labelSize: Double
    /// Longer words get smaller letters.
    var width: Double

    func image(_ color: UIColor) -> UIImage? {
        switch content {
        case .none: return nil
        case .symbol(let name):
            let size = UIImage.SymbolConfiguration(pointSize: labelSize + 1.5, weight: .medium)
            // Some signs, the smile among them, have another drawing in the dark. Ours stays one.
            let traits = UITraitCollection(userInterfaceStyle: .light)
            return UIImage(systemName: name, compatibleWith: traits)?
                .applyingSymbolConfiguration(size.applying(UIImage.SymbolConfiguration(paletteColors: [color])))
        case .letter(let text): return Self.text(text, size: letterSize, color: color, width: width - 4)
        case .text(let text): return Self.text(text, size: labelSize, color: color, width: width - 6)
        case .smallText(let text): return Self.text(text, size: labelSize - 1, color: color, width: width - 6)
        }
    }

    /// Drawn in the middle of `room`, in the current context.
    func draw(_ color: UIColor, in room: CGRect) {
        guard let image = image(color) else { return }
        image.draw(at: CGPoint(x: room.midX - image.size.width / 2, y: room.midY - image.size.height / 2))
    }

    static func font(_ size: Double, weight: UIFont.Weight = .medium) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        return font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? font
    }

    private static func text(_ text: String, size: Double, color: UIColor, width: Double) -> UIImage {
        let string = text as NSString
        var font = font(size)
        var bounds = string.size(withAttributes: [.font: font])
        if bounds.width > width {
            font = Self.font(max(size * width / bounds.width, 9))
            bounds = string.size(withAttributes: [.font: font])
        }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: bounds, format: format).image { _ in
            string.draw(at: .zero, withAttributes: [.font: font, .foregroundColor: color])
        }
    }
}
