import KeyboardCore
import KeyboardModel
import UIKit

/// A key as VoiceOver and the UI tests see it. Its name is read when asked for, so nothing has to follow every letter.
final class KeyElement: UIAccessibilityElement {
    let place: Int
    let key: Key
    let name: String
    private var view: KeyboardView? { accessibilityContainer as? KeyboardView }

    init(_ key: Key, place: Int, frame: CGRect, on layer: KeyboardLayer, in view: KeyboardView) {
        (self.key, self.place, name) = (key, place, Theme.name(of: key, on: layer))
        super.init(accessibilityContainer: view)
        accessibilityFrameInContainerSpace = frame
        accessibilityTraits = view.picking.map { $0.offers(name) ? $0.chosen == name ? [.button, .selected] : .button : [.button, .notEnabled] } ?? .keyboardKey
        accessibilityIdentifier = name
    }

    override var accessibilityLabel: String? {
        get { view.map { Self.name(of: key, face: $0.board.face(of: key), returns: $0.board.engine.traits.returnKind) } }
        set {}
    }

    override var accessibilityValue: String? {
        get {
            if let picking = view?.picking { return picking.uses[name].flatMap(KeyNote.spoken) ?? picking.marked[name] }
            guard key.action == .shift, let view else { return nil }
            return switch view.board.engine.shift {
            case .off: nil
            case .on: String(localized: "On")
            case .locked: String(localized: "Caps lock")
            }
        }
        set {}
    }

    /// Holding a key is hard with VoiceOver: what its hotkey does is among its actions.
    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get {
            guard view?.picking == nil, let board = view?.board, let hotkey = board.hotkey(of: key) else { return nil }
            return [
                UIAccessibilityCustomAction(name: hotkey.title) { [weak board] _ in
                    board?.run(hotkey)
                    return board != nil
                }
            ]
        }
        set {}
    }

    override func accessibilityActivate() -> Bool { view?.press(self) ?? false }

    private static func name(of key: Key, face: KeyFace, returns: ReturnKind) -> String {
        switch key.action {
        case .space: return String(localized: "Space")
        case .delete: return String(localized: "Delete")
        case .shift: return String(localized: "Shift")
        case .return: return name(of: returns)
        case .layer(.letters): return String(localized: "Letters")
        case .layer(.numbers): return String(localized: "Numbers")
        case .layer: return String(localized: "Symbols")
        case .emoji: return String(localized: "Emoji")
        case .nextKeyboard: return String(localized: "Next keyboard")
        case .tool: return KeyTool(key)?.title ?? ""
        case .character("( )"): return String(localized: "Parentheses")
        default: break
        }
        return switch face.content {
        case .letter(let text), .text(let text), .smallText(let text): text
        default: ""
        }
    }

    private static func name(of kind: ReturnKind) -> String {
        switch kind {
        case .go: String(localized: "Go")
        case .google, .yahoo, .search: String(localized: "Search")
        case .send: String(localized: "Send")
        case .next: String(localized: "Next")
        case .done: String(localized: "Done")
        case .join: String(localized: "Join")
        case .route: String(localized: "Route")
        case .continue: String(localized: "Continue")
        case .emergencyCall: String(localized: "Emergency call")
        case .default: String(localized: "Return")
        }
    }
}
