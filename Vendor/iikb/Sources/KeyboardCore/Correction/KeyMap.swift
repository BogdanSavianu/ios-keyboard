/// Which key a touch means, worked out after every edit from where your taps for each key land and how likely each key
/// is next, so a touch costs a few multiplications. It holds only for the text it was made for.
public struct KeyMap: Sendable {
    let signature: String
    private let keys: [String: Entry]
    /// Ours: the sign just typed after a word, on the keys with the signs. A space comes next nearly always, and "heart,!Kimberly" was one
    /// that landed a little high.
    var sign: String?
    /// Ours: how likely delete and shift come next, where a tap on their edge may have meant the letter beside them. An "m" that lands a little
    /// too far right took the space before it away: "of migratory" became "ofigratory".
    var edges: (delete: Double, shift: Double)?
    private let hasOdds: Bool
    /// How somebody taps a key that isn't learned.
    private let usual: Posterior

    private struct Entry: Sendable {
        let posterior: Posterior
        let logOdds: Double
        /// The same beside a digit.
        var besideDigit: Double { max(logOdds, Math.log(KeyMap.leastLetter)) }
    }

    /// `next` is how likely each key is next, by its label.
    /// - Parameter digit: how likely each digit is, where words are expected.
    init(grid: KeyGrid, touches: TouchModel.Layout, next: [String: Double]?, digit: Double = 1) {
        signature = grid.signature
        (hasOdds, usual) = (next != nil, touches.posterior(""))
        var keys: [String: Entry] = [:]
        for row in grid.rows {
            for item in row {
                guard let label = item.key.label, keys[label] == nil else { continue }
                keys[label] = Entry(
                    posterior: touches.posterior(label),
                    logOdds: next.flatMap { ($0[label.lowercased()] ?? (Self.isDigit(label) ? digit : nil)).map(Math.log) } ?? 0)
            }
        }
        self.keys = keys
    }

    /// Ours: how likely each digit is to come next after a space, and inside a word, in the row above the letters. Counted as sure, as
    /// every key without odds is, the digits took the taps that land high on the top letters, and one word in five came out wrong.
    nonisolated(unsafe) public static var digitOdds = (first: 0.0005, inside: 0.00001)
    /// Ours: how likely a letter is at least, beside a digit inside a word. After "poziti", which is written "poziți", an "e" was thought to be
    /// less likely than any digit, and "poziti3" came out though the tap was on the e.
    nonisolated(unsafe) public static var leastLetter = 0.0001
    private static func isDigit(_ label: String) -> Bool { label.count == 1 && label.first?.isNumber == true }

    /// The borders as they rest, wherever nothing is known of the next letter.
    public init(_ touches: TouchModel, on grid: KeyGrid) { self.init(grid: grid, touches: touches.layout(grid), next: nil) }

    /// The touch model's likelihood for each key the tap reaches, times how likely that key is next. Keys without a
    /// label (shift, delete, return…) keep exactly the taps that land on them. Ours: so does the middle of every key.
    public func key(atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        guard let nearest = grid.index(atX: x, y: y) else { return nil }
        if let sign, let space = space(insteadOf: nearest, after: sign, atX: x, y: y, in: grid) { return space }
        if let letter = letter(insteadOf: nearest, atX: x, y: y, in: grid) { return letter }
        guard grid.signature == signature, grid.rows[nearest.row][nearest.key].key.label != nil else { return nearest }
        let frame = grid.rows[nearest.row][nearest.key].frame
        if abs(x - frame.midX) < frame.width * 0.25, abs(y - frame.midY) < frame.height * 0.25 { return nearest }
        var best = nearest
        var bestScore = -Double.infinity
        var (digit, letter): (Reach?, Double) = (nil, -.infinity)
        for (r, row) in grid.rows.enumerated() {
            for (k, item) in row.enumerated() {
                guard let label = item.key.label, grid.reaches(label, x: x, y: y), let entry = keys[label] else {
                    continue
                }
                let cell = grid.cell(of: item.frame)
                let (u, v) = TouchModel.offset(x: x, y: y, in: cell)
                let fit = entry.posterior.logPredictive(u, v) - Math.log(cell.width * cell.height)
                let score = fit + entry.logOdds
                if Self.isDigit(label) {
                    if score > digit?.score ?? -.infinity { digit = Reach(row: r, key: k, score: score) }
                    continue
                }
                letter = max(letter, fit + entry.besideDigit)
                if score > bestScore { (best, bestScore) = ((r, k), score) }
            }
        }
        if let digit, digit.score > bestScore, digit.score > letter { return (digit.row, digit.key) }
        return best
    }

    /// Never for the same sign again ("..."), nor from the middle of a key.
    private func space(insteadOf nearest: (row: Int, key: Int), after sign: String, atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        let (key, frame) = grid.rows[nearest.row][nearest.key]
        guard case .character(let hit) = key.action, hit != sign, y > frame.midY + frame.height * 0.25, grid.reaches(" ", x: x, y: y) else { return nil }
        let below = nearest.row + 1
        guard below < grid.rows.count else { return nil }
        // A split keyboard has two.
        return grid.rows[below].firstIndex { $0.key.action == .space && x >= $0.frame.x && x <= $0.frame.x + $0.frame.width }.map { (below, $0) }
    }

    private func letter(insteadOf nearest: (row: Int, key: Int), atX x: Double, y: Double, in grid: KeyGrid) -> (row: Int, key: Int)? {
        guard let edges, hasOdds, grid.signature == signature else { return nil }
        let (key, frame) = grid.rows[nearest.row][nearest.key]
        guard let odds = key.action == .delete ? edges.delete : key.action == .shift ? edges.shift : nil else { return nil }
        guard abs(x - frame.midX) >= frame.width * 0.25 || abs(y - frame.midY) >= frame.height * 0.25 else { return nil }
        func fit(_ posterior: Posterior, _ cell: Rect) -> Double {
            let (u, v) = TouchModel.offset(x: x, y: y, in: cell)
            return posterior.logPredictive(u, v) - Math.log(cell.width * cell.height)
        }
        var (best, bestScore): ((row: Int, key: Int)?, Double) = (nil, fit(usual, grid.cell(of: frame)) + Math.log(odds))
        for (r, row) in grid.rows.enumerated() {
            for (k, item) in row.enumerated() {
                guard let label = item.key.label, label != " ", !Self.isDigit(label), grid.reaches(label, x: x, y: y), let entry = keys[label] else { continue }
                let score = fit(entry.posterior, grid.cell(of: item.frame)) + entry.logOdds
                if score > bestScore { (best, bestScore) = ((r, k), score) }
            }
        }
        return best
    }

    /// How often each is the next key: after a letter, and where a word begins.
    nonisolated(unsafe) public static var edgeOdds = (delete: 0.04, shift: 0.004, shiftFirst: 0.05)

    private struct Reach {
        var row: Int, key: Int, score: Double
    }
}

extension Corrector {
    /// The key map for the next touch after `prefix` (`nil` where words aren't expected).
    func keyMap(after prefix: String?) -> KeyMap {
        let next = prefix.flatMap { prefix in
            lexicon.map { letters($0).keyOdds(languageModel($0).next(after: prefix.lowercased())) }
        }
        let digit = prefix?.isEmpty == true ? KeyMap.digitOdds.first : KeyMap.digitOdds.inside
        return KeyMap(grid: grid, touches: memory.touches.layout(grid), next: next, digit: digit)
    }
}
