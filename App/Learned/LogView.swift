import KeyboardCore
import KeyboardModel
import SwiftUI

/// What autocorrect did, word by word.
struct LogView: View {
    @Environment(SettingsModel.self) private var model
    @State private var log: CorrectionLog?
    @State private var asks = false

    var body: some View {
        @Bindable var model = model
        List {
            // Not rows of the list: those have their corners cut.
            Section {} header: {
                VStack(spacing: 8) {
                    Plate(columns: 1) {
                        KeySwitch(title: "Keep a log", symbol: "clock.arrow.circlepath", isOn: $model.settings.keepsLog, isLow: true)
                        if let log, !log.isEmpty {
                            Display {
                                LabeledContent("Words typed", value: log.words, format: .number)
                                LabeledContent("Corrected", value: log.corrected, format: .number)
                                LabeledContent("Taken back", value: log.takenBack, format: .number)
                                LabeledContent("Suggestions used", value: log.picked, format: .number)
                            }
                        }
                    }
                    Note("Keeps each word that was corrected, with the word before it and where you tapped. It stays on this phone.")
                }
                .textCase(nil)
                .listRowInsets(EdgeInsets())
            }
            if let log, !log.isEmpty {
                Section {
                    ForEach(log.entries.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text([entry.word.typed, entry.word.instead, entry.word.became].compactMap(\.self).joined(separator: " → "))
                            Text("\(entry.word.kind.title), \(entry.date.formatted(date: .abbreviated, time: .shortened))")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    .onDelete { places in
                        let entries = Array(log.entries.reversed())
                        self.log = Kept.log.delete(places.map { entries[$0].id.uuidString }, after: model.settings.logClears)
                    }
                }
                .stageRow()
            }
        }
        .overlay {
            if model.settings.keepsLog, log?.isEmpty ?? true {
                ContentUnavailableView(
                    "Nothing yet", systemImage: "list.bullet.rectangle",
                    description: Text("The log appears here when the keyboard has Full Access."))
            }
        }
        .onStage()
        .navigationTitle("Correction log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let log, !log.isEmpty {
                ShareLink(item: log, preview: SharePreview("Correction log"))
            }
            Button("Delete all", systemImage: "trash", role: .destructive) { asks = true }
        }
        .confirmationDialog("Delete the whole log?", isPresented: $asks, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) {
                // The keyboard may have one that can't be reached from here.
                model.settings.logClears = Settings.nextClear(after: model.settings.logClears)
                Kept.log.delete()
                read()
            }
        }
        .task { read() }
    }

    private func read() { log = Kept.log.read(after: model.settings.logClears) }
}

/// Written only when it is shared, and not kept.
nonisolated extension CorrectionLog: @retroactive Transferable {
    nonisolated public static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { try JSONEncoder().encode($0) }
            .suggestedFileName("corrections.json")
    }
}

extension Outcome.Kind {
    fileprivate var title: String {
        switch self {
        case .corrected, .revised: String(localized: "Corrected")
        case .takenBack: String(localized: "Taken back")
        case .picked: String(localized: "Suggestion used")
        case .byHand: String(localized: "Changed by you")
        }
    }
}
