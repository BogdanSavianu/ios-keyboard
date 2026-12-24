import Foundation

/// Tells the keyboard that the app wrote new settings, so it changes while it is open. The message carries nothing.
public enum SettingsWatch {
    private static let name = "dev.savianu.keyboard.settings"
    private static var changed: (() -> Void)?

    public static func post() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }

    public static func start(_ changed: @escaping () -> Void) {
        let isWatching = self.changed != nil
        self.changed = changed
        // Each new keyboard takes the place of the one before.
        guard !isWatching else { return }
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, _, _, _ in Task { @MainActor in SettingsWatch.changed?() } },
            name as CFString, nil, .deliverImmediately)
    }
}
