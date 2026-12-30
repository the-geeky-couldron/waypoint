import XCTest
@testable import WaypointKit

final class CursorTests: XCTestCase {
    private var folder = URL(fileURLWithPath: NSTemporaryDirectory())
    override func setUp() { folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func word(_ value: Int) -> Data { Data((0..<4).map { UInt8(truncatingIfNeeded: value >> (8 * $0)) }) }
    private func glb(_ json: String, _ binary: Data) -> Data {
        let text = Data(json.padding(toLength: (json.count + 3) / 4 * 4, withPad: " ", startingAt: 0).utf8)
        return word(0x46546C67) + word(2) + word(28 + text.count + binary.count) + word(text.count) + word(0x4E4F534A) + text + word(binary.count) + word(0x004E4942) + binary
    }
    private func floats(_ values: [Float]) -> Data { values.reduce(into: Data()) { $0 += word(Int($1.bitPattern)) } }
    /// One triangle, 2 wide, 1 high and 4 long, whose nose points along glTF's forward axis.
    private let corners: [Float] = [-1, 0, -2, 1, 0, -2, 0, 1, 2]
    private let views = #""bufferViews":[{"buffer":0,"byteLength":36}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"}]"#
    private func triangle(_ extra: String = "", views: String? = nil, attributes: String = #""POSITION":0"#) -> Data {
        glb(#"{"asset":{"version":"2.0"},"meshes":[{"primitives":[{"attributes":{\#(attributes)}}]}],\#(views ?? self.views)\#(extra)}"#, floats(corners))
    }
    private func read(_ data: Data, _ size: (Int, Int)? = (16, 16)) throws -> CursorModel { try CursorModel(glb: data) { _ in size.map { (width: $0.0, height: $0.1) } } }
    private func assertRefused(_ data: Data, _ size: (Int, Int)? = (16, 16), line: UInt = #line) {
        XCTAssertThrowsError(try read(data, size), line: line) { XCTAssertEqual($0 as? CursorProblem, .model, line: line) }
    }
    private func bundled(_ name: String) throws -> CursorModel {
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
        return try read(Data(contentsOf: root.appendingPathComponent("app/src/main/assets/cursor-models/\(name).glb")))
    }

    func testIncludedModelsFaceForwardWithTheirRoofUp() throws {
        for (name, parts) in [("Waypoint", 6), ("Motorcycle", 10), ("Bicycle", 10)] {
            let model = try bundled(name)
            XCTAssertEqual(model.parts.count, parts)
            XCTAssertTrue(model.parts.allSatisfy { $0.positions.count == $0.normals.count && $0.triangles.count % 3 == 0 })
            let flat = model.placement(imported: false, turns: 0, tilt: 0), points = model.parts.flatMap { $0.positions.map(flat.point) }
            XCTAssertEqual(points.map(\.y).min()!, 0, accuracy: 0.001, "the back is at the traveller's position")
            XCTAssertEqual(points.map(\.y).max()!, 2, accuracy: 0.001)
        }
        // On a tilted map the car is seen from behind: its tail lights are nearer than its headlights, its roof above its wheels.
        let car = try bundled("Waypoint"), view = car.placement(imported: false, turns: 0, tilt: 45)
        func middle(_ part: Int) -> SIMD3<Float> { let points = car.parts[part].positions.map(view.point); return points.reduce(SIMD3(0, 0, 0), +) / Float(points.count) }
        let (tyres, roof, front, back) = (middle(1), middle(2), middle(4), middle(5))
        XCTAssertGreaterThan(front.y, back.y)
        XCTAssertGreaterThan(back.z, front.z)
        XCTAssertGreaterThan(roof.y, tyres.y)
    }
    func testImportedModelsFaceTheDirectionOfTravel() throws {
        let model = try read(triangle())
        let nose = SIMD3<Float>(0, 1, 2)
        func tip(_ turns: Int, ahead: Bool = false) -> SIMD3<Float> { model.placement(imported: true, turns: turns, tilt: 0, ahead: ahead).point(nose) }
        func assertPoint(_ point: SIMD3<Float>, _ x: Float, _ y: Float, line: UInt = #line) {
            XCTAssertEqual(point.x, x, accuracy: 0.001, line: line); XCTAssertEqual(point.y, y, accuracy: 0.001, line: line); XCTAssertEqual(point.z, 0.25, accuracy: 0.001, line: line)
        }
        assertPoint(tip(0), 0, 1)
        assertPoint(tip(1), 1, 0)
        assertPoint(tip(2), 0, -1)
        assertPoint(tip(3), -1, 0)
        assertPoint(tip(4), 0, 1)
        assertPoint(tip(0, ahead: true), 0, 2)
        assertPoint(tip(1, ahead: true), 1, 0.5)
        // Without normals in the file, faces are flat and look away from the surface.
        XCTAssertEqual(model.parts[0].normals.count, 3)
        XCTAssertEqual(model.parts[0].normals[0].x, 0, accuracy: 0.001)
        XCTAssertLessThan(model.parts[0].normals[0].z * model.parts[0].normals[0].y, 0)
    }
    func testNodesMoveTurnAndStretchTheirMeshes() throws {
        let nodes = #","scene":0,"scenes":[{"nodes":[1]}],"nodes":[{"mesh":0,"scale":[2,2,2]},{"children":[0],"translation":[10,0,0],"rotation":[0,0.70710677,0,0.70710677]},{"mesh":0}]"#
        let part = try read(triangle(nodes)).parts
        XCTAssertEqual(part.count, 1, "only what the scene shows")
        // The nose at (0, 1, 2) doubles, turns a quarter around y, then moves 10 along x.
        let nose = part[0].positions[2]
        XCTAssertEqual(nose.x, 14, accuracy: 0.001); XCTAssertEqual(nose.y, 2, accuracy: 0.001); XCTAssertEqual(nose.z, 0, accuracy: 0.001)
        assertRefused(triangle(#","scenes":[{"nodes":[0]}],"nodes":[{"mesh":0,"children":[0]}]"#))
        assertRefused(triangle(#","scenes":[{"nodes":[4]}],"nodes":[{"mesh":0}]"#))
        assertRefused(triangle(#","nodes":[{"mesh":3}]"#))
        assertRefused(triangle(#","nodes":[{"mesh":0,"scale":[0,0,0]}]"#))
        assertRefused(triangle(#","nodes":[{"mesh":0,"scale":[1]}]"#))
    }
    func testGeometryOutsideTheFileIsRefused() throws {
        XCTAssertNoThrow(try read(triangle()))
        for (old, new) in [(#""byteLength":36"#, #""byteLength":4000"#), (#""byteLength":36"#, #""byteLength":-4"#), (#""count":3"#, #""count":4"#), (#""count":3"#, #""count":0"#),
                           (#""bufferView":0"#, #""bufferView":7"#), (#""count":3"#, #""byteOffset":9223372036854775800,"count":3"#), (#""count":3"#, #""byteOffset":-8,"count":3"#),
                           (#""count":3"#, #""sparse":{},"count":3"#), (#""buffer":0"#, #""buffer":1"#), (#""componentType":5126"#, #""componentType":9"#), (#""count":3"#, #""count":99999999999999999999"#)] {
            assertRefused(triangle(views: views.replacingOccurrences(of: old, with: new)))
        }
        assertRefused(triangle(attributes: #""POSITION":5"#))
        assertRefused(triangle(attributes: #""POSITION":0,"NORMAL":-1"#))
        assertRefused(triangle(#","buffers":[{"uri":"mesh.bin"}]"#))
        assertRefused(triangle(#","extensionsRequired":["KHR_draco_mesh_compression"]"#))
        XCTAssertNoThrow(try read(triangle(#","extensionsRequired":["KHR_materials_unlit"]"#)))
        // Corner numbers past the last corner.
        let indexed = glb(#"{"asset":{"version":"2.0"},"meshes":[{"primitives":[{"attributes":{"POSITION":0},"indices":1}]}],"bufferViews":[{"buffer":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":6}],"accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":1,"componentType":5123,"count":3,"type":"SCALAR"}]}"#,
                          floats(corners) + Data([0, 0, 1, 0, 9, 0, 0, 0]))
        assertRefused(indexed)
    }
    func testDamagedAndOversizedFilesAreRefused() {
        let file = triangle()
        for size in [0, 3, 4, 12, 19, 24, 60, file.count - 4] { assertRefused(file.prefix(size)) }
        assertRefused(file + Data(count: 4))
        assertRefused(Data(file.dropFirst(4)))
        XCTAssertThrowsError(try read(Data(count: CursorModel.maxBytes + 1))) { XCTAssertEqual($0 as? CursorProblem, .size) }
        assertRefused(triangle(views: #""accessors":[{"componentType":5126,"count":2000000000,"type":"VEC3"}]"#))
        let picture = #","images":[{"bufferView":0}]"#
        XCTAssertNoThrow(try read(triangle(picture), (1024, 1024)))
        assertRefused(triangle(picture), (20000, 20000))
        assertRefused(triangle(picture), (0, 5))
        assertRefused(triangle(picture), nil)
    }

    func testAPictureSharedByManyPartsIsKeptOnce() throws {
        let primitive = #"{"attributes":{"POSITION":0,"TEXCOORD_0":1},"material":0}"#
        let part = { (count: Int) in self.glb(#"{"asset":{"version":"2.0"},"meshes":[{"primitives":["# + Array(repeating: primitive, count: count).joined(separator: ",") +
            #"]}],"materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}],"textures":[{"source":0}],"images":[{"bufferView":2}],"# +
            #""bufferViews":[{"buffer":0,"byteLength":36},{"buffer":0,"byteOffset":36,"byteLength":24},{"buffer":0,"byteOffset":60,"byteLength":8}],"# +
            #""accessors":[{"bufferView":0,"componentType":5126,"count":3,"type":"VEC3"},{"bufferView":1,"componentType":5126,"count":3,"type":"VEC2"}]}"#,
            self.floats(self.corners + [0, 0, 1, 0, 0, 1]) + Data([1, 2, 3, 4, 5, 6, 7, 8])) }
        let model = try read(part(200))
        XCTAssertEqual(model.parts.count, 200)
        XCTAssertEqual(model.pictures, [0: Data([1, 2, 3, 4, 5, 6, 7, 8])])
        XCTAssertTrue(model.parts.allSatisfy { $0.material.texture == 0 && $0.texture?.count == 3 })
    }
    /// Small files that ask for far more work than their size suggests have to be refused quickly.
    func testFilesThatRepeatTheSameLargePieceAreRefusedQuickly() {
        let corners = 300_000, points = Data(count: corners * 12)
        let list = #""accessors":[{"bufferView":0,"componentType":5126,"count":\#(corners),"type":"VEC3"},{"bufferView":0,"componentType":5123,"count":2,"type":"SCALAR"}],"bufferViews":[{"buffer":0,"byteLength":\#(points.count)}]"#
        let started = Date()
        // Two corners make no triangle, so none of these parts shows anything.
        let empty = Array(repeating: #"{"attributes":{"POSITION":0},"indices":1}"#, count: 20_000).joined(separator: ",")
        assertRefused(glb(#"{"asset":{"version":"2.0"},"meshes":[{"primitives":[\#(empty)]}],\#(list)}"#, points))
        // The same mesh, shown by thousands of nodes.
        let nodes = Array(repeating: #"{"mesh":0}"#, count: 15_000).joined(separator: ",")
        let lines = Array(repeating: #"{"attributes":{"POSITION":0},"mode":1}"#, count: 20_000).joined(separator: ",")
        assertRefused(glb(#"{"asset":{"version":"2.0"},"nodes":[\#(nodes)],"meshes":[{"primitives":[\#(lines)]}],\#(list)}"#, points))
        // Thousands of pictures that are all the whole file.
        let pictures = Array(repeating: #"{"bufferView":0}"#, count: 20_000).joined(separator: ",")
        assertRefused(glb(#"{"asset":{"version":"2.0"},"meshes":[{}],"images":[\#(pictures)],\#(list)}"#, points), (1, 1))
        // The largest part of this is reading the lists of names. Reading the geometry as well took over 20 seconds here.
        XCTAssertLessThan(Date().timeIntervalSince(started), 5)
    }
    /// Damage at any place may be refused or read, but must never stop the app.
    func testDamagedModelsNeverStopTheApp() throws {
        var random = Repeatable(seed: 20261229)
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
        let files = [triangle(), try Data(contentsOf: root.appendingPathComponent("app/src/main/assets/cursor-models/Waypoint.glb"))]
        for file in files {
            for _ in 0..<150 {
                var damaged = file
                for _ in 0..<Int.random(in: 1...6, using: &random) { damaged[Int.random(in: 0..<min(damaged.count, 4000), using: &random)] = UInt8.random(in: 0...255, using: &random) }
                if Bool.random(using: &random) { damaged = damaged.prefix(Int.random(in: 0...damaged.count, using: &random)) }
                do { _ = try read(damaged) } catch { XCTAssertEqual(error as? CursorProblem, .model) }
            }
        }
    }

    func testNamesStayReadableAndSafe() {
        XCTAssertEqual(CursorLibrary.label("My car (2).png"), "My car (2)")
        XCTAssertEqual(CursorLibrary.label("../../etc/passwd.glb"), "etc passwd")
        XCTAssertEqual(CursorLibrary.label("मेरी कार.png"), "मेरी कार")
        XCTAssertEqual(CursorLibrary.label(nil), "Cursor")
        XCTAssertEqual(CursorLibrary.label("~~.png"), "Cursor")
        XCTAssertEqual(CursorLibrary.label(String(repeating: "a", count: 300)).count, 40)
        XCTAssertEqual(CursorLibrary.title("Waypoint.glb"), "Car")
        XCTAssertEqual(CursorLibrary.title("Bicycle.glb"), "Bicycle")
        XCTAssertFalse(CursorLibrary.isPicture("Waypoint.glb"))
    }
    func testImportedCursorsAreKeptListedAndRemoved() throws {
        let library = CursorLibrary(directory: folder)
        XCTAssertEqual(library.list(), [])
        let car = try library.add(triangle(), named: "My car.glb"), arrow = try library.add(Data([1, 2, 3]), named: "मेरी कार.jpeg")
        XCTAssertEqual(CursorLibrary.title(car), "My car")
        XCTAssertEqual(CursorLibrary.title(arrow), "मेरी कार")
        XCTAssertFalse(CursorLibrary.isPicture(car))
        XCTAssertTrue(CursorLibrary.isPicture(arrow))
        XCTAssertEqual(Set(CursorLibrary(directory: folder).list()), [car, arrow])
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(library.file(car))), triangle())
        for unsafe in ["custom/../index.json", "Waypoint.glb", "custom/a.png", "custom/" + UUID().uuidString.lowercased() + "~a/b.png"] { XCTAssertNil(library.file(unsafe)) }
        try Data([1]).write(to: folder.appendingPathComponent("notes.txt"))
        library.remove(car)
        XCTAssertEqual(library.list(), [arrow])
        for _ in 1..<CursorLibrary.limit { _ = try library.add(Data([1]), named: String(repeating: "क", count: 300)) }
        XCTAssertThrowsError(try library.add(Data([1]), named: nil)) { XCTAssertEqual($0 as? CursorProblem, .limit) }
        XCTAssertThrowsError(try CursorLibrary(directory: folder.appendingPathComponent("new")).add(Data(count: CursorModel.maxBytes + 1), named: nil)) { XCTAssertEqual($0 as? CursorProblem, .size) }
    }
}

final class MapControlsTests: XCTestCase {
    func testToolsMoveOnlyWhenTheyAreOnTheOtherSide() {
        XCTAssertFalse(MapControlSide.original.mirrors(toolsOnLeft: true))
        XCTAssertFalse(MapControlSide.original.mirrors(toolsOnLeft: false))
        XCTAssertTrue(MapControlSide.left.mirrors(toolsOnLeft: false))
        XCTAssertFalse(MapControlSide.left.mirrors(toolsOnLeft: true))
        XCTAssertTrue(MapControlSide.right.mirrors(toolsOnLeft: true))
        XCTAssertFalse(MapControlSide.right.mirrors(toolsOnLeft: false))
    }
    func testNamesGrowWithTheScreenAndStrength() {
        func scale(_ side: Double, _ strength: Int) -> Double { MapLabelSizes.scale(enabled: true, longestSide: side, strength: strength) }
        XCTAssertEqual(MapLabelSizes.scale(enabled: false, longestSide: 900, strength: 100), 1)
        XCTAssertEqual(scale(400, 30), 1.03, accuracy: 1e-9)
        XCTAssertEqual(scale(900, 30), 1.18, accuracy: 1e-9)
        XCTAssertEqual(scale(5000, 100), 1.7, accuracy: 1e-9)
        XCTAssertEqual(scale(900, 0), 1)
        XCTAssertEqual(scale(.nan, 900), 1.1, accuracy: 1e-9)
        XCTAssertTrue(MapLabelSizes.roadNamesMayOverlap(1.18))
        XCTAssertFalse(MapLabelSizes.roadNamesMayOverlap(1.14))
    }
    func testOnlyTextSizesAreScaledFromTheOriginals() throws {
        let sizes = MapLabelSizes(style: Data(#"{"layers":[{"id":"roads","type":"symbol","layout":{"text-field":"x","text-size":["interpolate",["linear"],["zoom"],10,12,18,["get","s"]]}},{"id":"fixed","type":"symbol","layout":{"text-field":"x","text-size":10}},{"id":"icons","type":"symbol","layout":{"text-size":10}},{"id":"odd","type":"symbol","layout":{"text-field":"x","text-size":["get","s"]}},{"id":"land","type":"fill"}]}"#.utf8))
        XCTAssertEqual(Set(sizes.sizes(scale: 1.5).keys), ["roads", "fixed"])
        XCTAssertEqual(sizes.sizes(scale: 1.5)["fixed"] as? Double, 15)
        let roads = try XCTUnwrap(sizes.sizes(scale: 1.5)["roads"] as? [Any])
        XCTAssertEqual((roads[3] as? NSNumber)?.doubleValue, 10, "zoom levels stay")
        XCTAssertEqual(roads[4] as? Double, 18)
        XCTAssertEqual((roads[6] as? [Any])?.count, 3)
        XCTAssertTrue(MapLabelSizes(style: Data("no".utf8)).sizes(scale: 2).isEmpty)
    }
}
