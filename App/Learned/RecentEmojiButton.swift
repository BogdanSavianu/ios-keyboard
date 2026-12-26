import SwiftUI

/// The keyboard keeps the recent emoji where the app can't see them, only have them cleared.
struct RecentEmojiButton: View {
    @Environment(SettingsModel.self) private var model
    @State private var hasCleared = false

    var body: some View {
        KeyButton(title: hasCleared ? "Recent emoji cleared" : "Clear recent emoji", symbol: hasCleared ? "checkmark" : "face.smiling", isLow: false) {
            model.settings.emojiClears += 1
            hasCleared = model.isShared
        }
        .disabled(hasCleared)
        .task(id: hasCleared) {
            guard hasCleared, (try? await Task.sleep(for: .seconds(2))) != nil else { return }
            hasCleared = false
        }
    }
}
