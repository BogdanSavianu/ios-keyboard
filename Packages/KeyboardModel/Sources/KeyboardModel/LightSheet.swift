import Foundation
import KeyboardCore

/// Which dot of the small picture under the keys shows which key.
public struct LightMap: Sendable {
    public let columns, rows: Int
    /// The part of the keyboard the picture covers, in points, and how much of it is above the keys, where the light of the
    /// top row fades out.
    public let width, height, above: Double
    /// The key each dot shows, 255 for none, row by row.
    let keyOfDot: [UInt8]

    static let none: UInt8 = 255

    public init(_ grid: KeyGrid, height: Double) {
        let items = grid.rows.flatMap { $0 }
        let letter = items.filter { $0.key.label != nil && $0.key.action != .space }.map(\.frame)
        let pitchX = (letter.map(\.width).min() ?? 40) + 6
        let pitchY = (items.first?.frame.height ?? 45) + 8
        columns = max(Int((grid.width / pitchX * 4).rounded()), 4)
        let ownRows = max(Int((height / pitchY * 4).rounded()), 4)
        let rowHeight = height / Double(ownRows)
        rows = ownRows + 2
        width = grid.width
        above = 2 * rowHeight
        self.height = height + above
        var map = [UInt8](repeating: Self.none, count: columns * rows)
        for row in 0..<rows {
            for column in 0..<columns {
                let x = (Double(column) + 0.5) / Double(columns) * grid.width
                let y = (Double(row) - 1.5) * rowHeight
                // Beside a short row the light goes on to the edge, but not over the middle of two halves. The first line
                // stays dark, so the light ends softly above the keys.
                let reach = row == 0 ? 0 : pitchX * 0.9
                var best = (key: Self.none, away: reach * reach)
                for (key, item) in items.enumerated() {
                    let f = item.frame
                    let dx = max(f.x - x, 0, x - f.x - f.width)
                    let dy = max(f.y - y, 0, y - f.y - f.height)
                    let away = dx * dx + dy * dy
                    if away < best.away { best = (UInt8(key), away) }
                }
                map[row * columns + column] = best.key
            }
        }
        keyOfDot = map
    }
}

/// A piece of light, drawn ahead of time: all its pictures, one under the other, in a single small image. The system shows
/// them one by one, so nothing runs while they play.
///
/// Each picture has a copy of its first and last line above and below it, so stretching one never mixes in the next.
public struct LightSheet: Sendable {
    public let columns: Int
    /// The height of one picture, without the two extra lines.
    public let rows: Int
    public let frames: Int
    public let framesPerSecond: Double
    /// Red, green, blue and alpha, a byte each, multiplied by alpha.
    public let pixels: [UInt8]

    public var duration: Double { Double(frames) / framesPerSecond }
    public var pixelHeight: Int { frames * (rows + 2) }

    /// The part of the image that holds one picture, from 0 to 1.
    public func rect(of frame: Int) -> Rect {
        let height = Double(pixelHeight)
        return Rect(
            x: 0, y: (Double(frame * (rows + 2)) + 1) / height, width: 1, height: Double(rows) / height)
    }

    /// The light of these presses from `start` until the last one is gone. The final picture is empty.
    public init(_ field: LightField, _ map: LightMap, presses: [Press], from start: Double, framesPerSecond: Double? = nil) {
        let rate = framesPerSecond ?? (field.settings.press == .heat ? 20 : 60)
        let end = (presses.map(\.time).max() ?? start) + field.pressDuration
        let count = max(Int(((end - start) * rate).rounded(.up)), 1) + 1
        self.init(map, frames: count, framesPerSecond: rate, keys: field.keys.count) { frame, glow in
            if frame == count - 1 {
                for i in glow.indices { glow[i] = .zero }
            } else {
                field.presses(presses, at: start + Double(frame) / rate, into: &glow)
            }
        }
    }

    /// One turn of the background, which begins where it ends; a single picture when it stands still.
    public init(background field: LightField, _ map: LightMap, framesPerSecond rate: Double = 30) {
        let count = max(Int((field.loop * rate).rounded()), 1)
        self.init(map, frames: count, framesPerSecond: rate, keys: field.keys.count) { frame, glow in
            field.background(at: Double(frame) / Double(count) * field.loop, into: &glow)
        }
    }

    private init(
        _ map: LightMap, frames: Int, framesPerSecond: Double, keys: Int, light: (Int, inout [Glow]) -> Void
    ) {
        columns = map.columns
        rows = map.rows
        self.frames = frames
        self.framesPerSecond = framesPerSecond
        let (columns, rows) = (map.columns, map.rows)
        let line = columns * 4
        var glow = [Glow](repeating: .zero, count: keys)
        var colors = [UInt32](repeating: 0, count: 256)
        // The line above the keys is dimmer, on the way to the dark one.
        var dimmed = colors
        pixels = [UInt8](unsafeUninitializedCapacity: frames * (rows + 2) * line) { bytes, used in
            bytes.withMemoryRebound(to: UInt32.self) { dots in
                for frame in 0..<frames {
                    light(frame, &glow)
                    for key in 0..<min(keys, 255) {
                        colors[key] = Self.packed(glow[key])
                        dimmed[key] = Self.packed(glow[key] * 0.35)
                    }
                    let base = frame * (rows + 2) * columns
                    for row in 0..<rows {
                        let from = row * columns
                        let to = base + (row + 1) * columns
                        if row == 1 {
                            for column in 0..<columns { dots[to + column] = dimmed[Int(map.keyOfDot[from + column])] }
                        } else {
                            for column in 0..<columns { dots[to + column] = colors[Int(map.keyOfDot[from + column])] }
                        }
                    }
                    for column in 0..<columns {
                        dots[base + column] = dots[base + columns + column]
                        dots[base + (rows + 1) * columns + column] = dots[base + rows * columns + column]
                    }
                }
            }
            used = frames * (rows + 2) * line
        }
    }

    private static func packed(_ glow: Glow) -> UInt32 {
        let scaled = (glow * 255 + 0.5).clamped(lowerBound: .zero, upperBound: Glow(repeating: 255))
        return UInt32(scaled.x) | UInt32(scaled.y) << 8 | UInt32(scaled.z) << 16 | UInt32(scaled.w) << 24
    }
}
