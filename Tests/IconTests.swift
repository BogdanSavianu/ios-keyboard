import Testing
import UIKit
@testable import KeyboardApp

/// Each icon that can be chosen is one iOS knows, and has its picture.
@Test(arguments: AppIcon.allCases) func everyIconIsThere(_ icon: AppIcon) throws {
    #expect(UIImage(named: icon.picture) != nil)
    let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
    #expect(icons["CFBundlePrimaryIcon"] != nil)
    let others = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
    #expect(others[icon.name] != nil)
}

/// On the phone iOS changed the icon and went on saying that the app has its own.
@Test func theChosenIconStaysChosen() {
    #expect(AppIcon.shown(iOS: nil, chosen: nil) == .firefly)
    #expect(AppIcon.shown(iOS: nil, chosen: "coral") == .coral)
    #expect(AppIcon.shown(iOS: "Coral", chosen: "dragon") == .dragon)
    #expect(AppIcon.shown(iOS: "Dragon", chosen: nil) == .dragon)
    #expect(AppIcon.shown(iOS: "gone", chosen: "gone") == .firefly)
}
