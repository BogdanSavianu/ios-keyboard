import KeyboardCore
import KeyboardModel
import QuartzCore
import UIKit

/// Plays light under the keys. Each piece is drawn ahead into one small picture and handed to the system, which shows its
/// parts one after another: no timer runs, and a slow moment of ours never makes the light stutter.
final class LightPlayer {
    /// Under the presses, the light that runs on its own.
    let background = CALayer()
    let presses = CALayer()

    private var field: LightField?
    private var map: LightMap?
    private var loop: (sheet: LightSheet, start: Double, end: Double)?
    private var recent: [Press] = []
    private var phase = Double.random(in: 0..<1)
    private var made: (shown: Shown, settings: LightSettings)?

    /// How long the background goes on after the last key.
    static let rest = 10.0

    init() {
        for layer in [background, presses] {
            layer.contentsGravity = .resize
            layer.magnificationFilter = .linear
            layer.minificationFilter = .linear
            layer.actions = ["contents": NSNull(), "contentsRect": NSNull(), "bounds": NSNull(), "position": NSNull()]
        }
    }

    /// - Parameter top: where the keys begin.
    func use(_ grid: KeyGrid, _ shown: Shown, top: Double, settings: LightSettings) {
        guard made?.shown != shown || made?.settings != settings else { return }
        let sameKeys = made?.shown == shown
        made = (shown, settings)
        let height = shown.metrics.keysHeight
        let map = sameKeys ? self.map ?? LightMap(grid, height: height) : LightMap(grid, height: height)
        let frame = CGRect(x: 0, y: top - map.above, width: map.width, height: map.height)
        background.frame = frame
        presses.frame = frame
        let field = LightField(settings, on: grid)
        (self.map, self.field) = (map, field)
        if !sameKeys || settings.press == .off { recent = [] }
        presses.removeAllAnimations()
        presses.contents = nil
        guard settings.background != .off, settings.strength > 0 else {
            loop = nil
            background.removeAllAnimations()
            background.contents = nil
            return
        }
        let sheet = LightSheet(background: field, map, framesPerSecond: 20)
        let now = CACurrentMediaTime()
        // The colors go on from where they were when only the keys changed.
        let start = loop.map { sheet.frames == $0.sheet.frames ? $0.start : now } ?? now
        loop = (sheet, start, 0)
        background.contents = sheet.image
        background.contentsRect = CGRect(sheet.rect(of: 0))
        keepMoving(at: now)
    }

    /// The background goes on for whole turns, and so rests where it began.
    func keepMoving(at now: Double = CACurrentMediaTime()) {
        guard var loop, loop.sheet.frames > 1 else { return }
        let length = loop.sheet.duration
        if now > loop.end, loop.end > 0 { loop.start = now }
        let end = loop.start + ((now + Self.rest - loop.start) / length).rounded(.up) * length
        guard end != loop.end || loop.start == now else { return }
        loop.end = end
        self.loop = loop
        background.add(loop.sheet.animation(from: loop.start, turns: (end - loop.start) / length), forKey: "light")
    }

    func press(_ key: Int, at now: Double = CACurrentMediaTime()) {
        guard let field, let map else { return }
        keepMoving(at: now)
        guard field.settings.press != .off, field.settings.strength > 0 else { return }
        phase = (phase + 0.618_034).truncatingRemainder(dividingBy: 1)
        recent.removeAll { now - $0.time > field.pressDuration }
        recent.append(Press(key: key, time: now, phase: phase))
        recent = recent.suffix(field.settings.press == .heat ? 40 : 6)
        let sheet = LightSheet(field, map, presses: recent, from: now)
        presses.contents = sheet.image
        presses.contentsRect = CGRect(sheet.rect(of: sheet.frames - 1))
        presses.add(sheet.animation(from: now, turns: 1), forKey: "light")
    }

    func stop() {
        recent = []
        presses.removeAllAnimations()
        presses.contents = nil
        background.removeAllAnimations()
        loop?.end = 0
        loop?.start = CACurrentMediaTime()
    }
}

extension CGRect {
    init(_ rect: Rect) { self.init(x: rect.x, y: rect.y, width: rect.width, height: rect.height) }
}

extension LightSheet {
    var image: CGImage? {
        guard let data = CGDataProvider(data: Data(pixels) as CFData), let space = CGColorSpace(name: CGColorSpace.sRGB) else {
            return nil
        }
        return CGImage(
            width: columns, height: pixelHeight, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: columns * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: data, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }

    func animation(from start: Double, turns: Double) -> CAAnimation {
        let animation = CAKeyframeAnimation(keyPath: "contentsRect")
        animation.values = (0..<frames).map { NSValue(cgRect: CGRect(rect(of: $0))) }
        animation.keyTimes = (0...frames).map { NSNumber(value: Double($0) / Double(frames)) }
        animation.calculationMode = .discrete
        animation.duration = duration
        animation.beginTime = start
        animation.repeatCount = Float(turns)
        // Shown from the first moment, however late the system starts it.
        animation.fillMode = .backwards
        return animation
    }
}
