import KeyboardModel
import KeyboardViews
import SwiftUI

extension Color {
    init(_ tint: Tint) { self.init(red: tint.red, green: tint.green, blue: tint.blue) }
}

extension Tint {
    /// For a color picker.
    var color: Color {
        get { Color(self) }
        set { self = UIColor(newValue).tint }
    }
}
