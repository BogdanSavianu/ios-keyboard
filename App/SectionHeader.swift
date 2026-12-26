import SwiftUI

/// The title of a section, and beside it a key that puts back this section alone, once something in it was changed.
struct SectionHeader: View {
    var title: LocalizedStringKey
    var isChanged = false
    var reset: () -> Void = {}

    var body: some View {
        HStack {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary).accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Reset", action: reset)
                .buttonStyle(SmallKeyStyle())
                .accessibilityLabel(Text("Reset \(Text(title))"))
                // Its place stays, so that nothing moves under the finger.
                .opacity(isChanged ? 1 : 0)
                .disabled(!isChanged)
                .accessibilityHidden(!isChanged)
        }
        .textCase(nil)
        .padding(.horizontal, 8)
    }
}
