import SwiftUI

/// A name on the left and what is typed beside it, or under it where the text is very large. The field says the name to VoiceOver itself.
struct FieldRow<Content: View>: View {
    var title: LocalizedStringKey
    @ViewBuilder var content: Content
    @ScaledMetric private var width = 104.0
    @Environment(\.dynamicTypeSize) private var size

    var body: some View {
        let isLarge = size.isAccessibilitySize
        let layout = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        layout {
            Text(title).foregroundStyle(.secondary).frame(width: isLarge ? nil : width, alignment: .leading).accessibilityHidden(true)
            content
        }
    }
}
