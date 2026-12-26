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
    /// What iOS knows it as. The app's own has no name.
    var name: String? { self == .firefly ? nil : rawValue.capitalized }
    var picture: String { "\(rawValue.capitalized) small" }

    /// The one on the Home Screen.
    static var shown: Self { allCases.first { $0.name == UIApplication.shared.alternateIconName } ?? .firefly }
    func show() async throws { try await UIApplication.shared.setAlternateIconName(name) }
}
