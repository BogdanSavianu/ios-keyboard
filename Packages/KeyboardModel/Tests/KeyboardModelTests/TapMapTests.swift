import Foundation
@testable import KeyboardCore
import Testing

@testable import KeyboardModel

extension TapMap {
    /// Every one there is, the most used first.
    fileprivate static func all(_ touches: TouchModel) -> [TapMap] { places(touches).compactMap { TapMap(touches, at: $0) } }
}

/// What the app shows of the taps, and what the borders may never do.
struct TapMapTests {
    /// Taps on every letter, each off by this much of a key.
    private func touches(_ posture: Posture = .folded, off: (String) -> (x: Double, y: Double), times: Int = 40) throws -> (TouchModel, KeyGrid) {
        let board = Board.plain(Field(), Place(width: posture.usualWidth, isShort: posture == .foldedTurned))
        #expect(board.posture == posture)
        var touches = TouchModel()
        var random = SplitMix(3)
        for _ in 0..<times {
            for item in board.grid.rows.joined() {
                guard let label = item.key.label else { continue }
                let (cell, off) = (board.grid.cell(of: item.frame), off(label))
                let at = (
                    x: cell.midX + (off.x + Double.random(in: -0.08...0.08, using: &random)) * cell.width,
                    y: cell.midY + (off.y + Double.random(in: -0.08...0.08, using: &random)) * cell.height
                )
                touches.learn([TapSample(tap: Tap(x: at.x, y: at.y, key: label), intended: label)], on: board.grid)
            }
        }
        return (touches, board.grid)
    }

    @Test(arguments: Posture.allCases) func theMapIsOfTheKeysThatWereTapped(posture: Posture) throws {
        let (touches, grid) = try touches(posture, off: { _ in (0, 0) }, times: 3)
        let maps = TapMap.all(touches)
        let map = try #require(maps.first)
        #expect(maps.count == 1 && map.posture == posture)
        #expect(map.grid.rows.map { $0.map(\.frame) } == grid.rows.map { $0.map(\.frame) })
        #expect(map.taps.count == map.hits.taps && map.hits.drawn == map.hits.taps && map.hits.learned == map.hits.taps)
        // Tapped in the middle, the borders run between the keys and through none of their middles.
        #expect(map.borders.count > 100)
        for (from, to) in map.borders {
            for point in [from, to] {
                #expect(!grid.rows.joined().contains { abs(point.x - $0.frame.midX) < $0.frame.width * 0.25 && abs(point.y - $0.frame.midY) < $0.frame.height * 0.25 })
            }
        }
    }

    @Test func aBorderGoesWhereTheTapsAre() throws {
        let (touches, grid) = try touches(off: { $0 == "m" ? (-0.5, 0) : (0, 0) })
        let (n, m) = (try #require(grid.frame(of: "n")), try #require(grid.frame(of: "m")))
        let map = KeyMap(touches, on: grid)
        func key(_ x: Double) -> String? { map.key(atX: x, y: m.midY, in: grid).flatMap { grid.rows[$0.row][$0.key].key.label } }
        // A little to the left of m's edge is m now, and was n.
        let between = m.x - 8
        #expect(grid.key(atX: between, y: m.midY)?.label == "n" && key(between) == "m")
        #expect(key(n.midX) == "n")
        let hits = touches.hits(on: grid)
        #expect(hits.learned > hits.drawn)
        let border = try #require(TapMap.all(touches).first).borders.flatMap { [$0.from, $0.to] }
            .filter { abs($0.y - m.midY) < 4 && $0.x > n.midX && $0.x < m.midX }
        #expect(!border.isEmpty && border.allSatisfy { $0.x < between })
    }

    /// What the app fills in: a neighbor reaches over the edge of a key only where the taps pulled its border.
    @Test func aNeighborReachesOverAKeyOnlyWhereItWasTapped() throws {
        let map = try #require(TapMap.all(try touches(off: { $0 == "m" ? (-0.55, 0) : (0, 0) }).0).first)
        let keys = map.grid.rows.joined().map(\.key.label)
        let (n, m, q) = (try #require(keys.firstIndex(of: "n")), try #require(keys.firstIndex(of: "m")), try #require(keys.firstIndex(of: "q")))
        #expect(map.growth(of: m) > 0.05 && map.growth(of: n) < -0.05 && abs(map.growth(of: q)) < 0.08)
        let taken = zip(map.overlaps, map.areas.owners).enumerated().filter(\.element.0)
        #expect(!taken.isEmpty && taken.contains { $0.element.1 == m })
        let frame = Array(map.grid.rows.joined())[n].frame
        // Nearly all of it is n's, some of it that of the keys above.
        let ofN = taken.filter { place, value in
            let (x, y) = ((Double(place % map.areas.columns) + 0.5) * map.areas.step, (Double(place / map.areas.columns) + 0.5) * map.areas.step)
            return value.1 == m && x > frame.x && x < frame.x + frame.width && y > frame.y && y < frame.y + frame.height
        }
        #expect(ofN.count > 40 && Double(ofN.count) > 0.8 * Double(taken.count { $0.element.1 == m }))
        // Nobody who taps in the middle has any of it.
        let even = try #require(TapMap.all(try touches(off: { _ in (0, 0) }).0).first)
        #expect(Double(even.overlaps.count { $0 }) < Double(even.overlaps.count) * 0.01)
    }

    /// The keyboard gives the lower edge of an action key to the letters under it. The map has to show the same.
    @Test func theMapAsksWhatARealTapAsks() throws {
        var settings = plain
        settings.showsTools = true
        let board = Board.plain(Field(), settings: settings)
        let q = try #require(board.grid.frame(of: "q"))
        var touches = TouchModel()
        for _ in 0..<5 { touches.learn([TapSample(tap: Tap(x: q.midX, y: q.midY, key: "q"), intended: "q")], on: board.grid) }
        let place = try #require(TapMap.places(touches).first)
        let map = try #require(TapMap(touches, at: place, settings: settings))
        #expect(map.grid.rows.map { $0.map(\.frame) } == board.grid.rows.map { $0.map(\.frame) })
        let before = board.grid.rows.indices.map { board.grid.rows[..<$0].reduce(0) { $0 + $1.count } }
        board.engine.keyMap = KeyMap(touches, on: board.grid)
        var (checked, wrong) = (0, 0)
        for (place, owner) in map.areas.owners.enumerated() {
            let (x, y) = ((Double(place % map.areas.columns) + 0.5) * map.areas.step, (Double(place / map.areas.columns) + 0.5) * map.areas.step)
            checked += 1
            if board.key(atX: x, y: y).map({ before[$0.row] + $0.key }) ?? -1 != owner { wrong += 1 }
        }
        #expect(checked > 10_000 && wrong == 0)
        let tool = board.grid.rows[0][0].frame
        #expect(map.areas.owners[Int((tool.y + tool.height * 0.95) / map.areas.step) * map.areas.columns + Int(tool.midX / map.areas.step)] >= board.grid.rows[0].count)
    }

    @Test func wordsAreForgottenWithoutTheTaps() throws {
        var memory = TypingMemory()
        memory.touches = try touches(off: { _ in (0.1, 0) }, times: 3).0
        let touches = memory.touches
        memory.record("casa", after: nil)
        memory.keep("Fjord")
        #expect(!memory.learnedWords.isEmpty)
        memory.forget(TypingMemory.words)
        #expect(memory.learnedWords.isEmpty && memory.kept.isEmpty && memory.touches == touches)
    }

    /// However somebody taps, no key can become impossible to hit.
    @Test(arguments: [(0.7, 0.0), (-0.7, 0.2), (0.0, 0.8), (0.9, -0.9)]) func theMiddleOfAKeyIsAlwaysThatKey(x: Double, y: Double) throws {
        let (touches, grid) = try touches(off: { _ in (x, y) })
        let map = KeyMap(touches, on: grid)
        for item in grid.rows.joined() {
            for (dx, dy) in [(0.0, 0.0), (0.24, 0.24), (-0.24, 0.24), (0.24, -0.24), (-0.24, -0.24)] {
                let at = try #require(map.key(atX: item.frame.midX + dx * item.frame.width, y: item.frame.midY + dy * item.frame.height, in: grid))
                #expect(grid.rows[at.row][at.key].frame == item.frame)
            }
        }
    }

    @Test func eachWayOfHoldingThePhoneIsForgottenAlone() throws {
        var memory = TypingMemory()
        memory.touches = try touches(.folded, off: { _ in (0.1, 0) }).0
        let open = Board.plain(Field(), Place(width: Posture.open.usualWidth, isShort: false)).grid
        let a = try #require(open.frame(of: "a"))
        memory.touches.learn([TapSample(tap: Tap(x: a.midX, y: a.midY, key: "a"), intended: "a")], on: open)
        memory.record("casa", after: nil)
        #expect(TapMap.all(memory.touches).map(\.posture) == [.folded, .open])
        memory.forget(TypingMemory.taps("folded-letters"))
        #expect(TapMap.all(memory.touches).map(\.posture) == [.open])
        #expect(memory.touches.hits(on: open).taps == 1 && memory.count(of: "casa") == 1)
    }

    @Test func theHeatIsWhereTheTapsWere() throws {
        let (touches, grid) = try touches(off: { _ in (0, 0) }, times: 3)
        let map = try #require(TapMap.all(touches).first)
        let heat = map.heat(step: 2)
        #expect(heat.values.count == heat.columns * heat.rows && heat.values.max() == 1 && heat.values.min()! >= 0)
        let q = try #require(grid.frame(of: "q"))
        func value(_ x: Double, _ y: Double) -> Double { heat.values[Int(y / 2) * heat.columns + Int(x / 2)] }
        #expect(value(q.midX, q.midY) > 0.3 && value(q.x + q.width + 2, q.midY) < 0.1)
    }

    /// A finger that slid lifts anywhere, and with narrower margins an old tap can lie beside the keys.
    @Test(arguments: [(0.0, 1.4), (0.0, -1.4), (1.4, 0.0), (-1.4, 0.0), (1.4, 1.4)]) func tapsOutsideTheKeysAreNoTrouble(x: Double, y: Double) throws {
        let (touches, _) = try touches(off: { _ in (x, y) }, times: 3)
        let map = try #require(TapMap.all(touches).first)
        #expect(map.taps.contains { !(0...map.grid.width).contains($0.x) || !(0...map.metrics.keysHeight).contains($0.y) })
        #expect(map.heat().values.allSatisfy { (0...1).contains($0) })
        #expect(map.borders.allSatisfy { $0.from.x.isFinite && $0.to.y.isFinite })
    }

    /// What was saved before it counted.
    @Test func olderTapsCanStillBeRead() throws {
        let (touches, grid) = try touches(off: { _ in (0, 0) }, times: 2)
        var saved = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(touches)) as? [String: Any])
        #expect(saved.removeValue(forKey: "hits") != nil)
        let read = try JSONDecoder().decode(TouchModel.self, from: JSONSerialization.data(withJSONObject: saved))
        #expect(read.taps(for: "a", on: grid) == 2 && read.hits(on: grid).taps == 0)
        let map = try #require(TapMap.all(read).first)
        #expect(map.learned > 0 && map.hits.taps == 0)
    }

    /// With another row above the letters thumbs aim another way: what is learned with one arrangement moves nothing in the others, and
    /// a new one begins with what is known already.
    @Test func eachArrangementOfRowsLearnsAlone() throws {
        func grid(_ rows: UpperRows) -> KeyGrid {
            var settings = plain
            (settings.showsTools, settings.showsNumberRow) = (rows.contains(.tools), rows.contains(.numbers))
            return Board.plain(Field(), settings: settings).grid
        }
        func learn(_ touches: inout TouchModel, on grid: KeyGrid, off: Double) {
            let e = grid.cell(of: grid.frame(of: "e")!)
            for _ in 0..<60 {
                touches.learn([TapSample(tap: Tap(x: e.midX, y: e.midY + off * e.height, key: "e"), intended: "e")], on: grid)
            }
        }
        func aim(_ touches: TouchModel, on grid: KeyGrid) -> Double {
            touches.center(of: "e", on: grid).y
        }
        let (alone, numbers, both) = (grid([]), grid(.numbers), grid([.tools, .numbers]))
        #expect(Set([alone, numbers, both].map(\.signature)).count == 3)
        var touches = TouchModel()
        learn(&touches, on: alone, off: 0.3)
        #expect(abs(aim(touches, on: alone) - 0.3) < 0.03)
        // It begins there.
        #expect(abs(aim(touches, on: numbers) - 0.3) < 0.05)
        learn(&touches, on: numbers, off: -0.2)
        #expect(aim(touches, on: numbers) < -0.12)
        #expect(abs(aim(touches, on: alone) - 0.3) < 0.03)
        #expect(TapMap.all(touches).map(\.rows) == [.numbers, []])
        // Forgotten, it doesn't come back from another one, also after it was saved.
        touches.forget(numbers.signature)
        touches = try JSONDecoder().decode(TouchModel.self, from: JSONEncoder().encode(touches)).finite()
        #expect(aim(touches, on: numbers) == 0)
        #expect(abs(aim(touches, on: alone) - 0.3) < 0.03)
        #expect(TapMap.all(touches).map(\.rows) == [[]])
    }
}
