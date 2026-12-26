/// The letters a key holds under it, the one a hold types first.
///
/// On a, i, s and t that is the Romanian one, with a comma below ș and ț, never a cedilla, and the plain letter follows. On
/// every other key the plain one is first, so a slow thumb types what it would have typed quickly. The rest is in the order
/// of Hex's Romanian keyboard, which has the same letters as Apple's.
public enum Accents {
    private static let romanian: [String: Int] = ["a": 2, "i": 1, "s": 1, "t": 1]

    public static func held(by character: String) -> [String] {
        guard var held = all[character]?.split(separator: " ").map(String.init) else { return [] }
        held.insert(character, at: romanian[character] ?? 0)
        return held
    }

    /// Those there is room for on the key itself, as the app shows it.
    static func printed(on character: String) -> [String] {
        let held = held(by: character).filter { $0 != character }
        return character.allSatisfy(\.isLetter) ? Array(held.prefix(romanian[character] ?? 2)) : []
    }

    /// As it is typed with shift. Swift makes "SS" of ß, which has had a capital of its own since 2017.
    public static func capital(_ letter: String) -> String { letter == "ß" ? "ẞ" : letter.uppercased() }

    private static let all: [String: String] = [
        "a": "ă â à á ä æ ã å ā",
        "c": "ç ć č",
        "d": "đ",
        "e": "é è ê ë ę ė ē",
        "g": "ğ",
        "i": "î ï ì í į ī",
        "l": "ł",
        "n": "ñ ń",
        "o": "ö ô ó ò õ ø œ ō",
        "s": "ș ß ś š",
        "t": "ț",
        "u": "ü ú ù û ū",
        "y": "ÿ ý",
        "z": "ž ź ż",
        "0": "°",
        "-": "– — •",
        "/": "\\",
        "$": "€ £ ¥ ₩ ₽ ¢",
        "&": "§",
        "\"": "„ ” “ « »",
        "'": "’ ‘ ‚ `",
        ".": "… : ;",
        ",": ";",
        "?": "¿",
        "!": "¡",
        "%": "‰",
        "=": "≠ ≈",
        "+": "±",
    ]
}
