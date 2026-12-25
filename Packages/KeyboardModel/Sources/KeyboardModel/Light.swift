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
            let at = Double(place) / Double(count) * Double(stops.count)
            let (first, share) = (Int(at), at - at.rounded(.down))
            let color = stops[first % stops.count].mixed(with: stops[(first + 1) % stops.count], share)
            return SIMD3(Float(color.red), Float(color.green), Float(color.blue))
        }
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

    public init(key: Int, time: Double, phase: Double) {
        (self.key, self.time, self.phase) = (key, time, phase)
    }
}

/// The light of a whole keyboard as one function: which key and when in, color out. Every effect is a few lines here,
/// and the same lines draw the keyboard, the preview in the app, and the pictures the tests look at.
public struct LightField: Sendable {
    public let settings: LightSettings
    let keys: [LightKey]
    let wheel: ColorWheel
    let size: (width: Double, height: Double)
    /// `distances[a * count + b]`, worked out once per layout.
    private let distances: [Float]
    /// The keys around each key that heat reaches, and how much of it.
    private let warmed: [[(key: Int, share: Double)]]
    public let count: Int

    public init(_ settings: LightSettings, on grid: KeyGrid) {
        self.settings = settings
        wheel = ColorWheel(settings.palette.stops(custom: settings.color))
        let items = grid.rows.flatMap { $0 }
        let letter = items.filter { $0.key.label != nil && $0.key.action != .space }.map(\.frame)
        let width = letter.map(\.width).min() ?? items.map(\.frame.width).min() ?? 1
        let height = items.first?.frame.height ?? 1
        let unit = (width + height) / 2 + 7
        keys = items.map {
            LightKey(x: $0.frame.midX / unit, y: $0.frame.midY / unit, half: max($0.frame.width - width, 0) / 2 / unit)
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
        let base: Double =
            switch settings.press {
            case .off: 0.45
            case .ripple: 0.95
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
        for press in presses where press.key < count {
            let age = (time - press.time) * settings.pace
            guard age >= 0, age < pressDuration * settings.pace else { continue }
            for key in 0..<count {
                let light = light(of: press, on: key, age: age)
                guard light.w > 0.004 else { continue }
                glow[key] = Self.add(glow[key], light)
            }
        }
    }

    private func light(of press: Press, on key: Int, age: Double) -> Glow {
        let d = distance(press.key, key)
        let isPressed = key == press.key
        switch settings.press {
        case .off, .heat: return .zero
        case .ripple:
            if isPressed { return pressed(press, age) }
            // The ring reaches each key later, and each lights up and fades by itself.
            let local = age - d * 0.052
            guard local > 0, d < 4.8 else { return .zero }
            let strength = swell(local, 0.045, 0.075) * pow(1 - d / 4.8, 0.5)
            return paint(wheel[press.phase + 0.15 * d + local * 0.8], strength, white: 0)
        case .burst:
            if isPressed { return pressed(press, age) }
            let local = age - d * 0.02
            guard local > 0, d < 3.8 else { return .zero }
            let strength = swell(local, 0.04, 0.2) * pow(1 - d / 3.8, 0.9)
            return paint(wheel[press.phase + 0.11 * d - age * 0.5], strength * fade(age, 0.8), white: 0)
        case .key: return isPressed ? pressed(press, age) : .zero
        case .cross, .row:
            if isPressed { return pressed(press, age) }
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

    /// The key under the finger is at full light at once. Its color runs on toward white, and it leaves last.
    private func pressed(_ press: Press, _ age: Double) -> Glow {
        let end = pressDuration * settings.pace
        let strength = exp(-max(age - 0.12, 0) / 0.24) * fade(age, end)
        return paint(wheel[press.phase + min(age, 0.3) * 0.8], strength, white: 0.12 + 0.58 * smooth(0, 0.14, age))
    }

    /// Up softly, so the light seems to move on instead of jumping from key to key, then down slowly.
    private func swell(_ age: Double, _ up: Double, _ down: Double) -> Double {
        age < up ? smooth(0, up, age) : exp(-(age - up) / down)
    }

    private func heat(_ presses: [Press], at time: Double, into glow: inout [Glow]) {
        var warmth = [Double](repeating: 0, count: count)
        for press in presses where press.key < count {
            let age = time - press.time
            guard age >= 0, age < pressDuration else { continue }
            let left = exp(-age / 2.4) * fade(age, pressDuration)
            for (key, share) in warmed[press.key] { warmth[key] += left * share }
            // The pressed key still answers at once.
            if age < 0.5 { glow[press.key] = paint(SIMD3(1, 1, 1), 0.7 * exp(-age / 0.12), white: 0) }
        }
        // Rainbow goes from blue, cold, to red, hot. The others go once through their colors.
        for key in 0..<count where warmth[key] > 0.01 {
            let hot = min(warmth[key], 1)
            let phase = settings.palette == .spectrum ? 0.66 * (1 - hot) : 0.7 * (1 - hot)
            glow[key] = Self.add(glow[key], paint(wheel[phase], min(hot * 1.7, 1), white: 0))
        }
    }

    // MARK: Background

    /// The light on every key at `time`, which repeats after `loop`.
    public func background(at time: Double, into glow: inout [Glow]) {
        let turn = loop > 0 ? time / loop : 0
        for key in 0..<count {
            let place = keys[key]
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
                case .stars: stars(key, turn)
                case .rain: rain(place, turn)
                case .snake: snake(key, turn)
                }
            // Quiet, even at full strength: it is there all the time, and presses have to stand out from it.
            glow[key] = paint(color, strength * 0.38, white: 0)
        }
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

    private func snake(_ key: Int, _ turn: Double) -> (SIMD3<Float>, Double) {
        let place = keys[key]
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
