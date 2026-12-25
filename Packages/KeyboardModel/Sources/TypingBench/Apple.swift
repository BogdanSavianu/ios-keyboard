import AppKit

/// What a keyboard gets from Apple without any words of its own: the key nearest to each tap, and then the system's spell checker,
/// told which language it is. This is where we start from.
enum Apple {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: String] = [:]

    static func corrected(_ text: String, language: String) -> String {
        text.split(separator: " ").map { word($0.description, language) }.joined(separator: " ") + " "
    }

    private static func word(_ word: String, _ language: String) -> String {
        lock.withLock {
            let key = language + " " + word
            if let known = known[key] { return known }
            let checker = NSSpellChecker.shared
            let all = NSRange(location: 0, length: (word as NSString).length)
            var result = word
            let slip = checker.checkSpelling(of: word, startingAt: 0, language: language, wrap: false, inSpellDocumentWithTag: 0, wordCount: nil)
            if slip.length > 0 {
                result = checker.correction(forWordRange: all, in: word, language: language, inSpellDocumentWithTag: 0)
                    ?? checker.guesses(forWordRange: all, in: word, language: language, inSpellDocumentWithTag: 0)?.first ?? word
            }
            known[key] = result
            return result
        }
    }
}
