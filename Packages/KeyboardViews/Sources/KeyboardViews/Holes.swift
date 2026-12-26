import KeyboardModel
import UIKit

/// The small holes in a case, in rows that stand between each other. They are around the plate and the words, never cut by an edge.
/// Their dark insides are pictures. The light in them is drawn by `LightDrawing`, at the same places: Light.metal has the same rules.
nonisolated struct Holes: Equatable, Sendable {
    /// The case, and how round it is.
    var size: CGSize
    var radius: Double
    /// What the keys stand on.
    var plate: CGRect
    var plateRadius: Double
    /// Something else may need the place above the keys.
    var isOpenAbove = true
    var isDark: Bool

    /// From one to the next in a row, and from row to row.
    static let pitch = CGSize(width: 4, height: 3.5)
    static let radius = 0.92
    static let first = 1.0
    /// The metal left at the case's edge and around the plate, from the middle of a hole.
    static let (edge, rim) = (3.9, 2.5)

    /// How far a point is outside a rounded box.
    static func away(_ point: CGPoint, _ box: CGRect, _ radius: Double) -> Double {
        let (x, y) = (abs(point.x - box.midX) - box.width / 2 + radius, abs(point.y - box.midY) - box.height / 2 + radius)
        return hypot(max(x, 0), max(y, 0)) + min(max(x, y), 0) - radius
    }

    func isHole(_ middle: CGPoint) -> Bool {
        Self.away(middle, CGRect(origin: .zero, size: size), radius) < -Self.edge && Self.away(middle, plate, plateRadius) > Self.rim
            && (isOpenAbove || middle.y > plate.minY)
    }

    /// The middles of those in one part of the case.
    func middles(in part: CGRect) -> [CGPoint] {
        let rows = Int((part.minY - Self.first) / Self.pitch.height)...Int((part.maxY - Self.first) / Self.pitch.height)
        return rows.flatMap { row in
            let from = size.width / 2 + (row % 2 == 0 ? 0 : Self.pitch.width / 2)
            let places = Int(((part.minX - from) / Self.pitch.width).rounded(.down))...Int(((part.maxX - from) / Self.pitch.width).rounded(.up))
            return places.map { CGPoint(x: from + Double($0) * Self.pitch.width, y: Self.first + Double(row) * Self.pitch.height) }.filter {
                part.contains($0) && isHole($0)
            }
        }
    }

    /// The case above the plate with its round corners, beside it, and below: a sharp picture of all of it would be mostly empty.
    var parts: [CGRect] {
        let (left, right) = (plate.minX.rounded(.up), plate.maxX.rounded(.down))
        let (top, bottom) = ((plate.minY + plateRadius).rounded(.up), (plate.maxY - plateRadius).rounded(.down))
        return [
            CGRect(x: 0, y: 0, width: size.width, height: top), CGRect(x: 0, y: top, width: left, height: bottom - top),
            CGRect(x: right, y: top, width: size.width - right, height: bottom - top),
            CGRect(x: 0, y: bottom, width: size.width, height: size.height - bottom),
        ]
    }

    // MARK: Light

    /// Where the light is worked out: a net over the whole case. Between its points it changes evenly.
    var net: (columns: Int, rows: Int, step: CGSize) {
        let (columns, rows) = (Int((size.width / 24).rounded(.up)), Int((size.height / 22).rounded(.up)))
        return (columns + 1, rows + 1, CGSize(width: size.width / Double(columns), height: size.height / Double(rows)))
    }

    /// Those points of it that some hole takes light from. Under the keys there are none.
    var lamps: [(place: Int, x: Double, y: Double)] {
        let (columns, rows, step) = net
        return (0..<columns * rows).compactMap { place in
            let (x, y) = (Double(place % columns) * step.width, Double(place / columns) * step.height)
            let around = CGRect(x: x - step.width, y: y - step.height, width: 2 * step.width, height: 2 * step.height)
            return plate.contains(around) ? nil : (place, x, y)
        }
    }
}

extension Case {
    /// The holes as they are without light: dark, with a bright edge below, where the metal catches the light from above.
    static func pictures(of holes: Holes, in color: Tint, scale: Double) -> [(frame: CGRect, picture: CGImage?)] {
        let inside = color.mixed(with: holes.isDark ? .black : Tint(0x3A4460), holes.isDark ? 0.82 : 0.42).ui
        let edge = UIColor(white: 1, alpha: holes.isDark ? 0.1 : 0.85)
        return holes.parts.map { part in
            // Where two parts meet, each has its share of the same hole.
            let middles = holes.middles(in: part.insetBy(dx: -2, dy: -2))
            guard !middles.isEmpty else { return (part, nil) }
            return (part, picture(part.size, scale: scale) { context in
                context.translateBy(x: -part.minX, y: -part.minY)
                for (color, lower) in [(edge, 0.55), (inside, 0)] {
                    context.setFillColor(color.cgColor)
                    // One at a time: a path with a thousand of them took 40 ms.
                    for middle in middles {
                        context.fillEllipse(
                            in: CGRect(x: middle.x - Holes.radius, y: middle.y + lower - Holes.radius, width: 2 * Holes.radius, height: 2 * Holes.radius))
                    }
                }
            })
        }
    }

    /// A piece of the case without holes, to lie over them under a word or around the knob. Its edges are soft, so the holes there close
    /// little by little. A case with holes has the same color all across, so it can be made as wide as a word is: `middle` is what stretches.
    /// - Parameters picture: the case; top: where the piece begins; core: the part that hides all; soft: how far it goes on around that.
    static func cover(from picture: CGImage?, of size: CGSize, top: Double, height: Double, core: CGSize, soft: Double) -> CGImage? {
        guard let picture, size.width > 0 else { return nil }
        let (scale, radius) = (Double(picture.width) / size.width, min(core.width, core.height) / 2)
        let (width, middle) = (core.width + 2 * soft, height / 2)
        let (across, down) = (Int((width * scale).rounded()), Int((height * scale).rounded()))
        guard across > 0, down > 0,
            let piece = picture.cropping(to: CGRect(x: (picture.width - across) / 2, y: Int((max(top, 0) * scale).rounded()), width: across, height: down)),
            let context = CGContext(
                data: nil, width: across, height: down, bitsPerComponent: 8, bytesPerRow: across * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.draw(piece, in: CGRect(x: 0, y: 0, width: across, height: down))
        guard let dots = context.data?.bindMemory(to: UInt8.self, capacity: context.bytesPerRow * down) else { return nil }
        let box = CGRect(x: soft, y: middle - core.height / 2, width: core.width, height: core.height)
        for y in 0..<down {
            for x in 0..<across {
                let far = Holes.away(CGPoint(x: (Double(x) + 0.5) / scale, y: (Double(y) + 0.5) / scale), box, radius)
                let share = min(max(1 - far / soft, 0), 1)
                let there = share * share * (3 - 2 * share)
                for part in 0..<4 { dots[y * context.bytesPerRow + 4 * x + part] = UInt8(Double(dots[y * context.bytesPerRow + 4 * x + part]) * there) }
            }
        }
        return context.makeImage()
    }
}
