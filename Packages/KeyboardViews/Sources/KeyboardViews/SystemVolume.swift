import UIKit

/// The phone's volume. Only a slider of Apple's may change it (`MPVolumeView`), so one is here, out of sight, and is moved by the knob. Apple
/// doesn't promise that this works: where it doesn't, the knob turns and nothing happens.
final class SystemVolume {
    /// One for the whole process. A keyboard comes up a hundred times a day, and Apple's view connects to the sound system each time it is made.
    private static var made: UIView?
    private let view: UIView
    private weak var host: UIView?
    /// The simulator has none.
    private var slider: UISlider? { Self.slider(in: view) }

    private static func slider(in view: UIView) -> UISlider? { view as? UISlider ?? view.subviews.lazy.compactMap(slider).first }

    /// MediaPlayer is large, and few keyboards have a knob: it is loaded for those only, and a letter never waits for it.
    @concurrent nonisolated static func load() async { Bundle(path: "/System/Library/Frameworks/MediaPlayer.framework")?.load() }

    /// Nil where there is no such slider, or before it was loaded.
    /// - Parameter host: it does nothing outside a window, and iOS may show no sign for the volume while there is one in it.
    init?(in host: UIView) {
        guard let kind = NSClassFromString("MPVolumeView") as? UIView.Type else { return nil }
        view = Self.made ?? kind.init(frame: CGRect(x: -300, y: 0, width: 200, height: 30))
        (Self.made, self.host) = (view, host)
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        host.insertSubview(view, at: 0)
        view.layoutIfNeeded()
    }

    /// 0 to 1.
    var level: Double? { slider.map { Double($0.value) } }

    /// - Parameter isDone: the finger let go.
    func set(_ level: Double, isDone: Bool) {
        guard let slider else { return }
        slider.setValue(Float(level), animated: false)
        slider.sendActions(for: isDone ? [.valueChanged, .touchUpInside] : .valueChanged)
    }

    /// Another keyboard may have it by now.
    func leave() { if view.superview === host { view.removeFromSuperview() } }
}
