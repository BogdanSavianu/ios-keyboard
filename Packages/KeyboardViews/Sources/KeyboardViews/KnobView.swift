import KeyboardModel
import UIKit

/// The knob beside the suggestions. A finger that moves up or right turns it up, as far as one likes past its edge. A tap turns it off, and
/// the next one back to where it was.
final class KnobView: UIView {
    /// Where it is, 0 to 1.
    private(set) var level = 0.45
    /// Turned by a finger, or by VoiceOver. `isDone` when it was let go.
    var turned: (_ level: Double, _ isDone: Bool) -> Void = { _, _ in }
    /// A finger landed: where the volume really is, if that is known.
    var asks: () -> Double? = { nil }
    /// It went past one of the dots.
    var ticks: () -> Void = {}
    /// How much of its lower edge belongs to the keys under it.
    var edge = 0.0

    /// Its middle, seen from this view, and its size beside the usual one.
    struct Place: Equatable {
        var middle: CGPoint
        var share: Double
    }

    /// Without holes under it: the space the dots take. With them, those around it are closed.
    static let (radius, ring) = (14.6, 19.1)
    static let dots = 13
    private static let travel = 130.0

    private let cover = CALayer(), body = CALayer(), turning = CALayer()
    private var lights: [(off: CALayer, on: CALayer)] = []
    private var made: Made?
    private struct Made: Equatable {
        var place: Place
        var surface: Tint
        var light: LightSettings
        var scale: Double
    }
    private var held: (touch: UITouch, at: CGPoint, level: Double, moved: Bool)?
    var isHeld: Bool { held != nil }
    /// Where a tap turned it off.
    private var before: Double?

    init() {
        super.init(frame: .zero)
        // iOS passes no touches to a clear view of a keyboard.
        backgroundColor = UIColor(white: 0.5, alpha: 0.004)
        layer.addSublayer(cover)
        for _ in 0..<Self.dots {
            let (off, on) = (CALayer(), CALayer())
            for dot in [off, on] { layer.addSublayer(dot) }
            lights.append((off, on))
        }
        layer.addSublayer(body)
        layer.addSublayer(turning)
        isAccessibilityElement = true
        accessibilityTraits = .adjustable
        accessibilityLabel = String(localized: "Volume")
        accessibilityIdentifier = "knob"
    }

    required init?(coder: NSCoder) { fatalError() }

    /// Radians from the right, clockwise: from the lower left over the top to the lower right.
    static func angle(_ level: Double) -> Double { (0.75 + 1.5 * level) * .pi }

    /// - Parameters surface: what it stands on; closes: a piece of the case that hides the holes around it.
    func show(_ place: Place, on surface: Tint, light: LightSettings, closes: CGImage?, scale: Double) {
        cover.contents = closes
        let size = closes.map { CGSize(width: $0.width / 2, height: $0.height / 2) } ?? .zero
        cover.frame = CGRect(x: place.middle.x - size.width / 2, y: place.middle.y - size.height / 2, width: size.width, height: size.height)
        let wanted = Made(place: place, surface: surface, light: light, scale: scale)
        guard made != wanted else { return }
        made = wanted
        let isDark = surface.luminance < 0.18
        let radius = Self.radius * place.share
        let room = 2 * (radius + 8)
        for (part, picture) in [(body, Self.body(radius, isDark, scale)), (turning, Self.turning(radius, isDark, scale))] {
            part.contents = picture
            part.bounds.size = CGSize(width: room, height: room)
            part.position = place.middle
        }
        for (number, light) in lights.enumerated() {
            let share = Double(number) / Double(Self.dots - 1)
            let at = CGPoint(
                x: place.middle.x + cos(Self.angle(share)) * Self.ring * place.share, y: place.middle.y + sin(Self.angle(share)) * Self.ring * place.share)
            let color = made!.light.color(ofLevel: share)
            light.off.contents = Self.dot(surface.mixed(with: isDark ? .white : .black, isDark ? 0.09 : 0.2), glows: false, isDark, scale)
            light.on.contents = Self.dot(color, glows: true, isDark, scale)
            for dot in [light.off, light.on] {
                dot.bounds.size = CGSize(width: 10, height: 10)
                dot.position = at
            }
        }
        turn(to: level)
    }

    /// - Parameter animated: a tap turns it on its own.
    func turn(to level: Double, animated: Bool = false) {
        let old = Self.angle(self.level)
        self.level = min(max(level, 0), 1)
        let angle = Self.angle(self.level)
        CATransaction.begin()
        CATransaction.setDisableActions(!animated)
        CATransaction.setAnimationDuration(0.22)
        turning.setAffineTransform(CGAffineTransform(rotationAngle: angle))
        if animated {
            // Left to itself it takes the shortest way, through the bottom.
            let turn = CABasicAnimation(keyPath: "transform.rotation.z")
            (turn.fromValue, turn.toValue, turn.duration) = (old, angle, 0.22)
            turn.timingFunction = CAMediaTimingFunction(name: .easeOut)
            turning.add(turn, forKey: "transform")
        }
        for (number, light) in lights.enumerated() {
            let share = Double(number) / Double(Self.dots - 1)
            light.on.opacity = self.level < 0.005 ? 0 : Float(min(max((self.level + 0.03 - share) * Double(Self.dots - 1) + 0.6, 0), 1))
        }
        CATransaction.commit()
    }

    // MARK: Touches

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { bounds.contains(point) && point.y <= bounds.height - edge }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard held == nil, let touch = touches.first else { return }
        catchUp()
        held = (touch, touch.location(in: window), level, false)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        let at = held.touch.location(in: window)
        let way = (at.x - held.at.x) - (at.y - held.at.y)
        // Any way at all: only a finger that stayed was a tap.
        guard held.moved || hypot(at.x - held.at.x, at.y - held.at.y) > 4 else { return }
        // It begins where the finger was when that was clear, not with a jump.
        if !held.moved { return self.held = (held.touch, at, level, true) }
        set(held.level + way / Self.travel, isDone: false)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        self.held = nil
        if held.moved { turned(level, true) } else { switchOff() }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let held, touches.contains(held.touch) else { return }
        letGo()
    }

    func letGo() {
        if held?.moved == true { turned(level, true) }
        held = nil
    }

    /// The buttons at the phone's side may have changed it.
    private func catchUp() {
        guard let real = asks(), abs(real - level) > 0.01 else { return }
        before = nil
        turn(to: real)
    }

    private func set(_ wanted: Double, isDone: Bool) {
        let old = level
        let new = min(max(wanted, 0), 1)
        guard new != old else { return }
        before = nil
        turn(to: new)
        let steps = Double(Self.dots - 1)
        if (old * steps).rounded() != (new * steps).rounded() { ticks() }
        turned(new, isDone)
    }

    private func switchOff() {
        let isOff = level < 0.005
        let wanted = isOff ? before ?? 0.3 : 0
        before = isOff ? nil : level
        turn(to: wanted, animated: true)
        ticks()
        turned(wanted, true)
    }

    // MARK: VoiceOver

    override var accessibilityValue: String? {
        get { (asks() ?? level).formatted(.percent.precision(.fractionLength(0))) }
        set {}
    }
    override func accessibilityIncrement() {
        catchUp()
        set(level + 1 / 16, isDone: true)
    }
    override func accessibilityDecrement() {
        catchUp()
        set(level - 1 / 16, isDone: true)
    }
    override func accessibilityActivate() -> Bool {
        catchUp()
        switchOff()
        return true
    }

    // MARK: Pictures

    private static func picture(_ radius: Double, _ scale: Double, _ draw: (CGContext) -> Void) -> CGImage? {
        Case.picture(CGSize(width: 2 * (radius + 8), height: 2 * (radius + 8)), scale: scale) { context in
            context.translateBy(x: radius + 8, y: radius + 8)
            draw(context)
        }
    }

    private static func gray(_ white: Double, _ alpha: Double = 1) -> UIColor { UIColor(red: white, green: white, blue: min(white * 1.02 + 0.012, 1), alpha: alpha) }

    /// What stays as it is while it turns: its shadow, its metal, and the light on that.
    private static func body(_ radius: Double, _ isDark: Bool, _ scale: Double) -> CGImage? {
        picture(radius, scale) { context in
            func disc(_ radius: Double, _ down: Double = 0) -> UIBezierPath {
                UIBezierPath(ovalIn: CGRect(x: -radius, y: down - radius, width: 2 * radius, height: 2 * radius))
            }
            func fill(_ path: UIBezierPath, _ colors: [UIColor]) {
                context.saveGState()
                path.addClip()
                if let made = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(\.cgColor) as CFArray, locations: nil) {
                    context.drawLinearGradient(
                        made, start: CGPoint(x: 0, y: path.bounds.minY), end: CGPoint(x: 0, y: path.bounds.maxY), options: [])
                }
                context.restoreGState()
            }
            // Its side, seen a little from the front, as the keys' sides are.
            context.saveGState()
            context.setShadow(offset: CGSize(width: 0, height: 2.4), blur: 5.5, color: UIColor(white: 0, alpha: isDark ? 0.85 : 0.4).cgColor)
            gray(isDark ? 0.05 : 0.57).setFill()
            disc(radius, 1.4).fill()
            context.restoreGState()
            fill(disc(radius), isDark ? [gray(0.29), gray(0.17), gray(0.09)] : [gray(1), gray(0.9), gray(0.73)])
            // Its top is turned metal: the light stays where it is. In thin wedges, each a little under the next, or lines would show between them.
            context.saveGState()
            disc(radius - 2.9).addClip()
            let count = 120
            for wedge in 0...count {
                let (angle, next) = (Double(wedge) / Double(count) * 2 * .pi, Double(wedge + 2) / Double(count) * 2 * .pi)
                let wave = -cos(2 * angle)
                gray(isDark ? 0.18 + wave * (wave > 0 ? 0.13 : 0.06) : 0.94 + wave * (wave > 0 ? 0.06 : 0.1)).setFill()
                context.move(to: .zero)
                context.addLine(to: CGPoint(x: cos(angle) * radius, y: sin(angle) * radius))
                context.addLine(to: CGPoint(x: cos(next) * radius, y: sin(next) * radius))
                context.fillPath()
            }
            context.restoreGState()
            for (radius, color, width) in [(radius - 3.1, UIColor(white: 1, alpha: isDark ? 0.16 : 1), 0.7), (radius - 2.6, UIColor(white: isDark ? 0 : 0.35, alpha: isDark ? 0.55 : 0.3), 0.6)] {
                let ring = disc(radius)
                ring.lineWidth = width
                color.setStroke()
                ring.stroke()
            }
        }
    }

    /// The ridges for the finger, and the mark, which points right.
    private static func turning(_ radius: Double, _ isDark: Bool, _ scale: Double) -> CGImage? {
        picture(radius, scale) { context in
            let count = 44
            for ridge in 0..<count {
                let angle = Double(ridge) / Double(count) * 2 * .pi
                context.move(to: CGPoint(x: cos(angle) * (radius - 2.5), y: sin(angle) * (radius - 2.5)))
                context.addLine(to: CGPoint(x: cos(angle) * (radius - 0.2), y: sin(angle) * (radius - 0.2)))
            }
            context.setLineWidth(0.62)
            context.setStrokeColor((isDark ? UIColor(white: 0, alpha: 0.55) : UIColor(red: 0.27, green: 0.31, blue: 0.38, alpha: 0.32)).cgColor)
            context.strokePath()
            context.setLineCap(.round)
            context.setLineWidth(2.1 * radius / Self.radius)
            context.setStrokeColor(gray(isDark ? 0.95 : 0.17).cgColor)
            context.move(to: CGPoint(x: radius * 0.34, y: 0))
            context.addLine(to: CGPoint(x: radius * 0.66, y: 0))
            context.strokePath()
        }
    }

    private static func dot(_ color: Tint, glows: Bool, _ isDark: Bool, _ scale: Double) -> CGImage? {
        Case.picture(CGSize(width: 10, height: 10), scale: scale) { context in
            let size = glows ? 1.2 : 1.05
            if glows { context.setShadow(offset: .zero, blur: isDark ? 4 : 2, color: color.ui.withAlphaComponent(0.9).cgColor) }
            color.ui.setFill()
            context.fillEllipse(in: CGRect(x: 5 - size, y: 5 - size, width: 2 * size, height: 2 * size))
        }
    }
}
