import KeyboardCore

/// Turns touches into key events. It knows no views and no clock: positions and times come in, so a test can type ten
/// thousand letters with overlapping fingers in a second.
///
/// - A letter is typed when its finger lifts, or as soon as another finger lands: fast typing overlaps, and the letters
///   must come in the order the fingers landed. Return waits no longer than a letter.
/// - What was pressed is typed, also when the touch is cut short or held a little long.
/// - Shift, delete and the layer keys act when the finger lands.
/// - Every touch means a key: gaps belong to the nearest one.
public final class Fingers {
    public struct Timing: Sendable {
        /// How long a letter is held before it offers what is under it.
        public var hold = 0.4
        /// How long space is held before it moves the cursor.
        public var cursorHold = 0.4
        /// Space held this long without moving was meant for the cursor, and types nothing.
        public var slowSpace = 0.75
        public var repeatDelay = 0.42
        public var repeatEvery = 0.085
        /// After this many single letters, delete goes on by whole words.
        public var lettersBeforeWords = 16
        public var wordEvery = 0.22
        public var doubleTap = 0.32
        /// A letter that lands later than this after shift, while shift is down, is its capital. Sooner, shift was tapped.
        public var shiftTap = 0.2
        /// How far a finger moves, in keys, before it means another key than the one it landed on.
        public var slide = 0.65
        /// How far down a top letter is pulled, in its height, before it gives its number, and how far back before it doesn't.
        public var pull = 0.5
        public var pullBack = 0.35
        /// How far a finger moves the cursor one place.
        public var cursorStep = 9.0

        public init() {}
    }

    /// What the view shows and the phone does, apart from the text.
    public enum Feedback: Equatable, Sendable {
        /// A finger is on this key: light it, click.
        case pressed(row: Int, key: Int)
        /// The finger moved on to another key without lifting.
        case moved(row: Int, key: Int)
        case choices(Choices?)
        case cursor(Bool)
        case deleted
        /// A tool that is held did its work once more.
        case repeated
    }

    public typealias ID = Int

    /// Which key a touch means. The engine's answer moves the borders with what it learned.
    public var resolve: (Double, Double) -> (row: Int, key: Int)? = { _, _ in nil }
    /// What a held key offers, as it will be typed. Nothing, and holding it does nothing.
    public var offer: (Key) -> [Held] = { $0.alternates.map(Held.letter) }
    public var send: (KeyboardEvent) -> Void = { _ in }
    /// Something else than a letter was picked from under a held key.
    public var act: (Held) -> Void = { _ in }
    public var deleteWord: () -> Void = {}
    public var feedback: (Feedback) -> Void = { _ in }
    public var timing = Timing()
    /// How far above the keys can be drawn, for the letters a held key offers.
    public var roomAbove = 0.0
    public private(set) var grid = KeyGrid()

    private enum State: Equatable {
        case down
        case choosing(Choices)
        /// A top letter that was pulled down, for the number on it.
        case pulled(Choices)
        case cursor(sent: Int, from: Double, moved: Bool)
        /// Typed or given up already; its lifting means nothing.
        case done
    }

    private struct Finger {
        let id: ID
        let landed: (x: Double, y: Double)
        let time: Double
        /// The key it acted on when it landed, which has to be let go: shift, delete or a layer key.
        var held: Key?
        var key: Key
        var frame: Rect
        var at: (x: Double, y: Double)
        var slid = false
        var state = State.down
        var due: Double?
        var repeats = 0
        /// It lies on delete, and was read as the letter beside it: whoever holds it there means delete.
        var isOnDelete = false
    }

    /// In the order they landed.
    private var fingers: [Finger] = []
    private var lastShift = -Double.infinity
    private var isCapital = false
    /// The time of the last event.
    private var now = -Double.infinity

    public init() {}

    public var isIdle: Bool { fingers.allSatisfy { $0.state == .done } }

    /// Shift is held for what is typed now: it is a capital.
    public var holdsShift: Bool { isCapital || fingers.contains { $0.state != .done && $0.held?.action == .shift } }

    /// When `tick` has something to do, if nothing else happens before.
    public var deadline: Double? { fingers.compactMap(\.due).min() }

    /// The keys changed: another layer, another size.
    public func use(_ grid: KeyGrid) { self.grid = grid }

    /// The keys are about to change or go away: letters still held are typed first, as the keys they were.
    public func typeHeld() {
        finishLetters()
        for finger in fingers where finger.held != nil && finger.slid { finish(finger.id) }
    }

    /// A suggestion took the place of the word: a letter that was down before it was tapped belongs to that word, and is not
    /// typed any more. One that came down since belongs to the next.
    public func dropLetters(before time: Double) {
        for finger in fingers where finger.held == nil && finger.time < time && Self.isLetter(finger.key) {
            guard end(finger.id) != nil else { continue }
            switch finger.state {
            case .choosing, .pulled: feedback(.choices(nil))
            default: break
            }
        }
    }

    /// What was down before a suggestion was tapped, and is not a letter of the word, comes before it.
    public func typeHeld(before time: Double) {
        for finger in fingers where finger.held == nil && finger.time < time && finger.key.isInput && !Self.isLetter(finger.key) {
            finish(finger.id)
        }
    }

    /// When the last letter that was typed came down.
    private var lastTyped = -Double.infinity
    /// Whether somebody is in the middle of typing.
    var typedLately: Bool { now - lastTyped < 1 }

    private static func isLetter(_ key: Key) -> Bool {
        if case .character(let value) = key.action { value.allSatisfy(\.isLetter) } else { false }
    }

    public func land(_ id: ID, x: Double, y: Double, at time: Double) {
        now = time
        fingers.removeAll { $0.id == id }
        finishLetters(andReturn: true)
        guard let spot = resolve(x, y) ?? grid.index(atX: x, y: y) else { return }
        let (key, frame) = grid.rows[spot.row][spot.key]
        var finger = Finger(id: id, landed: (x, y), time: time, key: key, frame: frame, at: (x, y))
        switch key.action {
        case .shift:
            finger.held = key
            let taps = time - lastShift < timing.doubleTap ? 2 : 1
            lastShift = taps == 2 ? -.infinity : time
            send(.down(key, tapCount: taps))
        case .delete:
            finger.held = key
            finger.due = time + timing.repeatDelay
            send(.down(key, tapCount: 1))
        case .layer:
            finger.held = key
            send(.down(key, tapCount: 1))
        case .space:
            finger.due = time + timing.cursorHold
        case .character:
            if let under = grid.index(atX: x, y: y), grid.rows[under.row][under.key].key.action == .delete {
                finger.isOnDelete = true
                finger.due = time + timing.repeatDelay
            } else if !offer(key).isEmpty {
                finger.due = time + timing.hold
            }
        case .tool:
            if KeyTool(key)?.repeats == true { finger.due = time + timing.repeatDelay }
        default: break
        }
        if key.action != .shift { lastShift = -.infinity }
        fingers.append(finger)
        feedback(.pressed(row: spot.row, key: spot.key))
    }

    public func move(_ id: ID, x: Double, y: Double, at time: Double) {
        now = time
        guard let i = fingers.firstIndex(where: { $0.id == id }) else { return }
        fingers[i].at = (x, y)
        switch fingers[i].state {
        case .done: return
        case .choosing(var choices):
            choices.move(to: x)
            guard fingers[i].state != .choosing(choices) else { return }
            fingers[i].state = .choosing(choices)
            feedback(.choices(choices))
        case .cursor(let sent, let from, _):
            let steps = Int((x - from) / timing.cursorStep)
            guard steps != sent else { return }
            fingers[i].state = .cursor(sent: steps, from: from, moved: true)
            fingers[i].due = nil
            send(.cursor(offset: steps - sent))
        case .pulled:
            guard fingers[i].at.y - fingers[i].landed.y < timing.pullBack * fingers[i].frame.height else { return }
            fingers[i].state = .down
            feedback(.choices(nil))
        case .down:
            if !pull(i) { slide(i) }
        }
    }

    /// Down from a top letter is the number on it, never the letter below.
    private func pull(_ i: Int) -> Bool {
        let finger = fingers[i]
        guard let number = finger.key.secondary, finger.held == nil, !finger.slid else { return false }
        let (x, y) = (finger.at.x - finger.landed.x, finger.at.y - finger.landed.y)
        guard y > timing.pull * finger.frame.height, abs(x) < y else { return false }
        let choices = Choices([.letter(number)], over: finger.frame, width: grid.width, room: roomAbove, landedAt: finger.landed.x)
        fingers[i].state = .pulled(choices)
        fingers[i].due = nil
        feedback(.choices(choices))
        return true
    }

    /// A finger that goes clearly past its key means the one it is on now. Up to then a rolling thumb stays on its key.
    private func slide(_ i: Int) {
        let finger = fingers[i]
        if finger.held?.action == .delete { return }
        guard finger.slid || isFar(finger), let spot = grid.index(atX: finger.at.x, y: finger.at.y) else { return }
        let (key, frame) = grid.rows[spot.row][spot.key]
        guard frame != finger.frame || key != finger.key else { return }
        // A letter slides to letters, and shift or a layer key to what it opened. The rest stay where they landed.
        guard key.isInput, finger.key.isInput || finger.held != nil else { return }
        fingers[i].slid = true
        fingers[i].key = key
        fingers[i].frame = frame
        fingers[i].due = offer(key).isEmpty ? nil : now + timing.hold
        feedback(.moved(row: spot.row, key: spot.key))
    }

    private func isFar(_ finger: Finger) -> Bool {
        let unit = (x: max(finger.frame.width, 1), y: max(finger.frame.height, 1))
        let reach = finger.key.action == .space ? 0.5 : timing.slide
        return max(abs(finger.at.x - finger.landed.x) / min(unit.x, unit.y * 1.4), abs(finger.at.y - finger.landed.y) / unit.y)
            > reach
    }

    public func lift(_ id: ID, x: Double, y: Double, at time: Double) {
        move(id, x: x, y: y, at: time)
        finish(id)
        fingers.removeAll { $0.id == id }
    }

    /// The system took the touch, because the phone folds, an app comes up or a swipe of its own began. A thumb that only
    /// rolled on its key had typed, and so it does; one that went far, or up from the bottom row on the way home, had not.
    public func cancel(_ id: ID) {
        guard let finger = fingers.first(where: { $0.id == id }) else { return }
        if isTypedWhenCutShort(finger) { finish(id) } else { letGo(id) }
        fingers.removeAll { $0.id == id }
    }

    private func isTypedWhenCutShort(_ finger: Finger) -> Bool {
        guard finger.key.isInput, finger.held == nil else { return false }
        switch finger.state {
        case .cursor, .done: return false
        case .choosing(let choices): return choices.picked.letter != nil
        case .pulled: return true
        case .down:
            let isLast = finger.frame.y >= grid.rows.last?.first?.frame.y ?? .infinity
            let goesHome = isLast && finger.at.y < finger.landed.y - 8
            return !finger.slid && !isFar(finger) && !goesHome
        }
    }

    /// The keyboard is going away, or a panel covers the keys.
    public func cancelAll() {
        typeHeld()
        for finger in fingers { cancel(finger.id) }
    }

    /// Runs what became due: a held letter opens, delete repeats, space takes the cursor.
    public func tick(_ time: Double) {
        now = time
        for id in fingers.filter({ $0.due.map { $0 <= time } ?? false }).map(\.id) {
            guard let i = fingers.firstIndex(where: { $0.id == id }) else { continue }
            fingers[i].due = nil
            if fingers[i].isOnDelete, !fingers[i].slid { becomeDelete(i) }
            switch fingers[i].key.action {
            case .delete:
                fingers[i].repeats += 1
                let words = fingers[i].repeats > timing.lettersBeforeWords
                fingers[i].due = time + (words ? timing.wordEvery : timing.repeatEvery)
                if words { deleteWord() } else { send(.down(fingers[i].key, tapCount: 1)) }
                feedback(.deleted)
            case .space:
                if case .cursor(let sent, let from, _) = fingers[i].state {
                    // Held on without moving, it was meant for the cursor all the same.
                    fingers[i].state = .cursor(sent: sent, from: from, moved: true)
                    break
                }
                fingers[i].state = .cursor(sent: 0, from: fingers[i].at.x, moved: false)
                fingers[i].due = fingers[i].time + timing.slowSpace
                feedback(.cursor(true))
            case .character:
                let finger = fingers[i]
                let offered = offer(finger.key)
                guard !offered.isEmpty else { break }
                let choices = Choices(offered, over: finger.frame, width: grid.width, room: roomAbove, landedAt: finger.at.x)
                fingers[i].state = .choosing(choices)
                feedback(.choices(choices))
            case .tool:
                fingers[i].repeats += 1
                fingers[i].due = time + timing.repeatEvery
                send(.trigger(fingers[i].key))
                feedback(.repeated)
            default: break
            }
        }
    }

    private func becomeDelete(_ i: Int) {
        fingers[i].isOnDelete = false
        // It may have moved onto the letter by now.
        guard let spot = grid.index(atX: fingers[i].at.x, y: fingers[i].at.y) else { return }
        let (key, frame) = grid.rows[spot.row][spot.key]
        guard key.action == .delete else { return }
        (fingers[i].key, fingers[i].frame, fingers[i].held) = (key, frame, key)
        feedback(.moved(row: spot.row, key: spot.key))
    }

    private func finishLetters(andReturn: Bool = false) {
        for id in fingers.map(\.id) {
            guard let i = fingers.firstIndex(where: { $0.id == id }) else { continue }
            if fingers[i].held?.action == .delete { fingers[i].due = nil }
            guard fingers[i].held == nil else { continue }
            let key = fingers[i].key
            // What moves the cursor or takes something back comes before the letter, too.
            let isOrdered = [.left, .right, .undo, .redo].contains(KeyTool(key))
            if key.isInput || andReturn && (key.action == .return || isOrdered) { finish(id, hurried: true) }
        }
    }

    /// Shift, delete or a layer key goes up. Letters that landed while it was down belong to it, whichever finger lifts first,
    /// and are typed before. One that has its accents open goes on being chosen.
    private func release(_ key: Key, of finger: Finger, cutShort: Bool) {
        if key.action != .delete {
            for other in fingers where other.held == nil && other.state == .down && other.key.isInput {
                if cutShort, !isTypedWhenCutShort(other) { continue }
                isCapital = key.action == .shift && other.time - finger.time > timing.shiftTap
                finish(other.id)
                isCapital = false
            }
        }
        send(.up(key))
    }

    /// Ends a finger and says how it was. What a key does can change the keys, or end every finger, before the call returns:
    /// each finger is ended here, once, and only then acts.
    private func end(_ id: ID) -> Finger? {
        guard let i = fingers.firstIndex(where: { $0.id == id }), fingers[i].state != .done else { return nil }
        let finger = fingers[i]
        fingers[i].state = .done
        fingers[i].due = nil
        return finger
    }

    /// Does what lifting the finger means.
    /// - Parameter hurried: it did not lift, another finger landed. Somebody is typing, and a letter held a little long is still that
    /// letter, whatever holding it would do.
    private func finish(_ id: ID, hurried: Bool = false) {
        guard let finger = end(id) else { return }
        switch finger.state {
        case .done: break
        case .cursor(_, _, let moved):
            feedback(.cursor(false))
            // A slow press on space is still a space.
            if !moved, now - finger.time < timing.slowSpace { type(finger, as: " ", opened: false) }
        case .choosing(let choices):
            feedback(.choices(nil))
            if let letter = choices.picked.letter {
                type(finger, as: letter, opened: true)
            } else if !hurried {
                act(choices.picked)
            } else if case .character(let value) = finger.key.action {
                type(finger, as: value, opened: false)
            }
        case .pulled(let choices):
            feedback(.choices(nil))
            choices.picked.letter.map { type(finger, as: $0, opened: true) }
        case .down:
            if finger.held != nil, !finger.slid { break }
            if finger.held?.action == .shift { isCapital = true }
            defer { if finger.held != nil { isCapital = false } }
            switch finger.key.action {
            case .character(let value): type(finger, as: value, opened: false)
            case .space: type(finger, as: " ", opened: false)
            case .shift, .delete, .layer: break
            case .tool where finger.repeats > 0: break
            default:
                // Return and the rest act where the finger lifts, so sliding off takes the press back. Rolling does not, even
                // past the lower edge.
                let cell = finger.frame
                let inside =
                    abs(finger.at.x - cell.midX) < cell.width / 2 + 16 && abs(finger.at.y - cell.midY) < cell.height / 2 + 16
                if inside || !isFar(finger) { send(.trigger(finger.key)) }
            }
        }
        if let held = finger.held { release(held, of: finger, cutShort: false) }
    }

    private func type(_ finger: Finger, as text: String, opened: Bool) {
        if case .layer = finger.held?.action { return send(.slide(text)) }
        lastTyped = finger.time
        let point = finger.slid ? finger.at : finger.landed
        var key = finger.key
        // The engine reads a tap's letter as what was aimed at. A letter picked from under the key was not aimed: it is
        // typed as it is, and teaches nothing.
        if opened { key = Key(.character(text), width: key.width) }
        send(.type(key, Tap(x: point.x, y: point.y, key: text)))
    }

    /// Ends the finger without what lifting it means.
    private func letGo(_ id: ID) {
        guard let finger = end(id) else { return }
        switch finger.state {
        case .choosing, .pulled: feedback(.choices(nil))
        case .cursor: feedback(.cursor(false))
        case .down, .done: break
        }
        if let held = finger.held { release(held, of: finger, cutShort: true) }
    }
}
