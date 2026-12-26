import Testing
import UIKit
@testable import KeyboardApp

/// Each icon that can be chosen is one iOS knows, and has its picture.
@Test(arguments: AppIcon.allCases) func everyIconIsThere(_ icon: AppIcon) throws {
    #expect(UIImage(named: icon.picture) != nil)
    let icons = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any])
    #expect(icons["CFBundlePrimaryIcon"] != nil)
    let others = try #require(icons["CFBundleAlternateIcons"] as? [String: Any])
    if let name = icon.name { #expect(others[name] != nil) }
    #expect(others.count == AppIcon.allCases.count - 1)
}
