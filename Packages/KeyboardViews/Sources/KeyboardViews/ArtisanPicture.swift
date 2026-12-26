import KeyboardModel
import UIKit

/// An artisan key's picture for a key of any width. Stretched, one would see it at once. So a longer key has a longer scene, and what is
/// too much of it is cut out from top to bottom, along the line where both sides look most alike. On a key longer than the longest
/// scene, part of it comes twice.
nonisolated enum ArtisanPicture {
    /// - Parameter ratio: how many times wider than high the key is, without the room around it. The picture's own is within a few percent.
    static func made(_ artisan: Artisan, ratio: Double) -> CGImage? {
        let width = artisan.picture(for: ratio)
        guard let path = Bundle.module.path(forResource: "Artisans/\(artisan.rawValue)-\(width)", ofType: "png"),
            let picture = UIImage(contentsOfFile: path)?.cgImage
        else { return nil }
        let isLittle = abs(log(width / ratio)) <= log(Artisan.little)
        guard abs(log(width / ratio)) > 0.005, artisan.isPulled(width) || !isLittle, var dots = Dots(picture) else { return picture }
        // How many dots a key's height is.
        let high = Double(picture.height) / (1 + Artisan.room.above + Artisan.room.below)
        let wanted = Int(((ratio + 2 * Artisan.room.beside) * high).rounded())
        let (left, right) = (Int((Artisan.room.beside + artisan.head) * high), Int((Artisan.room.beside + 0.25) * high))
        if ratio > width, !isLittle {
            // By whole waves of a dragon or whole donuts, and at most by half of what there is, so that there are many places for it.
            let wave = artisan.wave.map { $0 * high }
            while true {
                var more = Double(min(wanted - dots.width, (dots.width - left - right) / 2))
                // Half a donut too long or too short is little, so far out.
                if let wave { more = (more / wave).rounded(artisan.isPulled(width) ? .down : .toNearestOrAwayFromZero) * wave }
                guard more >= 1, dots.move(by: -Int(more.rounded()), left: left, right: right) else { break }
            }
        }
        if artisan.isPulled(width) { return dots.pull(to: wanted, left: left, right: right) ? dots.picture : picture }
        if dots.width > wanted, artisan.wave == nil, !dots.move(by: dots.width - wanted, left: left, right: right) { return picture }
        return dots.picture
    }
}

nonisolated private struct Dots {
    private(set) var width: Int
    let height: Int
    /// Four numbers each: the colors, already multiplied by the last, how much it hides.
    private var values: [UInt8]

    init?(_ picture: CGImage) {
        (width, height) = (picture.width, picture.height)
        values = [UInt8](repeating: 0, count: width * height * 4)
        let isDrawn = values.withUnsafeMutableBytes { bytes in
            guard let context = Self.context(bytes.baseAddress, width, height) else { return false }
            context.draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        if !isDrawn { return nil }
    }

    var picture: CGImage? {
        var copy = values
        return copy.withUnsafeMutableBytes { Self.context($0.baseAddress, width, height)?.makeImage() }
    }

    private static func context(_ data: UnsafeMutableRawPointer?, _ width: Int, _ height: Int) -> CGContext? {
        CGColorSpace(name: CGColorSpace.sRGB).flatMap {
            CGContext(
                data: data, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: $0,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
    }

    /// Takes out this many columns, or with fewer than none has as many twice. Which ones may differ from row to row by a little.
    /// - Parameters left, right: how much of each end stays as it is, and is there once.
    mutating func move(by shift: Int, left: Int, right: Int) -> Bool {
        let (wanted, first) = (width - shift, left + max(-shift, 0))
        let places = min(width, wanted) - right - first
        guard places > 8 else { return false }
        let (from, bytes) = (width, wanted * 4)
        // In each row and at each place: how unlike the two sides are, and where the best line through here was in the row above.
        var came = [Int8](repeating: 0, count: places * height)
        var (above, here) = ([Int32](repeating: 0, count: places), [Int32](repeating: 0, count: places))
        var unlike = [Int32](repeating: 0, count: places + 1)
        let reach = 2
        values.withUnsafeBufferPointer { values in
            for row in 0..<height {
                let start = (row * from + first - 1) * 4
                for place in 0...places {
                    var sum: Int32 = 0
                    for part in 0..<4 {
                        let one = Int32(values[start + place * 4 + part]) - Int32(values[start + (place + shift) * 4 + part])
                        sum += one * one
                    }
                    unlike[place] = sum
                }
                for place in 0..<places {
                    var (least, step) = (Int32.max, 0)
                    for side in max(-reach, -place)...min(reach, places - 1 - place) {
                        let sum = above[place + side] + Int32(abs(side)) * 60
                        if sum < least { (least, step) = (sum, side) }
                    }
                    here[place] = least + unlike[place] + unlike[place + 1]
                    came[row * places + place] = Int8(step)
                }
                swap(&above, &here)
            }
        }
        guard var place = above.indices.min(by: { above[$0] < above[$1] }) else { return false }
        var made = [UInt8](repeating: 0, count: bytes * height)
        for row in stride(from: height - 1, through: 0, by: -1) {
            let (line, start, seam) = (row * from * 4, row * bytes, first + place)
            made.replaceSubrange(start..<start + seam * 4, with: values[line..<line + seam * 4])
            made.replaceSubrange(start + seam * 4..<start + bytes, with: values[line + (seam + shift) * 4..<line + from * 4])
            // Over a few dots one side becomes the other.
            for dot in seam - 2..<seam + 2 {
                let share = (dot - seam) * 2 + 5
                for part in 0..<4 {
                    let (one, other) = (Int(values[line + dot * 4 + part]), Int(values[line + (dot + shift) * 4 + part]))
                    made[start + dot * 4 + part] = UInt8((one * (8 - share) + other * share) / 8)
                }
            }
            place += Int(came[row * places + place])
        }
        (width, values) = (wanted, made)
        return true
    }

    /// Makes only what is between the ends longer or shorter.
    mutating func pull(to wanted: Int, left: Int, right: Int) -> Bool {
        let (old, new) = (width - left - right, wanted - left - right)
        guard old > 8, new > 8 else { return false }
        var made = [UInt8](repeating: 0, count: wanted * 4 * height)
        for dot in 0..<wanted {
            let at = dot < left ? Double(dot) : dot >= wanted - right ? Double(dot + width - wanted) : Double(left) + (Double(dot - left) + 0.5) * Double(old) / Double(new) - 0.5
            let one = min(max(Int(at), 0), width - 1)
            let (next, share) = (min(one + 1, width - 1), Int((at - Double(one)) * 256))
            for row in 0..<height {
                let line = row * width * 4
                for part in 0..<4 {
                    let sum = Int(values[line + one * 4 + part]) * (256 - share) + Int(values[line + next * 4 + part]) * share
                    made[(row * wanted + dot) * 4 + part] = UInt8(clamping: sum >> 8)
                }
            }
        }
        (width, values) = (wanted, made)
        return true
    }
}
