import KeyboardCore
import KeyboardModel
import UIKit

/// The field of the app the keyboard is in.
///
/// Nothing here may run after the keyboard went away: iOS takes the proxy down while our controller lives on.
public final class ProxyDocument: @MainActor TextDocument {
    private let proxy: () -> (any UITextDocumentProxy)?

    /// - Parameter proxy: nil once the controller is gone. A repeating key may still ask.
    public init(_ proxy: @escaping () -> (any UITextDocumentProxy)?) { self.proxy = proxy }

    public var textBeforeInput: String? { proxy()?.documentContextBeforeInput }
    public var textAfterInput: String? { proxy()?.documentContextAfterInput }
    public var selectedText: String? { proxy()?.selectedText }

    public func insert(_ text: String) { proxy()?.insertText(text) }

    public func deleteBackward(_ count: Int) {
        for _ in 0..<count { proxy()?.deleteBackward() }
    }

    /// We count letters as they are seen, iOS in UTF-16 units: an emoji is one for us and two or more for it.
    public func moveCursor(by offset: Int) {
        guard let proxy = proxy() else { return }
        let crossed =
            offset > 0
            ? (proxy.documentContextAfterInput ?? "").prefix(offset) : (proxy.documentContextBeforeInput ?? "").suffix(-offset)
        let extra = crossed.utf16.count - crossed.count
        proxy.adjustTextPosition(byCharacterOffset: offset > 0 ? offset + extra : offset - extra)
    }
}

/// What a field asks for.
public struct FieldTraits {
    public var traits: InputTraits
    public var pad: Pad?

    public init(_ proxy: any UITextDocumentProxy) {
        let type = proxy.keyboardType ?? .default
        let content = proxy.textContentType ?? nil
        let kind: InputKind =
            switch type {
            case .emailAddress: .email
            case .URL: .url
            case .numberPad, .asciiCapableNumberPad, .phonePad, .namePhonePad, .numbersAndPunctuation: .number
            case .decimalPad: .decimal
            case .twitter: .twitter
            case .webSearch: .webSearch
            default: .text
            }
        pad =
            switch type {
            case .numberPad, .asciiCapableNumberPad, .phonePad: .digits
            case .decimalPad: .decimal(mark: Locale.current.decimalSeparator ?? ".")
            default: nil
            }
        traits = InputTraits(
            kind: kind,
            content: Self.contents[content ?? .name] ?? .other,
            returnKind: Self.returnKind(proxy.returnKeyType ?? .default, in: kind),
            autocapitalization: Self.capitals(proxy.autocapitalizationType ?? .sentences),
            // Addresses and numbers are typed as they are. The engine knows only both or none.
            smartPunctuation: [.text, .twitter].contains(kind) && proxy.smartQuotesType != .no && proxy.smartDashesType != .no,
            returnRequiresText: proxy.enablesReturnKeyAutomatically ?? false,
            autocorrection: proxy.autocorrectionType != .no && !(content.map(Self.literal.contains) ?? false),
            // Numbers may be codes and cards, and a field without autocorrection holds a name to sign in with or a password.
            isPrivate: proxy.isSecureTextEntry == true || [.email, .url, .webSearch, .number, .decimal].contains(kind)
                || proxy.autocorrectionType == .no || (content.map(Self.secret.contains) ?? false))
    }

    /// Passwords, codes, cards, email and the web: nothing is learned or kept from these.
    private static let secret: Set<UITextContentType> = [
        .password, .newPassword, .username, .oneTimeCode, .creditCardNumber, .creditCardSecurityCode, .emailAddress, .URL,
        .creditCardExpiration, .creditCardExpirationMonth, .creditCardExpirationYear, .creditCardName, .creditCardGivenName,
        .creditCardMiddleName, .creditCardFamilyName, .creditCardType, .telephoneNumber,
    ]

    /// Typed letter by letter, never corrected.
    private static let literal: Set<UITextContentType> = secret.union([.postalCode])

    private static let contents: [UITextContentType: InputContent] = [
        .emailAddress: .emailAddress, .URL: .url, .username: .username, .telephoneNumber: .telephoneNumber,
        .oneTimeCode: .oneTimeCode, .postalCode: .postalCode, .creditCardNumber: .creditCardNumber,
    ]

    private static func returnKind(_ type: UIReturnKeyType, in kind: InputKind) -> ReturnKind {
        switch type {
        case .go: .go
        case .google: .google
        case .join: .join
        case .next: .next
        case .route: .route
        case .search: .search
        case .send: .send
        case .yahoo: .yahoo
        case .done: .done
        case .emergencyCall: .emergencyCall
        case .continue: .continue
        default: kind == .webSearch ? .go : .default
        }
    }

    private static func capitals(_ type: UITextAutocapitalizationType) -> Autocapitalization {
        switch type {
        case .none: .none
        case .words: .words
        case .allCharacters: .allCharacters
        default: .sentences
        }
    }
}
