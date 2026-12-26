import Foundation
import KeyboardModel

/// Whether the keyboard was turned on in the phone's settings.
enum Setup {
    static var isDone: Bool {
        // iOS keeps the list where any app can read it.
        let keyboards = UserDefaults.standard.stringArray(forKey: "AppleKeyboards") ?? []
        let ours = (Bundle.main.bundleIdentifier ?? "dev.savianu.keyboard") + "."
        // It writes this file itself, so then it was opened before.
        return keyboards.contains { $0.hasPrefix(ours) } || Kept.health.written != nil
    }
}
