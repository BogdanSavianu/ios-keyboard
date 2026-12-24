import KeyboardCore
import QuartzCore
import Testing
import UIKit

@testable import KeyboardViews

/// One suite with the others: suites run at the same time, which would spoil both kinds of measurements.
extension ViewTests {
    private static var megabytes: Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return Double(info.phys_footprint) / 1_048_576
    }

    /// How much of a picture is drawn on, from 0 to 1.
    private static func ink(_ image: CGImage) -> Double {
        let (width, height) = (image.width, image.height)
        var pixels = [UInt8](repeating: 0, count: width * height)
        let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue)!
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return Double(pixels.count { $0 > 40 }) / Double(pixels.count)
    }

    @Test func scrollingThroughEveryEmojiKeepsMemoryLow() async throws {
        let all = Array(Set(EmojiPanel.everyEmoji)).sorted()
        #expect(all.count > 1500)
        #expect(EmojiPictures.copyOfFont() != nil)
        let pictures = EmojiPictures(scale: 3)
        _ = pictures.picture(of: "😀")
        let before = Self.megabytes
        var (most, times, faint) = (0.0, [Double](), [String]())
        for (place, emoji) in all.enumerated() {
            let start = CACurrentMediaTime()
            let image = try #require(pictures.picture(of: emoji))
            times.append((CACurrentMediaTime() - start) * 1000)
            if Self.ink(image) < 0.08 { faint.append(emoji) }
            if place % 40 == 39 {
                most = max(most, Self.megabytes - before)
                try await Task.sleep(for: .milliseconds(1))
            }
        }
        times.sort()
        print(
            "MEASURED \(all.count) emoji: memory grew \(String(format: "%.1f", most)) MB at most, drawing half under "
                + "\(String(format: "%.2f", times[times.count / 2])) ms, 95 % under \(String(format: "%.2f", times[times.count * 95 / 100])) ms, most \(String(format: "%.1f", times.last!)) ms; little ink: \(faint.joined(separator: " "))")
        // As text they would take over 300.
        #expect(most < 16)
        #expect(faint.count < 30)
        #expect(pictures.count <= 110)
    }
}
