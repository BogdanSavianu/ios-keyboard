import Foundation
import KeyboardCore
import Testing

@testable import KeyboardModel

struct LightTests {
    static let grid = Board.plain(Field()).grid

    private static func field(_ change: (inout LightSettings) -> Void = { _ in }) -> LightField {
        var settings = LightSettings()
        settings.strength = 1
        change(&settings)
        return LightField(settings, on: grid)
    }

    private static func place(_ name: String) -> Int {
        grid.rows.flatMap { $0 }.firstIndex { Theme.name(of: $0.key) == name }!
    }

    private func light(_ field: LightField, _ presses: [Press], at time: Double) -> [Glow] {
        var glow = [Glow](repeating: .zero, count: field.keys.count)
        field.presses(presses, at: time, into: &glow)
        return glow
    }

    @Test(arguments: PressEffect.allCases.filter { $0 != .off })
    func thePressedKeyIsLitInTheFirstPicture(_ effect: PressEffect) {
        let field = Self.field { $0.press = effect }
        let g = Self.place("g")
        let glow = light(field, [Press(key: g, time: 5, phase: 0.3)], at: 5)
        #expect(glow[g].w > 0.6)
        let end = light(field, [Press(key: g, time: 5, phase: 0.3)], at: 5 + field.pressDuration)
        #expect(end.allSatisfy { $0 == .zero })
    }

    @Test func theRingRunsOutwardAndIsGoneInHalfASecond() {
        let field = Self.field()
        let (g, h, j, l) = (Self.place("g"), Self.place("h"), Self.place("j"), Self.place("l"))
        let press = [Press(key: g, time: 0, phase: 0)]
        func peak(_ key: Int) -> Double {
            stride(from: 0, to: 0.7, by: 1.0 / 120).max { light(field, press, at: $0)[key].w < light(field, press, at: $1)[key].w }!
        }
        #expect(peak(h) > 0.02 && peak(h) < 0.09)
        #expect(peak(j) > peak(h))
        #expect(peak(l) > peak(j))
        let late = light(field, press, at: 0.5)
        #expect(late.enumerated().allSatisfy { $0.offset == g || $0.element.w < 0.08 })
        #expect(light(field, press, at: 0.25)[g].w > light(field, press, at: 0.25)[h].w)
    }

    @Test func pressesAddUp() {
        let field = Self.field()
        let (f, h, g) = (Self.place("f"), Self.place("h"), Self.place("g"))
        let one = light(field, [Press(key: f, time: 0, phase: 0)], at: 0.08)[g].w
        let both = light(field, [Press(key: f, time: 0, phase: 0), Press(key: h, time: 0, phase: 0.5)], at: 0.08)[g].w
        #expect(both > one)
        #expect(both <= 1)
    }

    @Test func spaceLightsTheRowAboveOverItsWholeWidth() {
        let field = Self.field()
        let glow = light(field, [Press(key: Self.place("space"), time: 0, phase: 0)], at: 0.09)
        for letter in ["c", "v", "b", "n"] { #expect(glow[Self.place(letter)].w > 0.3, "\(letter)") }
    }

    @Test(arguments: BackgroundEffect.allCases)
    func theBackgroundBeginsWhereItEnds(_ effect: BackgroundEffect) {
        let field = Self.field { $0.background = effect }
        var (first, last) = ([Glow](repeating: .zero, count: field.keys.count), [Glow](repeating: .zero, count: field.keys.count))
        field.background(at: 0, into: &first)
        field.background(at: field.loop, into: &last)
        for (a, b) in zip(first, last) { #expect((a - b).max() < 0.02) }
        #expect((field.loop > 0) == effect.moves)
        guard effect != .off else { return }
        var seen = [Glow](repeating: .zero, count: field.keys.count)
        for step in 0..<200 {
            field.background(at: field.loop * Double(step) / 200, into: &last)
            for i in seen.indices { seen[i] = pointwiseMax(seen[i], last[i]) }
        }
        #expect(seen.allSatisfy { $0.w > 0.15 }, "a key that never lights")
        #expect(seen.allSatisfy { $0.w < 0.4 }, "too bright for something that never stops")
    }

    /// The letters must be readable at the brightest moment of any color, 4.5 to 1. The colored keys carry large signs, 3 to 1.
    @Test(arguments: Settings.Material.allCases) func lettersStayReadableInEveryLight(_ material: Settings.Material) {
        for isDark in [false, true] {
            for colorful in [false, true] {
                let theme = Theme.standard(dark: isDark, colorful: colorful, material: material)
                // Nothing is printed on space.
                for (name, colors) in [("letters", theme.letters), ("sides", theme.sides)] + theme.keys.filter({ $0.key != "space" }).map({ ($0, $1) }) {
                    let isLetter = name == "letters" || name == "sides"
                    let opacity = Look.opacity(material, isDark: isDark, isColored: !isLetter)
                    var worst = 100.0
                    for palette in Palette.allCases {
                        for stop in palette.stops(custom: Tint(0x7A5CFF)) + [.white, .black] {
                            for amount in [0, 0.25, 0.5, 0.75, 1] {
                                let seen = Look.seen(colors, on: theme.board, opacity: opacity, light: stop, amount: amount * Look.brightest(material))
                                worst = min(worst, seen.cap.contrast(with: seen.legend))
                            }
                        }
                    }
                    let needed = isLetter ? 4.5 : 3
                    #expect(worst >= needed, "\(isDark ? "dark" : "light") \(name) \(material) \(worst)")
                }
            }
        }
    }

    @Test func everyPictureOfASheetHasItsOwnLines() {
        let map = LightMap(Self.grid, height: 230)
        #expect(map.above > 20 && map.above < 40)
        let field = Self.field()
        let sheet = LightSheet(field, map, presses: [Press(key: Self.place("g"), time: 0, phase: 0)], from: 0)
        #expect(sheet.pixels.count == sheet.columns * 4 * sheet.pixelHeight)
        #expect(sheet.frames > 30 && sheet.frames < 60)
        let line = sheet.columns * 4
        let last = sheet.pixels.suffix((sheet.rows + 2) * line)
        #expect(last.allSatisfy { $0 == 0 })
        #expect(sheet.pixels.prefix((sheet.rows + 2) * line).contains { $0 > 100 })
        #expect(sheet.pixelHeight < 4096)
        for effect in BackgroundEffect.allCases {
            for speed in [0.0, 0.5, 1] {
                let background = LightSheet(background: Self.field { ($0.background, $0.speed) = (effect, speed) }, map, framesPerSecond: 15)
                #expect(background.pixelHeight < 16_384, "\(effect) \(background.pixelHeight)")
            }
        }
    }

    /// The work a press adds on the main thread: six rings at once, more than eight letters a second ever give, and for
    /// heat the forty presses it remembers.
    @Test func drawingTheLightOfAPressIsQuick() {
        for effect in PressEffect.allCases {
            let map = LightMap(Self.grid, height: 230)
            let field = Self.field { $0.press = effect }
            let presses = (0..<(effect == .heat ? 40 : 6)).map { Press(key: 5 + $0 * 4 % 24, time: Double($0) * 0.1, phase: 0) }
            var times: [Double] = []
            for _ in 0..<200 {
                let start = ContinuousClock.now
                let sheet = LightSheet(field, map, presses: presses, from: presses.last!.time)
                times.append((ContinuousClock.now - start) / .milliseconds(1))
                #expect(sheet.frames > 1)
            }
            times.sort()
            print("MEASURED light of a press, \(effect.rawValue), on the Mac: half under \(String(format: "%.2f", times[100])) ms, 95 % under \(String(format: "%.2f", times[190])) ms")
            #expect(times[100] < 3)
        }
    }
}
