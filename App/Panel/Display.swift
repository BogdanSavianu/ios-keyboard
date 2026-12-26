import SwiftUI

/// What the keyboard knows, on a dark display.
struct Display<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
            .labeledContentStyle(Readout())
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 0.045, green: 0.05, blue: 0.06).shadow(.inner(color: .black, radius: 3, y: 1)))
                    .shadow(color: scheme.plastic.edge, radius: 0, y: 1)
            }
            // It is dark by day too.
            .environment(\.colorScheme, .dark)
    }

    private struct Readout: LabeledContentStyle {
        func makeBody(configuration: Configuration) -> some View {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    name(configuration)
                    Spacer(minLength: 12)
                    value(configuration)
                }
                VStack(alignment: .leading, spacing: 2) {
                    name(configuration)
                    value(configuration)
                }
            }
            .accessibilityElement(children: .combine)
        }

        private func name(_ configuration: Configuration) -> some View { configuration.label.font(.footnote).foregroundStyle(.white.opacity(0.62)) }
        private func value(_ configuration: Configuration) -> some View {
            configuration.content.font(.system(.subheadline, design: .monospaced, weight: .medium)).foregroundStyle(.white)
        }
    }
}

/// One large number, and what it counts.
struct Count: View {
    var number: Int?
    var title: LocalizedStringKey

    var body: some View {
        Display {
            VStack(alignment: .leading, spacing: 1) {
                Text(number.map { $0.formatted() } ?? "–").font(.system(.title2, design: .monospaced, weight: .semibold)).foregroundStyle(.white).minimumScaleFactor(0.6).lineLimit(1)
                Text(title).font(.footnote).foregroundStyle(.white.opacity(0.62))
            }
        }
        .accessibilityElement(children: .combine)
    }
}
