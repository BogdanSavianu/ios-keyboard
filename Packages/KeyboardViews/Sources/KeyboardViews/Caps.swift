import KeyboardCore
import KeyboardModel
import UIKit

/// Everything one key's pictures depend on.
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

    /// The key without its print: the same for most letters.
    fileprivate var blank: Cap {
        var blank = self
        (blank.print, blank.isDimmed, blank.colors.legend) = (.none, false, colors.cap)
        return blank
    }

    fileprivate var legend: Legend {
        Legend(print: print, color: colors.legend, alpha: isDimmed ? 0.4 : print.corner != nil ? 0.5 : 1)
    }

    /// The flat top, where the print is.
    fileprivate var face: CGRect {
        CGRect(origin: .zero, size: size)
            .inset(by: UIEdgeInsets(top: shape.top, left: shape.side, bottom: shape.bottom, right: shape.side))
    }

    fileprivate struct Legend: Hashable {
        var print: Print
        var color: Tint
        var alpha: Double
        var isSmall = false
    }

    /// The small number, which is the same beside a small and a large letter.
    fileprivate var smallLegend: Legend? {
        guard print.small != nil else { return nil }
        var alone = print
        (alone.content, alone.letterSize, alone.corner) = (.none, 0, nil)
        return Legend(print: alone, color: colors.legend, alpha: Print.smallAlpha, isSmall: true)
    }
}

/// Draws the keys once each, as they are without light, and keeps the pictures. A key and its print are two pictures: whole keys
/// for all letters in both sizes took 5 MB, and more on the open phone.
struct Caps {
    private var blanks: [Cap: CGImage] = [:]
    private var prints: [Cap.Legend: CGImage] = [:]
    var scale = 3.0 { didSet { if scale != oldValue { (blanks, prints) = ([:], [:]) } } }

    mutating func blank(of cap: Cap) -> CGImage? {
        let blank = cap.blank
        if let made = blanks[blank] { return made }
        let made = draw(blank)
        blanks[blank] = made
        return made
    }

    /// The print, and where it is on the key.
    mutating func print(of cap: Cap) -> (picture: CGImage, frame: CGRect)? {
        cap.print.isEmpty ? nil : picture(cap.legend, at: cap.print.place(on: cap.face.size), on: cap)
    }

    /// The small number, and where it is.
    mutating func small(of cap: Cap) -> (picture: CGImage, frame: CGRect)? {
        guard let legend = cap.smallLegend, let small = cap.print.small else { return nil }
        return picture(legend, at: small.at, on: cap)
    }

    private mutating func picture(_ legend: Cap.Legend, at: CGPoint, on cap: Cap) -> (picture: CGImage, frame: CGRect)? {
        guard let picture = prints[legend] ?? draw(legend) else { return nil }
        prints[legend] = picture
        let face = cap.face
        let size = CGSize(width: Double(picture.width) / scale, height: Double(picture.height) / scale)
        // On whole dots, or the letters would be soft.
        func whole(_ value: Double) -> Double { (value * scale).rounded() / scale }
        return (
            picture,
            CGRect(origin: CGPoint(x: whole(face.midX + at.x - size.width / 2), y: whole(face.midY + at.y - size.height / 2)), size: size)
        )
    }

    /// Keeps only these. The letters stay in both sizes, so shift never waits for them.
    mutating func keep(_ wanted: Set<Cap>) {
        let (keys, legends) = (Set(wanted.map(\.blank)), Set(wanted.map(\.legend) + wanted.compactMap(\.smallLegend)))
        blanks = blanks.filter { keys.contains($0.key) }
        prints = prints.filter { legends.contains($0.key) }
    }

    func has(_ cap: Cap) -> Bool { blanks[cap.blank] != nil && (cap.print.isEmpty || prints[cap.legend] != nil) }

    private func draw(_ legend: Cap.Legend) -> CGImage? {
        let color = legend.color.ui.withAlphaComponent(legend.alpha)
        guard let image = legend.isSmall ? legend.print.smallImage(color) : legend.print.image(color) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (scale, false, .standard)
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }.cgImage
    }

    private func draw(_ cap: Cap) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let bounds = CGRect(origin: .zero, size: cap.size)
        let (shape, colors, face) = (cap.shape, cap.colors, cap.face)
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
            let top = UIBezierPath(roundedRect: face, cornerRadius: max(cap.radius - shape.side * 0.8, 2))
            if isWhite, cap.opacity == 1 {
                // White keys: a light base with a sharp darker edge and a lip at the foot, and a flat, nearly white top.
                let outline = UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius)
                fill(context, outline, [(colors.cap.mixed(with: Self.shade, 0.54), 0), (colors.cap.mixed(with: Self.shade, 0.64), 1)], alpha: 1)
                let line = 0.7
                let lip = max(3.5 * shape.bottom / 8, 1.5)
                let base = bounds.inset(by: UIEdgeInsets(top: 0, left: line, bottom: lip, right: line))
                fill(context, UIBezierPath(roundedRect: base, cornerRadius: max(cap.radius - line, 1)), [(colors.cap.mixed(with: Self.shade, 0.3), 0), (colors.cap.mixed(with: Self.shade, 0.32), 1)], alpha: 1)
                fill(context, top, [(colors.cap.mixed(with: Self.shade, 0.01), 0), (colors.cap.mixed(with: Self.shade, 0.1), 1)], alpha: 1)
                return
            }
            if cap.isDark, cap.opacity == 1, colors.cap.luminance < 0.05 {
                // Dark keys: a base hardly darker than the top, which runs into it at the foot, and under it a thin dark lip. No bright
                // edge: what shows the key's shape is the light around it.
                let outline = UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius)
                fill(context, outline, [(colors.cap.mixed(with: .black, 0.36), 0), (colors.cap.mixed(with: .black, 0.36), 0.93), (colors.cap.mixed(with: .black, 0.56), 1)], alpha: 1)
                let base = bounds.inset(by: UIEdgeInsets(top: 0, left: 0, bottom: max(3 * shape.bottom / 8, 1.5), right: 0))
                fill(context, UIBezierPath(roundedRect: base, cornerRadius: cap.radius), [(colors.cap.mixed(with: .black, 0.18), 0), (colors.cap.mixed(with: .black, 0.21), 1)], alpha: 1)
                fill(context, top, [(colors.cap.mixed(with: .white, 0.02), 0), (colors.cap.mixed(with: .black, 0.16), 1)], alpha: 1)
                return
            }
            fill(context, UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius), sides, alpha: cap.opacity)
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

    /// The plate the keys stand on, a little larger than they reach. The light ends where it does.
    static func plate(under frames: [CGRect], in size: CGSize) -> CGRect? {
        guard let first = frames.first else { return nil }
        return frames.reduce(first) { $0.union($1) }.inset(by: UIEdgeInsets(top: -6, left: -4, bottom: -6, right: -4))
            .intersection(CGRect(origin: .zero, size: size))
    }

    /// How much rounder the plate is than the keys, in points.
    static let plateCorner = 6.0

    /// The soft shadow all keys throw on what is under them. It has no edge of its own, so the keyboard has none either. It goes on
    /// a little under each key, or a key held down, which is smaller, would have a light rim.
    static func shadow(of frames: [CGRect], on plate: CGRect, size: CGSize, metrics: Metrics, isDark: Bool) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        // Soft things need few dots.
        format.scale = 2
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let context = context.cgContext
            // Light keys have an edge of their own, and need only a breath of shadow.
            if !frames.isEmpty {
                // Lighter than the board under white keys, nearly black under dark ones, where the light in the gaps shows best.
                (isDark ? UIColor(red: 0x09 / 255, green: 0x08 / 255, blue: 0x0B / 255, alpha: 1)
                    : UIColor(red: 0xE7 / 255, green: 0xE9 / 255, blue: 0xED / 255, alpha: 1)).setFill()
                UIBezierPath(roundedRect: plate, cornerRadius: metrics.cornerRadius + plateCorner).fill()
            }
            let color = isDark ? UIColor(white: 0, alpha: 0.6) : UIColor(red: 0.36, green: 0.39, blue: 0.47, alpha: 0.12)
            // Nothing under the keys themselves: see-through ones would turn darker.
            let around = UIBezierPath(rect: CGRect(origin: .zero, size: size))
            let shapes = UIBezierPath()
            for frame in frames {
                let radius = metrics.cornerRadius(of: frame.height)
                around.append(UIBezierPath(roundedRect: frame.insetBy(dx: LightPlayer.sinking, dy: LightPlayer.sinking), cornerRadius: radius))
                // The keys themselves are drawn out of sight, so that only their shadow is here.
                shapes.append(UIBezierPath(roundedRect: frame.offsetBy(dx: size.width + 50, dy: 0), cornerRadius: radius))
            }
            around.usesEvenOddFillRule = true
            around.addClip()
            context.setShadow(offset: CGSize(width: -(size.width + 50), height: isDark ? 1.4 : 0.6), blur: isDark ? 3.6 : 1.2, color: color.cgColor)
            color.withAlphaComponent(1).setFill()
            shapes.fill()
        }.cgImage
    }
}
