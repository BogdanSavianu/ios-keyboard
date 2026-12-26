import Foundation
import KeyboardCore

/// One small file that is read whole and written whole. Reading a damaged or missing one gives nil, never an error: the
/// keyboard must come up either way.
public struct SavedFile<Value: Codable>: Sendable {
    public let url: URL?
    /// It never goes into a backup, since a backup leaves the phone.
    private let staysHere: Bool

    public init(_ name: String, in folder: URL?, staysHere: Bool = false) {
        url = folder?.appending(path: name)
        self.staysHere = staysHere
    }

    public func read() -> Value? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(Value.self, from: data)
    }

    public var written: Date? {
        guard let url else { return nil }
        return (try? FileManager.default.attributesOfItem(atPath: url.path))?[.modificationDate] as? Date
    }

    public func delete() { if let url { try? FileManager.default.removeItem(at: url) } }

    @discardableResult public func write(_ value: Value) -> Bool {
        guard var url, let data = try? JSONEncoder().encode(value) else { return false }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard (try? data.write(to: url, options: .atomic)) != nil else { return false }
        if staysHere {
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return true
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

    public static var memory: SavedFile<Memory> { SavedFile("memory.json", in: folder, staysHere: true) }

    public struct Memory: Codable, Equatable, Sendable {
        public var emoji = EmojiHistory()
        /// The last clearing in the app that was carried out.
        public var emojiClears = 0
        public var logClears: Int?
        /// The keys split or joined with the key for it, by posture, and what was chosen in the app then.
        private var splits: [String: Bool]?
        private var splitChoice: Settings.Split?

        public init() {}

        /// Forgets what the app was asked to forget. Returns true when that was something new.
        public mutating func obey(_ settings: Settings) -> Bool {
            guard settings.emojiClears != emojiClears else { return false }
            (emoji, emojiClears) = (EmojiHistory(), settings.emojiClears)
            return true
        }

        /// The same for the correction log, which may lie where the app can't delete it.
        public mutating func forgetsLog(_ settings: Settings) -> Bool {
            guard settings.logClears != logClears ?? 0 else { return false }
            logClears = settings.logClears
            return true
        }

        /// A choice made in the app since counts more than the key.
        public func splits(under settings: Settings) -> [Posture: Bool] {
            guard splitChoice == settings.split, let splits else { return [:] }
            return Dictionary(uniqueKeysWithValues: splits.compactMap { name, isSplit in Posture(rawValue: name).map { ($0, isSplit) } })
        }

        public mutating func keep(_ splits: [Posture: Bool], under settings: Settings) {
            self.splits = splits.isEmpty ? nil : Dictionary(uniqueKeysWithValues: splits.map { ($0.key.rawValue, $0.value) })
            splitChoice = settings.split
        }
    }
}
