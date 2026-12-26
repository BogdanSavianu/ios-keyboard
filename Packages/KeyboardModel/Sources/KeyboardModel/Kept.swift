import Foundation
import KeyboardCore

/// Something the app can delete a part of.
public protocol Forgetting {
    mutating func forget(_ part: String)
}

/// What the keyboard keeps over the days. With Full Access it lies in the folder shared with the app, where it can be seen and
/// deleted. Without, iOS lets the keyboard write only into its own.
///
/// So there can be two copies, and the app can't reach one of them. Each says how often the app had asked to forget everything when
/// it was begun: one from before the last time counts as gone, wherever it lies. And the app never writes what the keyboard knows:
/// it notes what to delete, which the keyboard then does to the copy that knows the most.
public struct KeptFile<Value: Codable & Sendable & Forgetting>: Sendable {
    public struct Copy: Codable, Sendable {
        public var clears: Int
        /// How often the keyboard saved it. The copy with the most knows the most.
        public var saves = 0
        /// What the app deleted since, numbered, and the last number that was carried out here.
        var deleted: [Int: String] = [:]
        var obeyed = 0
        public var value: Value

        public init(clears: Int = 0, _ value: Value) {
            self.clears = clears
            self.value = value
        }

        /// Whether this one knows more.
        public func isNewer(than other: Copy) -> Bool { (clears, saves) > (other.clears, other.saves) }

        /// Deletes what the app deleted from another copy since.
        /// - Returns: what that was.
        @discardableResult public mutating func obey(_ other: Copy) -> [String] {
            let new = other.deleted.filter { $0.key > obeyed }.sorted { $0.key < $1.key }
            for (number, part) in new {
                value.forget(part)
                deleted[number] = part
            }
            obeyed = max(obeyed, other.obeyed, new.last?.key ?? 0)
            return new.map(\.value)
        }
    }

    let shared: SavedFile<Copy>
    let own: SavedFile<Copy>

    public init(_ name: String, shared: URL? = Shared.folder, own: URL? = Own.folder) {
        self.shared = SavedFile(name, in: shared, staysHere: true)
        self.own = SavedFile(name, in: own, staysHere: true)
    }

    /// When either copy was last written, by the app or by us.
    public var written: Date? { [shared.written, own.written].compactMap { $0 }.max() }

    /// - Parameter clears: how often the app has asked to forget everything.
    public func copy(after clears: Int = 0) -> Copy? {
        let copies = [shared, own].compactMap { $0.read() }.filter { $0.clears >= clears }
        guard var best = copies.max(by: { $1.isNewer(than: $0) }) else { return nil }
        for copy in copies { best.obey(copy) }
        return best
    }

    public func read(after clears: Int = 0) -> Value? { copy(after: clears)?.value }

    /// For the keyboard. There is only ever one copy that can be written: a second one would come back when the first is deleted.
    /// Full Access comes and goes, and a shared copy that can't be written any more falls behind.
    public func write(_ copy: Copy) {
        var copy = copy
        copy.saves += 1
        copy.deleted = [:]
        if shared.write(copy) { own.delete() } else { own.write(copy) }
    }

    /// For the app: what is left without these parts.
    public func delete(_ parts: [String], after clears: Int = 0) -> Value? {
        guard var copy = shared.read(), copy.clears >= clears else { return nil }
        for part in parts {
            copy.deleted[max(copy.obeyed, copy.deleted.keys.max() ?? 0) + 1] = part
            copy.value.forget(part)
        }
        shared.write(copy)
        return copy.value
    }

    /// Whatever was begun before the app asked to forget everything.
    public func deleteOld(before clears: Int) {
        for file in [shared, own] where file.read().map({ $0.clears < clears }) ?? false { file.delete() }
    }

    public func delete() {
        shared.delete()
        own.delete()
    }
}

extension KeptFile.Copy where Value == TypingMemory {
    /// What another keyboard of ours knows, and the words that were removed from the suggestions here meanwhile. When the app deleted something
    /// since, it may have been one of them, and what the other one says counts.
    /// - Parameter memory: what is known here, on top of this copy.
    /// - Returns: whether it now knows more than it did.
    public mutating func keepRefusals(of memory: TypingMemory, since last: Self) -> Bool {
        guard clears == last.clears, obeyed == last.obeyed else { return false }
        let missing = (memory.unwanted ?? []).subtracting(value.unwanted ?? [])
        for word in missing { value.refuse(word) }
        return !missing.isEmpty
    }
}

extension TypingMemory: Forgetting {
    public static func word(_ word: String) -> String { "word " + word }
    public static func fixes(of typed: String) -> String { "fix " + typed }
    /// That a word was removed from the suggestions.
    public static func refusal(of word: String) -> String { "refusal " + word }
    /// Where the taps landed on one layout.
    public static func taps(_ signature: String) -> String { "taps " + signature }
    /// All of them, and all it knows of how they are used.
    public static let words = "words"

    public mutating func forget(_ part: String) {
        let word = String(part.drop { $0 != " " }.dropFirst())
        if part == Self.words {
            let touches = touches
            self = TypingMemory()
            self.touches = touches
        } else if part.hasPrefix("word ") {
            forgetUsage(of: word)
            stopKeeping(word)
        } else if part.hasPrefix("refusal ") {
            offerAgain(word)
        } else if part.hasPrefix("taps ") {
            touches.forget(word)
        } else {
            forgetFixes(of: word)
        }
    }
}

extension CorrectionLog: Forgetting {
    public mutating func forget(_ part: String) { UUID(uuidString: part).map { delete([$0]) } }
}

extension Health: Forgetting {
    public mutating func forget(_ part: String) {}
}

public enum Kept {
    /// Files are written one after another here, off the main thread.
    static let queue = DispatchQueue(label: "dev.savianu.keyboard.saving", qos: .utility)

    /// - Parameter last: iOS may stop the keyboard any moment: it is asked to wait for this.
    public static func later(last: Bool = false, _ work: @escaping @Sendable () -> Void) {
        #if os(iOS)
            if last {
                let done = DispatchSemaphore(value: 0)
                ProcessInfo.processInfo.performExpiringActivity(withReason: "saving") { isOver in
                    if !isOver { _ = done.wait(timeout: .now() + 5) }
                }
                return queue.async {
                    work()
                    done.signal()
                }
            }
        #endif
        queue.async(execute: work)
    }

    /// The words, what follows what, and where the thumbs land.
    public static var memory: KeptFile<TypingMemory> { KeptFile("learned.json") }
    public static var log: KeptFile<CorrectionLog> { KeptFile("corrections.json") }
    public static var health: KeptFile<Health> { KeptFile("health.json") }
}
