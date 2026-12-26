import Foundation
import KeyboardModel

/// What gets the next color.
enum ColorTarget: Hashable {
    /// A key with its place on the keyboard, 0 to 1: colors may run across all keys.
    case letters, sides, key(String, at: CGPoint)

    var key: String? { if case .key(let name, _) = self { name } else { nil } }

    var title: String {
        switch self {
        case .letters: String(localized: "Letters")
        case .sides: String(localized: "Other keys")
        case .key(let name, _): Self.title(of: name)
        }
    }

    static func title(of key: String) -> String {
        switch key {
        case "space": String(localized: "Space")
        case "layer": String(localized: "123")
        case "symbols": String(localized: "#+=")
        case "globe": String(localized: "Globe")
        case _ where key.hasSuffix(" tool"): KeyTool(rawValue: String(key.dropLast(5)))?.title ?? key
        case _ where key.count == 1: key.uppercased()
        default: key.capitalized
        }
    }
}
