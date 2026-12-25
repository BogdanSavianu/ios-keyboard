import KeyboardCore
import KeyboardModel
import KeyboardViews
import SwiftUI

/// The keyboard itself, typing into nothing.
struct KeyboardPreview: UIViewRepresentable {
    var settings: Settings

    func makeUIView(context: Context) -> KeyboardView {
        let view = KeyboardView(document: Nowhere(), settings: settings)
        view.drawsBoard = true
        view.isAccessibilityElement = true
        view.accessibilityLabel = String(localized: "Keyboard preview")
        return view
    }

    func updateUIView(_ view: KeyboardView, context: Context) { view.board.settings = settings }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: KeyboardView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite else { return nil }
        let posture = Posture(width: width, isShort: uiView.traitCollection.verticalSizeClass == .compact)
        return CGSize(width: width, height: Metrics(posture, split: settings.isSplit(posture)).keysHeight)
    }

    private final class Nowhere: TextDocument {
        var textBeforeInput: String? { "" }
        var textAfterInput: String? { "" }
        func insert(_ text: String) {}
        func deleteBackward(_ count: Int) {}
        func moveCursor(by offset: Int) {}
    }
}
