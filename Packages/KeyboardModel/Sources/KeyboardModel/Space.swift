import KeyboardCore

/// How the phone is held, read from the room the keyboard is given and never from the device: the Duo folds while the
/// keyboard is open.
public enum Posture: String, Codable, CaseIterable, Sendable {
    case folded, foldedTurned, open, openTurned

    /// - Parameter isShort: the height class is compact, as on a phone turned sideways.
    public init(width: Double, isShort: Bool) {
        self =
            isShort ? .foldedTurned
            : width < 560 ? .folded
            : width < 740 ? .open
            : .openTurned
    }
}

/// The sizes of one posture's keys. Rows are as far apart as on Apple's keyboard, so thumbs land where they are used to.
public struct Metrics: Hashable, Sendable {
    public var barHeight: Double
    public var keyHeight: Double
    public var keyGap: Double
    public var rowGap: Double
    public var sideInset: Double
    public var topInset: Double
    public var bottomInset: Double
    public var columns = 10.0
    public var cornerRadius: Double
    public var letterSize: Double
    public var labelSize: Double

    public init(_ posture: Posture, split: Bool) {
        switch posture {
        case .folded:
            self.init(
                barHeight: 44, keyHeight: 51, keyGap: 4.5, rowGap: 5, sideInset: 3, topInset: 4, bottomInset: 4,
                cornerRadius: 10.5, letterSize: 25, labelSize: 16.5)
        case .foldedTurned:
            self.init(
                barHeight: 34, keyHeight: 37, keyGap: 5, rowGap: 4.5, sideInset: 3, topInset: 3, bottomInset: 3,
                cornerRadius: 8.5, letterSize: 21, labelSize: 15.5)
        case .open:
            self.init(
                barHeight: 46, keyHeight: 54, keyGap: 5.5, rowGap: 5, sideInset: 4, topInset: 4, bottomInset: 4,
                cornerRadius: 12, letterSize: 27, labelSize: 18)
        case .openTurned:
            self.init(
                barHeight: 42, keyHeight: 46.5, keyGap: 5, rowGap: 5, sideInset: 4, topInset: 4, bottomInset: 4,
                cornerRadius: 11, letterSize: 25, labelSize: 17)
        }
        if split { columns = posture == .openTurned ? 12.8 : 12 }
    }

    private init(
        barHeight: Double, keyHeight: Double, keyGap: Double, rowGap: Double, sideInset: Double, topInset: Double,
        bottomInset: Double, cornerRadius: Double, letterSize: Double, labelSize: Double
    ) {
        self.barHeight = barHeight
        self.keyHeight = keyHeight
        self.keyGap = keyGap
        self.rowGap = rowGap
        self.sideInset = sideInset
        self.topInset = topInset
        self.bottomInset = bottomInset
        self.cornerRadius = cornerRadius
        self.letterSize = letterSize
        self.labelSize = labelSize
    }

    public static let rows = 4

    /// The height of the keys alone, without the bar above them.
    public var keysHeight: Double {
        topInset + Double(Self.rows) * keyHeight + Double(Self.rows - 1) * rowGap + bottomInset
    }

    public var height: Double { barHeight + keysHeight }

    func grid(rowShare: Double = 0) -> GridMetrics {
        GridMetrics(
            columns: columns, sideInset: sideInset, keyGap: keyGap, rowGap: rowGap, keyHeight: keyHeight + rowShare,
            numberRowHeight: keyHeight, topInset: topInset)
    }
}
