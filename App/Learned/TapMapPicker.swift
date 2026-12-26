import KeyboardModel
import SwiftUI

/// The ways the phone was held while typing, and which rows were above the letters.
struct TapMapPicker: View {
    var places: [TapMap.Place]
    @Binding var shown: TapMap.Place?

    var body: some View {
        Group {
            if places.count > 3 { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
        }
        .textCase(nil)
        .padding(.bottom, 8)
    }

    private var picker: some View {
        Picker("Phone", selection: $shown) {
            ForEach(places) { Text($0.title).tag($0) }
        }
    }
}

extension TapMap.Place {
    fileprivate var title: String {
        let phone =
            switch posture {
            case .folded: "Folded"
            case .foldedTurned: "Turned"
            case .open: "Open"
            case .openTurned: "Open turned"
            }
        let parts = [isSplit ? "split" : nil, rows.contains(.tools) ? "action keys" : nil, rows.contains(.numbers) ? "number row" : nil]
        return ([phone] + parts.compactMap(\.self)).joined(separator: ", ")
    }
}
