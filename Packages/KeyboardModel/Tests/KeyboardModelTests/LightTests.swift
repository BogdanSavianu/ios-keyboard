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
        #expect(peak(h) > 0.06 && peak(h) < 0.13)
        #expect(peak(j) > peak(h))
        #expect(peak(l) > peak(j))
        let late = light(field, press, at: 0.5)
        #expect(late.enumerated().allSatisfy { $0.offset == g || $0.element.w < 0.08 })
        #expect(light(field, press, at: 0.25)[g].w > light(field, press, at: 0.25)[h].w)
        // Behind the ring it is dark again before the ring has gone.
        let far = light(field, press, at: peak(l))
        #expect(far[h].w < far[l].w * 0.75)
    }

    /// Nothing jumps from one picture to the next, 120 a second, but the key under the finger, which is lit at once.
    @Test(arguments: PressEffect.allCases.filter { $0 != .off }) func theLightNeverJumps(_ effect: PressEffect) {
        let field = Self.field { $0.press = effect }
        let g = Self.place("g")
        let press = [Press(key: g, time: 0, phase: 0.4)]
        var last = light(field, press, at: 0)
        for step in 1...Int(field.pressDuration * 120) + 2 {
            let next = light(field, press, at: Double(step) / 120)
            for key in next.indices where key != g || effect != .heat {
                #expect((next[key] - last[key]).max() < 0.36 && (last[key] - next[key]).max() < 0.2, "\(effect) key \(key) at \(step)")
            }
            last = next
        }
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
            for accents in [false, true] {
                let theme = Theme.standard(dark: isDark, accents: accents, material: material)
                // Nothing is printed on space.
                for (name, colors) in [("letters", theme.letters), ("sides", theme.sides)] + theme.keys.filter({ $0.key != "space" }).map({ ($0, $1) }) {
                    let isLetter = name == "letters" || name == "sides"
                    let shine = Look.shine(material, isDark: isDark, isColored: !isLetter)
                    var worst = 100.0
                    for palette in Palette.allCases {
                        for stop in palette.stops(custom: Tint(0x7A5CFF)) + [.white, .black] {
                            for amount in [0, 0.25, 0.5, 0.75, 1] {
                                let seen = Look.seen(colors, on: theme.board, opacity: Look.opacity(material), shine: shine, light: stop, amount: amount, isDark: isDark)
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

    /// The work of one picture on the light's own thread: eight rings at once, more than anybody's typing gives, and for heat
    /// the forty presses it remembers, over a moving background.
    @Test func oneMomentOfLightIsQuick() {
        for effect in PressEffect.allCases {
            let field = Self.field { ($0.press, $0.background) = (effect, .swirl) }
            let presses = (0..<(effect == .heat ? 40 : 8)).map { Press(key: 5 + $0 * 4 % 24, time: Double($0) * 0.02, phase: 0) }
            var times: [Double] = []
            var sum = Glow.zero
            for step in 0..<2000 {
                let start = ContinuousClock.now
                let glow = field.light(presses, at: 0.16 + Double(step % 60) / 120, background: Double(step) / 120)
                times.append((ContinuousClock.now - start) / .milliseconds(1))
                sum += glow[3]
            }
            times.sort()
            print("MEASURED one moment of light, \(effect.rawValue), on the Mac: half under \(String(format: "%.3f", times[1000])) ms, 95 % under \(String(format: "%.3f", times[1900])) ms")
            #expect(times[1000] < 0.5 && sum.w.isFinite)
        }
    }
}
