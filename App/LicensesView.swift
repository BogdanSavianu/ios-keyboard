import SwiftUI

/// The notices of everything in the app that others made. The file is kept by hand, next to THIRD_PARTY.md.
struct LicensesView: View {
    private let text = Bundle.main.url(forResource: "Licenses", withExtension: "txt")
        .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""

    var body: some View {
        ScrollView {
            // In pieces: one text this long is slow to lay out.
            LazyVStack(alignment: .leading, spacing: 12) {
                ForEach(Array(text.split(separator: "\n\n").enumerated()), id: \.offset) { Text($0.element) }
            }
            .font(.footnote)
            .textSelection(.enabled)
            .padding()
        }
        .navigationTitle("Licenses")
        .navigationBarTitleDisplayMode(.inline)
    }
}
