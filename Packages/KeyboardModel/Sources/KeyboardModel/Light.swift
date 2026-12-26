import Foundation
import KeyboardCore

/// Red, green and blue already multiplied by the fourth value, how much light there is.
public typealias Glow = SIMD4<Float>

/// Colors around a circle, looked up instead of computed.
struct ColorWheel: Sendable {
    private let colors: [SIMD3<Float>]

    init(_ stops: [Tint]) {
        let count = 256
        colors = (0..<count).map { place in
            let color = Self.color(at: Double(place) / Double(count), of: stops)
            return SIMD3(Float(color.red), Float(color.green), Float(color.blue))
        }
    }

    static func color(at phase: Double, of stops: [Tint]) -> Tint {
        let at = (phase - phase.rounded(.down)) * Double(stops.count)
        let (first, share) = (Int(at), at - at.rounded(.down))
        return stops[first % stops.count].mixed(with: stops[(first + 1) % stops.count], share)
    }

    subscript(phase: Double) -> SIMD3<Float> {
        let turn = phase - phase.rounded(.down)
        return colors[min(Int(turn * 256), 255)]
    }
}

/// A key as the light sees it. Lengths are in keys: about 50 points, the same across and down, so rings are round.
struct LightKey: Sendable {
    var x, y: Double
    /// How far the key goes on past a letter's width, to each side. A press on space comes from all of it.
    var half: Double
}

public struct Press: Hashable, Sendable {
    public var key: Int
    public var time: Double
    /// Where on the color wheel it starts. Each press starts elsewhere.
    public var phase: Double
    /// When its first picture was on the screen. How long after the touch that is depends on the phone, and an effect that begins
    /// fast would lose its beginning, so it is timed from here.
    public var seen: Double?

    public init(key: Int, time: Double, phase: Double) {
        (self.key, self.time, self.phase) = (key, time, phase)
    }
}

/// The light of a whole keyboard as one function: which key and when in, color out. Every effect is a few lines here,
/// and the same lines draw the keyboard, the preview in the app, and the pictures the tests look at.
public struct LightField: Sendable {
    public let settings: LightSettings
    let keys: [LightKey]
    /// Where the light is seen that comes through holes beside the keys.
    let lamps: [LightKey]
    /// How far each lamp is from each key: `reaches[key * lamps.count + lamp]`.
    private let reaches: [Float]
    let wheel: ColorWheel
    let size: (width: Double, height: Double)
    /// `distances[a * count + b]`, worked out once per layout.
    private let distances: [Float]
    /// The keys around each key that heat reaches, and how much of it.
    private let warmed: [[(key: Int, share: Double)]]
    public let count: Int

    /// - Parameter lamps: where there is light beside the keys, in points, seen from the first of them.
    public init(_ settings: LightSettings, on grid: KeyGrid, lamps: [(x: Double, y: Double)] = []) {
        self.settings = settings
        wheel = ColorWheel(settings.palette.stops(custom: settings.color))
        let items = grid.rows.flatMap { $0 }
        let letter = items.filter { $0.key.label != nil && $0.key.action != .space }.map(\.frame)
        let width = letter.map(\.width).min() ?? items.map(\.frame.width).min() ?? 1
        // The upper rows may be lower.
        let height = items.last?.frame.height ?? 1
        let unit = (width + height) / 2 + 7
        keys = items.map {
            LightKey(x: $0.frame.midX / unit, y: $0.frame.midY / unit, half: max($0.frame.width - width, 0) / 2 / unit)
        }
        let places = lamps.map { LightKey(x: $0.x / unit, y: $0.y / unit, half: 0) }
        self.lamps = places
        reaches = keys.flatMap { key in
            places.map { Float(hypot(max(abs(key.x - $0.x) - key.half, 0), key.y - $0.y)) }
        }
        size = (grid.width / unit, (items.map { $0.frame.y + $0.frame.height }.max() ?? 1) / unit)
        count = keys.count
        var distances = [Float](repeating: 0, count: keys.count * keys.count)
        for (a, one) in keys.enumerated() {
            for (b, other) in keys.enumerated() where a != b {
                let dx = max(abs(one.x - other.x) - one.half - other.half, 0)
                distances[a * keys.count + b] = Float((dx * dx + (one.y - other.y) * (one.y - other.y)).squareRoot())
            }
        }
        self.distances = distances
        let count = keys.count
        warmed = (0..<count).map { from in
            (0..<count).compactMap { key in
                let d = Double(distances[from * count + key])
                return d < 2.4 ? (key, exp(-d * d * 1.4) * 0.42) : nil
            }
        }
    }

    func distance(_ a: Int, _ b: Int) -> Double { Double(distances[a * count + b]) }

    /// How long a press is seen.
    public var pressDuration: Double {
        // Light flows on behind the holes after the keys are dark.
        max(keyDuration, lamps.isEmpty || !travels ? 0 : Self.flow / settings.pace)
    }

    private static let flow = 5.0

    /// Light that stays with its key doesn't run beside the keys either: that is also what those get who asked iOS for less motion.
    private var travels: Bool { ![.off, .key, .heat].contains(settings.press) }

    private var keyDuration: Double {
        let base: Double =
            switch settings.press {
            case .off: 0.45
            case .ripple: 1
            case .ring: 0.9
            case .burst: 0.8
            case .key: 1
            case .cross, .row: 0.9
            case .heat: 8
            }
        return settings.press == .heat ? base : base / settings.pace
    }

    /// How long the background takes to come back to where it started.
    public var loop: Double {
        let base: Double =
            switch settings.background {
            case .off, .solid, .gradient: 0
            case .wave: 5
            case .swirl: 6
            case .breathing: 12
            case .cycle: 14
            case .stars: 10
            case .rain: 6
            case .snake: 5
            }
        return base / settings.pace
    }

    /// All the light there is: that of the presses, and the background where they leave room for it.
    public func light(_ list: [Press], at time: Double, background moment: Double) -> [Glow] {
        var glow = [Glow](repeating: .zero, count: count)
        if !list.isEmpty { presses(list, at: time, into: &glow) }
        guard settings.background != .off, settings.strength > 0 else { return glow }
        var under = glow
        background(at: moment, into: &under)
        for key in glow.indices { glow[key] += under[key] * (1 - glow[key].w) }
        return glow
    }

    // MARK: Presses

    /// The light on every key from these presses at `time`.
    public func presses(_ presses: [Press], at time: Double, into glow: inout [Glow]) {
        for i in glow.indices { glow[i] = .zero }
        if settings.press == .heat { return heat(presses, at: time, into: &glow) }
        let times = presses.map(\.time)
        for press in presses where press.key < count {
            let age = (time - press.time) * settings.pace
            guard age >= 0, age < keyDuration * settings.pace else { continue }
            let shown = max(time - (press.seen ?? press.time), 0) * settings.pace
            // Once another key is pressed, this one's light around it steps aside quickly, so that fast typing stays calm
            // and the newest press is the one seen. The key itself keeps its light.
            let next = times.filter { $0 > press.time && $0 <= time }.min()
            let calm = next.map { exp(-(time - $0) * settings.pace / 0.07) } ?? 1
            for key in 0..<count {
                var light = light(of: press, on: key, age: age, shown: shown)
                if key != press.key { light *= Float(calm) }
                guard light.w > 0.004 else { continue }
                glow[key] = Self.add(glow[key], light)
            }
        }
    }

    /// - Parameter shown: how long its light has been on the screen.
    private func light(of press: Press, on key: Int, age: Double, shown: Double) -> Glow {
        let d = distance(press.key, key)
        let isPressed = key == press.key
        switch settings.press {
        case .off, .heat: return .zero
        case .ripple:
            if isPressed { return pressed(press, age, shown) }
            // The ring reaches each key later, and each lights up and fades by itself.
            let local = age - d * 0.064
            guard local > 0, d < 4.8 else { return .zero }
            let strength = swell(local, 0.045, 0.075) * pow(1 - d / 4.8, 0.5)
            return paint(wheel[press.phase + 0.15 * d + local * 0.8], strength, white: 0)
        case .ring:
            if isPressed { return pressed(press, age, shown) }
            // As in the reference, measured on every key of eight presses at 60 pictures a second. A band runs outward and slows a
            // little. What makes it flow is the color: each key goes through most of the wheel while the band is over it, in
            // the same order at any distance, so the band's outer edge has one color and its inner edge another. And it fades all
            // the way out, by half in about one key, with nothing to see where it ends.
            guard d < 6 else { return .zero }
            let (rise, fall) = (0.034 + 0.016 * d, 0.063 + 0.0125 * d)
            let local = shown - (0.0175 + 0.0707 * d + 0.004 * d * d)
            guard local > -rise, local < fall else { return .zero }
            let shape = local < 0 ? cos(local / rise * .pi / 2) : cos(local / fall * .pi / 2)
            let strength = shape * shape * min(exp(-(d - 1.2) / 1.5), 1) * (1 - smooth(4.5, 6, d))
            return paint(wheel[press.phase + Self.sweep * (local + rise) / (rise + fall)], strength, white: 0)
        case .burst:
            if isPressed { return pressed(press, age, shown) }
            let local = age - d * 0.02
            guard local > 0, d < 3.8 else { return .zero }
            let strength = swell(local, 0.04, 0.2) * pow(1 - d / 3.8, 0.9)
            return paint(wheel[press.phase + 0.11 * d - age * 0.5], strength * fade(age, 0.8), white: 0)
        case .key: return isPressed ? pressed(press, age, shown) : .zero
        case .cross, .row:
            if isPressed { return pressed(press, age, shown) }
            let (one, other) = (keys[press.key], keys[key])
            let dx = max(abs(one.x - other.x) - one.half - other.half, 0)
            let sameRow = abs(one.y - other.y) < 0.4
            guard sameRow || settings.press == .cross && dx < 0.42 else { return .zero }
            let along = sameRow ? dx : abs(one.y - other.y)
            let local = age - along * 0.03
            guard local > 0 else { return .zero }
            let strength = swell(local, 0.045, 0.15) * max(1 - along / 14, 0.2)
            return paint(wheel[press.phase + along * 0.07], strength * fade(age, 0.9), white: 0)
        }
    }

    /// The key under the finger is at full light at once, white, then in color for a moment, then nearly white, so the key that was
    /// pressed stands out from the colors around it. It holds a little, and leaves last.
    private func pressed(_ press: Press, _ age: Double, _ shown: Double) -> Glow {
        let end = keyDuration * settings.pace
        if settings.press == .ring {
            // As in the reference: white in the first picture, then through its colors for four, as the band that starts here, then
            // white, going out softly.
            let strength = (1 - 0.2 * smooth(0.085, 0.12, shown)) * exp(-max(shown - 0.12, 0) / 0.22) * fade(age, end)
            let white = 0.05 + 0.65 * (1 - smooth(0, 0.025, shown)) + 0.9 * smooth(0.065, 0.11, shown)
            return paint(wheel[press.phase + Self.sweep * min(max(shown / 0.1, 0), 1)], strength, white: min(white, 0.95))
        }
        let strength = exp(-max(age - 0.16, 0) / 0.32) * fade(age, end)
        let white = 0.05 + 0.65 * (1 - smooth(0, 0.045, shown)) + 0.9 * smooth(0.05, 0.11, shown)
        return paint(wheel[press.phase], strength, white: min(white, 0.95))
    }

    /// How much of the wheel a key goes through while the ring is over it.
    static let sweep = 0.72

    /// Up softly, so the light seems to move on instead of jumping from key to key, then down slowly.
    private func swell(_ age: Double, _ up: Double, _ down: Double) -> Double {
        age < up ? smooth(0, up, age) : exp(-(age - up) / down)
    }

    private func heat(_ presses: [Press], at time: Double, into glow: inout [Glow]) {
        var warmth = [Double](repeating: 0, count: count)
        for press in presses where press.key < count {
            let age = time - press.time
            guard age >= 0, age < keyDuration else { continue }
            let left = exp(-age / 2.4) * fade(age, keyDuration)
            for (key, share) in warmed[press.key] { warmth[key] += left * share }
            // The pressed key still answers at once.
            if age < 0.5 { glow[press.key] = paint(SIMD3(1, 1, 1), 0.7 * exp(-age / 0.12), white: 0) }
        }
        // Rainbow goes from blue, cold, to red, hot. Cool from green to violet. The others go once through their colors.
        for key in 0..<count where warmth[key] > 0.01 {
            let hot = min(warmth[key], 1)
            let phase = switch settings.palette {
            case .spectrum: 0.66 * (1 - hot)
            case .cool: 0.5 * hot
            default: 0.7 * (1 - hot)
            }
            glow[key] = Self.add(glow[key], paint(wheel[phase], min(hot * 1.7, 1), white: 0))
        }
    }

    // MARK: Beside the keys

    /// The light on every lamp. The ring of each press goes on past the keys and leaves some of its color, and as long as somebody types, and
    /// a little longer, a slow current goes through all of them.
    public func beside(_ list: [Press], at time: Double, background moment: Double) -> [Glow] {
        guard !lamps.isEmpty, settings.strength > 0 else { return [Glow](repeating: .zero, count: lamps.count) }
        let presses = settings.press == .off ? [] : list.suffix(8).filter { $0.key < count && $0.time <= time }.map {
            (press: $0, age: (time - min($0.seen ?? $0.time, time)) * settings.pace)
        }
        let (travels, end) = (travels, keyDuration * settings.pace)
        let sleep = presses.reduce(1) { $0 * (1 - smooth(0, 0.35, $1.age) * exp(-$1.age / 1.6) * fade($1.age, Self.flow)) }
        let now = time * settings.pace
        return lamps.indices.map { lamp in
            let place = lamps[lamp]
            var (color, share, most) = (SIMD3<Float>.zero, Float(0), 0.0)
            func add(_ phase: Double, _ strength: Double) {
                guard strength > 0.004 else { return }
                // The strongest gives the color: all of them mixed would be mud.
                let part = Float(strength * strength * strength)
                (color, share, most) = (color + wheel[phase] * part, share + part, max(most, strength))
            }
            for (press, age) in presses {
                let d = Double(reaches[press.key * lamps.count + lamp])
                guard travels else {
                    add(press.phase, max(1 - d / 3, 0) * exp(-age / 0.3) * fade(age, min(end, 2)))
                    continue
                }
                // It arrives when it would arrive at a key there, and is seen further out: holes are small.
                let rise = 0.04 + 0.014 * min(d, 6)
                let local = age - (0.0175 + 0.0707 * d + 0.004 * d * d)
                guard local > -rise, d < 13 else { continue }
                let band = local < 0 ? cos(local / rise * .pi / 2) : max(exp(-local / 0.1), 0.55 * exp(-local / 0.5))
                let sweep = Self.sweep * min((local + rise) / (rise + 0.2), 1)
                add(press.phase + sweep + 0.03 * d, band * band * pow(1 - d / 13, 0.85) * fade(age, 3))
            }
            if travels, sleep < 1 {
                let wave = 0.8 * sin(2.2 * place.x - 1.1 * now) + 1.7 * sin(1.15 * place.y - 0.9 * now)
                let swell = 0.5 + 0.5 * sin(place.x + 1.5 * now + wave)
                add(0.08 * place.x + 0.05 * place.y - 0.07 * now + 0.12 * swell, (1 - sleep) * (0.1 + 0.9 * swell * swell) * 0.6)
            }
            let light = share > 0 ? paint(color / share, most, white: 0) : .zero
            guard settings.background != .off else { return light }
            return light + background(at: moment, on: place, number: count + lamp) * (1 - light.w)
        }
    }

    /// Full light of the color a level has there, 0 to 1, as when a volume is shown.
    public func level(_ share: Double) -> Glow { Glow(wheel[LightSettings.phase(ofLevel: share)], 1) }

    // MARK: Background

    /// The light on every key at `time`, which repeats after `loop`.
    public func background(at time: Double, into glow: inout [Glow]) {
        for key in 0..<count { glow[key] = background(at: time, on: keys[key], number: key) }
    }

    private func background(at time: Double, on place: LightKey, number: Int) -> Glow {
        let turn = loop > 0 ? time / loop : 0
        let across = place.x / max(size.width, 0.01)
        let (color, strength): (SIMD3<Float>, Double) =
            switch settings.background {
            case .off: (.zero, 0)
            case .solid: (wheel[0], 1)
            case .gradient: (wheel[across * 0.85], 1)
            case .wave: (wheel[across * 0.8 + place.y * 0.05 - turn], 1)
            case .swirl: swirl(place, turn)
            case .breathing: breathing(turn)
            case .cycle: (wheel[turn], 1)
            case .stars: stars(number, turn)
            case .rain: rain(place, turn)
            case .snake: snake(place, turn)
            }
        // Quiet, even at full strength: it is there all the time, and presses have to stand out from it.
        return paint(color, strength * 0.38, white: 0)
    }

    private func swirl(_ place: LightKey, _ turn: Double) -> (SIMD3<Float>, Double) {
        let (x, y) = (place.x - size.width / 2, (place.y - size.height / 2) * 1.6)
        return (wheel[atan2(y, x) / (2 * .pi) + (x * x + y * y).squareRoot() * 0.05 - turn], 1)
    }

    /// Four breaths, each in the next color.
    private func breathing(_ turn: Double) -> (SIMD3<Float>, Double) {
        let breath = turn * 4
        let wave = sin((breath - breath.rounded(.down)) * .pi)
        return (wheel[breath.rounded(.down) / 4], 0.08 + 0.92 * wave * wave)
    }

    private func stars(_ key: Int, _ turn: Double) -> (SIMD3<Float>, Double) {
        var best = (color: SIMD3<Float>.zero, strength: 0.0)
        for star in 0..<3 {
            let start = Self.noise(key, star)
            var age = turn - start
            age -= age.rounded(.down)
            let seconds = age * 10
            guard seconds < 1.8 else { continue }
            let strength = sin(seconds / 1.8 * .pi)
            if strength > best.strength { best = (wheel[Self.noise(key, star + 7)], strength * strength) }
        }
        return best
    }

    private func rain(_ place: LightKey, _ turn: Double) -> (SIMD3<Float>, Double) {
        let column = Int(place.x / 0.9)
        var best = (color: SIMD3<Float>.zero, strength: 0.0)
        for drop in 0..<2 {
            var age = turn - Self.noise(column, drop + 20)
            age -= age.rounded(.down)
            // A drop crosses the keyboard in a fifth of the loop, with its tail above it.
            let head = age * 5 * (size.height + 1.5)
            let above = head - place.y
            guard above >= 0, above < 4 else { continue }
            let strength = exp(-above * 0.9)
            if strength > best.strength { best = (wheel[Self.noise(column, drop + 31)], strength) }
        }
        return best
    }

    private func snake(_ place: LightKey, _ turn: Double) -> (SIMD3<Float>, Double) {
        let row = Int(place.y / max(size.height, 0.01) * 4)
        let across = place.x / max(size.width, 0.01)
        let at = (Double(row) + (row % 2 == 0 ? across : 1 - across)) / 4
        var behind = turn - at
        behind -= behind.rounded(.down)
        return (wheel[at], max(1 - behind / 0.32, 0))
    }

    // MARK: Helpers

    /// A number from 0 to 1 that is always the same for the same two.
    private static func noise(_ a: Int, _ b: Int) -> Double {
        var z = UInt64(truncatingIfNeeded: a &* 7919 &+ b &* 104_729 &+ 12_345) &* 0x9E37_79B9_7F4A_7C15
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
    }

    private func paint(_ color: SIMD3<Float>, _ strength: Double, white: Double) -> Glow {
        let amount = Float(min(max(strength * settings.strength, 0), 1))
        let mixed = color + (SIMD3(1, 1, 1) - color) * Float(white)
        return Glow(mixed * amount, amount)
    }

    /// Lights add up, and stop at full.
    private static func add(_ a: Glow, _ b: Glow) -> Glow {
        let amount = 1 - (1 - a.w) * (1 - b.w)
        let sum = a + b
        let brightest = max(sum.x, sum.y, sum.z)
        let scale = brightest > amount && brightest > 0 ? amount / brightest : 1
        return Glow(sum.x * scale, sum.y * scale, sum.z * scale, amount)
    }

    private func fade(_ age: Double, _ end: Double) -> Double { 1 - smooth(end * 0.7, end, age) }

    private func smooth(_ from: Double, _ to: Double, _ value: Double) -> Double {
        let t = min(max((value - from) / (to - from), 0), 1)
        return t * t * (3 - 2 * t)
    }
}
