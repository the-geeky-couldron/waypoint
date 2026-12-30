import Foundation

/// Why a cursor could not be imported.
public enum CursorProblem: Error, Equatable { case type, size, model, limit }

/// A 4 by 4 matrix, stored by column.
public struct Transform: Sendable, Equatable {
    public var columns: [SIMD4<Float>]
    public static let identity = Transform(columns: [SIMD4(1, 0, 0, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 0, 0, 1)])
    static func move(_ by: SIMD3<Float>) -> Transform { var result = identity; result.columns[3] = SIMD4(by, 1); return result }
    static func scale(_ by: SIMD3<Float>) -> Transform { Transform(columns: [SIMD4(by.x, 0, 0, 0), SIMD4(0, by.y, 0, 0), SIMD4(0, 0, by.z, 0), SIMD4(0, 0, 0, 1)]) }
    /// Turns from the first axis towards the second.
    static func turn(_ first: Int, _ second: Int, degrees: Double) -> Transform {
        let angle = degrees * .pi / 180, c = Float(cos(angle)), s = Float(sin(angle))
        var result = identity
        result.columns[first][first] = c; result.columns[first][second] = s
        result.columns[second][first] = -s; result.columns[second][second] = c
        return result
    }
    static func rotation(_ q: SIMD4<Float>) -> Transform {
        let length = (q * q).sum().squareRoot(), n = length > 0 ? q / length : SIMD4(0, 0, 0, 1), x = n.x, y = n.y, z = n.z, w = n.w
        return Transform(columns: [SIMD4(1 - 2 * (y * y + z * z), 2 * (x * y + z * w), 2 * (x * z - y * w), 0),
                                   SIMD4(2 * (x * y - z * w), 1 - 2 * (x * x + z * z), 2 * (y * z + x * w), 0),
                                   SIMD4(2 * (x * z + y * w), 2 * (y * z - x * w), 1 - 2 * (x * x + y * y), 0), SIMD4(0, 0, 0, 1)])
    }
    static func * (left: Transform, right: Transform) -> Transform { Transform(columns: right.columns.map(left.apply)) }
    private func apply(_ v: SIMD4<Float>) -> SIMD4<Float> {
        let xy = columns[0] * v.x + columns[1] * v.y, zw = columns[2] * v.z + columns[3] * v.w
        return xy + zw
    }
    public func point(_ v: SIMD3<Float>) -> SIMD3<Float> { let r = apply(SIMD4(v, 1)); return SIMD3(r.x, r.y, r.z) }
    /// Directions across a surface stay at right angles to it, also when an axis is stretched or mirrored.
    func normal(_ v: SIMD3<Float>) -> SIMD3<Float> {
        let a = SIMD3(columns[0].x, columns[0].y, columns[0].z), b = SIMD3(columns[1].x, columns[1].y, columns[1].z), c = SIMD3(columns[2].x, columns[2].y, columns[2].z)
        let bc = cross(b, c), sum = bc * v.x + cross(c, a) * v.y + cross(a, b) * v.z
        return unit((a * bc).sum() < 0 ? -sum : sum)
    }
}
func cross(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { SIMD3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
func unit(_ v: SIMD3<Float>) -> SIMD3<Float> { let length = (v * v).sum().squareRoot(); return length > 0 && length.isFinite ? v / length : SIMD3(0, 0, 1) }

/// A 3D model read from a GLB file. Sizes and offsets that would leave the file or exhaust memory are refused first,
/// because the file can come from anywhere.
public struct CursorModel: Sendable {
    public struct Material: Sendable {
        /// Linear red, green, blue and opacity.
        public var color = SIMD4<Float>(1, 1, 1, 1)
        public var metallic: Float = 1, roughness: Float = 1, glow = SIMD3<Float>(0, 0, 0)
        /// The place of this surface's picture in the model's `pictures`.
        public var texture: Int?
        public var doubleSided = false, transparent = false
    }
    public struct Part: Sendable {
        public var positions = [SIMD3<Float>](), normals = [SIMD3<Float>](), colors: [SIMD4<Float>]?, texture: [SIMD2<Float>]?
        public var triangles = [UInt32]()
        public var material = Material()
    }
    public static let maxBytes = 10 * 1024 * 1024
    private static let maxVertices = 3_000_000, maxDrawn = 1_000_000, maxTextureSide = 4096, maxTexturePixels = 32 * 1024 * 1024

    public let parts: [Part]
    /// The pictures the parts use, each held once however many parts share it.
    public let pictures: [Int: Data]
    let center: SIMD3<Float>, half: SIMD3<Float>

    public static func isGLB(_ data: Data) -> Bool { data.prefix(4).elementsEqual([0x67, 0x6C, 0x54, 0x46]) }

    /// `imageSize` returns the width and height of an embedded picture, or nil if it cannot be read.
    public init(glb: Data, imageSize: (Data) -> (width: Int, height: Int)?) throws {
        guard glb.count <= Self.maxBytes else { throw CursorProblem.size }
        do {
            (parts, pictures) = try File(glb, imageSize: imageSize).parts()
            var low = SIMD3<Float>(repeating: .infinity), high = -low
            for part in parts { for point in part.positions { low = pointwiseMin(low, point); high = pointwiseMax(high, point) } }
            center = (low + high) / 2
            half = (high - low) / 2
            guard half.max().isFinite, half.max() > 0 else { throw CursorProblem.model }
        } catch { throw CursorProblem.model }
    }

    /// Lays the model on the map: its longest side two units, its front towards +y, its roof towards +z, seen by
    /// someone looking down -z after the map tilts away from them. `ahead` puts its back at the origin.
    /// Included models already face that way; imported ones follow glTF, with +y up and +z forward.
    public func placement(imported: Bool, turns: Int, tilt: Double, heading: Double = 0, ahead: Bool = true) -> Transform {
        var axes = Transform.identity
        if imported {
            axes.columns = [SIMD4(-1, 0, 0, 0), SIMD4(0, 0, 1, 0), SIMD4(0, 1, 0, 0), SIMD4(0, 0, 0, 1)]
            axes = .turn(0, 1, degrees: -90 * Double(turns % 4)) * axes
        }
        let size = half.max(), forward = (0..<3).reduce(Float(0)) { $0 + abs(axes.columns[$1].y) * half[$1] } / size
        return .turn(1, 2, degrees: -tilt) * .turn(0, 1, degrees: heading) * .move(SIMD3(0, ahead ? forward : 0, 0))
            * axes * .scale(SIMD3(repeating: 1 / size)) * .move(-center)
    }

    private struct Anything: Decodable { init(from decoder: Decoder) {} }
    private struct Document: Decodable {
        struct Asset: Decodable { let version: String }
        struct Resource: Decodable { let uri: Anything?; let bufferView: Int? }
        struct View: Decodable { let buffer: Int, byteLength: Int; let byteOffset: Int?, byteStride: Int? }
        struct Accessor: Decodable { let bufferView: Int?, byteOffset: Int?, componentType: Int, normalized: Bool?, count: Int, type: String, sparse: Anything? }
        struct Primitive: Decodable { let attributes: [String: Int]?; let indices: Int?, material: Int?, mode: Int? }
        struct Mesh: Decodable { let primitives: [Primitive]? }
        struct Node: Decodable { let mesh: Int?, children: [Int]?, matrix: [Float]?, translation: [Float]?, rotation: [Float]?, scale: [Float]? }
        struct Scene: Decodable { let nodes: [Int]? }
        struct TextureUse: Decodable { let index: Int, texCoord: Int? }
        struct Surface: Decodable { let baseColorFactor: [Float]?, baseColorTexture: TextureUse?, metallicFactor: Float?, roughnessFactor: Float? }
        struct Paint: Decodable { let pbrMetallicRoughness: Surface?, emissiveFactor: [Float]?, alphaMode: String?, doubleSided: Bool? }
        struct Texture: Decodable { let source: Int? }
        let asset: Asset, buffers: [Resource]?, bufferViews: [View]?, accessors: [Accessor]?, images: [Resource]?, textures: [Texture]?
        let materials: [Paint]?, meshes: [Mesh]?, nodes: [Node]?, scenes: [Scene]?, scene: Int?, extensionsRequired: [String]?
    }

    private struct File {
        let bytes: [UInt8], start: Int, document: Document

        init(_ data: Data, imageSize: (Data) -> (width: Int, height: Int)?) throws {
            let bytes = [UInt8](data)
            self.bytes = bytes
            func word(_ at: Int) throws -> Int {
                guard at + 4 <= bytes.count else { throw CursorProblem.model }
                return (0..<4).reduce(0) { $0 | Int(bytes[at + $1]) << (8 * $1) }
            }
            func check(_ valid: Bool) throws { if !valid { throw CursorProblem.model } }
            try check(CursorModel.isGLB(data) && word(4) == 2 && word(8) == bytes.count)
            let json = try word(12)
            try check(word(16) == 0x4E4F534A && json > 0 && json % 4 == 0 && json <= bytes.count - 28)
            let binary = try word(20 + json)
            start = 28 + json
            try check(word(24 + json) == 0x004E4942 && binary > 0 && binary % 4 == 0 && binary == bytes.count - start)
            document = try JSONDecoder().decode(Document.self, from: Data(bytes[20..<(20 + json)]))
            try check(document.asset.version == "2.0" && document.meshes?.isEmpty == false)
            // Extensions that only change how a surface shines can be ignored; compressed geometry cannot.
            try check((document.extensionsRequired ?? []).allSatisfy { $0 == "KHR_mesh_quantization" || $0.hasPrefix("KHR_materials_") })
            try check(((document.buffers ?? []) + (document.images ?? [])).allSatisfy { $0.uri == nil })

            let views = document.bufferViews ?? []
            for view in views {
                let offset = view.byteOffset ?? 0
                try check(view.buffer == 0 && (0...binary).contains(offset) && view.byteLength > 0 && view.byteLength <= binary - offset)
            }
            var vertices = 0
            for accessor in document.accessors ?? [] {
                try check(accessor.count > 0 && accessor.count <= CursorModel.maxVertices && accessor.sparse == nil)
                vertices += accessor.count
                try check(vertices <= CursorModel.maxVertices)
                guard let width = Self.widths[accessor.type], let size = Self.sizes[accessor.componentType] else { throw CursorProblem.model }
                guard let index = accessor.bufferView else { continue }
                try check(views.indices.contains(index))
                let offset = accessor.byteOffset ?? 0, stride = views[index].byteStride.flatMap { $0 == 0 ? nil : $0 } ?? width * size
                try check((1...252).contains(stride) && (0...views[index].byteLength).contains(offset))
                try check(offset + (accessor.count - 1) * stride + width * size <= views[index].byteLength)
            }
            var pixels = 0, pictureBytes = 0
            for image in document.images ?? [] {
                guard let index = image.bufferView, views.indices.contains(index) else { throw CursorProblem.model }
                // Many small entries could otherwise all name the same large piece of the file.
                pictureBytes += views[index].byteLength
                try check(pictureBytes <= CursorModel.maxBytes)
                guard let size = imageSize(content(views[index])) else { throw CursorProblem.model }
                try check((1...CursorModel.maxTextureSide).contains(size.width) && (1...CursorModel.maxTextureSide).contains(size.height))
                pixels += size.width * size.height
                try check(pixels <= CursorModel.maxTexturePixels)
            }
        }
        private static let widths = ["SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT2": 4, "MAT3": 9, "MAT4": 16]
        private static let sizes = [5120: 1, 5121: 1, 5122: 2, 5123: 2, 5125: 4, 5126: 4]

        private func content(_ view: Document.View) -> Data {
            let offset = start + (view.byteOffset ?? 0)
            return Data(bytes[offset..<(offset + view.byteLength)])
        }
        /// The place of an accessor's first value and the distance between values. Every offset was checked on opening.
        private func layout(_ index: Int, width: Int) throws -> (accessor: Document.Accessor, first: Int, stride: Int)? {
            guard let accessors = document.accessors, accessors.indices.contains(index) else { throw CursorProblem.model }
            let accessor = accessors[index]
            guard Self.widths[accessor.type] == width, let size = Self.sizes[accessor.componentType] else { throw CursorProblem.model }
            guard let view = accessor.bufferView.map({ document.bufferViews![$0] }) else { return nil }
            return (accessor, start + (view.byteOffset ?? 0) + (accessor.byteOffset ?? 0), view.byteStride.flatMap { $0 == 0 ? nil : $0 } ?? width * size)
        }
        private func bits(_ at: Int, _ size: Int) -> UInt32 { (0..<size).reduce(UInt32(0)) { $0 | UInt32(bytes[at + $1]) << UInt32(8 * $1) } }
        private func values(_ index: Int, width: Int, count: Int? = nil) throws -> [Float] {
            guard let (accessor, first, stride) = try layout(index, width: width) else { throw CursorProblem.model }
            guard count == nil || count == accessor.count else { throw CursorProblem.model }
            let size = Self.sizes[accessor.componentType]!, scaled = accessor.normalized == true
            var result = [Float]()
            result.reserveCapacity(accessor.count * width)
            for item in 0..<accessor.count {
                for part in 0..<width {
                    let raw = bits(first + item * stride + part * size, size)
                    switch accessor.componentType {
                    case 5126: result.append(Float(bitPattern: raw))
                    case 5120: let v = Float(Int8(truncatingIfNeeded: raw)); result.append(scaled ? max(v / 127, -1) : v)
                    case 5122: let v = Float(Int16(truncatingIfNeeded: raw)); result.append(scaled ? max(v / 32767, -1) : v)
                    case 5121: result.append(scaled ? Float(raw) / 255 : Float(raw))
                    case 5123: result.append(scaled ? Float(raw) / 65535 : Float(raw))
                    default: throw CursorProblem.model
                    }
                }
            }
            guard result.allSatisfy(\.isFinite) else { throw CursorProblem.model }
            return result
        }

        /// How many corners reading this part takes, whether or not anything of it shows.
        private func work(_ primitive: Document.Primitive) -> Int {
            [primitive.attributes?["POSITION"], primitive.indices].compactMap { $0 }.reduce(1) { sum, index in
                sum + (document.accessors.flatMap { $0.indices.contains(index) ? $0[index].count : nil } ?? 0)
            }
        }
        func parts() throws -> ([Part], [Int: Data]) {
            let nodes = document.nodes ?? []
            var waitingParts = [(Document.Primitive, Transform)](), work = 0
            // Counts the work of the whole file before any of it is read, so that a file asking for too much is refused at once.
            func draw(_ mesh: Int, _ place: Transform) throws {
                guard let meshes = document.meshes, meshes.indices.contains(mesh) else { throw CursorProblem.model }
                for primitive in meshes[mesh].primitives ?? [] {
                    work += self.work(primitive)
                    guard work <= CursorModel.maxDrawn * 4 else { throw CursorProblem.model }
                    // Points and lines do not show at this size.
                    guard (4...6).contains(primitive.mode ?? 4), primitive.attributes?["POSITION"] != nil else { continue }
                    guard waitingParts.count < 4096 else { throw CursorProblem.model }
                    waitingParts.append((primitive, place))
                }
            }
            if nodes.isEmpty {
                for mesh in document.meshes!.indices { try draw(mesh, .identity) }
            } else {
                let children = Set(nodes.flatMap { $0.children ?? [] }), scenes = document.scenes ?? [], shown = document.scene ?? 0
                let roots = scenes.isEmpty ? nodes.indices.filter { !children.contains($0) } : scenes.indices.contains(shown) ? scenes[shown].nodes ?? [] : []
                var waiting = roots.map { ($0, Transform.identity) }, visited = 0
                while let (index, parent) = waiting.popLast() {
                    visited += 1
                    // A tree visits each node once. More means a loop.
                    guard nodes.indices.contains(index), visited <= nodes.count, visited <= 20_000 else { throw CursorProblem.model }
                    let place = try parent * Self.transform(nodes[index])
                    if let mesh = nodes[index].mesh { try draw(mesh, place) }
                    waiting += (nodes[index].children ?? []).map { ($0, place) }
                }
            }
            var parts = [Part](), pictures = [Int: Data](), drawn = 0
            for (primitive, place) in waitingParts {
                guard let part = try part(primitive, place) else { continue }
                drawn += part.positions.count + part.triangles.count
                guard drawn <= CursorModel.maxDrawn * 4 else { throw CursorProblem.model }
                parts.append(part)
                if let source = part.material.texture, pictures[source] == nil { pictures[source] = content(document.bufferViews![document.images![source].bufferView!]) }
            }
            guard !parts.isEmpty else { throw CursorProblem.model }
            return (parts, pictures)
        }
        private static func transform(_ node: Document.Node) throws -> Transform {
            func vector(_ values: [Float]?, _ standard: [Float]) throws -> [Float] {
                guard let values else { return standard }
                guard values.count == standard.count, values.allSatisfy(\.isFinite) else { throw CursorProblem.model }
                return values
            }
            if node.matrix != nil {
                let m = try vector(node.matrix, [Float](repeating: 0, count: 16))
                return Transform(columns: (0..<4).map { SIMD4(m[$0 * 4], m[$0 * 4 + 1], m[$0 * 4 + 2], m[$0 * 4 + 3]) })
            }
            let t = try vector(node.translation, [0, 0, 0]), r = try vector(node.rotation, [0, 0, 0, 1]), s = try vector(node.scale, [1, 1, 1])
            return .move(SIMD3(t[0], t[1], t[2])) * .rotation(SIMD4(r[0], r[1], r[2], r[3])) * .scale(SIMD3(s[0], s[1], s[2]))
        }

        private func part(_ primitive: Document.Primitive, _ place: Transform) throws -> Part? {
            let mode = primitive.mode ?? 4
            guard (4...6).contains(mode), let attributes = primitive.attributes, let position = attributes["POSITION"] else { return nil }
            let raw = try values(position, width: 3), count = raw.count / 3
            guard count <= CursorModel.maxDrawn else { throw CursorProblem.model }
            func triple(_ v: [Float], _ i: Int) -> SIMD3<Float> { SIMD3(v[i * 3], v[i * 3 + 1], v[i * 3 + 2]) }
            var part = Part()
            part.positions = (0..<count).map { place.point(triple(raw, $0)) }
            guard part.positions.allSatisfy({ $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }) else { throw CursorProblem.model }

            var order = [UInt32]()
            if let index = primitive.indices {
                guard let (accessor, first, stride) = try layout(index, width: 1), [5121, 5123, 5125].contains(accessor.componentType) else { throw CursorProblem.model }
                let size = Self.sizes[accessor.componentType]!
                order = (0..<accessor.count).map { bits(first + $0 * stride, size) }
                guard order.allSatisfy({ $0 < UInt32(count) }) else { throw CursorProblem.model }
            } else { order = (0..<UInt32(count)).map { $0 } }
            switch mode {
            case 4: part.triangles = Array(order.prefix(order.count / 3 * 3))
            case 5: for i in 0..<max(0, order.count - 2) { part.triangles += i % 2 == 0 ? [order[i], order[i + 1], order[i + 2]] : [order[i + 1], order[i], order[i + 2]] }
            default: for i in 1..<max(1, order.count - 1) { part.triangles += [order[0], order[i], order[i + 1]] }
            }
            guard !part.triangles.isEmpty else { return nil }

            if let index = primitive.material {
                guard let materials = document.materials, materials.indices.contains(index) else { throw CursorProblem.model }
                let paint = materials[index], surface = paint.pbrMetallicRoughness
                if let c = surface?.baseColorFactor, c.count == 4 { part.material.color = SIMD4(c[0], c[1], c[2], c[3]).clamped(lowerBound: SIMD4(repeating: 0), upperBound: SIMD4(repeating: 1)) }
                if let g = paint.emissiveFactor, g.count == 3 { part.material.glow = SIMD3(g[0], g[1], g[2]).clamped(lowerBound: SIMD3(repeating: 0), upperBound: SIMD3(repeating: 1)) }
                part.material.metallic = min(max(surface?.metallicFactor ?? 1, 0), 1)
                part.material.roughness = min(max(surface?.roughnessFactor ?? 1, 0), 1)
                part.material.doubleSided = paint.doubleSided ?? false
                part.material.transparent = paint.alphaMode == "BLEND" || paint.alphaMode == "MASK"
                if let use = surface?.baseColorTexture, let textures = document.textures, textures.indices.contains(use.index), let source = textures[use.index].source,
                   let images = document.images, images.indices.contains(source), let coordinates = attributes["TEXCOORD_\(use.texCoord ?? 0)"] {
                    part.material.texture = source
                    let uv = try values(coordinates, width: 2, count: count)
                    part.texture = (0..<count).map { SIMD2(uv[$0 * 2], uv[$0 * 2 + 1]) }
                }
            }
            if let index = attributes["COLOR_0"], let accessors = document.accessors, accessors.indices.contains(index) {
                let width = accessors[index].type == "VEC4" ? 4 : 3, c = try values(index, width: width, count: count)
                part.colors = (0..<count).map { SIMD4(c[$0 * width], c[$0 * width + 1], c[$0 * width + 2], width == 4 ? c[$0 * width + 3] : 1) }
            }
            if let index = attributes["NORMAL"] {
                let n = try values(index, width: 3, count: count)
                part.normals = (0..<count).map { place.normal(triple(n, $0)) }
            } else { part.flatten() }
            return part
        }
    }
}

private func pointwiseMin(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a.replacing(with: b, where: b .< a) }
private func pointwiseMax(_ a: SIMD3<Float>, _ b: SIMD3<Float>) -> SIMD3<Float> { a.replacing(with: b, where: b .> a) }

extension CursorModel.Part {
    /// Without normals, glTF asks for flat faces, so every triangle gets its own corners.
    fileprivate mutating func flatten() {
        let order = triangles.map(Int.init), corners = positions
        positions = order.map { corners[$0] }
        if let old = colors { colors = order.map { old[$0] } }
        if let old = texture { texture = order.map { old[$0] } }
        normals = []
        normals.reserveCapacity(order.count)
        for face in stride(from: 0, to: order.count, by: 3) {
            let normal = unit(cross(positions[face + 1] - positions[face], positions[face + 2] - positions[face]))
            normals += [normal, normal, normal]
        }
        triangles = (0..<UInt32(order.count)).map { $0 }
    }
}
