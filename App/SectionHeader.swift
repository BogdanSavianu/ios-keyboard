import SwiftUI

/// The title of a section, and beside it a button that puts back this section alone, once something in it was changed.
struct SectionHeader: View {
    var title: LocalizedStringKey
    var isChanged: Bool
    var reset: () -> Void

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            if isChanged {
                Button("Reset", action: reset)
                    .font(.subheadline)
                    .textCase(nil)
                    .accessibilityLabel(Text("Reset \(Text(title))"))
            }
        }
    }
}
