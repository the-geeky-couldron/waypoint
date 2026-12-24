import UIKit
import WaypointKit
import XCTest
@testable import Waypoint

final class CursorArtistTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory
    override func setUp() { folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private struct Pixels {
        let width: Int, height: Int, bytes: [UInt8]
        init(_ image: UIImage) throws {
            let source = try XCTUnwrap(image.cgImage)
            width = source.width; height = source.height
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let context = try XCTUnwrap(CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
            self.bytes = bytes
        }
        /// The first and last rows with something solid in them, from 0 at the top to 1 at the bottom.
        var extent: (top: Double, bottom: Double)? {
            let solid = (0..<height).filter { row in (0..<width).contains { bytes[(row * width + $0) * 4 + 3] > 200 } }
            guard let first = solid.first, let last = solid.last else { return nil }
            return (Double(first) / Double(height), Double(last + 1) / Double(height))
        }
        func at(_ x: Double, _ y: Double) -> (red: Int, green: Int, blue: Int, alpha: Int) {
            let start = (min(Int(y * Double(height)), height - 1) * width + min(Int(x * Double(width)), width - 1)) * 4
            return (Int(bytes[start]), Int(bytes[start + 1]), Int(bytes[start + 2]), Int(bytes[start + 3]))
        }
    }

    func testIncludedModelsAreDrawnAheadOfTheirPosition() throws {
        XCTAssertEqual(Cursors.included, ["Bicycle.glb", "Motorcycle.glb", "Waypoint.glb"])
        for name in Cursors.included {
            for tilt in [0.0, 55] {
                let image = try XCTUnwrap(CursorArtist.forMap(name, turns: 0, tilt: tilt), name), pixels = try Pixels(image)
                add(attachment(image, "\(name) at \(Int(tilt))"))
                XCTAssertEqual(image.size, CGSize(width: 128, height: 128))
                XCTAssertEqual(pixels.at(0, 0).alpha, 0, "clear around the model")
                let model = try XCTUnwrap(pixels.extent)
                XCTAssertEqual(model.bottom, 0.5, accuracy: 0.04, "\(name) starts at the position")
                XCTAssertLessThan(model.top, 0.33, "\(name) reaches ahead of it")
            }
            add(attachment(try XCTUnwrap(CursorArtist.preview(name, turns: 0)), "\(name) preview"))
        }
        let body = try Pixels(XCTUnwrap(CursorArtist.forMap("Waypoint.glb", turns: 0, tilt: 0))).at(0.5, 0.22)
        XCTAssertGreaterThan(body.blue, body.red + 40, "the car is blue")
    }
    func testPicturesBecomeSmallUprightCopies() throws {
        // Wide, with a red left half and a clear right half.
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 800, height: 400), format: format).image { context in
            UIColor.red.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 400, height: 400))
        }
        let library = CursorLibrary(directory: folder), id = try CursorArtist.keep(XCTUnwrap(wide.pngData()), named: "Wide arrow.png", in: library)
        XCTAssertTrue(CursorLibrary.isPicture(id))
        XCTAssertEqual(CursorLibrary.title(id), "Wide arrow")
        let kept = try XCTUnwrap(UIImage(contentsOfFile: XCTUnwrap(library.file(id)).path)), pixels = try Pixels(kept)
        XCTAssertEqual(pixels.width, 256)
        XCTAssertEqual(pixels.height, 128)
        XCTAssertGreaterThan(pixels.at(0.2, 0.5).red, 240)
        XCTAssertEqual(pixels.at(0.8, 0.5).alpha, 0)
    }
    func testFilesThatAreNotCursorsAreRefused() throws {
        let library = CursorLibrary(directory: folder)
        func assertRefused(_ data: Data, _ problem: CursorProblem, line: UInt = #line) {
            XCTAssertThrowsError(try CursorArtist.keep(data, named: "file", in: library), line: line) { XCTAssertEqual($0 as? CursorProblem, problem, line: line) }
        }
        assertRefused(Data("not a picture".utf8), .type)
        assertRefused(Data([0x67, 0x6C, 0x54, 0x46, 2, 0, 0, 0]), .model)
        assertRefused(Data(count: CursorModel.maxBytes + 1), .size)
        let format = UIGraphicsImageRendererFormat()
        format.opaque = false
        assertRefused(try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20), format: format).image { _ in }.pngData()), .type)
        XCTAssertEqual(library.list(), [])
    }
    @MainActor func testAnImportedModelCanBeChosenTurnedAndRemoved() async throws {
        let car = try XCTUnwrap(Bundle.main.url(forResource: "Waypoint", withExtension: "glb", subdirectory: "cursors"))
        let cursors = Cursors(), before = cursors.imported
        let id = try await cursors.add(car)
        XCTAssertEqual(cursors.imported.count, before.count + 1)
        cursors.choose(id)
        XCTAssertTrue(cursors.enabled)
        XCTAssertEqual(Cursors().selected, id, "the choice is kept")
        cursors.turn(id)
        XCTAssertEqual(Cursors().turns[id], 1)
        for _ in 0..<100 where cursors.mapDrawing(tilt: 12) == nil { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(cursors.mapDrawing(tilt: 11)?.tilt, 10)
        cursors.remove(id)
        XCTAssertNil(cursors.selected)
        XCTAssertFalse(cursors.enabled)
        XCTAssertNil(cursors.mapDrawing(tilt: 0))
        XCTAssertEqual(cursors.imported, before)
    }
    private func attachment(_ image: UIImage, _ name: String) -> XCTAttachment {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        return attachment
    }
}
