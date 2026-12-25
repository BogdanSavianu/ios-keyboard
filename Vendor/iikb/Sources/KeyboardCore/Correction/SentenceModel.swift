import Accelerate
import Foundation

/// Ours: a second look at a word already written, with the sentence on both sides of it. A small transformer (mmBERT-small, MIT,
/// taught by Tools/model) reads the sentence with that word hidden and weighs each reading the keyboard found for it, beside how
/// well the taps fit it and the keyboard's own score for it. It never makes a word up.
///
/// Its weights stay in the file, mapped and only read, so they cost the keyboard no memory of its own: the system can drop and
/// reread those pages whenever it likes. What it computes with is a few megabytes, only while it reads.
public final class SentenceModel: @unchecked Sendable {
    public struct Reading: Sendable, Hashable {
        public var word: String
        /// How well the taps fit it, and its score in context, as `Corrector.Candidate` has them.
        public var taps: Double
        public var score: Double

        public init(word: String, taps: Double, score: Double) {
            self.word = word
            self.taps = taps
            self.score = score
        }
    }

    struct Matrix {
        let rows: Int
        let columns: Int
        let scales: UnsafePointer<Float>
        let values: UnsafePointer<Int8>
    }

    struct Layer {
        let attentionNorm: UnsafePointer<Float>?
        let qkv: Matrix
        let out: Matrix
        let mlpNorm: UnsafePointer<Float>
        let inner: Matrix
        let outer: Matrix
    }

    static let length = 40
    static let wordPieces = 6
    /// How many readings of a word it chooses among, as in training.
    static let readings = 8
    static let (pad, eos, bos, unknown, mask): (Int32, Int32, Int32, Int32, Int32) = (0, 1, 2, 3, 4)

    private let base: UnsafeMutableRawPointer
    private let size: Int
    let width: Int
    let heads: Int
    let inner: Int
    let pieces: Int
    private let theta: Float
    private let epsilon: Float
    private let table: Matrix
    private let tableNorm: UnsafePointer<Float>
    private let layers: [Layer]
    private let finalNorm: UnsafePointer<Float>
    private let dense: Matrix
    private let headNorm: UnsafePointer<Float>
    private let bias: UnsafePointer<Float>
    private let mix: Matrix
    private let weigh: [Float]
    private let merges: UnsafeRawPointer
    private let mergeCount: Int
    private let kept: UnsafePointer<Int32>
    private let parts: UnsafePointer<Int32>
    private let letters: [UInt32: Int32]
    private let lock = NSLock()
    /// The last few answers, newest last: what was weighed ahead on another thread is there when the space asks. They have a lock of
    /// their own, so that forgetting never waits for a sentence that is being read.
    private let answersLock = NSLock()
    /// Goes up when all is forgotten: what was being read then is not kept.
    private var forgotten = 0
    var timesForgotten: Int { answersLock.withLock { forgotten } }
    private struct Answer {
        var ids: [Int32]
        var hidden: Int
        var readings: [Reading]
        var written: String
        var weights: [Double]
    }
    private var answers: [Answer] = []
    /// How often the answer was there already.
    private var found = 0
    var foundAhead: Int { answersLock.withLock { found } }
    var answered: Int { answersLock.withLock { answers.count } }

    public init?(url: URL) {
        let file = open(url.path, O_RDONLY)
        guard file >= 0 else { return nil }
        defer { close(file) }
        var info = stat()
        guard fstat(file, &info) == 0, info.st_size > 64,
            let mapped = mmap(nil, Int(info.st_size), PROT_READ, MAP_PRIVATE, file, 0), mapped != MAP_FAILED
        else { return nil }
        base = mapped
        let raw = UnsafeRawPointer(mapped)
        let size = Int(info.st_size)
        self.size = size
        var at = 0
        func align() { at = (at + 15) & ~15 }
        func u32() -> Int {
            defer { at += 4 }
            // Nothing is read behind the end of a file that was cut.
            return at + 4 <= size ? Int(raw.load(fromByteOffset: at, as: UInt32.self)) : 0
        }
        func f32() -> Float {
            defer { at += 4 }
            return raw.load(fromByteOffset: at, as: Float.self)
        }
        func floats(_ count: Int) -> UnsafePointer<Float> {
            align()
            defer { at += count * 4 }
            return UnsafePointer(raw.advanced(by: at).assumingMemoryBound(to: Float.self))
        }
        func ints(_ count: Int) -> UnsafePointer<Int32> {
            align()
            defer { at += count * 4 }
            return UnsafePointer(raw.advanced(by: at).assumingMemoryBound(to: Int32.self))
        }
        func matrix(_ rows: Int, _ columns: Int) -> Matrix {
            let scales = floats(rows)
            align()
            defer { at += rows * columns }
            return Matrix(
                rows: rows, columns: columns, scales: scales,
                values: UnsafePointer(raw.advanced(by: at).assumingMemoryBound(to: Int8.self)))
        }
        guard raw.load(as: UInt32.self) == 0x4D54_4E53 else {
            munmap(mapped, size)
            return nil
        }
        at = 4
        let version = u32()
        pieces = u32()
        width = u32()
        let depth = u32()
        heads = u32()
        inner = u32()
        let features = u32()
        theta = f32()
        epsilon = f32()
        guard version == 1, features == 3 else {
            munmap(mapped, size)
            return nil
        }
        table = matrix(pieces, width)
        tableNorm = floats(width)
        var layers: [Layer] = []
        for index in 0..<depth {
            let attentionNorm = floats(width)
            layers.append(
                Layer(
                    attentionNorm: index == 0 ? nil : attentionNorm, qkv: matrix(3 * width, width), out: matrix(width, width),
                    mlpNorm: floats(width), inner: matrix(2 * inner, width), outer: matrix(width, inner)))
        }
        self.layers = layers
        finalNorm = floats(width)
        dense = matrix(width, width)
        headNorm = floats(width)
        bias = floats(pieces)
        mix = matrix(width, 3 * width)
        let weights = floats(3)
        guard at <= size else {
            munmap(mapped, size)
            return nil
        }
        weigh = (0..<3).map { weights[$0] }
        align()
        let closed = u32()
        mergeCount = u32()
        align()
        merges = raw.advanced(by: at)
        at += mergeCount * 16
        kept = ints(closed)
        parts = ints(2 * closed)
        align()
        let count = u32()
        let pairs = ints(2 * count)
        guard at <= size, count > 0 else {
            munmap(mapped, size)
            return nil
        }
        var letters: [UInt32: Int32] = [:]
        for index in 0..<count { letters[UInt32(bitPattern: pairs[2 * index])] = pairs[2 * index + 1] }
        self.letters = letters
    }

    deinit { munmap(base, size) }

    // MARK: Cutting words into pieces, as Tools/model/vocab.py does

    private func merge(_ left: Int32, _ right: Int32) -> (rank: UInt32, made: Int32)? {
        let key = UInt64(UInt32(bitPattern: left)) << 32 | UInt64(UInt32(bitPattern: right))
        var (low, high) = (0, mergeCount)
        while low < high {
            let middle = (low + high) / 2
            let pair = merges.load(fromByteOffset: middle * 16, as: UInt64.self)
            if pair < key { low = middle + 1 } else { high = middle }
        }
        guard low < mergeCount, merges.load(fromByteOffset: low * 16, as: UInt64.self) == key else { return nil }
        return (
            merges.load(fromByteOffset: low * 16 + 8, as: UInt32.self),
            Int32(bitPattern: merges.load(fromByteOffset: low * 16 + 12, as: UInt32.self))
        )
    }

    private func back(_ piece: Int32, into out: inout [Int32]) {
        guard piece >= 0 else { return out.append(Self.unknown) }
        if kept[Int(piece)] >= 0 { return out.append(kept[Int(piece)]) }
        let (left, right) = (parts[2 * Int(piece)], parts[2 * Int(piece) + 1])
        guard left >= 0 else { return out.append(Self.unknown) }
        back(left, into: &out)
        back(right, into: &out)
    }

    /// The pieces of one word, or of one sign, with "▁" before it when a space came before it.
    func cut(_ word: Substring, spaced: Bool) -> [Int32] {
        var parts: [Int32] = spaced ? [letters[0x2581] ?? -1] : []
        parts += word.unicodeScalars.map { letters[$0.value] ?? -1 }
        while parts.count > 1 {
            var best: (rank: UInt32, at: Int, made: Int32)?
            for at in 0..<(parts.count - 1) where parts[at] >= 0 && parts[at + 1] >= 0 {
                if let found = merge(parts[at], parts[at + 1]), found.rank < best?.rank ?? .max {
                    best = (found.rank, at, found.made)
                }
            }
            guard let best else { break }
            parts.replaceSubrange(best.at...(best.at + 1), with: [best.made])
        }
        var out: [Int32] = []
        for part in parts { back(part, into: &out) }
        return out
    }

    static func isWordScalar(_ scalar: Unicode.Scalar) -> Bool {
        scalar.properties.isAlphabetic || scalar.properties.numericType != nil || scalar == "_" || scalar == "'"
    }

    /// Words and signs in order, as Tools/model/vocab.py `pieces` finds them: each with its range and whether a space came before.
    static func pieces(of text: String) -> [(range: Range<String.Index>, spaced: Bool, isWord: Bool)] {
        var out: [(Range<String.Index>, Bool, Bool)] = []
        let scalars = text.unicodeScalars
        var index = scalars.startIndex
        var previous: Unicode.Scalar?
        while index < scalars.endIndex {
            let scalar = scalars[index]
            if scalar.properties.isWhitespace {
                previous = scalar
                index = scalars.index(after: index)
                continue
            }
            let spaced = previous == nil || previous!.properties.isWhitespace
            var end = scalars.index(after: index)
            let isWord = isWordScalar(scalar)
            if isWord {
                while end < scalars.endIndex, isWordScalar(scalars[end]) { end = scalars.index(after: end) }
            }
            out.append((index..<end, spaced, isWord))
            previous = scalars[scalars.index(before: end)]
            index = end
        }
        return out
    }

    // MARK: Reading

    /// Forgets the sentences it has read.
    public func forget() {
        answersLock.withLock {
            answers = []
            forgotten += 1
        }
    }

    /// Each reading's weight, likeliest highest, for the word at `range` of `sentence` (the sentence as written, up to where the
    /// typing is). `written` is what the keyboard wrote there.
    public func weigh(_ readings: [Reading], at range: Range<String.Index>, in sentence: String, written: String) -> [Double] {
        guard readings.count > 1 else { return readings.map { _ in 0 } }
        var ids: [Int32] = [Self.bos]
        var hidden = -1
        for piece in Self.pieces(of: sentence) {
            // All of "s-au", its hyphen too.
            if piece.range.overlaps(range) || piece.range == range {
                if hidden < 0 {
                    hidden = ids.count
                    ids.append(Self.mask)
                }
                continue
            }
            ids += cut(sentence[piece.range], spaced: piece.spaced)
        }
        guard hidden >= 0 else { return readings.map { _ in 0 } }
        ids.append(Self.eos)
        if ids.count > Self.length {
            let start = min(max(0, min(hidden + 1 - Self.length / 2, ids.count - Self.length)), hidden)
            ids = Array(ids[start..<(start + Self.length)])
            hidden -= start
        }
        func known(isAhead: Bool) -> [Double]? {
            answersLock.withLock {
                let answer = answers.last { $0.ids == ids && $0.hidden == hidden && $0.written == written && $0.readings == readings }
                if answer != nil, isAhead { found += 1 }
                return answer?.weights
            }
        }
        if let weights = known(isAhead: true) { return weights }
        let before = answersLock.withLock { forgotten }
        return lock.withLock {
            // It may be what the other thread was reading just now.
            if let weights = known(isAhead: false) { return weights }
            defer { scratch = [] }
            let weights = score(readings, ids: ids, hidden: hidden, written: written.lowercased())
            answersLock.withLock {
                guard forgotten == before else { return }
                answers = answers.suffix(3) + [Answer(ids: ids, hidden: hidden, readings: readings, written: written, weights: weights)]
            }
            return weights
        }
    }

    private func score(_ readings: [Reading], ids: [Int32], hidden: Int, written: String) -> [Double] {
        let states = encode(ids)
        var h = [Float](repeating: 0, count: width)
        let row = Array(states[(hidden * width)..<((hidden + 1) * width)])
        linear(row, rows: 1, dense, into: &h)
        for at in h.indices { h[at] = Self.gelu(h[at]) }
        layerNorm(&h, rows: 1, headNorm)
        var words: [Float] = []
        for reading in readings {
            let pieces = Array(cut(Substring(reading.word.lowercased()), spaced: true).prefix(Self.wordPieces))
            guard let first = pieces.first else {
                words.append(-1e4)
                continue
            }
            var joined = [Float](repeating: 0, count: 3 * width)
            var vector = [Float](repeating: 0, count: width)
            for (place, piece) in pieces.enumerated() {
                embedding(piece, into: &vector)
                if place == 0 { for i in 0..<width { joined[i] = vector[i] } }
                for i in 0..<width { joined[width + i] += vector[i] / Float(pieces.count) }
                if place == pieces.count - 1 { for i in 0..<width { joined[2 * width + i] = vector[i] } }
            }
            var g = [Float](repeating: 0, count: width)
            linear(joined, rows: 1, mix, into: &g)
            var dot: Float = 0
            vDSP_dotpr(h, 1, g, 1, &dot, vDSP_Length(width))
            words.append(dot + bias[Int(first)])
        }
        let top = words.max() ?? 0
        let total = words.reduce(0) { $0 + exp($1 - top) }
        let taps = readings.map(\.taps).max() ?? 0
        let scores = readings.map(\.score).max() ?? 0
        return readings.indices.map { at in
            Double(words[at] - top - log(total)) + Double(weigh[0]) * (readings[at].taps - taps) / 10
                + Double(weigh[1]) * (readings[at].score - scores) / 10
                + Double(weigh[2]) * (readings[at].word.lowercased() == written ? 1 : 0)
        }
    }

    private func embedding(_ piece: Int32, into out: inout [Float]) {
        let row = table.values.advanced(by: Int(piece) * width)
        vDSP_vflt8(row, 1, &out, 1, vDSP_Length(width))
        var scale = table.scales[Int(piece)]
        vDSP_vsmul(out, 1, &scale, &out, 1, vDSP_Length(width))
    }

    /// The sentence's pieces read through every layer.
    func encode(_ ids: [Int32]) -> [Float] {
        let rows = ids.count
        var x = [Float](repeating: 0, count: rows * width)
        var vector = [Float](repeating: 0, count: width)
        for (place, id) in ids.enumerated() {
            embedding(id, into: &vector)
            x.replaceSubrange((place * width)..<((place + 1) * width), with: vector)
        }
        layerNorm(&x, rows: rows, tableNorm)
        let size = width / heads
        let half = size / 2
        var cosines = [Float](repeating: 0, count: rows * half)
        var sines = [Float](repeating: 0, count: rows * half)
        for position in 0..<rows {
            for i in 0..<half {
                let angle = Float(position) / pow(theta, Float(2 * i) / Float(size))
                cosines[position * half + i] = cos(angle)
                sines[position * half + i] = sin(angle)
            }
        }
        var normed = x
        var qkv = [Float](repeating: 0, count: rows * 3 * width)
        var attended = [Float](repeating: 0, count: rows * width)
        var added = [Float](repeating: 0, count: rows * width)
        var middle = [Float](repeating: 0, count: rows * 2 * inner)
        var gated = [Float](repeating: 0, count: rows * inner)
        var weights = [Float](repeating: 0, count: rows * rows)
        let scale = 1 / Float(size).squareRoot()
        for layer in layers {
            normed = x
            if let norm = layer.attentionNorm { layerNorm(&normed, rows: rows, norm) }
            linear(normed, rows: rows, layer.qkv, into: &qkv)
            // Turn each query and key by its place.
            for position in 0..<rows {
                for part in 0..<2 {
                    for head in 0..<heads {
                        let start = position * 3 * width + part * width + head * size
                        for i in 0..<half {
                            let (a, b) = (qkv[start + i], qkv[start + half + i])
                            let (c, s) = (cosines[position * half + i], sines[position * half + i])
                            qkv[start + i] = a * c - b * s
                            qkv[start + half + i] = b * c + a * s
                        }
                    }
                }
            }
            qkv.withUnsafeBufferPointer { all in
                attended.withUnsafeMutableBufferPointer { out in
                    weights.withUnsafeMutableBufferPointer { w in
                        for head in 0..<heads {
                            let q = all.baseAddress! + head * size
                            let k = all.baseAddress! + width + head * size
                            let v = all.baseAddress! + 2 * width + head * size
                            cblas_sgemm(
                                CblasRowMajor, CblasNoTrans, CblasTrans, Int32(rows), Int32(rows), Int32(size), scale, q,
                                Int32(3 * width), k, Int32(3 * width), 0, w.baseAddress!, Int32(rows))
                            for row in 0..<rows { Self.softmax(w.baseAddress! + row * rows, rows) }
                            cblas_sgemm(
                                CblasRowMajor, CblasNoTrans, CblasNoTrans, Int32(rows), Int32(size), Int32(rows), 1,
                                w.baseAddress!, Int32(rows), v, Int32(3 * width), 0, out.baseAddress! + head * size, Int32(width))
                        }
                    }
                }
            }
            linear(attended, rows: rows, layer.out, into: &added)
            vDSP_vadd(x, 1, added, 1, &x, 1, vDSP_Length(x.count))
            normed = x
            layerNorm(&normed, rows: rows, layer.mlpNorm)
            linear(normed, rows: rows, layer.inner, into: &middle)
            for row in 0..<rows {
                for i in 0..<inner {
                    gated[row * inner + i] = Self.gelu(middle[row * 2 * inner + i]) * middle[row * 2 * inner + inner + i]
                }
            }
            linear(gated, rows: rows, layer.outer, into: &added)
            vDSP_vadd(x, 1, added, 1, &x, 1, vDSP_Length(x.count))
        }
        layerNorm(&x, rows: rows, finalNorm)
        return x
    }

    private var scratch: [Float] = []

    /// `out` = `x` (rows × columns) times the matrix turned over, row by row.
    private func linear(_ x: [Float], rows: Int, _ matrix: Matrix, into out: inout [Float]) {
        let count = matrix.rows * matrix.columns
        if scratch.count < count { scratch = [Float](repeating: 0, count: count) }
        vDSP_vflt8(matrix.values, 1, &scratch, 1, vDSP_Length(count))
        cblas_sgemm(
            CblasRowMajor, CblasNoTrans, CblasTrans, Int32(rows), Int32(matrix.rows), Int32(matrix.columns), 1, x,
            Int32(matrix.columns), scratch, Int32(matrix.columns), 0, &out, Int32(matrix.rows))
        out.withUnsafeMutableBufferPointer { out in
            for row in 0..<rows {
                let start = out.baseAddress! + row * matrix.rows
                vDSP_vmul(start, 1, matrix.scales, 1, start, 1, vDSP_Length(matrix.rows))
            }
        }
    }

    private func layerNorm(_ x: inout [Float], rows: Int, _ weight: UnsafePointer<Float>) {
        x.withUnsafeMutableBufferPointer { x in
            for row in 0..<rows {
                let start = x.baseAddress! + row * width
                var mean: Float = 0
                var deviation: Float = 0
                vDSP_normalize(start, 1, start, 1, &mean, &deviation, vDSP_Length(width))
                // vDSP_normalize divides by the deviation without epsilon; put it back as LayerNorm has it.
                let fix = deviation / (deviation * deviation + epsilon).squareRoot()
                var factor = fix
                vDSP_vsmul(start, 1, &factor, start, 1, vDSP_Length(width))
                vDSP_vmul(start, 1, weight, 1, start, 1, vDSP_Length(width))
            }
        }
    }

    static func gelu(_ x: Float) -> Float { 0.5 * x * (1 + erf(x * 0.707_106_77)) }

    static func softmax(_ row: UnsafeMutablePointer<Float>, _ count: Int) {
        var top: Float = 0
        vDSP_maxv(row, 1, &top, vDSP_Length(count))
        var total: Float = 0
        for i in 0..<count {
            row[i] = exp(row[i] - top)
            total += row[i]
        }
        var inverse = 1 / total
        vDSP_vsmul(row, 1, &inverse, row, 1, vDSP_Length(count))
    }
}
