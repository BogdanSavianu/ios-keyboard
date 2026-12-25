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
    /// Somebody's own word in the lower right corner, instead of a sign in the middle.
    var corner: String?

    var isEmpty: Bool { content == .none && corner == nil }

    static let none = Print(content: .none, letterSize: 0, labelSize: 0, width: 0)

    private init(content: KeyFace.Content, letterSize: Double, labelSize: Double, width: Double) {
        (self.content, self.letterSize, self.labelSize, self.width) = (content, letterSize, labelSize, width)
    }

    init(_ face: KeyFace, letterSize: Double, labelSize: Double, width: Double) {
        (content, corner) = (face.content, face.corner)
        (self.letterSize, self.labelSize, self.width) = (letterSize, labelSize, width)
    }

    func image(_ color: UIColor) -> UIImage? {
        if let corner {
            // Never wider than the light's room for it.
            return Self.text(corner, size: labelSize * 0.56, color: color, width: min(width - 16, 60), weight: .bold, apart: 1.4)
        }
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

    /// Where its middle is, seen from the middle of a key's flat top of this size.
    func place(on top: CGSize) -> CGPoint {
        guard corner != nil, let size = image(.white)?.size else { return .zero }
        return CGPoint(x: (top.width - size.width) / 2 - 7, y: (top.height - size.height) / 2 - 3)
    }

    static func font(_ size: Double, weight: UIFont.Weight = .medium) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        return font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? font
    }

    private static func text(
        _ text: String, size: Double, color: UIColor, width: Double, weight: UIFont.Weight = .medium, apart: Double = 0
    ) -> UIImage {
        let string = text as NSString
        var font = font(size, weight: weight)
        var bounds = string.size(withAttributes: [.font: font, .kern: apart])
        if bounds.width > width {
            font = Self.font(max(size * width / bounds.width, min(size, 9) * (apart > 0 ? 0.6 : 1)), weight: weight)
            bounds = string.size(withAttributes: [.font: font, .kern: apart])
        }
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: bounds, format: format).image { _ in
            string.draw(at: .zero, withAttributes: [.font: font, .foregroundColor: color, .kern: apart])
        }
    }
}
