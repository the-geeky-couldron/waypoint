import ImageIO
import Observation
import SceneKit
import UIKit
import WaypointKit

/// The position marker people choose: an included 3D model, or their own picture or model.
@MainActor @Observable final class Cursors {
    struct Drawing: Equatable {
        let id: String, turns: Int, tilt: Double
        var picture = UIImage()
        func sameCursor(as other: Drawing) -> Bool { id == other.id && turns == other.turns }
        static func == (a: Drawing, b: Drawing) -> Bool { a.sameCursor(as: b) && a.tilt == b.tilt }
    }
    nonisolated static let library = CursorLibrary(directory: URL.applicationSupportDirectory.appending(path: "CustomCursors"))
    static let included = (Bundle.main.urls(forResourcesWithExtension: "glb", subdirectory: "cursors") ?? []).map(\.lastPathComponent).sorted()

    private(set) var imported: [String]
    private(set) var selected: String?
    var enabled: Bool { didSet { UserDefaults.standard.set(enabled, forKey: "cursorEnabled") } }
    private(set) var turns: [String: Int]
    private var drawing: Drawing?
    @ObservationIgnored private var wanted: Drawing?
    var all: [String] { Self.included + imported }

    init() {
        let defaults = UserDefaults.standard, imported = Self.library.list()
        let choice = defaults.string(forKey: "cursorModel").flatMap { (Self.included + imported).contains($0) ? $0 : nil }
        self.imported = imported
        selected = choice
        enabled = choice != nil && defaults.bool(forKey: "cursorEnabled")
        turns = defaults.dictionary(forKey: "cursorTurns") as? [String: Int] ?? [:]
    }
    func choose(_ id: String) {
        guard all.contains(id) else { return }
        selected = id
        enabled = true
        UserDefaults.standard.set(id, forKey: "cursorModel")
    }
    func turn(_ id: String) {
        turns[id] = ((turns[id] ?? 0) + 1) % 4
        UserDefaults.standard.set(turns, forKey: "cursorTurns")
    }
    func remove(_ id: String) {
        Self.library.remove(id)
        imported = Self.library.list()
        turns[id] = nil
        UserDefaults.standard.set(turns, forKey: "cursorTurns")
        guard selected == id else { return }
        selected = nil
        enabled = false
        UserDefaults.standard.removeObject(forKey: "cursorModel")
    }
    /// Checks and keeps a file. Returns its id.
    func add(_ file: URL) async throws -> String {
        let id = try await Task.detached(priority: .userInitiated) { try CursorArtist.keep(file, in: Self.library) }.value
        imported = Self.library.list()
        return id
    }

    /// The chosen cursor for a map tilt, or nil to show the world's own marker. A new tilt shows the last drawing until its own is ready.
    func mapDrawing(tilt: Double) -> Drawing? {
        guard enabled, let selected else { return nil }
        // Drawn again only in steps, so small camera movements cost nothing.
        let next = Drawing(id: selected, turns: turns[selected] ?? 0, tilt: CursorLibrary.isPicture(selected) ? 0 : (min(max(tilt, 0), 90) / 5).rounded() * 5)
        if wanted != next {
            wanted = next
            Task {
                let picture = await Task.detached(priority: .userInitiated) { CursorArtist.forMap(next.id, turns: next.turns, tilt: next.tilt) }.value
                guard wanted == next else { return }
                drawing = picture.map { Drawing(id: next.id, turns: next.turns, tilt: next.tilt, picture: $0) }
            }
        }
        return drawing.flatMap { $0.sameCursor(as: next) ? $0 : nil }
    }
}

/// Reads and draws cursors. Everything here may run away from the main thread.
enum CursorArtist {
    private static let screenScale: CGFloat = 3

    static func keep(_ file: URL, in library: CursorLibrary) throws -> String {
        let opened = file.startAccessingSecurityScopedResource()
        defer { if opened { file.stopAccessingSecurityScopedResource() } }
        guard let handle = try? FileHandle(forReadingFrom: file) else { throw CursorProblem.type }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: CursorModel.maxBytes + 1), !data.isEmpty else { throw CursorProblem.type }
        return try keep(data, named: file.lastPathComponent, in: library)
    }
    static func keep(_ data: Data, named name: String, in library: CursorLibrary) throws -> String {
        guard data.count <= CursorModel.maxBytes else { throw CursorProblem.size }
        // The content decides, because file names and types are often wrong.
        guard CursorModel.isGLB(data) else { return try library.add(picture(data), named: name) }
        _ = try CursorModel(glb: data, imageSize: pixels)
        return try library.add(data, named: name)
    }
    private static func pixels(_ data: Data) -> (width: Int, height: Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Int, let height = facts[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (width, height)
    }
    /// A small upright PNG, which also drops the location and other details a photo can carry.
    private static func picture(_ data: Data) throws -> Data {
        guard let size = pixels(data), (1...16000).contains(size.width), (1...16000).contains(size.height), let source = CGImageSourceCreateWithData(data as CFData, nil) else { throw CursorProblem.type }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 256] as [CFString: Any]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary), let context = canvas(image.width, image.height) else { throw CursorProblem.type }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard hasVisiblePixels(context), let clean = context.makeImage(), let png = UIImage(cgImage: clean).pngData() else { throw CursorProblem.type }
        return png
    }
    private static func canvas(_ width: Int, _ height: Int) -> CGContext? {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    }
    private static func hasVisiblePixels(_ context: CGContext) -> Bool {
        guard let data = context.data else { return false }
        let bytes = data.bindMemory(to: UInt8.self, capacity: context.height * context.bytesPerRow)
        return stride(from: 3, to: context.height * context.bytesPerRow, by: 4).contains { bytes[$0] != 0 }
    }
    private static func file(_ id: String) -> URL? {
        CursorLibrary.isImported(id) ? Cursors.library.file(id) : Bundle.main.url(forResource: id, withExtension: nil, subdirectory: "cursors")
    }

    /// Pictures are 48 points along their longer side. Models are drawn in a 128 point square with their back in the middle.
    static func forMap(_ id: String, turns: Int, tilt: Double) -> UIImage? {
        CursorLibrary.isPicture(id) ? picture(id, turns: turns, side: 48) : model(id, turns: turns, tilt: tilt, heading: 0, ahead: true, side: 128, view: 6)
    }
    static func preview(_ id: String, turns: Int) -> UIImage? {
        CursorLibrary.isPicture(id) ? picture(id, turns: turns, side: 96) : model(id, turns: turns, tilt: 42, heading: 205, ahead: false, side: 144, view: 2.7)
    }

    private static func picture(_ id: String, turns: Int, side: CGFloat) -> UIImage? {
        guard let file = file(id), let image = UIImage(contentsOfFile: file.path), image.size.width > 0, image.size.height > 0 else { return nil }
        let scale = side / max(image.size.width, image.size.height), size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let turned = turns % 2 == 0 ? size : CGSize(width: size.height, height: size.width)
        let format = UIGraphicsImageRendererFormat()
        format.scale = screenScale
        format.opaque = false
        return UIGraphicsImageRenderer(size: turned, format: format).image { context in
            context.cgContext.translateBy(x: turned.width / 2, y: turned.height / 2)
            context.cgContext.rotate(by: .pi / 2 * CGFloat(turns % 4))
            image.draw(in: CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height))
        }
    }
    private static func model(_ id: String, turns: Int, tilt: Double, heading: Double, ahead: Bool, side: CGFloat, view: Double) -> UIImage? {
        guard let file = file(id), let data = try? Data(contentsOf: file), let model = try? CursorModel(glb: data, imageSize: pixels) else { return nil }
        return draw(model, at: model.placement(imported: CursorLibrary.isImported(id), turns: turns, tilt: tilt, heading: heading, ahead: ahead), side: side, view: view)
    }
    /// `view` is how many model units fit across the picture. Every model is two units long.
    static func draw(_ model: CursorModel, at place: Transform, side: CGFloat, view: Double) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scene = SCNScene(), root = SCNNode(), camera = SCNNode(), sun = SCNNode()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = sky
        root.simdTransform = simd_float4x4(place.columns[0], place.columns[1], place.columns[2], place.columns[3])
        // Each picture is decoded once, however many parts share it.
        let pictures = model.pictures.compactMapValues(UIImage.init(data:))
        for part in model.parts { root.addChildNode(SCNNode(geometry: geometry(part, pictures))) }
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = view / 2
        camera.camera?.zNear = 0.1
        camera.camera?.zFar = 40
        camera.position = SCNVector3(0, 0, 20)
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 900
        sun.simdPosition = SIMD3(4, 10, 6)
        sun.simdLook(at: .zero)
        for node in [root, camera, sun] { scene.rootNode.addChildNode(node) }
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        let pixels = side * screenScale
        guard let image = renderer.snapshot(atTime: 0, with: CGSize(width: pixels, height: pixels), antialiasingMode: .multisampling4X).cgImage,
              let context = canvas(image.width, image.height) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard hasVisiblePixels(context), let result = context.makeImage() else { return nil }
        return UIImage(cgImage: result, scale: screenScale, orientation: .up)
    }
    /// Bright above and darker below, so metal has something to reflect.
    private static let sky: UIImage = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 32)).image { context in
        let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 0.62, alpha: 1).cgColor, UIColor(white: 0.35, alpha: 1).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) else { return }
        context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 32), options: [])
    }
    private static func geometry(_ part: CursorModel.Part, _ pictures: [Int: UIImage]) -> SCNGeometry {
        var sources = [SCNGeometrySource(vertices: part.positions.map { SCNVector3($0) }), SCNGeometrySource(normals: part.normals.map { SCNVector3($0) })]
        if let points = part.texture { sources.append(SCNGeometrySource(textureCoordinates: points.map { CGPoint(x: CGFloat($0.x), y: CGFloat($0.y)) })) }
        if let colors = part.colors {
            let stride = MemoryLayout<SIMD4<Float>>.stride
            sources.append(SCNGeometrySource(data: colors.withUnsafeBytes { Data($0) }, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                             componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: stride))
        }
        let geometry = SCNGeometry(sources: sources, elements: [SCNGeometryElement(indices: part.triangles, primitiveType: .triangles)])
        geometry.materials = [surface(part.material, pictures)]
        return geometry
    }
    private static func surface(_ paint: CursorModel.Material, _ pictures: [Int: UIImage]) -> SCNMaterial {
        let material = SCNMaterial(), color = linear(SIMD3(paint.color.x, paint.color.y, paint.color.z))
        material.lightingModel = .physicallyBased
        if let texture = paint.texture.flatMap({ pictures[$0] }) {
            material.diffuse.contents = texture
            material.diffuse.wrapS = .repeat
            material.diffuse.wrapT = .repeat
            material.multiply.contents = color
        } else { material.diffuse.contents = color }
        material.metalness.contents = NSNumber(value: paint.metallic)
        material.roughness.contents = NSNumber(value: paint.roughness)
        material.emission.contents = linear(paint.glow)
        material.isDoubleSided = paint.doubleSided
        if paint.transparent { material.transparency = CGFloat(paint.color.w) }
        return material
    }
    private static func linear(_ color: SIMD3<Float>) -> UIColor {
        guard let space = CGColorSpace(name: CGColorSpace.linearSRGB), let value = CGColor(colorSpace: space, components: [CGFloat(color.x), CGFloat(color.y), CGFloat(color.z), 1]) else { return .gray }
        return UIColor(cgColor: value)
    }
}
