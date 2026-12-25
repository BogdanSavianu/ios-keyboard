import KeyboardCore
import KeyboardModel
import UIKit

/// Everything one key's picture depends on.
struct Cap: Hashable {
    var size: CGSize
    var print: Print
    var isDimmed: Bool
    var colors: KeyColors
    var opacity: Double
    /// What see-through keys lie on, when it isn't what iOS draws there.
    var ground: Tint?
    var shape: Look.Shape
    var isDark: Bool
    var radius: Double
}

/// Draws the keys once each, as they are without light, and keeps the pictures.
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
        let (shape, colors) = (cap.shape, cap.colors)
        let face = bounds.inset(by: UIEdgeInsets(top: shape.top, left: shape.side, bottom: shape.bottom, right: shape.side))
        return UIGraphicsImageRenderer(size: cap.size, format: format).image { context in
            let context = context.cgContext
            // The sides fall away from the top, darkest at the foot.
            let foot = 1 - (shape.bottom + 1) / cap.size.height
            // White keys are shaded with a cool gray, all others with black.
            let isWhite = !cap.isDark && colors.cap.luminance > 0.7
            let deep = cap.isDark ? 0.66 : 0.4
            let sides: [(Tint, Double)] =
                !isWhite
                ? [(colors.cap.mixed(with: .black, deep * 0.45), 0), (colors.cap.mixed(with: .black, deep * 0.64), foot), (colors.cap.mixed(with: .black, deep), 1)]
                : [(colors.cap.mixed(with: Self.shade, 0.16), 0), (colors.cap.mixed(with: Self.shade, 0.26), foot), (colors.cap.mixed(with: Self.shade, 0.62), 1)]
            fill(context, UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius), sides, alpha: cap.opacity)
            let top = UIBezierPath(roundedRect: face, cornerRadius: max(cap.radius - shape.side * 0.8, 2))
            if cap.opacity < 1 {
                context.saveGState()
                top.addClip()
                context.clear(face)
                context.restoreGState()
            }
            fill(
                context, top,
                !isWhite
                    ? [(colors.cap.mixed(with: .white, 0.06), 0), (colors.cap.mixed(with: .black, 0.1), 1)]
                    : [(colors.cap.mixed(with: .white, 0.4), 0), (colors.cap.mixed(with: Self.shade, 0.06), 1)], alpha: cap.opacity)
            // The room's light on the upper edge.
            context.saveGState()
            let edge = UIBezierPath(roundedRect: face.insetBy(dx: 0.3, dy: 0.3), cornerRadius: max(cap.radius - shape.side * 0.8, 2))
            context.addPath(edge.cgPath)
            context.setLineWidth(0.6)
            context.replacePathWithStrokedPath()
            context.clip()
            let shine = [isWhite ? 0.9 : cap.isDark ? 0.13 : 0.3, 0].map { UIColor(white: 1, alpha: $0).cgColor }
            if let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: shine as CFArray, locations: nil) {
                context.drawLinearGradient(
                    gradient, start: CGPoint(x: 0, y: face.minY), end: CGPoint(x: 0, y: face.minY + cap.radius), options: [])
            }
            context.restoreGState()
            cap.print.draw(colors.legend.ui.withAlphaComponent(cap.isDimmed ? 0.4 : 1), in: face)
            if let ground = cap.ground {
                ground.ui.setFill()
                UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius).fill(with: .destinationOver, alpha: 1)
            }
        }.cgImage
    }

    /// What white keys turn to in the shade.
    private static let shade = Tint(0xA9AFBE)

    private func fill(_ context: CGContext, _ path: UIBezierPath, _ stops: [(tint: Tint, place: Double)], alpha: Double) {
        context.saveGState()
        path.addClip()
        let colors = stops.map { $0.tint.ui.withAlphaComponent(alpha).cgColor }
        if let gradient = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: stops.map { CGFloat($0.place) }) {
            context.drawLinearGradient(
                gradient, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        }
        context.restoreGState()
    }

    /// The soft shadow all keys throw on what is under them. It has no edge of its own, so the keyboard has none either.
    static func shadow(of frames: [CGRect], size: CGSize, radius: Double, isDark: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        // Soft things need few dots.
        format.scale = 2
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let context = context.cgContext
            let color = isDark ? UIColor(white: 0, alpha: 0.6) : UIColor(red: 0.36, green: 0.39, blue: 0.47, alpha: 0.42)
            // Nothing under the keys themselves: see-through ones would turn darker.
            let around = UIBezierPath(rect: CGRect(origin: .zero, size: size))
            let shapes = UIBezierPath()
            for frame in frames { shapes.append(UIBezierPath(roundedRect: frame, cornerRadius: radius)) }
            around.append(shapes)
            around.usesEvenOddFillRule = true
            around.addClip()
            context.setShadow(offset: CGSize(width: 0, height: 1.4), blur: 3.6, color: color.cgColor)
            color.withAlphaComponent(1).setFill()
            shapes.fill()
        }.cgImage
    }
}
