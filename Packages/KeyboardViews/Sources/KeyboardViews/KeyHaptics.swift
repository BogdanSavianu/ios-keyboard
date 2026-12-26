import CoreHaptics
import KeyboardCore
import KeyboardModel

/// What a key feels like. The patterns are ours, after the three kinds of switches in keyboards, but for the one like iOS.
///
/// It has an engine of its own, as in iikb's `KeyHaptics`: UIKit's feedback generators go to sleep with the app the keyboard was in
/// before. All of it happens on its own queue, so no key waits. In a keyboard it needs Full Access.
public nonisolated final class KeyHaptics: @unchecked Sendable {
    enum Touch: Hashable, CaseIterable {
        case letter, wide, delete, other, release
    }

    /// One moment of a pattern. With `lasts` it fades away instead of being a single knock.
    struct Beat: Equatable {
        var at = 0.0
        var intensity: Float
        var sharpness: Float
        var lasts = 0.0
    }

    private let queue = DispatchQueue(label: "dev.savianu.keyboard.haptics", qos: .userInteractive)
    private var engine: CHHapticEngine?
    private var players: [Touch: CHHapticPatternPlayer] = [:]
    private var feel = Settings.Feel.off
    private var strength = 0.0
    private var isOn = false
    /// Who it plays for. A keyboard that is slow to leave must not silence the one that came after it.
    private var owner: ObjectIdentifier?
    /// Why nothing is felt, nil when it works. Called on another thread, and only when that changes.
    private let report: @Sendable (_ problem: String?) -> Void
    private var reported: String??

    public init(report: @escaping @Sendable (_ problem: String?) -> Void = { _ in }) { self.report = report }

    private func say(_ problem: String?) {
        guard reported != .some(problem) else { return }
        reported = .some(problem)
        report(problem)
    }

    private func say(_ what: String, _ error: any Error) { say("\(what), \((error as NSError).code)") }

    /// Ready before the first key: starting takes longer than a tap.
    public func start(_ settings: Settings, for owner: AnyObject? = nil) {
        queue.async { [self, owner = owner.map(ObjectIdentifier.init)] in
            (isOn, self.owner) = (true, owner)
            let isNew = feel != settings.feel || strength != settings.feelStrength
            (feel, strength) = (settings.feel, settings.feelStrength)
            guard feel != .off, strength > 0 else { return end() }
            if engine == nil { make() } else if isNew || players.isEmpty { makePlayers() }
            begin()
        }
    }

    /// iOS may refuse while the keyboard is still opening, so it is asked again, with an engine made anew, before anything is said.
    private func begin(after waits: ArraySlice<Double> = [0.2, 0.6, 1.5]) {
        do {
            try engine?.start()
        } catch {
            guard let wait = waits.first else { return say("not started", error) }
            queue.asyncAfter(deadline: .now() + wait) { [self] in
                guard isOn, feel != .off else { return }
                // The same one first: each new one connects to the phone again.
                if waits.count < 3 { make() }
                begin(after: waits.dropFirst())
            }
        }
    }

    /// The engine rests and is kept: a new one at each opening is work, and may leave memory behind.
    public func stop(for owner: AnyObject? = nil) {
        queue.async { [self, owner = owner.map(ObjectIdentifier.init)] in
            guard self.owner == owner else { return }
            isOn = false
            engine?.stop()
        }
    }

    public func press(_ action: KeyAction) {
        switch action {
        case .character: play(.letter)
        case .space, .return: play(.wide)
        case .delete: play(.delete)
        default: play(.other)
        }
    }

    public func release() { play(.release) }

    /// A key pressed and let go, to try a feel in the app.
    public func sample(_ settings: Settings) {
        start(settings)
        for (place, touch) in [Touch.letter, .release, .letter, .release, .wide, .release].enumerated() {
            let wait = Double(place / 2) * 0.22 + Double(place % 2) * 0.08 + 0.05
            queue.asyncAfter(deadline: .now() + wait) { [self] in playNow(touch) }
        }
    }

    private func play(_ touch: Touch) { queue.async { [self] in playNow(touch) } }

    private func playNow(_ touch: Touch) {
        guard isOn, let engine, let player = players[touch] else { return }
        if (try? player.start(atTime: CHHapticTimeImmediate)) != nil { return say(nil) }
        // iOS stops it for reasons of its own, and only a failed play tells.
        do {
            try engine.start()
            makePlayers()
            try players[touch]?.start(atTime: CHHapticTimeImmediate)
            say(nil)
        } catch {
            say("not played", error)
        }
    }

    private func end() {
        engine?.stop()
        engine = nil
        players = [:]
    }

    private func make() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return say("not supported") }
        do {
            engine?.stop()
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = false
            self.engine = engine
            makePlayers()
        } catch {
            say("no engine", error)
        }
    }

    private func makePlayers() {
        players = [:]
        for touch in Touch.allCases {
            let beats = Self.beats(feel, touch)
            guard !beats.isEmpty else { continue }
            do {
                players[touch] = try engine?.makePlayer(with: CHHapticPattern(events: beats.map { event($0) }, parameters: []))
            } catch {
                say("no pattern", error)
            }
        }
    }

    private func event(_ beat: Beat) -> CHHapticEvent {
        // The patterns are written for the usual strength.
        let intensity = min(1, beat.intensity * Float(strength / Settings().feelStrength))
        var parameters = [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: beat.sharpness),
        ]
        guard beat.lasts > 0 else {
            return CHHapticEvent(eventType: .hapticTransient, parameters: parameters, relativeTime: beat.at)
        }
        parameters += [
            CHHapticEventParameter(parameterID: .decayTime, value: Float(beat.lasts)),
            CHHapticEventParameter(parameterID: .sustained, value: 0),
        ]
        return CHHapticEvent(eventType: .hapticContinuous, parameters: parameters, relativeTime: beat.at, duration: beat.lasts)
    }

    /// Low sharpness is dull and deep, high is thin and hard.
    static func beats(_ feel: Settings.Feel, _ touch: Touch) -> [Beat] {
        switch (feel, touch) {
        case (.off, _): []
        // Silent, creamy: no edge anywhere. A soft landing that sinks into the damper, and a breath when the key comes back.
        case (.silent, .wide): [Beat(intensity: 0.5, sharpness: 0.02), Beat(intensity: 0.4, sharpness: 0, lasts: 0.05)]
        case (.silent, .release): [Beat(intensity: 0.17, sharpness: 0.05)]
        case (.silent, .letter): [Beat(intensity: 0.42, sharpness: 0.07), Beat(intensity: 0.3, sharpness: 0, lasts: 0.035)]
        case (.silent, _): [Beat(intensity: 0.38, sharpness: 0.1), Beat(intensity: 0.26, sharpness: 0, lasts: 0.03)]
        // One knock for each press: under a finger that doesn't move, a bump and then the bottom feel like two haptics.
        // Tactile is round, clicky as hard and thin as the phone can. Both give a lighter one back: a dull one has to be stronger to
        // be felt at all, 0.2 was not.
        case (.tactile, .wide): [Beat(intensity: 0.7, sharpness: 0.2)]
        case (.tactile, .release): [Beat(intensity: 0.38, sharpness: 0.4)]
        case (.tactile, _): [Beat(intensity: 0.6, sharpness: 0.35)]
        case (.clicky, .wide): [Beat(intensity: 1, sharpness: 0.85)]
        case (.clicky, .release): [Beat(intensity: 0.42, sharpness: 1)]
        case (.clicky, _): [Beat(intensity: 0.95, sharpness: 1)]
        // iOS's own keyboard, as iikb read it from iOS 27.
        case (.apple, .letter): [Beat(intensity: 0.51, sharpness: 0.31)]
        case (.apple, .delete): [Beat(intensity: 0.45, sharpness: 0.313)]
        case (.apple, .release): []
        case (.apple, _): [Beat(intensity: 0.49, sharpness: 0.229)]
        }
    }
}
