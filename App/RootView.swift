import SwiftUI

/// Looks, typing, and what was learned.
struct RootView: View {
    private enum Page { case look, typing, learned }

    @State private var page = Page.look

    var body: some View {
        TabView(selection: $page) {
            Tab("Look", systemImage: "paintpalette", value: .look) { LookView() }
            Tab("Typing", systemImage: "keyboard", value: .typing) { TypingView() }
            Tab("Learned", systemImage: "hand.tap", value: .learned) { LearnedView() }
        }
    }
}
