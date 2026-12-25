import Foundation
@testable import KeyboardCore

/// The sentence model's scores in Swift beside those Tools/model/reference.py worked out in Python with the same rounded weights.
enum SentenceCheck {
    struct Case: Decodable {
        var sentence: String
        /// Where the word begins and ends, in Unicode scalars.
        var hidden: [Int]
        var written: String
        var readings: [[ReadingField]]
        var scores: [Double]
    }

    enum ReadingField: Decodable {
        case word(String)
        case number(Double)

        init(from decoder: any Swift.Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let word = try? value.decode(String.self) { self = .word(word) } else { self = .number(try value.decode(Double.self)) }
        }
    }

    static func run(_ arguments: [String]) {
        let file = URL(fileURLWithPath: arguments.first ?? "build/model/check.json")
        let modelURL = file.deletingLastPathComponent().appendingPathComponent("sentence.model")
        guard let model = SentenceModel(url: modelURL) else { return print("no model at \(modelURL.path)") }
        let cases = try! JSONDecoder().decode([Case].self, from: Data(contentsOf: file))
        var worst = 0.0
        var apart: [(Double, String)] = []
        var sameBest = 0
        var times: [Double] = []
        let clock = ContinuousClock()
        for item in cases {
            let readings = item.readings.map { fields -> SentenceModel.Reading in
                guard case .word(let word) = fields[0], case .number(let taps) = fields[1], case .number(let score) = fields[2]
                else { fatalError() }
                return SentenceModel.Reading(word: word, taps: taps, score: score)
            }
            let scalars = item.sentence.unicodeScalars
            let hidden = scalars.index(scalars.startIndex, offsetBy: item.hidden[0])..<scalars.index(scalars.startIndex, offsetBy: item.hidden[1])
            let start = clock.now
            let got = model.weigh(readings, at: hidden, in: item.sentence, written: item.written)
            times.append((clock.now - start) / .milliseconds(1))
            let off = zip(got, item.scores).map { abs($0 - $1) }.max() ?? 0
            worst = max(worst, off)
            if off > 0.1 { apart.append((off, item.sentence)) }
            if got.indices.max(by: { got[$0] < got[$1] }) == item.scores.indices.max(by: { item.scores[$0] < item.scores[$1] }) {
                sameBest += 1
            }
        }
        for (off, what) in apart.sorted(by: { $0.0 > $1.0 }).prefix(5) { print(String(format: "%.2f", off), what) }
        times.sort()
        print(
            String(
                format: "%d cases: the same likeliest reading in %d, scores at most %.4f apart; %.1f ms each, half under %.1f ms",
                cases.count, sameBest, worst, times.reduce(0, +) / Double(times.count), times[times.count / 2]))
    }
}
