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
    var form: KeyForm
    var shape: Look.Shape
    var isDark: Bool
    var radius: Double
    /// Made by hand, in place of what the colors and the form say.
    var artisan: Artisan?
    /// Pressed into the cap, as on the space bar of a keyboard that is happy to see you.
    var smiles = false

    /// The key without its print: the same for most letters.
    fileprivate var blank: Cap {
        var blank = self
        (blank.print, blank.isDimmed) = (.none, false)
        // The ring around a round key is of the print's color.
        if form != .circle { blank.colors.legend = colors.cap }
        // An artisan key looks the same wherever it is, by day and by night.
        if artisan != nil {
            blank.colors = KeyColors(cap: .black, legend: .black)
            (blank.opacity, blank.form, blank.isDark, blank.radius, blank.smiles) = (1, .flat, false, 0, false)
        }
        return blank
    }

    fileprivate var legend: Legend {
        Legend(print: print, color: colors.legend, alpha: isDimmed ? 0.4 : print.corner != nil && artisan == nil ? 0.5 : 1, isRaised: artisan != nil)
    }

    /// What its picture takes: the key itself, or for an artisan key more, as it is higher and has its own shadow.
    var picture: CGRect {
        let whole = CGRect(origin: .zero, size: size)
        guard artisan != nil else { return whole }
        let room = Artisan.room
        return whole.inset(by: UIEdgeInsets(top: -room.above * size.height, left: -room.beside * size.height, bottom: -room.below * size.height, right: -room.beside * size.height))
    }

    /// The flat top, where the print is.
    var face: CGRect {
        CGRect(origin: .zero, size: size)
            .inset(by: UIEdgeInsets(top: shape.top, left: shape.side, bottom: shape.bottom, right: shape.side))
    }

    fileprivate struct Legend: Hashable {
        var print: Print
        var color: Tint
        var alpha: Double
        var isSmall = false
        /// With a shadow around it, to be read on a picture.
        var isRaised = false
    }

    /// The small number, which is the same beside a small and a large letter.
    fileprivate var smallLegend: Legend? {
        guard print.small != nil else { return nil }
        var alone = print
        (alone.content, alone.letterSize, alone.corner, alone.rises) = (.none, 0, nil, 0)
        return Legend(print: alone, color: colors.legend, alpha: artisan == nil ? Print.smallAlpha : 1, isSmall: true, isRaised: artisan != nil)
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

    /// What all of them take in memory.
    var bytes: Int { (Array(blanks.values) + Array(prints.values)).reduce(0) { $0 + $1.bytesPerRow * $1.height } }

    func has(_ cap: Cap) -> Bool { blanks[cap.blank] != nil && (cap.print.isEmpty || prints[cap.legend] != nil) }

    private func draw(_ legend: Cap.Legend) -> CGImage? {
        let color = legend.color.ui.withAlphaComponent(legend.alpha)
        guard let image = legend.isSmall ? legend.print.smallImage(color) : legend.print.image(color) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        (format.scale, format.opaque, format.preferredRange) = (scale, false, .standard)
        guard legend.isRaised else { return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }.cgImage }
        let room = 3.0
        return UIGraphicsImageRenderer(size: CGSize(width: image.size.width + 2 * room, height: image.size.height + 2 * room), format: format).image { context in
            let behind = legend.color.luminance > 0.4 ? UIColor(white: 0, alpha: 0.9) : UIColor(white: 1, alpha: 0.8)
            for blur in [1.0, 1.6, 2.8] {
                context.cgContext.setShadow(offset: CGSize(width: 0, height: 0.3), blur: blur, color: behind.cgColor)
                image.draw(at: CGPoint(x: room, y: room))
            }
        }.cgImage
    }

    private func draw(_ cap: Cap) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let bounds = CGRect(origin: .zero, size: cap.size)
        let (shape, colors, face) = (cap.shape, cap.colors, cap.face)
        if let artisan = cap.artisan {
            let room = CGRect(origin: .zero, size: cap.picture.size)
            return UIGraphicsImageRenderer(size: room.size, format: format).image { context in
                context.cgContext.interpolationQuality = .high
                if let made = ArtisanPicture.made(artisan, ratio: cap.size.width / cap.size.height) { UIImage(cgImage: made).draw(in: room) }
            }.cgImage
        }
        return UIGraphicsImageRenderer(size: cap.size, format: format).image { context in
            let context = context.cgContext
            defer { if cap.smiles { smile(context, at: CGPoint(x: face.midX, y: face.midY - 1), size: 30, on: colors.cap) } }
            // The sides fall away from the top, darkest at the foot.
            let foot = 1 - (shape.bottom + 1) / cap.size.height
            // White keys are shaded with a cool gray, all others with black.
            let isWhite = !cap.isDark && colors.cap.luminance > 0.7
            let deep = cap.isDark ? 0.66 : 0.4
            let sides: [(Tint, Double)] =
                !isWhite
                ? [(colors.cap.mixed(with: .black, deep * 0.45), 0), (colors.cap.mixed(with: .black, deep * 0.64), foot), (colors.cap.mixed(with: .black, deep), 1)]
                : [(colors.cap.mixed(with: Self.shade, 0.16), 0), (colors.cap.mixed(with: Self.shade, 0.26), foot), (colors.cap.mixed(with: Self.shade, 0.62), 1)]
            let top = UIBezierPath(roundedRect: face, cornerRadius: shape.radius(in: cap.radius))
            if cap.form != .flat { return drawReal(cap, in: context) }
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
            let edge = UIBezierPath(roundedRect: face.insetBy(dx: 0.3, dy: 0.3), cornerRadius: shape.radius(in: cap.radius))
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

    // MARK: Keys as real ones are

    /// A cap with four sides around a hollow top, seen from above and a little from the front, with the light from above.
    private func drawReal(_ cap: Cap, in context: CGContext) {
        let bounds = CGRect(origin: .zero, size: cap.size)
        let (color, face, shape) = (cap.colors.cap, cap.face, cap.shape)
        let outline = UIBezierPath(roundedRect: bounds, cornerRadius: cap.radius)
        let top = UIBezierPath(roundedRect: face, cornerRadius: shape.radius(in: cap.radius))
        // Dark plastic shows its shape by what shines on it, light plastic by what is in the shade. A shade of a color keeps its hue.
        let isDark = color.luminance < 0.12
        let shaded = color.inShade
        func shade(_ amount: Double) -> Tint { color.mixed(with: shaded, amount) }
        func bright(_ amount: Double) -> Tint { color.mixed(with: .white, amount) }
        if cap.form == .circle {
            // A glass top in a metal ring of the print's color.
            let metal = cap.colors.legend
            fill(context, outline, [(metal, 0), (metal.mixed(with: .black, 0.3), 0.45), (metal.mixed(with: .black, 0.62), 1)], alpha: 1)
            let inner = UIBezierPath(roundedRect: face.insetBy(dx: -0.8, dy: -0.8), cornerRadius: face.height / 2 + 0.8)
            fill(context, inner, [(metal.mixed(with: .black, 0.75), 0), (metal.mixed(with: .black, 0.35), 1)], alpha: 1)
            fill(context, top, [(bright(isDark ? 0.16 : 0.3), 0), (color, 0.55), (shade(0.25), 1)], alpha: 1)
            // What the window leaves on the glass.
            context.saveGState()
            top.addClip()
            let gleam = CGRect(x: face.minX + face.height * 0.14, y: face.minY + 1.2, width: face.width - face.height * 0.28, height: face.height * 0.4)
            gradient(context, [(1, isDark ? 0.2 : 0.55), (1, 0)], in: UIBezierPath(roundedRect: gleam, cornerRadius: gleam.height / 2))
            context.restoreGState()
            return
        }
        // The sides. Each is one plane, lit by where it looks; the corners between them are round.
        context.saveGState()
        outline.addClip()
        context.setFillColor(shade(0.3).cg)
        context.fill(bounds)
        let (l, r, t, b) = (face.minX, face.maxX, face.minY, face.maxY)
        func plane(_ points: [CGPoint], _ from: Tint, _ to: Tint, _ start: CGPoint, _ end: CGPoint) {
            context.saveGState()
            context.beginPath()
            context.addLines(between: points)
            context.closePath()
            context.clip()
            if let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [from.cg, to.cg] as CFArray, locations: nil) {
                context.drawLinearGradient(made, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
            }
            context.restoreGState()
        }
        let (w, h) = (bounds.width, bounds.height)
        let low = cap.form == .low
        plane([.zero, CGPoint(x: w, y: 0), CGPoint(x: r, y: t), CGPoint(x: l, y: t)], bright(isDark ? 0.1 : 0.16), bright(isDark ? 0.16 : 0.3), .zero, CGPoint(x: 0, y: t))
        plane([.zero, CGPoint(x: l, y: t), CGPoint(x: l, y: b), CGPoint(x: 0, y: h)], shade(low ? 0.14 : 0.2), shade(low ? 0.3 : 0.36), .zero, CGPoint(x: 0, y: h))
        plane([CGPoint(x: w, y: 0), CGPoint(x: r, y: t), CGPoint(x: r, y: b), CGPoint(x: w, y: h)], shade(low ? 0.16 : 0.27), shade(low ? 0.34 : 0.46), .zero, CGPoint(x: 0, y: h))
        plane([CGPoint(x: 0, y: h), CGPoint(x: l, y: b), CGPoint(x: r, y: b), CGPoint(x: w, y: h)], shade(low ? 0.24 : 0.3), shade(low ? 0.44 : 0.58), CGPoint(x: 0, y: b), CGPoint(x: 0, y: h))
        // The front catches some light where it bends.
        if !low { gradient(context, [(1, isDark ? 0.07 : 0.16), (1, 0)], in: UIBezierPath(rect: CGRect(x: l, y: b, width: r - l, height: (h - b) * 0.55))) }
        context.restoreGState()

        // The top, hollow for the finger: a trough, or a bowl.
        context.saveGState()
        context.setShadow(offset: CGSize(width: 0, height: 0.5), blur: 1.2, color: UIColor(white: 0, alpha: isDark ? 0.5 : 0.22).cgColor)
        context.setFillColor(color.cg)
        top.fill()
        context.restoreGState()
        context.saveGState()
        top.addClip()
        switch cap.form {
        case .round:
            let middle = CGPoint(x: face.midX, y: face.midY + face.height * 0.1)
            let colors = [shade(isDark ? 0.2 : 0.1), color, bright(isDark ? 0.13 : 0.34)].map(\.cg)
            // As wide as the key is, so that the space bar has the bowl of a long key.
            context.translateBy(x: middle.x, y: middle.y)
            context.scaleBy(x: face.width / face.height, y: 1)
            if let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: [0, 0.55, 1]) {
                context.drawRadialGradient(
                    made, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: face.height * 0.74, options: .drawsAfterEndLocation)
            }
        case .low:
            linear(context, [(bright(isDark ? 0.07 : 0.2), 0), (color, 0.5), (shade(isDark ? 0.14 : 0.05), 1)], from: CGPoint(x: 0, y: t), to: CGPoint(x: 0, y: b))
        default:
            let edge = min(face.width * 0.3, 11) / face.width
            linear(
                context, [(bright(isDark ? 0.14 : 0.34), 0), (shade(isDark ? 0.1 : 0.05), edge), (shade(isDark ? 0.14 : 0.07), 0.5), (color, 1 - edge), (bright(isDark ? 0.08 : 0.22), 1)],
                from: CGPoint(x: l, y: 0), to: CGPoint(x: r, y: 0))
            gradient(context, [(1, isDark ? 0.05 : 0.14), (1, 0)], in: UIBezierPath(rect: CGRect(x: l, y: t, width: face.width, height: face.height * 0.45)))
        }
        context.restoreGState()

        // The room's light on the edge of the top, strongest at the upper one.
        context.saveGState()
        context.addPath(UIBezierPath(roundedRect: face.insetBy(dx: 0.35, dy: 0.35), cornerRadius: shape.radius(in: cap.radius)).cgPath)
        context.setLineWidth(0.7)
        context.replacePathWithStrokedPath()
        context.clip()
        gradient(context, [(1, isDark ? 0.3 : 0.75), (1, isDark ? 0.06 : 0.2)], in: UIBezierPath(rect: face))
        context.restoreGState()
        // And the end of the skirt, in the dark between the keys.
        context.saveGState()
        context.addPath(UIBezierPath(roundedRect: bounds.insetBy(dx: 0.3, dy: 0.3), cornerRadius: cap.radius).cgPath)
        context.setLineWidth(0.6)
        context.setStrokeColor(UIColor(white: 0, alpha: 0.22).cgColor)
        context.strokePath()
        context.restoreGState()
    }

    /// Two eyes and a mouth, cut into the plastic: dark, with light on the lower rim. Where that could not be seen they are filled with white.
    private func smile(_ context: CGContext, at middle: CGPoint, size: Double, on color: Tint) {
        let mouth = UIBezierPath()
        mouth.move(to: CGPoint(x: middle.x - size / 2, y: middle.y + 1))
        mouth.addQuadCurve(to: CGPoint(x: middle.x + size / 2, y: middle.y + 3), controlPoint: CGPoint(x: middle.x - 1, y: middle.y + size * 0.36))
        (mouth.lineWidth, mouth.lineCapStyle) = (2.2, .round)
        let eyes = UIBezierPath()
        for (x, y) in [(-0.36, -5.5), (0.38, -4.0)] {
            let eye = CGPoint(x: middle.x + size * x, y: middle.y + y)
            eyes.append(UIBezierPath(ovalIn: CGRect(x: eye.x - 1.4, y: eye.y - 1.4, width: 2.8, height: 2.8)))
        }
        let dark = color.mixed(with: .black, 0.62)
        let isFilled = dark.contrast(with: color) < 2.5
        let rim = isFilled ? (-0.8, Tint.black, 0.5) : (0.8, color.mixed(with: .white, 0.5), 0.55)
        for (offset, tint, alpha) in [rim, (0, isFilled ? color.mixed(with: .white, 0.86) : dark, 1)] {
            context.saveGState()
            context.translateBy(x: 0, y: offset)
            tint.ui.withAlphaComponent(alpha).set()
            mouth.stroke()
            eyes.fill()
            context.restoreGState()
        }
    }

    private func linear(_ context: CGContext, _ stops: [(tint: Tint, place: Double)], from: CGPoint, to: CGPoint) {
        guard let made = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.tint.cg) as CFArray, locations: stops.map { CGFloat($0.place) })
        else { return }
        context.drawLinearGradient(made, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// White, or black, that fades from the top of a shape to its foot.
    private func gradient(_ context: CGContext, _ stops: [(white: Double, alpha: Double)], in path: UIBezierPath) {
        context.saveGState()
        path.addClip()
        let colors = stops.map { UIColor(white: $0.white, alpha: $0.alpha).cgColor }
        if let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil) {
            context.drawLinearGradient(made, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        }
        context.restoreGState()
    }
}
