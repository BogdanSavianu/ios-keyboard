import KeyboardCore
import KeyboardModel
import Metal
import QuartzCore
import Synchronization
import UIKit

/// The light over the keys. It is drawn on a thread of its own, as often as the screen can show it, so the main thread only
/// says which key was pressed. While nothing moves, nothing is drawn.
final class LightPlayer {
    /// Where the light is. What it is drawn on lies in here only while there is light.
    let layer = CALayer()
    private var canvas: CAMetalLayer?
    private var dots = CGSize.zero
    private let loop = LightLoop()
    private var phase = Double.random(in: 0..<1)
    private var made: Made?
    private var leaving: Task<Void, Never>?
    /// Whether a held key gets smaller.
    var shrinks = true

    /// How long the background goes on after the last key.
    nonisolated static let rest = 10.0
    /// How much smaller a key is while it is held, on each side, in points. A share of its size would leave a wide rim around space.
    nonisolated static let sinking = 0.75
    nonisolated static let rising = 0.14
    /// How many times as far an artisan key goes down.
    nonisolated static let travel = 2.4

    private struct Made: Equatable {
        var shown: Shown
        var settings: LightSettings
        var theme: Theme
        var caps: [Cap]
        var plate: Case.Plate
        var size: CGSize
        var scale: Double
    }

    private struct Lit: Hashable {
        var colors: KeyColors
        var isColored: Bool
    }

    /// How long after the last light its pictures are let go of, in seconds.
    private static let patience = 3.0
    /// How many pictures the screen and the drawing pass to each other: 3, or 2 to save one.
    static let pictures = 2

    init() {
        layer.actions = ["bounds": NSNull(), "position": NSNull(), "hidden": NSNull(), "sublayers": NSNull()]
        loop.start { [weak self] in
            Task { @MainActor in self?.leaveSoon() }
        }
    }

    isolated deinit { loop.finish() }

    /// - Parameters caps, frames: how the keys are drawn, and where.
    /// - Parameter plate: what the keys stand on, seen from the first of them.
    /// - Parameter top: where the keys begin.
    func use(
        _ grid: KeyGrid, _ shown: Shown, caps: [Cap], figures: [CGImage?], frames: [Rect], plate: Case.Plate, theme: Theme, shape: Look.Shape,
        settings: LightSettings, size: CGSize, top: Double, scale: Double
    ) {
        let scale = Self.scale(of: size, on: scale)
        let made = Made(shown: shown, settings: settings, theme: theme, caps: caps, plate: plate, size: size, scale: scale)
        guard made != self.made else { return }
        let (sameKeys, sameLight) = (made.shown == self.made?.shown, settings == self.made?.settings)
        self.made = made
        layer.frame = CGRect(origin: .zero, size: size)
        dots = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        fit()
        let items = grid.rows.flatMap { $0 }
        var shines: [Lit: Look.Shine] = [:]
        let keys = zip(zip(items, zip(caps, figures)), frames).map { item, frame in
            let (item, (cap, figure)) = item
            let lit = Lit(colors: cap.colors, isColored: theme.isColored(item.key, on: shown.request.layer, cap.colors))
            let shine = shines[lit] ?? Look.shine(theme.style.material, cap.colors, on: theme, isColored: lit.isColored, light: settings)
            shines[lit] = shine
            var key = LitKeys.Key(
                frame: Rect(x: frame.x, y: frame.y + top, width: frame.width, height: frame.height), shine: shine, print: cap.print, radius: cap.radius)
            // Somebody's own word is there for the light, on a colored key too.
            if cap.print.corner != nil { key.shine.print = 1 }
            if let artisan = cap.artisan { (key.shine, key.artisan, key.figure) = (artisan.shine(shine), artisan, figure) }
            key.place = cap.print.place(on: CGSize(width: frame.width - 2 * shape.side, height: frame.height - shape.top - shape.bottom))
            return key
        }
        loop.use(
            LitKeys(
                keys: keys, field: LightField(settings, on: grid), size: size, plate: plate.frame.offsetBy(dx: 0, dy: top),
                plateRadius: plate.radius, shape: shape,
                isDark: theme.isDark), sameKeys: sameKeys)
        // A light just chosen is to be seen.
        if !sameLight { keepMoving() }
    }

    // MARK: What it is drawn on

    /// iOS keeps three pictures of the light, 12 MB in all, for as long as this layer is there. So it is there only when needed.
    private func open() {
        leaving?.cancel()
        leaving = nil
        guard canvas == nil, made != nil else { return }
        let canvas = CAMetalLayer()
        canvas.isOpaque = false
        canvas.pixelFormat = LightDrawing.format
        canvas.colorspace = CGColorSpace(name: CGColorSpace.displayP3)
        canvas.maximumDrawableCount = Self.pictures
        canvas.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        self.canvas = canvas
        fit()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.addSublayer(canvas)
        CATransaction.commit()
        loop.draw(on: LightLoop.Canvas(layer: canvas))
    }

    private func close() {
        leaving?.cancel()
        leaving = nil
        guard let canvas else { return }
        loop.draw(on: nil)
        canvas.removeFromSuperlayer()
        self.canvas = nil
    }

    private func fit() {
        guard let canvas, let made else { return }
        canvas.contentsScale = made.scale
        canvas.frame = CGRect(origin: .zero, size: made.size)
        if canvas.drawableSize != dots { canvas.drawableSize = dots }
    }

    /// The last picture had no light in it. A pause between two words is no reason to begin anew.
    private func leaveSoon() {
        guard canvas != nil, leaving == nil else { return }
        leaving = Task { [weak self] in
            guard (try? await Task.sleep(for: .seconds(Self.patience))) != nil, let self, !Task.isCancelled else { return }
            leaving = nil
            if loop.isDark { close() }
        }
    }

    var hasCanvas: Bool { canvas != nil }

    /// The pictures of the light count as the keyboard's memory: each at most 4 MB. Folded that is every dot of the screen, open
    /// five in six of them across.
    static func scale(of size: CGSize, on screen: Double) -> Double {
        min(screen, (1_048_576 / max(size.width * size.height, 1)).squareRoot())
    }

    func press(_ key: Int, at now: Double = CACurrentMediaTime()) {
        if let light = made?.settings, light.press != .off, light.strength > 0 { open() }
        phase = (phase + 0.618_034).truncatingRemainder(dividingBy: 1)
        loop.press(Press(key: key, time: now, phase: phase), shrinks: shrinks)
    }

    func rise(_ key: Int, at now: Double = CACurrentMediaTime()) { loop.rise(key, at: now) }

    /// - Parameter forgets: nobody sees it any more, so what it is drawn on goes too.
    func stop(forgets: Bool = false) {
        loop.stop()
        if forgets { close() }
    }

    /// The background goes on for a while.
    func keepMoving() {
        if let light = made?.settings, light.background != .off, light.strength > 0 { open() }
        loop.keepMoving()
    }

    var isPlaying: Bool { loop.hasPresses }

    var watch: LightWatch {
        get { loop.watch }
        set { loop.watch = newValue }
    }

    /// The light alone at one moment, for tests.
    func picture(_ presses: [Press], at time: Double) -> CGImage? {
        guard let keys = loop.keys, let drawing = LightDrawing() else { return nil }
        drawing.prepare(keys)
        let glow = keys.field.light(presses, at: time, background: time)
        return drawing.picture(keys, glow: glow, width: Int(dots.width), height: Int(dots.height))
    }
}

/// How the light keeps up, for tests.
nonisolated struct LightWatch: Sendable {
    /// Pictures drawn one right after the other, and those that came more than half a frame late.
    private(set) var pictures = 0
    private(set) var late = 0
    /// Those within a second of a press, and the time they took, in seconds.
    private(set) var quick = 0
    private(set) var quickTime = 0.0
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
            if let newest, last > newest, time - newest < 1 { (quick, quickTime) = (quick + 1, quickTime + time - last) }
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
        /// The shapes of these keys' prints were not fetched yet. Apart from `isNew`, which a picture drawn in between ends.
        var isUnprepared = false
        var presses: [Press] = []
        /// Keys going down or up: when they rose, or nothing while they are held.
        var held: [Int: Double?] = [:]
        var movesUntil = 0.0
        var isStopped = false
        var isDone = false
        /// The last picture had no light in it, and none is wanted.
        var isDark = true
        var canvas: Canvas?
        var watch = LightWatch()
    }

    /// Handed from the main thread, which only gives it its place, to the light's, which draws on it.
    struct Canvas: @unchecked Sendable { var layer: CAMetalLayer }

    private let state = Mutex(State())
    private var thread: Thread?
    private var wentDark: @Sendable () -> Void = {}

    // Only on the light's thread.
    private var drawing: LightDrawing?
    private var link: CAMetalDisplayLink?
    private var canvas: CAMetalLayer?
    /// The background's own time, which stands still at rest and goes on from there.
    private var clock = 0.0
    private var pace = 0.0
    private var last = 0.0

    // MARK: From the main thread

    /// - Parameter wentDark: called on the light's thread after a picture without light, when no other follows.
    func start(_ wentDark: @escaping @Sendable () -> Void) {
        self.wentDark = wentDark
        let thread = Thread { [self] in run() }
        thread.name = "light"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    func use(_ keys: LitKeys, sameKeys: Bool) {
        state.withLock {
            $0.keys = keys
            ($0.isNew, $0.isUnprepared) = (true, true)
            $0.isStopped = false
            if !sameKeys { ($0.presses, $0.held) = ([], [:]) }
        }
        wake()
    }

    func draw(on canvas: Canvas?) {
        state.withLock { ($0.canvas, $0.isDark) = (canvas, canvas == nil) }
        wake()
    }

    var isDark: Bool { state.withLock { $0.isDark } }

    func press(_ press: Press, shrinks: Bool) {
        state.withLock {
            $0.isDark = false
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
        go()
        while !state.withLock({ $0.isDone }) { RunLoop.current.run(mode: .default, before: .distantFuture) }
        link?.invalidate()
        (link, canvas) = (nil, nil)
    }

    private func use(_ canvas: CAMetalLayer?, _ drawing: LightDrawing) {
        guard canvas !== self.canvas else { return }
        link?.invalidate()
        (link, self.canvas) = (nil, canvas)
        guard let canvas else { return }
        canvas.device = drawing.device
        let link = CAMetalDisplayLink(metalLayer: canvas)
        link.delegate = self
        // A picture takes about half a millisecond, so it can be on the screen one frame later rather than two.
        link.preferredFrameLatency = 1
        link.preferredFrameRateRange = Self.fast
        link.isPaused = true
        link.add(to: .current, forMode: .default)
        self.link = link
    }

    /// The most iOS gives. Asked for before the first picture: left alone a link may begin at 60, and
    /// the ring's first pictures are its fastest.
    private static let fast = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
    private static let slow = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)

    @objc private func go() {
        guard let drawing else { return }
        let (keys, isStopped, canvas, pressed) = state.withLock {
            defer { $0.isUnprepared = false }
            return ($0.isUnprepared ? $0.keys : nil, $0.isStopped, $0.canvas, $0.presses.last?.time)
        }
        if let keys { drawing.prepare(keys) }
        use(canvas?.layer, drawing)
        guard let link else { return }
        // The last picture may have set the slow rate, and the next one would come at it.
        if let pressed, CACurrentMediaTime() - pressed < 1, link.preferredFrameRateRange != Self.fast { link.preferredFrameRateRange = Self.fast }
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
            for i in state.presses.indices where state.presses[i].seen == nil { state.presses[i].seen = max(time, state.presses[i].time) }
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
        let rate = now.presses.last.map { time - $0.time < 1 } ?? false ? Self.fast : Self.slow
        if link.preferredFrameRateRange != rate { link.preferredFrameRateRange = rate }
        guard let buffer = drawing.queue.makeCommandBuffer() else { return }
        drawing.draw(keys, glow: glow, down: now.held.mapValues { Self.down($0, at: time) }, into: update.drawable.texture, with: buffer)
        buffer.present(update.drawable)
        buffer.commit()
        state.withLock { $0.watch.drew(CACurrentMediaTime() - start) }
        // This picture stays on the screen.
        if !isPlaying, !moves, now.held.values.allSatisfy({ $0 == nil }) {
            let isDark = !glow.contains { $0.w > 0 }
            let rests = state.withLock {
                guard !$0.isNew, $0.presses.count == now.presses.count, $0.presses.last == now.presses.last else { return false }
                link.isPaused = true
                $0.isDark = isDark
                return isDark
            }
            if rests { wentDark() }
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
    private static func down(_ risen: Double?, at time: Double) -> Float {
        guard let risen else { return 1 }
        let share = min(max((time - risen) / LightPlayer.rising, 0), 1)
        return Float((1 - share) * (1 - share))
    }
}

extension CGRect {
    init(_ rect: Rect) { self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height) }
}
