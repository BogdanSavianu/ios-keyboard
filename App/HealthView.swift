import KeyboardModel
import SwiftUI

/// How the keyboard is doing. Numbers only.
struct HealthView: View {
    @State private var health: Health?

    var body: some View {
        List {
            if let health {
                Section {
                    LabeledContent("Opened", value: health.opened, format: .number)
                    if let usual = health.usualStart { LabeledContent("Usual start", value: seconds(usual)) }
                    if let slowest = health.slowestStart { LabeledContent("Slowest start", value: seconds(slowest)) }
                }
                Section {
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
                    Section {
                        ForEach(moments, id: \.self) { moment in
                            if let memory = health.memory(at: moment) {
                                LabeledContent(moment.title, value: "\(Int(memory.megabytes)) MB, \(Int(memory.graphics)) for graphics")
                            }
                        }
                    } header: {
                        Text("Memory")
                    }
                }
                let lights = [2, 3].compactMap { passed in health.light(passed: passed).map { (passed, $0) } }
                let rates = lights.compactMap { passed, light in light.rate.map { (passed, $0) } }
                if !rates.isEmpty {
                    Section("Light, frames a second") {
                        ForEach(rates, id: \.0) { passed, rate in LabeledContent("With \(passed) buffers", value: "\(Int(rate.rounded()))") }
                    }
                }
                if !lights.isEmpty {
                    Section("Pictures of the light that came late") {
                        ForEach(lights, id: \.0) { passed, light in
                            LabeledContent("With \(passed) buffers", value: "\(light.late) of \(light.pictures)")
                        }
                    }
                }
                if let words = health.rereading {
                    Section("Words read again in their sentence") {
                        LabeledContent("Read", value: words.words, format: .number)
                        LabeledContent("Changed", value: words.changed, format: .number)
                        LabeledContent("Changes taken back", value: words.takenBack, format: .number)
                        LabeledContent("Usual time", value: "\(Int((words.usual * 1000).rounded())) ms")
                        LabeledContent("Over 50 ms", value: words.slow, format: .number)
                    }
                }
                if let problem = health.hapticsProblem {
                    Section { LabeledContent("Haptics", value: problem) }
                }
                let bad = (health.failedToStart + health.ended).sorted(by: >)
                if !bad.isEmpty {
                    Section("When") {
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
        .navigationTitle("Keyboard health")
        .navigationBarTitleDisplayMode(.inline)
        .task { health = Kept.health.read() }
    }

    private func seconds(_ value: Double) -> String { Measurement(value: value, unit: UnitDuration.seconds).formatted(.measurement(width: .abbreviated, numberFormatStyle: .number.precision(.fractionLength(2)))) }
}
