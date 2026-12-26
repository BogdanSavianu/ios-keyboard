import UIKit

/// The icons of the app: artisan keys among lit ones. `Tools/draw-icons` draws them.
enum AppIcon: String, CaseIterable, Identifiable {
    case firefly, lantern, coral, river, dusk, dragon, donut

    var id: Self { self }
    var title: String {
        switch self {
        case .firefly: String(localized: "Firefly")
        case .lantern: String(localized: "Lantern")
        case .coral: String(localized: "Coral")
        case .river: String(localized: "River")
        case .dusk: String(localized: "Dusk")
        case .dragon: String(localized: "Dragon")
        case .donut: String(localized: "Donut")
        }
    }
    /// What iOS knows it as. The app's own is there a second time with a name: without one, iOS does nothing where it believes that it has it already.
    var name: String { rawValue.capitalized }
    var picture: String { "\(rawValue.capitalized) small" }

    /// The one on the Home Screen, as far as one can know. On a phone iOS changed it, and still told the app that it had its own, so what was chosen
    /// here counts more than that.
    static var shown: Self { shown(iOS: UIApplication.shared.alternateIconName, chosen: UserDefaults.standard.string(forKey: key)) }
    static func shown(iOS name: String?, chosen: String?) -> Self {
        chosen.flatMap(Self.init) ?? allCases.first { $0.name == name } ?? .firefly
    }
    private static let key = "app icon"

    /// iOS says it with a message of its own when it did. Its errors mean little: it also gives one when only that message was interrupted.
    func show() async {
        UserDefaults.standard.set(rawValue, forKey: Self.key)
        try? await UIApplication.shared.setAlternateIconName(name)
    }
}
