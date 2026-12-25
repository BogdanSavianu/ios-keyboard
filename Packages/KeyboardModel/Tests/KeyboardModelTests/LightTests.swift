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

    /// Ring, measured on the reference at 60 pictures a second: a band that runs outward, slowing a little, dark behind it, and
    /// fainter with every key until nothing is left.
    @Test func theRingRunsOutwardAndFadesAsItGoes() {
        let field = Self.field { $0.press = .ring }
        let g = Self.place("g")
        let row = ["h", "j", "k", "l"].map(Self.place)
        let press = [Press(key: g, time: 0, phase: 0)]
        let times = Array(stride(from: 0, to: 0.9, by: 1.0 / 240))
        let peaks = row.map { key in times.max { light(field, press, at: $0)[key].w < light(field, press, at: $1)[key].w }! }
        // From the first picture, as in the reference.
        #expect(peaks[0] > 0.065 && peaks[0] < 0.105)
        #expect(peaks[1] > 0.14 && peaks[1] < 0.185)
        #expect(peaks[3] > 0.3 && peaks[3] < 0.36)
        #expect(peaks[1] - peaks[0] < peaks[3] - peaks[2])
        // In the reference two keys out have half the light of the first, three keys a third, four a fifth.
        let tops = zip(row, peaks).map { light(field, press, at: $1)[$0].w }
        for (top, wanted) in zip(tops, [1, 0.6, 0.35, 0.2] as [Float]) { #expect(abs(top / tops[0] - wanted) < 0.12) }
        // The keys it has passed are dark.
        #expect(light(field, press, at: peaks[1])[row[0]].w < tops[1] * 0.35)
        #expect(light(field, press, at: peaks[3])[row[0]].w < 0.02)
        #expect(light(field, press, at: 0.65).enumerated().allSatisfy { $0.offset == g || $0.element.w < 0.08 })
    }

    /// A phone that needs longer to show the first picture still shows the ring from its beginning, at any speed.
    @Test(arguments: [0.0, 1]) func theRingBeginsWithItsFirstPicture(speed: Double) {
        let field = Self.field { ($0.press, $0.speed) = (.ring, speed) }
        let at = Press(key: Self.place("g"), time: 0, phase: 0)
        var late = at
        late.seen = 0.05
        for age in stride(from: 0, to: 0.3, by: 0.01) { #expect(light(field, [late], at: 0.05 + age)[Self.place("h")] == light(field, [at], at: age)[Self.place("h")]) }
    }

    /// What makes the ring flow: every key goes through the same colors while the band is over it, near and far.
    @Test func theRingsColorsRunThroughEveryKey() {
        let field = Self.field { $0.press = .ring }
        let press = [Press(key: Self.place("g"), time: 0, phase: 0)]
        func colors(_ name: String) -> [SIMD3<Float>] {
            stride(from: 0, to: 0.9, by: 1.0 / 240).compactMap {
                let light = light(field, press, at: $0)[Self.place(name)]
                return light.w > 0.02 ? SIMD3(light.x, light.y, light.z) / light.w : nil
            }
        }
        let (near, far) = (colors("h"), colors("l"))
        for (one, other) in [(near.first!, far.first!), (near.last!, far.last!)] {
            for part in 0..<3 { #expect(abs(one[part] - other[part]) < 0.35) }
        }
        for all in [near, far] {
            // Red first, green on the way, blue at the end.
            #expect(all.first!.x > 0.8 && all.first!.z < 0.5)
            #expect(all.contains { $0.y > 0.8 && $0.x < 0.5 })
            #expect(all.last!.z > 0.8 && all.last!.x < 0.5)
        }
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
                // The ring's colors run through each key, as fast as in the reference: there only how much light there is may not jump.
                let (up, down) = (next[key] - last[key], last[key] - next[key])
                let (rises, falls) = effect == .ring ? (up.w, down.w) : (up.max(), down.max())
                #expect(rises < 0.36 && falls < 0.2, "\(effect) key \(key) at \(step)")
                #expect(up.max() < 0.45 && down.max() < 0.45, "\(effect) color of \(key) at \(step)")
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
        let glow = light(field, [Press(key: Self.place("space"), time: 0, phase: 0)], at: 0.105)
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
                    var worst = 100.0
                    for (isRing, palette) in [false, true].flatMap({ ring in Palette.allCases.map { (ring, $0) } }) {
                        let shine = Look.shine(material, isDark: isDark, isColored: !isLetter, isRing: isRing)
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
