import KeyboardCore

/// The calculator that lies where the letters were: what was written on it, and what that makes.
public struct Calculator: Hashable, Sendable {
    /// As it is shown: `184÷3×2`.
    public private(set) var written = ""
    /// What `=` made. The next digit begins anew, the next sign goes on from it.
    private var isDone = false
    /// Before a number's fraction.
    public let mark: Character

    static let signs: Set<Character> = ["+", "−", "×", "÷"]
    static let length = 60

    public init(mark: Character = ".") { self.mark = mark }

    /// Its keys, row after row.
    static func rows(mark: Character) -> [[String]] {
        [["7", "8", "9", "÷"], ["4", "5", "6", "×", "( )"], ["1", "2", "3", "−", "%"], ["0", String(mark), "+", "="]]
    }

    /// The number after the last sign.
    private var number: Substring {
        let start = written.lastIndex { !$0.isNumber && $0 != mark }.map(written.index(after:))
        return written[(start ?? written.startIndex)...]
    }
    private var open: Int { written.count { $0 == "(" } - written.count { $0 == ")" } }

    public mutating func press(_ key: String) {
        guard let sign = key.first else { return }
        if key == "=" { return finish() }
        let begins = isDone && (sign.isNumber || sign == mark || key == "( )")
        isDone = false
        if begins { written = "" }
        guard written.count < Self.length else { return }
        let last = written.last
        switch sign {
        case _ where key == "( )":
            // It closes what can be closed, and opens anything else.
            let closes = open > 0 && (last?.isNumber == true || last == ")" || last == "%")
            if !closes, last?.isNumber == true || last == ")" || last == "%" { written += "×" }
            written += closes ? ")" : "("
        case mark:
            guard !number.contains(mark) else { return }
            if number.isEmpty { written += last == ")" || last == "%" ? "×0" : "0" }
            written.append(mark)
        case "%":
            guard last?.isNumber == true || last == ")" else { return }
            written += "%"
        case _ where Self.signs.contains(sign):
            if last == mark { written.removeLast() }
            // A number may begin with a minus. Otherwise the last sign counts.
            if written.isEmpty || last == "(" {
                if sign == "−" { written.append(sign) }
                return
            }
            while let end = written.last, Self.signs.contains(end) { written.removeLast() }
            if written.isEmpty || written.last == "(" { return }
            written.append(sign)
        default:
            if last == ")" || last == "%" { written += "×" }
            if number == "0" { written.removeLast() }
            written.append(sign)
        }
    }

    public mutating func delete() {
        if isDone { written = "" } else if !written.isEmpty { written.removeLast() }
        isDone = false
    }

    private mutating func finish() {
        guard let result else { return }
        (written, isDone) = (result, true)
    }

    /// What it makes so far, nil while that is nothing or only the number itself. Written with a minus sign one can type.
    public var result: String? {
        guard !isDone else { return written }
        var whole = written
        while let end = whole.last, Self.signs.contains(end) || end == "(" || end == mark { whole.removeLast() }
        guard whole.contains(where: { Self.signs.contains($0) || $0 == "%" }) else { return nil }
        // Half is a result too.
        if !whole.contains(where: Self.signs.contains) { whole += "×1" }
        whole += String(repeating: ")", count: max(whole.count { $0 == "(" } - whole.count { $0 == ")" }, 0))
        return Calculation(before: whole + "=", mark: mark).map { short($0.answer) }
    }

    /// Twelve digits are more than anybody wants in a message: a fraction ends after six, and never says 0 for a little.
    private func short(_ answer: String) -> String {
        guard !answer.contains("e"), let at = answer.firstIndex(of: mark), answer[at...].count > 7,
            let value = Double(answer.map { $0 == mark ? "." : String($0) }.joined()), abs(value) >= 0.001
        else { return answer }
        var short = String(Int((abs(value) * 1e6).rounded()))
        while short.count < 7 { short = "0" + short }
        let fraction = short.suffix(6).reversed().drop { $0 == "0" }.reversed()
        return (value < 0 ? "-" : "") + short.dropLast(6) + (fraction.isEmpty ? "" : String(mark) + String(fraction))
    }
}
