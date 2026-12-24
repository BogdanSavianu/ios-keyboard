import Foundation
import KeyboardCore

/// One small file that is read whole and written whole. Reading a damaged or missing one gives nil, never an error: the
/// keyboard must come up either way.
public struct SavedFile<Value: Codable>: Sendable {
    public let url: URL?

    public init(_ name: String, in folder: URL?) {
        url = folder?.appending(path: name)
    }

    public func read() -> Value? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    @discardableResult public func write(_ value: Value) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(value) else { return false }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}

/// The folder the app and the keyboard share. The app writes the settings there; the keyboard may read them without Full
/// Access. Which group it is comes from the Info.plist, since a signing certificate may only allow another.
public enum Shared {
    public static var folder: URL? {
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String, !group.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    public static var settings: SavedFile<Settings> { SavedFile("settings.json", in: folder) }
}

/// What the keyboard keeps for itself, in its own container: never leaves it.
public enum Own {
    public static var folder: URL { URL.applicationSupportDirectory }

    public static var memory: SavedFile<Memory> { SavedFile("memory.json", in: folder) }

    public struct Memory: Codable, Equatable, Sendable {
        public var emoji = EmojiHistory()
        /// The last clearing in the app that was carried out.
        public var emojiClears = 0

        public init() {}

        /// Forgets what the app was asked to forget. Returns true when that was something new.
        public mutating func obey(_ settings: Settings) -> Bool {
            guard settings.emojiClears != emojiClears else { return false }
            (emoji, emojiClears) = (EmojiHistory(), settings.emojiClears)
            return true
        }
    }
}
