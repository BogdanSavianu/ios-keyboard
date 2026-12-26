import SwiftUI

/// Looks, typing, what was learned, and the app itself.
struct RootView: View {
    private enum Page { case look, typing, learned, app }

    @State private var page = Page.look

    var body: some View {
        TabView(selection: $page) {
            Tab("Look", systemImage: "paintpalette", value: .look) { LookView() }
            Tab("Typing", systemImage: "keyboard", value: .typing) { TypingView() }
            Tab("Learned", systemImage: "hand.tap", value: .learned) { LearnedView() }
            Tab("Settings", systemImage: "gearshape", value: .app) { AppView() }
        }
    }
}
