import KeyboardCore
import KeyboardModel
import UIKit

/// What is under the keys: the plate they stand on with the shadow they throw, and around it the case.
enum Case {
    /// The plate, a little larger than the keys reach, and how round it is. The light ends where it does.
    struct Plate: Equatable {
        var frame: CGRect
        var radius: Double
    }

    /// How much of the bar over the keys belongs to the waves of a case made of layers, not to words: down to the lowest of them.
    static let waves = 7.6

    /// How far the case goes on under the last row: until its edge is as wide there as it is beside the keys.
    static func chin(_ style: Style, _ metrics: Metrics) -> Double {
        guard style.housing != nil else { return 0 }
        // The long keys at the sides are as wide as they are laid out, or wider.
        let key = Rect(x: metrics.sideInset, y: 0, width: metrics.letterWidth.isFinite ? metrics.letterWidth * 1.5 : 60, height: metrics.keyHeight)
        let drawn = style.form.drawn(key, metrics, narrowest: metrics.letterWidth)
        return max(drawn.x - (metrics.bottomInset + key.height - drawn.y - drawn.height), 0).rounded()
    }

    /// - Parameters frames: the keys as they are laid out; drawn: as they are drawn, which may be larger.
    static func plate(under frames: [CGRect], drawn: [CGRect], keyRadius: Double, style: Style, metrics: Metrics, in room: CGRect) -> Plate {
        func around(_ frames: [CGRect]) -> CGRect { frames.dropFirst().reduce(frames.first ?? .zero) { $0.union($1) } }
        guard !frames.isEmpty else { return Plate(frame: .zero, radius: 0) }
        let (laid, seen) = (around(frames), around(drawn))
        // In a case the keys stand close to its edge.
        let margin = 2.4
        if style.housing != nil { return Plate(frame: seen.insetBy(dx: -margin, dy: -margin), radius: min(keyRadius, 12) + margin) }
        let frame = laid.insetBy(dx: -4, dy: -6).union(seen.insetBy(dx: -margin, dy: -margin)).intersection(room)
        return Plate(frame: frame, radius: metrics.cornerRadius + 6)
    }

    /// The plate and the soft shadow all keys throw on it. It has no edge of its own, so the keyboard has none either. It goes on
    /// a little under each key, or a key held down, which is smaller, would have a light rim.
    static func shadow(of keys: [(frame: CGRect, radius: Double)], on plate: Plate, size: CGSize, theme: Theme) -> CGImage? {
        let isDark = theme.isDark
        return picture(size) { context in
            if !keys.isEmpty {
                let path = UIBezierPath(roundedRect: plate.frame, cornerRadius: plate.radius)
                let housing = theme.style.housing
                // A plate lighter than its case lies on it.
                let isRaised = housing.map { theme.plate.luminance > $0.color.luminance + 0.04 && !isDark } ?? false
                context.saveGState()
                if isRaised { context.setShadow(offset: CGSize(width: 0, height: 1), blur: 3, color: UIColor(red: 0.24, green: 0.27, blue: 0.37, alpha: 0.42).cgColor) }
                theme.plate.ui.setFill()
                path.fill()
                context.restoreGState()
                if isRaised {
                    edge(context, path, width: 1, [(1, 1), (1, 0.7), (1, 0.9)])
                } else if let housing {
                    // Where the case goes down to it.
                    let isDeep = housing.color.luminance < 0.12
                    let well = UIBezierPath(roundedRect: plate.frame.insetBy(dx: -0.9, dy: -0.9), cornerRadius: plate.radius + 0.9)
                    edge(context, well, width: 1.8, [(0, isDeep ? 0.5 : 0.3), (0, 0.06), (1, isDeep ? 0.18 : 0.5)])
                    // It lies deep in the case.
                    context.saveGState()
                    path.addClip()
                    let rim = UIBezierPath(rect: plate.frame.insetBy(dx: -20, dy: -20))
                    rim.append(path)
                    rim.usesEvenOddFillRule = true
                    context.setShadow(offset: CGSize(width: 0, height: 1.6), blur: 4, color: UIColor(white: 0, alpha: isDark ? 0.75 : 0.34).cgColor)
                    UIColor.black.setFill()
                    rim.fill()
                    context.restoreGState()
                }
            }
            // Light keys on a light plate have an edge of their own, and need only a breath of shadow.
            let isReal = theme.style.form != .flat
            let color = isDark ? UIColor(white: 0, alpha: 0.6) : UIColor(red: 0.36, green: 0.39, blue: 0.47, alpha: isReal ? 0.45 : 0.12)
            // Nothing under the keys themselves: see-through ones would turn darker.
            let around = UIBezierPath(rect: CGRect(origin: .zero, size: size))
            let shapes = UIBezierPath()
            for (frame, radius) in keys {
                around.append(UIBezierPath(roundedRect: frame.insetBy(dx: LightPlayer.sinking, dy: LightPlayer.sinking), cornerRadius: radius))
                // The keys themselves are drawn out of sight, so that only their shadow is here.
                shapes.append(UIBezierPath(roundedRect: frame.offsetBy(dx: size.width + 50, dy: 0), cornerRadius: radius))
            }
            around.usesEvenOddFillRule = true
            around.addClip()
            context.setShadow(
                offset: CGSize(width: -(size.width + 50), height: isDark || isReal ? 1.4 : 0.6), blur: isDark ? 3.6 : isReal ? 2.4 : 1.2, color: color.cgColor)
            color.withAlphaComponent(1).setFill()
            shapes.fill()
        }
    }

    // MARK: The case

    /// Everything of the case but the plate, which lies over it with the edge around it.
    static func picture(_ housing: Housing, size: CGSize, around plate: Plate?, radius: Double) -> CGImage? {
        picture(size) { context in
            let (color, bounds) = (housing.color, CGRect(origin: .zero, size: size))
            let outline = UIBezierPath(roundedRect: bounds, cornerRadius: radius)
            let isDark = color.luminance < 0.12
            func shade(_ amount: Double) -> Tint { color.mixed(with: color.mixed(with: .black, 0.78), amount) }
            func bright(_ amount: Double) -> Tint { color.mixed(with: .white, amount) }
            // Silver stays silver down to its lower edge.
            let isLight = color.luminance > 0.5
            switch housing.finish {
            case .layers: layers(context, bounds, plate, radius, shade)
            case .wood:
                fill(context, outline, [(bright(0.08), 0), (color, 0.5), (shade(0.22), 1)])
                grain(context, outline, color)
            case .metal:
                fill(context, outline, [(bright(isDark ? 0.07 : 0.26), 0), (bright(0.04), 0.35), (shade(isLight ? 0.04 : 0.08), 0.8), (shade(isLight ? 0.1 : 0.24), 1)])
            case .matte: fill(context, outline, [(bright(isDark ? 0.06 : 0.12), 0), (color, 0.4), (shade(0.12), 1)])
            }
            if housing.finish != .layers {
                // Its edge is bent: light on the upper one, shade on the lower one.
                let isSharp = housing.finish == .metal
                edge(context, outline, width: isSharp ? 1.1 : 1.6, [(1, isDark ? 0.24 : isSharp ? 0.85 : 0.55), (1, 0.04), (0, isDark ? 0.4 : 0.2)])
            }
            if !housing.strip.isEmpty { strip(context, housing.strip, bounds, radius) }
        }
    }

    /// Boards of the same color on each other: each looks out from behind the one before it, along soft waves, as far on every side as there
    /// is room around the keys. Where the sides have none, they are cut straight there.
    private static func layers(_ context: CGContext, _ bounds: CGRect, _ plate: Plate?, _ radius: Double, _ shade: (Double) -> Tint) {
        let count = 4
        let hole = plate?.frame ?? bounds.insetBy(dx: 10, dy: 12)
        /// Where the last one ends: it goes on a little around the keys.
        func end(_ room: Double) -> Double { min(max(room - 3.6, min(room - 2.4, 4.5)), 9) }
        /// Where one ends, and how high its waves are: they would run into each other where the boards lie close.
        func board(_ end: Double, _ share: Double) -> (at: Double, height: Double) { (1.3 + (end - 1.3) * share, min(max(end - 1.3, 0) / 4, 1.2)) }
        let (above, beside, below) = (min(end(hole.minY), waves - 1.2), end(hole.minX), end(bounds.maxY - hole.maxY))
        let goesAround = beside >= 3
        for layer in 0..<count {
            let share = Double(layer) / Double(count - 1)
            let isLowest = layer == 0
            let (upper, side, lower) = (board(above, share), board(beside, share), board(below, share))
            // Cut straight, the lowest one is the front of the case down to its end.
            let (left, foot) = goesAround ? (side.at, lower.at) : (isLowest ? 0 : -30, isLowest ? 0 : lower.at)
            let path = wave(
                CGRect(x: bounds.minX + left, y: bounds.minY + upper.at, width: bounds.width - 2 * left, height: bounds.height - upper.at - foot),
                radius: max(radius - (goesAround ? left * 0.6 : 0), 8), turn: 1.3 * share,
                heights: (above: upper.height, beside: goesAround ? side.height : 0, below: goesAround || !isLowest ? lower.height : 0))
            context.saveGState()
            if isLowest {
                path.addClip()
            } else {
                // It throws its shadow on the one behind it.
                context.setShadow(offset: CGSize(width: 0, height: 1), blur: 2.2, color: UIColor(white: 0, alpha: 0.55).cgColor)
            }
            shade(0.42 * (1 - share)).ui.setFill()
            path.fill()
            if !isLowest { context.restoreGState() }
            edge(context, path, width: 0.8, [(1, 0.4), (1, 0.12), (1, 0.28)])
        }
        // The lowest one held the others in.
        context.restoreGState()
    }

    /// A round rectangle whose edges go in and out along soft waves, never the same on two boards.
    private static func wave(
        _ frame: CGRect, radius: Double, turn: Double, heights: (above: Double, beside: Double, below: Double)
    ) -> UIBezierPath {
        func wave(_ at: Double, _ turn: Double) -> Double { (sin(at / 34 + turn) + 0.55 * sin(at / 19.5 + 1 + 1.7 * turn)) / 1.55 }
        let path = UIBezierPath()
        for (place, point) in along(UIBezierPath(roundedRect: frame, cornerRadius: radius).cgPath, every: 2).enumerated() {
            // Toward the outside of the nearest edge, turning along the round corners.
            let nearX = min(max(point.x, frame.minX + radius), frame.maxX - radius)
            let nearY = min(max(point.y, frame.minY + radius), frame.maxY - radius)
            let length = max(hypot(point.x - nearX, point.y - nearY), 0.001)
            let (dx, dy) = ((point.x - nearX) / length, (point.y - nearY) / length)
            let upright = dy < 0 ? -heights.above * wave(point.x, 0.6 + turn) : heights.below * wave(point.x, 1.85 * turn)
            let sideways = heights.beside * wave(point.y, (dx < 0 ? 2 : 4) + turn)
            let out = dy * dy * upright + dx * dx * sideways
            let moved = CGPoint(x: point.x + out * dx, y: point.y + out * dy)
            place == 0 ? path.move(to: moved) : path.addLine(to: moved)
        }
        path.close()
        return path
    }

    /// Points along a path, about this far apart.
    private static func along(_ path: CGPath, every step: Double) -> [CGPoint] {
        var points: [CGPoint] = []
        // A dashed line begins anew at each step.
        path.copy(dashingWithPhase: 0, lengths: [step / 2, step / 2]).applyWithBlock { element in
            if element.pointee.type == .moveToPoint { points.append(element.pointee.points[0]) }
        }
        return points
    }

    /// Lines of the wood: long, nearly straight, never two alike, and always the same ones.
    private static func grain(_ context: CGContext, _ outline: UIBezierPath, _ color: Tint) {
        context.saveGState()
        defer { context.restoreGState() }
        outline.addClip()
        var seed: UInt64 = 0x2F6B_93A1
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 33) / Double(1 << 31)
        }
        let size = outline.bounds.size
        var y = -6.0
        while y < size.height + 6 {
            let (bend, turn, dark) = (1.5 + 4 * random(), 6 * random(), random())
            let line = UIBezierPath()
            line.move(to: CGPoint(x: -4, y: y))
            for x in stride(from: 0.0, through: size.width + 12, by: 12) {
                line.addLine(to: CGPoint(x: x, y: y + bend * sin(x / 95 + turn) + 0.8 * sin(x / 31 + 2 * turn)))
            }
            line.lineWidth = 0.4 + 1.3 * random()
            (dark < 0.72 ? color.mixed(with: .black, 0.6) : color.mixed(with: .white, 0.45)).ui.withAlphaComponent(0.1 + 0.22 * random()).setStroke()
            line.stroke()
            y += 1.3 + 3.4 * random()
        }
    }

    /// Light behind a thin line of frosted plastic, along the lower edge and a little up its corners.
    private static func strip(_ context: CGContext, _ colors: [Tint], _ bounds: CGRect, _ radius: Double) {
        guard
            let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cg) as CFArray, locations: nil),
            let fade = CGGradient(
                colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [UIColor.clear.cgColor, UIColor.black.cgColor] as CFArray, locations: nil)
        else { return }
        let inset = 3.2
        let line = UIBezierPath(roundedRect: bounds.insetBy(dx: inset, dy: inset), cornerRadius: radius - inset).cgPath
        context.saveGState()
        context.beginTransparencyLayer(auxiliaryInfo: nil)
        for (width, alpha) in [(6.4, 0.2), (4, 0.4), (1.8, 1)] {
            context.saveGState()
            context.addPath(line)
            context.setLineWidth(width)
            context.replacePathWithStrokedPath()
            context.clip()
            context.setAlpha(alpha)
            context.drawLinearGradient(made, start: CGPoint(x: bounds.minX, y: 0), end: CGPoint(x: bounds.maxX, y: 0), options: [])
            context.restoreGState()
        }
        context.addPath(line)
        context.setLineWidth(0.7)
        context.setStrokeColor(UIColor(white: 1, alpha: 0.6).cgColor)
        context.strokePath()
        // It ends softly in the corners.
        context.setBlendMode(.destinationIn)
        context.drawLinearGradient(
            fade, start: CGPoint(x: 0, y: bounds.maxY - radius - 4), end: CGPoint(x: 0, y: bounds.maxY - radius * 0.35),
            options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        context.endTransparencyLayer()
        context.restoreGState()
    }

    /// Where the screws are: over the corners of the plate, on the flat of the case. Nowhere, where the waves of a case made of layers leave
    /// no flat there, as without suggestions.
    static func screws(_ housing: Housing, _ plate: Plate, width: Double) -> [CGRect] {
        guard housing.hasScrews, housing.finish != .layers || plate.frame.minY > 26 else { return [] }
        let size = 7.0
        let (side, above) = (max(plate.frame.minX + 6, 10), max(plate.frame.minY - 8.6, plate.frame.minY / 2 + 1))
        return [side, width - side].map { CGRect(x: $0 - size / 2, y: above - size / 2, width: size, height: size) }
    }

    /// One of brass. The other is the same, turned.
    static let screw: CGImage? = picture(CGSize(width: 7, height: 7)) { context in
        let frame = CGRect(x: 0.7, y: 0.7, width: 5.6, height: 5.6)
        UIColor(white: 0, alpha: 0.35).setFill()
        UIBezierPath(ovalIn: frame.insetBy(dx: -0.7, dy: -0.7)).fill()
        fill(context, UIBezierPath(ovalIn: frame), [(Tint(0xF0D595), 0), (Tint(0xB08A3E), 0.6), (Tint(0x7A5A22), 1)])
        context.translateBy(x: frame.midX, y: frame.midY)
        context.rotate(by: 0.6)
        UIColor(red: 0.27, green: 0.18, blue: 0.05, alpha: 0.9).setFill()
        context.fill(CGRect(x: -2.3, y: -0.45, width: 4.6, height: 0.9))
    }

    // MARK: Drawing

    /// Soft things need few dots, and each picture is as wide as the keyboard.
    static func picture(_ size: CGSize, scale: Double? = nil, _ draw: (CGContext) -> Void) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale ?? (size.width < 10 ? 3 : 2)
        format.opaque = false
        format.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext) }.cgImage
    }

    private static func fill(_ context: CGContext, _ path: UIBezierPath, _ stops: [(tint: Tint, place: Double)]) {
        context.saveGState()
        path.addClip()
        if let made = CGGradient(
            colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.tint.cg) as CFArray, locations: stops.map { CGFloat($0.place) }) {
            context.drawLinearGradient(
                made, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        }
        context.restoreGState()
    }

    /// A line inside a shape's edge that changes from top to bottom.
    private static func edge(_ context: CGContext, _ path: UIBezierPath, width: Double, _ stops: [(white: Double, alpha: Double)]) {
        context.saveGState()
        path.addClip()
        context.addPath(path.cgPath)
        context.setLineWidth(width * 2)
        context.replacePathWithStrokedPath()
        context.clip()
        let colors = stops.map { UIColor(white: $0.white, alpha: $0.alpha).cgColor }
        if let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil) {
            context.drawLinearGradient(
                made, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
        }
        context.restoreGState()
    }
}
