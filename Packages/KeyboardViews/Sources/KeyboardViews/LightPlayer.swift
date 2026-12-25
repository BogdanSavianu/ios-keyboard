import KeyboardCore
import KeyboardModel
import Metal
import QuartzCore
import Synchronization
import UIKit

/// The light over the keys. It is drawn on a thread of its own, as often as the screen can show it, so the main thread only
/// says which key was pressed. While nothing moves, nothing is drawn.
final class LightPlayer {
    let layer = CAMetalLayer()
    private let loop: LightLoop
    private var phase = Double.random(in: 0..<1)
    private var made: Made?
    /// Whether a held key gets smaller.
    var shrinks = true

    /// How long the background goes on after the last key.
    nonisolated static let rest = 10.0
    /// How large a key is while it is held.
    nonisolated static let held = 0.965
    nonisolated static let rising = 0.14

    private struct Made: Equatable {
        var shown: Shown
        var settings: LightSettings
        var theme: Theme
        var prints: [Print]
        var size: CGSize
        var scale: Double
    }

    init() {
        layer.isOpaque = false
        layer.pixelFormat = LightDrawing.format
        layer.colorspace = CGColorSpace(name: CGColorSpace.displayP3)
        layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull(), "hidden": NSNull()]
        loop = LightLoop(layer)
        loop.start()
    }

    isolated deinit { loop.finish() }

    /// - Parameter top: where the keys begin.
    func use(
        _ grid: KeyGrid, _ shown: Shown, prints: [Print], theme: Theme, material: Settings.Material, metrics: Metrics,
        settings: LightSettings, size: CGSize, top: Double, scale: Double
    ) {
        let scale = Self.scale(of: size, on: scale)
        let made = Made(shown: shown, settings: settings, theme: theme, prints: prints, size: size, scale: scale)
        guard made != self.made else { return }
        let (sameKeys, sameLight) = (made.shown == self.made?.shown, settings == self.made?.settings)
        self.made = made
        layer.contentsScale = scale
        layer.frame = CGRect(origin: .zero, size: size)
        let dots = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        if layer.drawableSize != dots { layer.drawableSize = dots }
        let items = grid.rows.flatMap { $0 }
        let keys = zip(items, prints).map { item, print in
            LitKeys.Key(
                frame: Rect(x: item.frame.x, y: item.frame.y + top, width: item.frame.width, height: item.frame.height),
                shine: Look.shine(material, isDark: theme.isDark, isColored: theme.isColored(item.key, on: shown.request.layer)),
                print: print)
        }
        loop.use(
            LitKeys(
                keys: keys, field: LightField(settings, on: grid), size: size, shape: Look.shape(material, metrics),
                radius: metrics.cornerRadius, isDark: theme.isDark), sameKeys: sameKeys)
        // A light just chosen is to be seen.
        if !sameLight { loop.keepMoving() }
    }

    /// iOS keeps three pictures of the light, and they count as the keyboard's memory: each at most 4 MB. Folded that is every
    /// dot of the screen, open five in six of them across.
    static func scale(of size: CGSize, on screen: Double) -> Double {
        min(screen, (1_048_576 / max(size.width * size.height, 1)).squareRoot())
    }

    func press(_ key: Int, at now: Double = CACurrentMediaTime()) {
        phase = (phase + 0.618_034).truncatingRemainder(dividingBy: 1)
        loop.press(Press(key: key, time: now, phase: phase), shrinks: shrinks)
    }

    func rise(_ key: Int, at now: Double = CACurrentMediaTime()) { loop.rise(key, at: now) }

    func stop() { loop.stop() }

    /// The background goes on for a while.
    func keepMoving() { loop.keepMoving() }

    var isPlaying: Bool { loop.hasPresses }

    var watch: LightWatch {
        get { loop.watch }
        set { loop.watch = newValue }
    }

    /// The light alone at one moment, for tests.
    func picture(_ presses: [Press], at time: Double) -> CGImage? {
        guard let keys = loop.keys, let drawing = LightDrawing() else { return nil }
        let glow = keys.field.light(presses, at: time, background: time)
        return drawing.picture(keys, glow: glow, width: Int(layer.drawableSize.width), height: Int(layer.drawableSize.height))
    }
}

/// How the light keeps up, for tests.
nonisolated struct LightWatch: Sendable {
    /// Pictures drawn one right after the other, and those that came more than half a frame late.
    private(set) var pictures = 0
    private(set) var late = 0
    /// From each press until the first picture with its light is on the screen, in milliseconds.
    private(set) var waits: [Double] = []
    /// What drawing took of our time, in milliseconds, without the graphics chip's part.
    private var draws: [Double] = []
    private var seen = 0.0

    mutating func drew(_ seconds: Double) { if draws.count < 5000 { draws.append(seconds * 1000) } }

    /// This share of the pictures took no longer.
    func drawing(_ share: Double) -> Double {
        draws.isEmpty ? 0 : draws.sorted()[min(Int(Double(draws.count) * share), draws.count - 1)]
    }

    mutating func note(_ time: Double, last: Double, newest: Double?, frame: Double) {
        if last > 0 {
            pictures += 1
            // The simulator's screen has 60 pictures a second. It shows only about 40 of Metal's, also when they are empty: see how
            // many are late on the phone.
            if time - last > max(frame, 1.0 / 60) * 1.5 { late += 1 }
        }
        if let newest, newest > seen {
            seen = newest
            if waits.count < 1000 { waits.append((time - newest) * 1000) }
        }
    }
}

/// Draws the light whenever the screen wants a picture. Everything the main thread changes is behind one lock, held for
/// a moment only.
private nonisolated final class LightLoop: NSObject, CAMetalDisplayLinkDelegate, @unchecked Sendable {
    private struct State {
        var keys: LitKeys?
        var isNew = false
        var presses: [Press] = []
        /// Keys going down or up: when they rose, or nothing while they are held.
        var held: [Int: Double?] = [:]
        var movesUntil = 0.0
        var isStopped = false
        var isDone = false
        var watch = LightWatch()
    }

    private let state = Mutex(State())
    private let layer: CAMetalLayer
    private var thread: Thread?

    // Only on the light's thread.
    private var drawing: LightDrawing?
    private var link: CAMetalDisplayLink?
    /// The background's own time, which stands still at rest and goes on from there.
    private var clock = 0.0
    private var pace = 0.0
    private var last = 0.0

    init(_ layer: CAMetalLayer) {
        self.layer = layer
        super.init()
    }

    // MARK: From the main thread

    func start() {
        let thread = Thread { [self] in run() }
        thread.name = "light"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    func use(_ keys: LitKeys, sameKeys: Bool) {
        state.withLock {
            $0.keys = keys
            $0.isNew = true
            $0.isStopped = false
            if !sameKeys { ($0.presses, $0.held) = ([], [:]) }
        }
        wake()
    }

    func press(_ press: Press, shrinks: Bool) {
        state.withLock {
            if shrinks { $0.held[press.key] = .some(nil) }
            $0.movesUntil = press.time + LightPlayer.rest
            guard let field = $0.keys?.field, field.settings.press != .off, field.settings.strength > 0 else { return }
            $0.presses.removeAll { press.time - $0.time > field.pressDuration }
            $0.presses.append(press)
            $0.presses = $0.presses.suffix(field.settings.press == .heat ? 40 : 8)
        }
        wake()
    }

    func rise(_ key: Int, at now: Double) {
        state.withLock { if $0.held[key] != nil { $0.held[key] = now } }
        wake()
    }

    func keepMoving() {
        state.withLock { ($0.movesUntil, $0.isStopped, $0.isNew) = (CACurrentMediaTime() + LightPlayer.rest, false, true) }
        wake()
    }

    func stop() {
        state.withLock { ($0.presses, $0.held, $0.movesUntil, $0.isStopped) = ([], [:], 0, true) }
        wake()
    }

    var watch: LightWatch {
        get { state.withLock { $0.watch } }
        set { state.withLock { $0.watch = newValue } }
    }

    var hasPresses: Bool { state.withLock { !$0.presses.isEmpty } }
    var keys: LitKeys? { state.withLock { $0.keys } }

    func finish() {
        state.withLock { $0.isDone = true }
        wake()
    }

    private func wake() {
        guard let thread, !thread.isFinished else { return }
        perform(#selector(go), on: thread, with: nil, waitUntilDone: false)
    }

    // MARK: On the light's thread

    private func run() {
        // Something to wait for, or the loop below would never rest.
        RunLoop.current.add(NSMachPort(), forMode: .default)
        // Without Metal there is no light, and the keys work as ever.
        drawing = LightDrawing()
        guard let drawing else {
            while !state.withLock({ $0.isDone }) { RunLoop.current.run(mode: .default, before: .distantFuture) }
            return
        }
        layer.device = drawing.device
        let link = CAMetalDisplayLink(metalLayer: layer)
        link.delegate = self
        // A picture takes about half a millisecond, so it can be on the screen one frame later rather than two.
        link.preferredFrameLatency = 1
        link.isPaused = true
        link.add(to: .current, forMode: .default)
        self.link = link
        go()
        while !state.withLock({ $0.isDone }) { RunLoop.current.run(mode: .default, before: .distantFuture) }
        link.invalidate()
        self.link = nil
    }

    @objc private func go() {
        guard let link, let drawing else { return }
        let (keys, isStopped) = state.withLock { ($0.isNew ? $0.keys : nil, $0.isStopped) }
        if let keys { drawing.prepare(keys) }
        if link.isPaused, !isStopped {
            last = 0
            link.isPaused = false
        }
    }

    func metalDisplayLink(_ link: CAMetalDisplayLink, needsUpdate update: CAMetalDisplayLink.Update) {
        let (time, start) = (update.targetPresentationTimestamp, CACurrentMediaTime())
        let now = state.withLock { state in
            state.isNew = false
            state.watch.note(time, last: last, newest: state.presses.last?.time, frame: 1 / Double(link.preferredFrameRateRange.maximum))
            state.held = state.held.filter { $0.value.map { time - $0 < LightPlayer.rising } ?? true }
            return state
        }
        guard let keys = now.keys, let drawing, !now.isStopped else {
            link.isPaused = true
            return
        }
        let field = keys.field
        defer { last = time }
        let moves = moveOn(field, to: time, until: now.movesUntil)
        let isPlaying = now.presses.contains { time - $0.time < field.pressDuration }
        let glow = field.light(isPlaying ? now.presses : [], at: time, background: clock)
        // The rings are fast. What glows on after them is slow.
        let rate: Float = now.presses.last.map { time - $0.time < 1 } ?? false ? 120 : 60
        if link.preferredFrameRateRange.maximum != rate {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: rate / 2, maximum: rate, preferred: rate)
        }
        guard let buffer = drawing.queue.makeCommandBuffer() else { return }
        drawing.draw(keys, glow: glow, sizes: now.held.mapValues { Self.size($0, at: time) }, into: update.drawable.texture, with: buffer)
        buffer.present(update.drawable)
        buffer.commit()
        state.withLock { $0.watch.drew(CACurrentMediaTime() - start) }
        // This picture stays on the screen.
        if !isPlaying, !moves, now.held.values.allSatisfy({ $0 == nil }) {
            state.withLock { if !$0.isNew, $0.presses.count == now.presses.count { link.isPaused = true } }
        }
    }

    /// Moves the background on, and lets it come to rest and start again softly.
    private func moveOn(_ field: LightField, to time: Double, until end: Double) -> Bool {
        guard field.settings.background.moves, field.settings.strength > 0 else { return false }
        let step = last > 0 ? min(max(time - last, 0), 0.1) : 0
        pace = min(max(pace + (time < end ? step : -step) / 0.8, 0), 1)
        clock = (clock + step * pace).truncatingRemainder(dividingBy: max(field.loop, 0.01))
        return time < end || pace > 0
    }

    /// The same curve as the key's own picture has.
    private static func size(_ risen: Double?, at time: Double) -> Float {
        guard let risen else { return Float(LightPlayer.held) }
        let share = min(max((time - risen) / LightPlayer.rising, 0), 1)
        return Float(LightPlayer.held + (1 - LightPlayer.held) * (1 - (1 - share) * (1 - share)))
    }
}

extension CGRect {
    init(_ rect: Rect) { self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height) }
}
