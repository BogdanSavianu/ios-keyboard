import KeyboardModel
import UIKit

/// While a finger holds the knob: the keyboard out of focus, and over it the same knob, larger, away from the edge.
final class KnobStage: UIView {
    private let blur = UIVisualEffectView()
    let knob = KnobView()
    /// From where it grows, and back to where it shrinks.
    private var small = CGAffineTransform.identity

    /// How large it is beside the usual one, and how far its middle is from the small one's, to the left and down: the finger is
    /// then a little outside its lights, and can go all the way around without leaving the keyboard.
    static let (share, shift) = (2.6, 52.0)

    init() {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        for view in [blur, knob] { addSubview(view) }
    }

    required init?(coder: NSCoder) { nil }

    /// - Parameter shape: the case, where there is one: nothing beside it is out of focus.
    func show(from place: KnobView.Place, on surface: Tint, light: LightSettings, isDark: Bool, shape: CGImage?, level: Double, scale: Double) {
        let middle = CGPoint(x: place.middle.x - Self.shift, y: place.middle.y + Self.shift)
        let reach = (KnobView.ring + 8) * Self.share
        UIView.performWithoutAnimation {
            blur.frame = bounds
            blur.mask = shape.map {
                let mask = UIImageView(image: UIImage(cgImage: $0))
                mask.frame = bounds
                return mask
            }
            blur.effect = nil
            knob.transform = .identity
            knob.frame = CGRect(x: middle.x - reach, y: middle.y - reach, width: 2 * reach, height: 2 * reach)
            knob.show(KnobView.Place(middle: CGPoint(x: reach, y: reach), share: Self.share), on: surface, light: light, closes: nil, scale: scale)
            knob.turn(to: level)
            let size = place.share / Self.share
            small = CGAffineTransform(translationX: Self.shift, y: -Self.shift).scaledBy(x: size, y: size)
            knob.transform = Self.isStill ? .identity : small
            knob.alpha = Self.isStill ? 0 : 1
        }
        let options: UIView.AnimationOptions = [.beginFromCurrentState, .allowUserInteraction]
        UIView.animate(springDuration: 0.34, bounce: 0.18, options: options) {
            knob.transform = .identity
            knob.alpha = 1
        }
        focus?.stopAnimation(true)
        // iOS only has blurs that leave nothing to see. One that stops on its way there leaves the keys.
        let focus = UIViewPropertyAnimator(duration: 1, curve: .linear) { [blur] in
            blur.effect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
        }
        focus.startAnimation()
        self.focus = focus
        Task { [weak focus] in
            try? await Task.sleep(for: .seconds(Self.strength))
            if let focus, focus.state == .active, !focus.isReversed { focus.pauseAnimation() }
        }
    }

    /// How far it goes, of all the blur there is. Also how long that takes.
    private static let strength = 0.22
    private var focus: UIViewPropertyAnimator?

    /// Before it goes: an animator that waits in the middle must not be let go.
    override func willMove(toSuperview view: UIView?) {
        super.willMove(toSuperview: view)
        guard view == nil, let focus, focus.state == .active else { return }
        focus.stopAnimation(true)
        self.focus = nil
    }

    func hide(then done: @escaping () -> Void) {
        if let focus, focus.state == .active {
            focus.pauseAnimation()
            focus.isReversed = true
            focus.startAnimation()
        }
        UIView.animate(springDuration: 0.26, bounce: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            if Self.isStill { knob.alpha = 0 } else { knob.transform = small }
        } completion: { _ in
            // Also when iOS ended it early, as it does when the app goes away.
            done()
        }
    }

    private static var isStill: Bool { UIAccessibility.isReduceMotionEnabled }
}
