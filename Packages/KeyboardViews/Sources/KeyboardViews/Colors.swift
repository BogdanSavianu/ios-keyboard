import KeyboardModel
import UIKit

extension Tint {
    var ui: UIColor { UIColor(red: red, green: green, blue: blue, alpha: 1) }
    var cg: CGColor { ui.cgColor }
}

extension UIColor {
    /// The color as the settings keep it.
    public var tint: Tint {
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        getRed(&red, green: &green, blue: &blue, alpha: nil)
        return Tint(min(max(red, 0), 1), min(max(green, 0), 1), min(max(blue, 0), 1))
    }
}
