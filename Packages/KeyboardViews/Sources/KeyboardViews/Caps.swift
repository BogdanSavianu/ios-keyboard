import KeyboardCore
import KeyboardModel
import UIKit

/// Everything one key's picture depends on.
struct Cap: Hashable {
    var size: CGSize
    var content: KeyFace.Content
    var isDimmed: Bool
    var colors: KeyColors
    var opacity: Look.Opacity
    var shape: Look.Shape
    var isDark: Bool
    var radius: Double
    var letterSize: Double
    var labelSize: Double
}

/// Draws the keys once each and keeps the pictures. The light is under them and shines through: a little through the cap,
/// more through its rim and its letter, which is cut into it.
struct Caps {
    private var pictures: [Cap: CGImage] = [:]
    var scale = 3.0 { didSet { if scale != oldValue { pictures = [:] } } }

    mutating func picture(of cap: Cap) -> CGImage? {
        if let made = pictures[cap] { return made }
        let made = draw(cap)
        pictures[cap] = made
        return made
    }

    /// Keeps only these. The letters stay in both sizes, so shift never waits for them.
    mutating func keep(_ wanted: Set<Cap>) { pictures = pictures.filter { wanted.contains($0.key) } }

    func has(_ cap: Cap) -> Bool { pictures[cap] != nil }

    private func draw(_ cap: Cap) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let bounds = CGRect(origin: .zero, size: cap.size)
        let shape = cap.shape
        return UIGraphicsImageRenderer(size: cap.size, format: format).image { context in
            let context = context.cgContext
            // The sides of the key, seen from above: lighter where the room's light falls.
            let whole = UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius + shape.spread)
            gradient(
                context, whole, from: cap.colors.cap.mixed(with: .white, 0.22), to: cap.colors.cap.mixed(with: .black, 0.42),
                alpha: cap.opacity.sides)
            if shape.spread > 0 { glass(context, cap, in: bounds) }
            // Its flat top, a little higher than the middle, as a key's front side is seen more than its back.
            let face = bounds.inset(
                by: UIEdgeInsets(top: shape.top, left: shape.side, bottom: shape.bottom, right: shape.side))
            let flat = UIBezierPath(roundedRect: face, cornerRadius: max(cap.radius + shape.spread - shape.side * 0.85, 2))
            context.saveGState()
            flat.addClip()
            context.clear(face)
            context.restoreGState()
            gradient(
                context, flat, from: cap.colors.cap.mixed(with: .black, 0.05), to: cap.colors.cap.mixed(with: .white, 0.05),
                alpha: cap.opacity.cap)
            guard cap.content != .none else { return }
            // Cut out, then filled with its color, which lets some light through.
            legend(cap, color: .black, in: face, mode: .destinationOut)
            legend(
                cap, color: cap.colors.legend.ui.withAlphaComponent(cap.isDimmed ? cap.opacity.legend * 0.45 : cap.opacity.legend), in: face,
                mode: .plusLighter)
        }.cgImage
    }

    /// Clear sides catch the light along their edge, and are thicker at the bottom, where the key stands.
    private func glass(_ context: CGContext, _ cap: Cap, in bounds: CGRect) {
        let radius = cap.radius + cap.shape.spread
        context.saveGState()
        UIBezierPath(roundedRect: bounds, cornerRadius: radius).addClip()
        let foot = UIBezierPath(rect: bounds)
        let above = CGRect(x: bounds.minX, y: bounds.minY - 20, width: bounds.width, height: bounds.height + 20 - 2.4)
        foot.append(UIBezierPath(roundedRect: above, cornerRadius: radius))
        foot.usesEvenOddFillRule = true
        cap.colors.cap.mixed(with: .black, cap.isDark ? 0.5 : 0.3).ui.withAlphaComponent(cap.isDark ? 0.4 : 0.36).setFill()
        foot.fill()
        context.restoreGState()
        let edge = UIBezierPath(roundedRect: bounds.insetBy(dx: 0.35, dy: 0.35), cornerRadius: radius - 0.35)
        edge.lineWidth = 0.7
        UIColor.white.withAlphaComponent(cap.isDark ? 0.13 : 0.55).setStroke()
        edge.stroke()
    }

    private func gradient(_ context: CGContext, _ path: UIBezierPath, from: Tint, to: Tint, alpha: Double) {
        context.saveGState()
        path.addClip()
        let colors = [from.ui.withAlphaComponent(alpha).cgColor, to.ui.withAlphaComponent(alpha).cgColor]
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        if let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        }
        context.restoreGState()
    }

    private func legend(_ cap: Cap, color: UIColor, in face: CGRect, mode: CGBlendMode) {
        let image: UIImage
        switch cap.content {
        case .none: return
        case .symbol(let name):
            let configuration = UIImage.SymbolConfiguration(pointSize: cap.labelSize + 1, weight: .medium)
            // Some signs, the smile among them, have another drawing in the dark. Ours stays one.
            let light = configuration.applying(UIImage.SymbolConfiguration(paletteColors: [color]))
            let traits = UITraitCollection(userInterfaceStyle: .light)
            guard let symbol = UIImage(systemName: name, compatibleWith: traits)?.applyingSymbolConfiguration(light) else { return }
            image = symbol
        case .letter(let text): image = Self.text(text, size: cap.letterSize, color: color, width: face.width - 4)
        case .text(let text): image = Self.text(text, size: cap.labelSize, color: color, width: face.width - 6)
        case .smallText(let text): image = Self.text(text, size: cap.labelSize - 1, color: color, width: face.width - 6)
        }
        let origin = CGPoint(x: face.midX - image.size.width / 2, y: face.midY - image.size.height / 2)
        image.draw(at: origin, blendMode: mode, alpha: 1)
    }

    static func font(_ size: Double, weight: UIFont.Weight = .medium) -> UIFont {
        let font = UIFont.systemFont(ofSize: size, weight: weight)
        return font.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: size) } ?? font
    }

    /// The text as a picture, smaller when it is too wide for its key.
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
