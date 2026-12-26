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
    /// The number that a top letter also has, in its upper right corner.
    var small: Small?
    var lettering = Lettering.rounded
    /// Small in the upper left corner, on a key that is a picture.
    var isBadge = false
    /// How much higher it is, with something under it.
    var rises = 0.0

    struct Small: Hashable, Sendable {
        var text: String
        var size: Double
        /// Its middle, from the middle of the key's flat top.
        var at: CGPoint
    }

    var isEmpty: Bool { content == .none && corner == nil }

    static let none = Print(content: .none, letterSize: 0, labelSize: 0, width: 0)

    private init(content: KeyFace.Content, letterSize: Double, labelSize: Double, width: Double) {
        (self.content, self.letterSize, self.labelSize, self.width) = (content, letterSize, labelSize, width)
    }

    /// - Parameter top: the size of the key's flat top.
    init(_ face: KeyFace, letterSize: Double, labelSize: Double, top: CGSize, style: Style, isBadge: Bool = false, rises: Double = 0) {
        (content, corner, lettering) = (face.content, face.corner, style.lettering)
        if style.alwaysCapitals, case .letter(let letter) = content { content = .letter(letter.uppercased()) }
        (self.letterSize, self.labelSize, self.width, self.isBadge, self.rises) = (letterSize, labelSize, top.width, isBadge, rises)
        if isBadge { (self.letterSize, self.labelSize) = (max(letterSize * 0.56, 11), max(labelSize * 0.66, 9)) }
        small = face.hint.map {
            // Clear of the widest capital.
            let size = max(labelSize * 0.56, 9)
            // A round top has no corner: there it is over the letter, or beside it where there is something under the letter too.
            let isRound = style.form == .circle
            if isRound, rises != 0 { return Small(text: $0, size: size, at: CGPoint(x: top.width * 0.34, y: -top.height * 0.2)) }
            return Small(text: $0, size: size, at: CGPoint(x: isRound ? 0 : top.width / 2 - size * 0.45, y: size * (isRound ? 0.72 : 0.62) - top.height / 2))
        }
    }

    func image(_ color: UIColor) -> UIImage? {
        if let corner {
            // Never wider than the light's room for it.
            return text(corner, size: labelSize * 0.56, color: color, width: min(width - 16, 60), weight: .bold, apart: 1.4)
        }
        switch content {
        case .none: return nil
        case .symbol(let name):
            let size = UIImage.SymbolConfiguration(pointSize: labelSize + 1.5, weight: isBadge ? .heavy : .medium)
            // Some signs, the smile among them, have another drawing in the dark. Ours stays one.
            let traits = UITraitCollection(userInterfaceStyle: .light)
            return UIImage(systemName: name, compatibleWith: traits)?
                .applyingSymbolConfiguration(size.applying(UIImage.SymbolConfiguration(paletteColors: [color])))
        case .letter(let letter): return text(letter, size: letterSize, color: color, width: width - 4, weight: isBadge ? .bold : .medium)
        case .text(let label): return text(label, size: labelSize, color: color, width: width - 6, weight: isBadge ? .bold : .medium)
        case .smallText(let label): return text(label, size: labelSize - 1, color: color, width: width - 6, weight: isBadge ? .bold : .medium)
        }
    }

    func smallImage(_ color: UIColor) -> UIImage? {
        small.map { text($0.text, size: $0.size, color: color, width: width, weight: .semibold) }
    }

    /// Drawn in the middle of `room`, in the current context.
    func draw(_ color: UIColor, in room: CGRect) {
        func draw(_ image: UIImage?, _ x: Double, _ y: Double, _ alpha: Double) {
            guard let image else { return }
            image.draw(at: CGPoint(x: x - image.size.width / 2, y: y - image.size.height / 2), blendMode: .normal, alpha: alpha)
        }
        draw(image(color), room.midX, room.midY, 1)
        if let small { draw(smallImage(color), room.midX + small.at.x, room.midY + small.at.y - lowers, Self.smallAlpha) }
    }

    private var lowers: Double { rises != 0 ? -rises : small == nil ? 0 : Self.lower }

    /// How much lower a letter is that has a number above it.
    private static let lower = 2.5
    /// How strong the number is beside the letter.
    static let smallAlpha = 0.55

    /// Where its middle is, seen from the middle of a key's flat top of this size.
    func place(on top: CGSize) -> CGPoint {
        if isBadge, let size = image(.white)?.size { return CGPoint(x: (size.width - top.width) / 2, y: (size.height - top.height) / 2) }
        if lowers != 0 { return CGPoint(x: 0, y: lowers) }
        guard corner != nil, let size = image(.white)?.size else { return .zero }
        return CGPoint(x: (top.width - size.width) / 2 - 7, y: (top.height - size.height) / 2 - 3)
    }

    static func font(_ size: Double, weight: UIFont.Weight = .medium, _ lettering: Lettering = .rounded) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        let design: UIFontDescriptor.SystemDesign =
            switch lettering {
            case .rounded: .rounded
            case .plain: .default
            case .typewriter: .serif
            }
        // It comes with iOS, as the others do.
        if lettering == .typewriter, let typed = UIFont(name: weight == .medium ? "AmericanTypewriter" : "AmericanTypewriter-Semibold", size: size) { return typed }
        return font.fontDescriptor.withDesign(design).map { UIFont(descriptor: $0, size: size) } ?? font
    }

    private func text(
        _ text: String, size: Double, color: UIColor, width: Double, weight: UIFont.Weight = .medium, apart: Double = 0
    ) -> UIImage {
        let string = text as NSString
        var font = Self.font(size, weight: weight, lettering)
        var bounds = string.size(withAttributes: [.font: font, .kern: apart])
        if bounds.width > width {
            font = Self.font(max(size * width / bounds.width, min(size, 9) * (apart > 0 ? 0.6 : 1)), weight: weight, lettering)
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
