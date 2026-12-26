import Accelerate
import KeyboardCore
import KeyboardModel
import Metal
import Synchronization
import UIKit

/// The keys as the light needs them. Handed over whole when the keys or the settings change.
nonisolated struct LitKeys: Sendable {
    struct Key: Sendable {
        var frame: Rect
        var shine: Look.Shine
        var print: Print
        /// Where the print's middle is, from the middle of the key's flat top.
        var place = CGPoint.zero
        var radius: Double
        /// It hides the light behind it, and takes some on its own shape.
        var artisan: Artisan?
        /// The picture it is drawn with.
        var figure: CGImage?
    }

    var keys: [Key]
    var field: LightField
    var size: CGSize
    /// What the keys stand on, and its corners. There is no light outside it.
    var plate: CGRect
    var plateRadius: Double
    var shape: Look.Shape
    var isDark: Bool
    /// What light comes through beside the keys.
    var holes: Holes?
}

/// The light beside the keys at one moment.
nonisolated struct Beside: Sendable {
    /// Of each point of the net the holes have.
    var lamps: [Glow] = []
    /// A volume shown above the keys: up to where, and how much of it is seen yet.
    var level = SIMD2<Float>.zero

    var isDark: Bool { !lamps.contains { $0.w > 0 } }
}

/// What the graphics chip reads for each picture. The same few are filled again and again: a new one 120 times a second is work, and memory
/// that iOS lets go of when it likes.
nonisolated final class Buffers: Sendable {
    private struct Free: @unchecked Sendable { var buffers: [any MTLBuffer] = [] }
    private struct Used: @unchecked Sendable { var buffer: any MTLBuffer }

    private let device: any MTLDevice
    private let free = Mutex(Free())
    /// Two for each of the pictures on their way.
    private static let most = 6

    init(device: any MTLDevice) { self.device = device }

    var count: Int { free.withLock { $0.buffers.count } }

    /// It is given back when the chip is done with this picture.
    func take(_ bytes: UnsafeRawPointer, length: Int, for picture: any MTLCommandBuffer) -> (any MTLBuffer)? {
        let kept = free.withLock { free in
            free.buffers.firstIndex { $0.length >= length }.map { Used(buffer: free.buffers.remove(at: $0)) }
        }
        guard length > 0, let buffer = kept?.buffer ?? device.makeBuffer(length: max(length, 4096)) else { return nil }
        buffer.contents().copyMemory(from: bytes, byteCount: length)
        let used = Used(buffer: buffer)
        picture.addCompletedHandler { [weak self] _ in
            self?.free.withLock { if $0.buffers.count < Self.most { $0.buffers.append(used.buffer) } }
        }
        return buffer
    }
}

/// Draws one picture of the light with Metal. Used from one thread at a time.
nonisolated final class LightDrawing {
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    private let holes, gaps, hide, taken, hideFigure, takenFigure: any MTLRenderPipelineState
    private let prints: any MTLTexture
    private var places: [Print: Int] = [:]
    private let buffers: Buffers

    static let format = MTLPixelFormat.bgra8Unorm
    /// The room for one key's print, and the dots per point it is kept with. Its light is soft, so few are enough.
    private static let printSize = CGSize(width: 64, height: 44)
    private static let printScale = 1.5
    private static let printCount = 128
    /// The shapes of the artisan keys shown so far, all of one height.
    private var figures: [Figure: any MTLTexture] = [:]
    private static let figureHeight = 112

    private struct Figure: Hashable {
        var artisan: Artisan
        /// How many hundred times wider than high it is.
        var width: Int

        init?(_ key: LitKeys.Key) {
            guard let artisan = key.artisan else { return nil }
            (self.artisan, width) = (artisan, Int((key.frame.width / max(key.frame.height, 1) * 100).rounded()))
        }
    }

    /// The same as in Light.metal.
    private struct Board {
        var size: SIMD2<Float>
        var scale: Float
        /// How much less round a key's top is than its outline.
        var cut: Float
        var inset: SIMD4<Float>
        var printSize: SIMD2<Float>
        var isDark, reach, even, plateRadius: Float
        var plate: SIMD4<Float>
        /// How far an artisan key's picture goes on around it, as shares of its height: beside, above, below. Last, how far it goes down.
        var room: SIMD4<Float>
    }

    private struct HoleBoard {
        var size: SIMD2<Float>
        var radius, isDark: Float
        var step: SIMD2<Float>
        var count: SIMD2<Int32>
        var pitch: SIMD2<Float>
        var hole, isOpenAbove: Float
        var level: SIMD4<Float>
        var rims: SIMD2<Float>
    }

    private struct Key {
        var frame, light, shine: SIMD4<Float>
        var down: Float
        var print: Int32
        var place: SIMD2<Float>
        var radius: Float
        var figure: Int32
    }

    init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
            let library = try? device.makeDefaultLibrary(bundle: .module)
        else { return nil }
        func pipeline(_ vertex: String, _ fragment: String, from source: MTLBlendFactor, to destination: MTLBlendFactor) -> (any MTLRenderPipelineState)? {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.vertexFunction = library.makeFunction(name: vertex)
            descriptor.fragmentFunction = library.makeFunction(name: fragment)
            let target = descriptor.colorAttachments[0]!
            target.pixelFormat = Self.format
            target.isBlendingEnabled = true
            (target.sourceRGBBlendFactor, target.sourceAlphaBlendFactor) = (source, source)
            (target.destinationRGBBlendFactor, target.destinationAlphaBlendFactor) = (destination, destination)
            return try? device.makeRenderPipelineState(descriptor: descriptor)
        }
        let texture = MTLTextureDescriptor()
        texture.textureType = .type2DArray
        texture.pixelFormat = .rg8Unorm
        (texture.width, texture.height) = (Int(Self.printSize.width * Self.printScale), Int(Self.printSize.height * Self.printScale))
        texture.arrayLength = Self.printCount
        texture.usage = .shaderRead
        guard let holes = pipeline("holeVertex", "holeFragment", from: .one, to: .oneMinusSourceAlpha),
            let gaps = pipeline("gapVertex", "gapFragment", from: .one, to: .oneMinusSourceAlpha),
            let hide = pipeline("keyVertex", "hideFragment", from: .zero, to: .oneMinusSourceAlpha),
            let taken = pipeline("keyVertex", "keyFragment", from: .one, to: .oneMinusSourceAlpha),
            let hideFigure = pipeline("figureVertex", "hideFigureFragment", from: .zero, to: .oneMinusSourceAlpha),
            let takenFigure = pipeline("figureVertex", "figureFragment", from: .one, to: .oneMinusSourceAlpha),
            let prints = device.makeTexture(descriptor: texture)
        else { return nil }
        (self.device, self.queue, self.gaps, self.hide, self.taken, self.prints) = (device, queue, gaps, hide, taken, prints)
        (self.hideFigure, self.takenFigure, self.holes, buffers) = (hideFigure, takenFigure, holes, Buffers(device: device))
    }

    /// One that nobody draws with. A new keyboard takes over the one of the keyboard before: what Metal sets up for each takes time and memory.
    private static let spare = Mutex<Spare>(Spare())
    private struct Spare: @unchecked Sendable { var drawing: LightDrawing? }

    static func take() -> LightDrawing? {
        spare.withLock { spare in
            defer { spare.drawing = nil }
            return spare.drawing
        } ?? LightDrawing()
    }

    func giveBack() {
        figures = [:]
        Self.spare.withLock { $0.drawing = self }
    }

    /// Fetches the shapes of these prints, so that a press never waits for one.
    /// - Parameter alone: nothing stays that these keys don't have.
    func prepare(_ keys: LitKeys, alone: Bool = false) {
        let prints = Set(keys.keys.map(\.print).filter { !$0.isEmpty })
        // All at once, or those of these keys would push each other out.
        if places.count + prints.count(where: { places[$0] == nil }) > Self.printCount { places = [:] }
        for print in prints { _ = place(of: print) }
        prepareFigures(keys, alone: alone)
    }

    /// - Parameter down: how far down each key is held, 1 being all the way.
    func draw(_ keys: LitKeys, glow: [Glow], beside: Beside = Beside(), down: [Int: Float], into texture: any MTLTexture, with buffer: any MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        defer { encoder.endEncoding() }
        let isLit = glow.contains { $0.w > 0 }
        guard isLit || !beside.isDark, keys.size.width > 0 else { return }
        let smallest = keys.keys.map(\.frame.height).min() ?? 50
        var board = Board(
            size: SIMD2(Float(keys.size.width), Float(keys.size.height)), scale: Float(Double(texture.width) / keys.size.width), cut: Float(keys.shape.cut),
            inset: SIMD4(Float(keys.shape.side), Float(keys.shape.top), Float(keys.shape.bottom), Float(Look.printLift)),
            printSize: SIMD2(Float(Self.printSize.width), Float(Self.printSize.height)), isDark: keys.isDark ? 1 : 0,
            // Ring: a wide soft haze on the plate, as in the reference, so the band reads as light moving under the keys.
            reach: Float(smallest * (keys.field.settings.press == .ring ? 0.6 : 0.5)),
            even: keys.field.settings.press == .ring ? 1 : 0, plateRadius: Float(keys.plateRadius),
            plate: SIMD4(Float(keys.plate.midX), Float(keys.plate.midY), Float(keys.plate.width / 2), Float(keys.plate.height / 2)),
            room: SIMD4(Float(Artisan.room.beside), Float(Artisan.room.above), Float(Artisan.room.below), Float(LightPlayer.travel)))
        if let holes = keys.holes, !beside.isDark { draw(holes, beside, &board, with: encoder, for: buffer) }
        guard isLit else { return }
        let items = zip(keys.keys, glow).enumerated().map { place, item in
            let (key, light) = item
            return Key(
                frame: SIMD4(Float(key.frame.x), Float(key.frame.y), Float(key.frame.width), Float(key.frame.height)), light: light,
                shine: SIMD4(Float(key.shine.gap), Float(key.shine.sides), Float(key.shine.cap), Float(key.shine.print)),
                down: Float(LightPlayer.sinking) * (down[place] ?? 0), print: key.print.isEmpty ? -1 : Int32(self.place(of: key.print)),
                place: SIMD2(Float(key.place.x), Float(key.place.y)), radius: Float(key.radius),
                figure: Figure(key).flatMap { figures[$0] } == nil ? -1 : 0)
        }
        let length = MemoryLayout<Key>.stride * items.count
        guard let data = buffers.take(items, length: length, for: buffer) else { return }
        for stage in [MTLRenderStages.vertex, .fragment] {
            if stage == .vertex {
                encoder.setVertexBytes(&board, length: MemoryLayout<Board>.stride, index: 0)
                encoder.setVertexBuffer(data, offset: 0, index: 1)
            } else {
                encoder.setFragmentBytes(&board, length: MemoryLayout<Board>.stride, index: 0)
                encoder.setFragmentBuffer(data, offset: 0, index: 1)
            }
        }
        encoder.setFragmentTexture(prints, index: 0)
        for pipeline in [gaps, hide, taken] {
            encoder.setRenderPipelineState(pipeline)
            encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: items.count)
        }
        let shown = keys.keys.enumerated().compactMap { place, key in Figure(key).flatMap { figures[$0] }.map { (place, $0) } }
        for pipeline in [hideFigure, takenFigure] where !shown.isEmpty {
            encoder.setRenderPipelineState(pipeline)
            for (place, figure) in shown {
                encoder.setFragmentTexture(figure, index: 0)
                encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: 1, baseInstance: place)
            }
        }
    }

    private func draw(_ holes: Holes, _ beside: Beside, _ board: inout Board, with encoder: any MTLRenderCommandEncoder, for buffer: any MTLCommandBuffer) {
        let net = holes.net
        guard beside.lamps.count == net.columns * net.rows,
            let lamps = buffers.take(beside.lamps, length: MemoryLayout<Glow>.stride * beside.lamps.count, for: buffer)
        else { return }
        var made = HoleBoard(
            size: SIMD2(Float(holes.size.width), Float(holes.size.height)), radius: Float(holes.radius), isDark: holes.isDark ? 1 : 0,
            step: SIMD2(Float(net.step.width), Float(net.step.height)), count: SIMD2(Int32(net.columns), Int32(net.rows)),
            pitch: SIMD2(Float(Holes.pitch.width), Float(Holes.pitch.height)), hole: Float(Holes.radius), isOpenAbove: holes.isOpenAbove ? 1 : 0,
            level: SIMD4(beside.level.x, beside.level.y, 0, Float(Holes.first)), rims: SIMD2(Float(Holes.edge), Float(Holes.rim)))
        encoder.setRenderPipelineState(self.holes)
        encoder.setVertexBytes(&board, length: MemoryLayout<Board>.stride, index: 0)
        encoder.setFragmentBytes(&board, length: MemoryLayout<Board>.stride, index: 0)
        encoder.setFragmentBytes(&made, length: MemoryLayout<HoleBoard>.stride, index: 1)
        encoder.setFragmentBuffer(lamps, offset: 0, index: 2)
        encoder.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    /// Fetches the shapes of these artisan keys: in red how bright each point is, in green how much it hides. Those of a few keyboards stay,
    /// or every change between letters and numbers would fetch them again.
    private func prepareFigures(_ keys: LitKeys, alone: Bool) {
        // Each look, fold and turn of the phone has others.
        let wanted = Set(keys.keys.compactMap(Figure.init))
        if alone || figures.count + wanted.count > 24 { figures = figures.filter { wanted.contains($0.key) } }
        for key in keys.keys {
            guard let figure = Figure(key), figures[figure] == nil, let picture = key.figure else { continue }
            let height = Self.figureHeight
            let width = max(picture.width * height / picture.height, 1)
            var dots = [UInt8](repeating: 0, count: width * height * 4)
            dots.withUnsafeMutableBytes { bytes in
                CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                    space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?
                    .draw(picture, in: CGRect(x: 0, y: 0, width: width, height: height))
            }
            var both = [UInt8](repeating: 0, count: width * height * 2)
            for dot in 0..<width * height {
                let (red, green, blue) = (Int(dots[4 * dot]), Int(dots[4 * dot + 1]), Int(dots[4 * dot + 2]))
                both[2 * dot] = UInt8((red * 54 + green * 183 + blue * 19) >> 8)
                both[2 * dot + 1] = dots[4 * dot + 3]
            }
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rg8Unorm, width: width, height: height, mipmapped: false)
            descriptor.usage = .shaderRead
            guard let texture = device.makeTexture(descriptor: descriptor) else { continue }
            texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, withBytes: both, bytesPerRow: width * 2)
            figures[figure] = texture
        }
    }

    /// The light as an image, for tests.
    func picture(_ keys: LitKeys, glow: [Glow], beside: Beside = Beside(), width: Int, height: Int) -> CGImage? {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .shared
        guard let texture = device.makeTexture(descriptor: descriptor), let buffer = queue.makeCommandBuffer() else { return nil }
        draw(keys, glow: glow, beside: beside, down: [:], into: texture, with: buffer)
        buffer.commit()
        buffer.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        texture.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        guard let data = CGDataProvider(data: Data(bytes) as CFData), let space = CGColorSpace(name: CGColorSpace.displayP3) else { return nil }
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: space,
            bitmapInfo: CGBitmapInfo(rawValue: info), provider: data, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Where in the texture this print is; the first time, it is drawn there: its shape in red, and softened in green.
    private func place(of print: Print) -> Int {
        if let place = places[print] { return place }
        // Rarely reached: both sizes of all letters, the digits and the signs are about a hundred.
        if places.count == Self.printCount { places = [:] }
        let place = places.count
        places[print] = place
        let (width, height) = (prints.width, prints.height)
        var shape = [UInt8](repeating: 0, count: width * height)
        shape.withUnsafeMutableBytes { bytes in
            guard
                let context = CGContext(
                    data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
            else { return }
            context.translateBy(x: 0, y: Double(height))
            context.scaleBy(x: Self.printScale, y: -Self.printScale)
            UIGraphicsPushContext(context)
            print.draw(.white, in: CGRect(origin: .zero, size: Self.printSize))
            UIGraphicsPopContext()
        }
        var soft = [UInt8](repeating: 0, count: width * height)
        shape.withUnsafeMutableBytes { from in
            soft.withUnsafeMutableBytes { to in
                var source = vImage_Buffer(data: from.baseAddress, height: UInt(height), width: UInt(width), rowBytes: width)
                var target = vImage_Buffer(data: to.baseAddress, height: UInt(height), width: UInt(width), rowBytes: width)
                vImageTentConvolve_Planar8(&source, &target, nil, 0, 0, 11, 11, 0, vImage_Flags(kvImageEdgeExtend))
            }
        }
        let both = zip(shape, soft).flatMap { [$0, $1] }
        prints.replace(
            region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0, slice: place, withBytes: both, bytesPerRow: width * 2,
            bytesPerImage: width * height * 2)
        return place
    }
}
