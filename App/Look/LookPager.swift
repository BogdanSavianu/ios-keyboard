import KeyboardModel
import SwiftUI

/// Swiped from side to side. The keyboards beside the one in the middle look in from the edges.
struct LookPager: View {
    var settings: KeyboardModel.Settings
    /// Called with the one that was swiped to.
    var wear: (String) -> Void
    @State private var shown: String?
    @State private var isMoving = false
    /// Of the room there is for it, and of the whole window.
    @State private var width = 0.0
    @State private var window = 0.0
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 8) {
                    ForEach(settings.gallery) { style in
                        KeyboardPreview(settings: wearing(style), label: style.name, showsBar: true)
                            .frame(width: page)
                            .frame(maxHeight: .infinity)
                            .scrollTransition(.interactive) { content, phase in
                                content.opacity(phase.isIdentity ? 1 : 0.55).scaleEffect(phase.isIdentity ? 1 : 0.92)
                            }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, max((width - page) / 2, 0), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
            .scrollPosition(id: $shown, anchor: .center)
            .scrollIndicators(.hidden)
            .onScrollPhaseChange { _, phase in
                isMoving = phase != .idle
                if !isMoving { settle() }
            }
            // When the phone folds, others pass the middle too. Only a swipe chooses.
            .onChange(of: shown) { if isMoving { settle() } }
            // Also when the worn one was deleted.
            .onChange(of: settings.look, initial: true) { _, look in if shown != look { shown = look } }
            .frame(height: tallest)
            // Wider or narrower, as when the phone unfolds, the same place shows another keyboard.
            .onChange(of: page) { Task { reader.scrollTo(settings.look, anchor: .center) } }
        }
        // The neighbors fade before they are under the bars.
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.04), .init(color: .black, location: 0.96), .init(color: .clear, location: 1)],
                startPoint: .leading, endPoint: .trailing)
        }
        .onGeometryChange(for: [Double].self) { proxy in
            [proxy.size.width, proxy.size.width + proxy.safeAreaInsets.leading + proxy.safeAreaInsets.trailing]
        } action: { sizes in
            (width, window) = (sizes[0], sizes[1])
        }
    }

    private func settle() { if let shown, shown != settings.look { wear(shown) } }

    private var page: Double { max(min(width * 0.86, 640), 1) }

    /// All pages are as high as the highest keyboard: nothing under them moves.
    private var tallest: Double {
        guard window > 0 else { return 260 }
        return settings.gallery.map {
            let real = KeyboardPreview.size(wearing($0), inWindow: window, isShort: height == .compact, isDark: scheme == .dark, hasBar: true)
            return (real.height * min(page / real.width, 1)).rounded(.up)
        }.max() ?? 260
    }

    private func wearing(_ style: Style) -> KeyboardModel.Settings {
        var settings = settings
        (settings.look, settings.lightLook) = (style.id, KeyboardModel.Settings.sameLook)
        return settings
    }
}
