import Foundation
import KeyboardCore

/// Where somebody taps on one layout, and where the borders between its keys went for it: what the app shows.
public struct TapMap: Sendable {
    public struct Point: Hashable, Sendable {
        public var x, y: Double
    }

    public let posture: Posture
    public let isSplit: Bool
    public let rows: UpperRows
    public let grid: KeyGrid
    public let metrics: Metrics
    /// How many taps were learned.
    public let learned: Int
    /// How many of those counted hit the key they were meant for. Counting began later than learning.
    public let hits: TouchModel.Hits
    /// The last taps for each key.
    public let taps: [Point]
    /// Pieces of line, each from one point to another.
    public let borders: [(from: Point, to: Point)]
    /// Which key is meant all over the keyboard.
    public let areas: Areas

    /// The place of a key among all of them, row after row, for each point of a lattice. -1 where there is none.
    public struct Areas: Sendable {
        public let columns, rows: Int
        public let step: Double
        public let owners: [Int]

        /// - Returns: the points that belong to this key.
        public func points(of key: Int) -> Int { owners.count { $0 == key } }
    }

    public var signature: String { grid.signature }

    /// - Returns: nil where nothing was typed yet.
    public init?(_ touches: TouchModel, _ posture: Posture, split: Bool, rows: UpperRows = [], settings: Settings = Settings(), showsGlobe: Bool = true) {
        let width = posture.usualWidth
        // The row may have been taken away since.
        let tools = rows.contains(.tools) ? (settings.tools.isEmpty ? KeyTool.usual : settings.tools) : []
        let request = KeyLayoutRequest(
            layer: .letters, kind: .text, showsGlobe: showsGlobe, isSplit: split, tools: tools, hasNumberRow: rows.contains(.numbers),
            hasNumbersOnLetters: settings.showsNumbersOnLetters)
        let metrics = Metrics(posture, split: split, spacing: settings.spacing, width: width, shortRows: request.shortRows)
        let grid = KeyGrid(
            KeyLayouts.layout(request), width: width, metrics: metrics.grid(), signature: Board.signature(posture, split: split, rows: rows))
        let taps = touches.recent(on: grid)
        guard !taps.isEmpty else { return nil }
        (self.posture, isSplit, self.rows, self.grid, self.metrics) = (posture, split, rows, grid, metrics)
        self.taps = taps.map { Point(x: $0.x, y: $0.y) }
        hits = touches.hits(on: grid)
        learned = touches.signatures.first { $0.signature == grid.signature }?.taps ?? 0
        let map = KeyMap(touches, on: grid)
        borders = Self.borders(of: map, on: grid, height: metrics.keysHeight)
        areas = Self.areas(of: map, on: grid, height: metrics.keysHeight)
        drawn = Self.areas(of: KeyMap(TouchModel(), on: grid), on: grid, height: metrics.keysHeight)
    }

    /// The same before anything was learned.
    private let drawn: Areas

    /// How much more room a key has than before anything was learned: 0.1 for a tenth more.
    public func growth(of key: Int) -> Double {
        let before = drawn.points(of: key)
        return before > 0 ? Double(areas.points(of: key)) / Double(before) - 1 : 0
    }

    /// For each point of the lattice, whether a tap there means another key than the one that is seen there.
    public var overlaps: [Bool] {
        var overlaps = [Bool](repeating: false, count: areas.owners.count)
        for (place, item) in grid.rows.joined().enumerated() {
            let frame = item.frame
            for row in 0..<areas.rows {
                let y = (Double(row) + 0.5) * areas.step
                guard y > frame.y, y < frame.y + frame.height else { continue }
                for column in 0..<areas.columns {
                    let x = (Double(column) + 0.5) * areas.step
                    guard x > frame.x, x < frame.x + frame.width else { continue }
                    let owner = areas.owners[row * areas.columns + column]
                    if owner != place, owner >= 0 { overlaps[row * areas.columns + column] = true }
                }
            }
        }
        return overlaps
    }

    static func areas(of map: KeyMap, on grid: KeyGrid, height: Double, step: Double = 1.5) -> Areas {
        let (columns, rows) = (Int(grid.width / step), Int(height / step))
        let before = grid.rows.indices.map { grid.rows[..<$0].reduce(0) { $0 + $1.count } }
        let owners = (0..<rows * columns).map { place in
            map.key(atX: (Double(place % columns) + 0.5) * step, y: (Double(place / columns) + 0.5) * step, in: grid).map { before[$0.row] + $0.key } ?? -1
        }
        return Areas(columns: columns, rows: rows, step: step, owners: owners)
    }

    /// One for each way the phone was held while typing, and for each arrangement of rows, the most used first.
    public static func all(_ touches: TouchModel, settings: Settings = Settings(), showsGlobe: Bool = true) -> [TapMap] {
        let used = Set(touches.signatures.map(\.signature))
        var maps: [TapMap] = []
        for posture in Posture.allCases {
            for split in [false, true] {
                for rows in UpperRows.all where used.contains(Board.signature(posture, split: split, rows: rows)) {
                    TapMap(touches, posture, split: split, rows: rows, settings: settings, showsGlobe: showsGlobe).map { maps.append($0) }
                }
            }
        }
        return maps.sorted { $0.learned > $1.learned }
    }

    /// Asks which key each point of a lattice means and goes between those that differ, as close as a sixteenth of a point.
    static func borders(of map: KeyMap, on grid: KeyGrid, height: Double, step: Double = 4) -> [(from: Point, to: Point)] {
        // Within a point of the edge another key may answer, which no finger will ever find.
        func key(_ point: Point) -> Int {
            map.key(atX: min(max(point.x, 1), grid.width - 1), y: point.y, in: grid).map { $0.row * 100 + $0.key } ?? -1
        }
        let (columns, rows) = (Int((grid.width / step).rounded(.up)), Int((height / step).rounded(.up)))
        func at(_ column: Int, _ row: Int) -> Point { Point(x: min(Double(column) * step, grid.width), y: min(Double(row) * step, height)) }
        let keys = (0...rows).map { row in (0...columns).map { key(at($0, row)) } }
        func crossing(_ a: Point, _ b: Point, from: Int) -> Point {
            var (a, b) = (a, b)
            for _ in 0..<6 {
                let middle = Point(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
                if key(middle) == from { a = middle } else { b = middle }
            }
            return Point(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
        }
        var lines: [(from: Point, to: Point)] = []
        for row in 0..<rows {
            for column in 0..<columns {
                let corners = [(column, row), (column + 1, row), (column + 1, row + 1), (column, row + 1)]
                let crossings = corners.indices.compactMap { corner -> Point? in
                    let (a, b) = (corners[corner], corners[(corner + 1) % 4])
                    let (from, to) = (keys[a.1][a.0], keys[b.1][b.0])
                    return from == to ? nil : crossing(at(a.0, a.1), at(b.0, b.1), from: from)
                }
                if crossings.count == 2 { lines.append((crossings[0], crossings[1])) }
                guard crossings.count > 2 else { continue }
                // Three keys or more meet here.
                let middle = Point(
                    x: crossings.map(\.x).reduce(0, +) / Double(crossings.count), y: crossings.map(\.y).reduce(0, +) / Double(crossings.count))
                lines += crossings.map { ($0, middle) }
            }
        }
        return lines
    }

    /// How close together the taps are around each point, from 0 to 1, row after row.
    public func heat(step: Double = 2, blur: Double = 6) -> (columns: Int, rows: Int, values: [Double]) {
        let (columns, rows) = (Int(grid.width / step), Int(metrics.keysHeight / step))
        var values = [Double](repeating: 0, count: columns * rows)
        let reach = Int(blur * 3 / step)
        for tap in taps {
            let (column, row) = (Int(tap.x / step), Int(tap.y / step))
            // A finger that slid may lift outside the keys, and with narrower margins an old tap can lie there.
            for y in (row - reach...row + reach) where (0..<rows).contains(y) {
                for x in (column - reach...column + reach) where (0..<columns).contains(x) {
                    let (dx, dy) = ((Double(x) + 0.5) * step - tap.x, (Double(y) + 0.5) * step - tap.y)
                    values[y * columns + x] += exp(-(dx * dx + dy * dy) / (2 * blur * blur))
                }
            }
        }
        let most = values.max() ?? 0
        return (columns, rows, most > 0 ? values.map { $0 / most } : values)
    }
}
