import KeyboardModel
import SwiftUI

/// How the keyboard is doing. Numbers only.
struct HealthView: View {
    @State private var health: Health?

    var body: some View {
        Panels {
            if let health {
                Readings {
                    if let build = health.build { LabeledContent("Build", value: build) }
                    LabeledContent("Opened", value: health.opened, format: .number)
                    if let usual = health.usualStart { LabeledContent("Usual start", value: seconds(usual)) }
                    if let slowest = health.slowestStart { LabeledContent("Slowest start", value: seconds(slowest)) }
                }
                Readings {
                    LabeledContent("Didn't finish opening", value: health.failedToStart.count, format: .number)
                    LabeledContent("Ended while open", value: health.ended.count, format: .number)
                    LabeledContent("Low memory warnings", value: health.memoryWarnings, format: .number)
                    if let last = health.starts.last {
                        LabeledContent("Memory at start", value: "\(Int(last.megabytes)) MB")
                        LabeledContent("Memory left", value: "\(Int(last.megabytesLeft)) MB")
                    }
                }
                let moments = Health.Moment.allCases.filter { health.memory(at: $0) != nil }
                if !moments.isEmpty {
                    Readings("Memory") {
                        ForEach(moments, id: \.self) { moment in
                            if let memory = health.memory(at: moment) {
                                LabeledContent(moment.title, value: "\(Int(memory.megabytes)) MB, \(Int(memory.graphics)) for graphics")
                            }
                        }
                        if let now = health.openings {
                            LabeledContent("Opened \(now.count) times", value: growth(now))
                            LabeledContent("Apps it is open in", value: now.keyboards, format: .number)
                        }
                        if let before = health.openingsBefore { LabeledContent("Before that, \(before.count) times", value: growth(before)) }
                    }
                }
                let grown = [health.openingsBefore, health.openings].compactMap(\.self).max { size($0) < size($1) }
                if let grown, case let kinds = grown.last.growth(since: grown.first), !kinds.isEmpty {
                    Readings("What grew over \(grown.count) openings") {
                        ForEach(kinds, id: \.kind) { LabeledContent($0.kind, value: "\(Int($0.from)) to \(Int($0.to)) MB") }
                    }
                }
                if let short = health.shortage {
                    Readings("When memory ran short") {
                        LabeledContent("At", value: short.date, format: .dateTime)
                        LabeledContent("First warning", value: "\(Int(short.first.megabytes)) MB, \(Int(short.first.graphics)) for graphics")
                        LabeledContent("Most", value: "\(Int(short.most.megabytes)) MB, \(Int(short.most.graphics)) for graphics")
                        LabeledContent("Memory left", value: "\(Int(short.left)) MB")
                        LabeledContent("Warnings", value: short.warnings, format: .number)
                        LabeledContent("Open", value: Health.Part.allCases.filter(short.open.contains).map(\.rawValue).joined(separator: ", ").ifEmpty("only the keys"))
                        LabeledContent("Keyboards", value: "\(short.keyboards), \(short.awake) with pictures")
                        LabeledContent("Light started", value: short.lights, format: .number)
                        ForEach(short.most.growth(since: Health.Memory(megabytes: 0, graphics: 0), most: 8), id: \.kind) { LabeledContent($0.kind, value: "\(Int($0.to)) MB") }
                    }
                }
                if let light = health.light(passed: 2) {
                    Readings("Light") {
                        if let rate = light.rate { LabeledContent("Frames a second", value: "\(Int(rate.rounded()))") }
                        LabeledContent("Late", value: "\(light.late) of \(light.pictures)")
                    }
                }
                Readings("Words read again in their sentence") {
                    LabeledContent("Read", value: health.rereading?.words ?? 0, format: .number)
                    if let words = health.rereading {
                        LabeledContent("Changed", value: words.changed, format: .number)
                        LabeledContent("Changes taken back", value: words.takenBack, format: .number)
                        if let ahead = words.ahead { LabeledContent("Ready before the space", value: ahead, format: .number) }
                        LabeledContent("Usual time", value: "\(Int((words.usual * 1000).rounded())) ms")
                        LabeledContent("Over 50 ms", value: words.slow, format: .number)
                    }
                }
                if let problem = health.hapticsProblem {
                    Readings { LabeledContent("Haptics", value: problem) }
                }
                let bad = (health.failedToStart + health.ended).sorted(by: >)
                if !bad.isEmpty {
                    Readings("When") {
                        ForEach(bad, id: \.self) { Text($0, format: .dateTime) }
                    }
                }
            }
        }
        .overlay {
            if health == nil {
                ContentUnavailableView(
                    "Nothing yet", systemImage: "waveform.path.ecg",
                    description: Text("This appears when the keyboard has Full Access and was opened once."))
            }
        }
        .onStage()
        .navigationTitle("Keyboard health")
        .navigationBarTitleDisplayMode(.inline)
        .task { health = Kept.health.read() }
    }

    private func size(_ openings: Health.Openings) -> Double { openings.last.megabytes - openings.first.megabytes }

    private func growth(_ openings: Health.Openings) -> String {
        "\(Int(openings.first.megabytes)) to \(Int(openings.last.megabytes)) MB, \(Int(openings.first.graphics)) to \(Int(openings.last.graphics)) for graphics"
    }

    private func seconds(_ value: Double) -> String { Measurement(value: value, unit: UnitDuration.seconds).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(2)))) }
}

private extension String {
    func ifEmpty(_ other: String) -> String { isEmpty ? other : self }
}

/// A display with a few numbers, and what they are about.
private struct Readings<Content: View>: View {
    var title: LocalizedStringKey?
    @ViewBuilder var content: Content

    init(_ title: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) { (self.title, self.content) = (title, content()) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title { SectionHeader(title: title) }
            Plate(columns: 1) { Display { content } }
        }
    }
}
