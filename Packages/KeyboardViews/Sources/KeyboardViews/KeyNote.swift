import KeyboardCore
import KeyboardModel
import UIKit

/// What a key does besides a tap, small on the key itself: a hotkey in the upper left, the letters it holds at its foot, and a shortcut that
/// begins with it in a tag.
struct KeyNote: Equatable {
    var name: String
    var uses: KeyUses
    var cap: Cap
    /// Of the words on the other keys, by which these are sized.
    var size: Double
    var scale: Double

    /// The letter gets smaller and higher, to make room for what is under it. All letters do, to be on one line.
    /// - Parameter height: of the key's flat top.
    /// - Returns: how large its print is, of what it would be, and how much higher than the middle.
    static func room(for uses: KeyUses, on key: Key, height: Double, letterSize: Double, labelSize: Double, isRound: Bool) -> (size: Double, rises: Double)? {
        let (usual, most, isLetter) =
            switch key.action {
            case .character: (letterSize, letterSize * 0.8, true)
            case .layer where !uses.shortcuts.isEmpty: (labelSize, labelSize, false)
            default: (0.0, 0.0, false)
            }
        guard usual > 0 else { return nil }
        // Of a letter's size: a capital is 0.7 high, and from its middle to its upper end it is half of that. y and g go on under the line.
        let whole = isLetter ? 0.92 : 0.74
        let top = isRound ? 3.0 : 1.5
        let free = height - small(labelSize, height) * 1.1 - top
        let size = min(most, free / whole)
        return (size / usual, height / 2 - top - (free - size * whole) / 2 - size * 0.35)
    }

    private static func small(_ labelSize: Double, _ height: Double) -> Double { max(min(labelSize * 0.64, height * 0.34), 8.5) }

    var picture: CGImage? {
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (scale, false, .standard)
        return UIGraphicsImageRenderer(size: cap.size, format: format).image { context in
            // To be read on a picture.
            if cap.artisan != nil { context.cgContext.setShadow(offset: .zero, blur: 2.5, color: UIColor(white: 0, alpha: 0.9).cgColor) }
            switch name {
            case "space": drawSpace()
            case "shift": drawCorner("capslock")
            case "delete": drawCorner("arrow.uturn.backward")
            default:
                drawHotkey()
                drawFoot()
            }
        }.cgImage
    }

    private var ink: UIColor { cap.colors.legend.ui }
    private var ground: UIColor { cap.artisan == nil ? cap.colors.cap.ui : Tint(0x26262B).ui }
    private var small: Double { Self.small(size, cap.face.height) }

    /// On space: held, it moves the cursor, and two taps are a period.
    private func drawSpace() {
        let face = cap.face
        let inset = min(face.width * 0.05, 9)
        let arrow = symbol("arrow.left.and.right", small * 0.95, .semibold, ink)
        let hold = text(String(localized: "hold"), small, .semibold, ink)
        let width = (arrow?.size.width ?? 0) + 4 + hold.size().width
        arrow?.draw(at: CGPoint(x: face.minX + inset, y: face.midY - (arrow?.size.height ?? 0) / 2), blendMode: .normal, alpha: 0.75)
        draw(hold, at: CGPoint(x: face.minX + inset + width - hold.size().width / 2, y: face.midY), alpha: 0.75)
        guard uses.twice == .period else { return }
        let twice = text(String(localized: "2 taps ."), small, .semibold, ink)
        // Somebody's own word is in the lower right corner.
        let y = cap.print.corner == nil ? face.midY : face.minY + small * 0.8
        // On half a keyboard there is room for one of them.
        guard face.width > 2 * width + 60 else { return }
        draw(twice, at: CGPoint(x: face.maxX - inset - twice.size().width / 2, y: y), alpha: 0.75)
    }

    /// Where the numbers are on the letters.
    private func drawCorner(_ name: String) {
        guard let sign = symbol(name, small * 0.85, .semibold, ink) else { return }
        let face = cap.face
        sign.draw(at: CGPoint(x: face.maxX - sign.size.width - 3, y: face.minY + 3), blendMode: .normal, alpha: 0.6)
    }

    private func drawHotkey() {
        guard let hotkey = uses.hotkey, let name = hotkey.symbol else { return }
        let (face, side) = (cap.face, small * 1.3)
        // Over the corner, off the letter. A key that is a picture has its letter there, and its number in the other one.
        let x = cap.artisan == nil ? max(face.minX - 2, 0) : face.midX - side / 2
        let room = CGRect(x: x, y: max(face.minY - 1.5, 0), width: side, height: side)
        ink.setFill()
        UIBezierPath(ovalIn: room).fill()
        guard let sign = symbol(name, small * 0.72, .bold, ground) else { return }
        // Some signs are wide.
        let shown = min(side * 0.72 / max(sign.size.width, sign.size.height), 1)
        let size = CGSize(width: sign.size.width * shown, height: sign.size.height * shown)
        sign.draw(in: CGRect(x: room.midX - size.width / 2, y: room.midY - size.height / 2, width: size.width, height: size.height))
    }

    private func drawFoot() {
        let face = cap.face
        // A round key is narrow at its foot.
        let isRound = cap.form == .circle
        let y = face.maxY - small * (isRound ? 0.8 : 0.66)
        let accents = cap.artisan == nil ? uses.accents : []
        guard let first = uses.shortcuts.first else {
            return draw(text(accents.joined(separator: " "), small, .semibold, ink, width: face.width - 4), at: CGPoint(x: face.midX, y: y), alpha: 0.8)
        }
        let label = text(first.typed + (uses.shortcuts.count > 1 ? "…" : ""), small * 0.88, .bold, ground, width: cap.size.width - (isRound ? 14 : 9))
        let tag = CGSize(width: max(label.size().width + 6, small * 1.4), height: small * 1.12)
        // Beside it there may be room for a letter.
        let edge = cap.size.width - tag.width - 2
        let hasRoom = !isRound && !accents.isEmpty && edge - face.minX >= small * 0.85
        let place = CGRect(x: hasRoom ? edge : cap.size.width / 2 - tag.width / 2, y: face.maxY - tag.height - (isRound ? 1.5 : 0), width: tag.width, height: tag.height)
        ink.setFill()
        UIBezierPath(roundedRect: place, cornerRadius: small * 0.35).fill()
        draw(label, at: CGPoint(x: place.midX, y: place.midY))
        if hasRoom { draw(text(accents[0], small, .semibold, ink), at: CGPoint(x: (face.minX + edge) / 2, y: y), alpha: 0.8) }
    }

    private func draw(_ text: NSAttributedString, at middle: CGPoint, alpha: Double = 1) {
        let size = text.size()
        UIGraphicsGetCurrentContext()?.setAlpha(alpha)
        text.draw(at: CGPoint(x: middle.x - size.width / 2, y: middle.y - size.height / 2))
        UIGraphicsGetCurrentContext()?.setAlpha(1)
    }

    /// Smaller where it is too wide, and cut where it would be too small to read.
    private func text(_ text: String, _ size: Double, _ weight: UIFont.Weight, _ color: UIColor, width: Double = .infinity) -> NSAttributedString {
        func made(_ text: String, _ size: Double) -> NSAttributedString {
            NSAttributedString(string: text, attributes: [.font: Print.font(size, weight: weight, cap.print.lettering), .foregroundColor: color])
        }
        let whole = made(text, size)
        if whole.size().width <= width { return whole }
        let least = size * 0.8
        var (cut, shown) = (text, made(text, max(size * width / whole.size().width, least)))
        while shown.size().width > width, cut.count > 1 {
            cut = String(cut.dropLast())
            shown = made(cut + "…", least)
        }
        return shown
    }

    private func symbol(_ name: String, _ size: Double, _ weight: UIImage.SymbolWeight, _ color: UIColor) -> UIImage? {
        UIImage(systemName: name, compatibleWith: UITraitCollection(userInterfaceStyle: .light))?
            .applyingSymbolConfiguration(.init(pointSize: size, weight: weight).applying(UIImage.SymbolConfiguration(paletteColors: [color])))
    }

    /// The same for VoiceOver, after the key's name.
    static func spoken(_ uses: KeyUses) -> String? {
        var parts: [String] = []
        if let hotkey = uses.hotkey {
            switch hotkey {
            case .tool(let tool): parts.append(tool.title)
            case .phrase(let text): parts.append(text)
            case .letter: break
            }
        }
        if let hold = uses.hold { parts.append(hold.title) }
        parts += uses.shortcuts.map(\.typed)
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }
}
