import KeyboardModel
import UIKit

/// What is forgotten counts as gone wherever it lies: the keyboard may have a copy the app can't reach, and begins anew when these go up.
extension SettingsModel {
    func forgetEverything() {
        settings.learningClears = Settings.nextClear(after: settings.learningClears)
        settings.logClears = Settings.nextClear(after: settings.logClears)
        settings.emojiClears += 1
        Kept.memory.delete()
        Kept.log.delete()
        emptyClipboard()
    }

    func emptyClipboard() {
        let isAllowed = Kept.clipboard.read()?.isAllowed ?? false
        settings.clipboard.clears = Settings.nextClear(after: settings.clipboard.clears)
        Kept.clipboard.delete()
        guard settings.clipboard.isOn else { return }
        // The last text is still on the phone's clipboard and must not come back. Whether iOS asks first is worth knowing still.
        var empty = Clipboard()
        (empty.seen, empty.isAllowed) = (UIPasteboard.general.changeCount, isAllowed)
        Kept.clipboard.write(.init(clears: settings.clipboard.clears, empty))
    }
}
