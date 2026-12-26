import Foundation

/// The circle a finger is drawing, wherever that is: few draw it around the middle of a knob without looking.
struct Round {
    private(set) var points: [CGPoint] = []
    /// Enough for once around a large circle. What is older is forgotten, as a finger wanders.
    private static let (many, apart) = (96, 3.0)

    init(from point: CGPoint) { points = [point] }

    mutating func add(_ point: CGPoint) {
        guard let last = points.last, hypot(point.x - last.x, point.y - last.y) >= Self.apart else { return }
        points.append(point)
        if points.count > Self.many { points.removeFirst() }
    }

    /// How far it went around a point, in radians: clockwise is more than 0.
    func angle(around middle: CGPoint) -> Double { angles(around: middle).last ?? 0 }

    private func angles(around middle: CGPoint) -> [Double] {
        var total = 0.0
        return zip(points, points.dropFirst()).map { old, new in
            total += Self.angle(from: old, to: new, around: middle)
            return total
        }
    }

    static func angle(from old: CGPoint, to new: CGPoint, around middle: CGPoint) -> Double {
        let (one, two) = (CGVector(dx: old.x - middle.x, dy: old.y - middle.y), CGVector(dx: new.x - middle.x, dy: new.y - middle.y))
        return atan2(one.dx * two.dy - one.dy * two.dx, one.dx * two.dx + one.dy * two.dy)
    }

    /// The circle nearest to these points. nil while they could still be anything else.
    var circle: (middle: CGPoint, radius: Double)? {
        guard points.count >= 8 else { return nil }
        // Of all circles x² + y² + a·x + b·y + c = 0 the one with the smallest squares, seen from the points' middle.
        let count = Double(points.count)
        let (x, y) = (points.reduce(0) { $0 + $1.x } / count, points.reduce(0) { $0 + $1.y } / count)
        var (xx, yy, xy, xz, yz, z) = (0.0, 0.0, 0.0, 0.0, 0.0, 0.0)
        for point in points {
            let (u, v) = (point.x - x, point.y - y)
            let square = u * u + v * v
            (xx, yy, xy, xz, yz, z) = (xx + u * u, yy + v * v, xy + u * v, xz + u * square, yz + v * square, z + square)
        }
        let whole = xx * yy - xy * xy
        guard whole > 1e-3 * (xx + yy) * (xx + yy) else { return nil }
        let (u, v) = ((xz * yy - yz * xy) / whole / 2, (yz * xx - xz * xy) / whole / 2)
        let (middle, radius) = (CGPoint(x: x + u, y: y + v), (u * u + v * v + z / count).squareRoot())
        guard radius > 9, radius < 160 else { return nil }
        let off = points.reduce(0) { $0 + pow(hypot($1.x - middle.x, $1.y - middle.y) - radius, 2) } / count
        guard off.squareRoot() < 0.3 * radius else { return nil }
        // A piece of one says little about where its middle is.
        let angles = angles(around: middle)
        guard let low = angles.min(), let high = angles.max(), max(high, 0) - min(low, 0) > 1.8 else { return nil }
        return (middle, radius)
    }
}
