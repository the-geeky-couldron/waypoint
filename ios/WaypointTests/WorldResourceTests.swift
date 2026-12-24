import UIKit
import XCTest
@testable import Waypoint

final class WorldResourceTests: XCTestCase {
    func testEveryStagedWorldHasArtworkTypographyVehiclesAndVoice() throws {
        SharedArt.install()
        XCTAssertFalse(World.all.isEmpty)
        XCTAssertEqual(Set(World.all.map(\.id)).count, World.all.count)
        for world in World.all {
            XCTAssertNotNil(SharedArt.image("world_emblem_\(world.id)"), world.id)
            XCTAssertNotNil(SharedArt.image("art_\(world.id)"), world.id)
            XCTAssertFalse(world.inspiration.isEmpty, world.id)
            XCTAssertEqual(world.voice.openings.count, 3, world.id)
            XCTAssertEqual(world.voice.cues.count, 3, world.id)
            XCTAssertEqual(world.voice.arrivals.count, 3, world.id)
            XCTAssertNotNil(UIFont(name: SharedArt.names[world.titleFontFile] ?? "", size: 20), world.id)
            XCTAssertNotNil(UIFont(name: SharedArt.names[world.hudFontFile] ?? "", size: 20), world.id)
            for night in [false, true] {
                for tilted in [false, true] { XCTAssertNoThrow(try world.at(night: night).styleURL(tilted: tilted), world.id) }
            }
        }
        let westernVoice = try XCTUnwrap(World.all.first(where: { $0.id == "old_west" })?.voice)
        XCTAssertEqual(westernVoice.pitch, 0.92, accuracy: 0.001)
        XCTAssertEqual(westernVoice.rate, 0.95, accuracy: 0.001)
    }
    func testEveryWorldHasVisibleDayAndNightMapIcons() throws {
        let place = try XCTUnwrap(MapArtwork.placeIcons(World.all[0])["place"])
        XCTAssertEqual(place.size.width, MapArtwork.placeWidth, accuracy: 0.5)
        for world in World.all {
            for appearance in [world, world.at(night: true)] {
                let icons = MapArtwork.placeIcons(appearance)
                XCTAssertGreaterThan(icons.count, 40, appearance.artFile)
                for (id, icon) in icons { XCTAssertTrue(hasVisiblePixels(icon), "\(appearance.artFile) \(id)") }
                XCTAssertTrue(hasVisiblePixels(MapArtwork.destination(appearance)), appearance.artFile)
            }
            XCTAssertTrue(hasVisiblePixels(MapArtwork.quest(world)), world.id)
        }
    }
    func testNightAppearanceUsesNightPaletteExceptForMachineAtlas() {
        for world in World.all {
            let night = world.at(night: true)
            XCTAssertEqual(night.theme, world.id == "nier" ? world.hudPalette : world.nightPalette, world.id)
            XCTAssertEqual(night.at(night: false), world)
        }
    }
    private func hasVisiblePixels(_ image: UIImage) -> Bool {
        guard let cg = image.cgImage else { return false }
        var pixels = [UInt8](repeating: 0, count: 32 * 32 * 4)
        pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: 32, height: 32, bitsPerComponent: 8, bytesPerRow: 128, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)?.draw(cg, in: CGRect(x: 0, y: 0, width: 32, height: 32))
        }
        return stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] > 40 }.count > 20
    }
    func testAllBundledFontsRegisterWithDistinctPostScriptNames() {
        SharedArt.install()
        XCTAssertEqual(Set(SharedArt.names.values).count, SharedArt.names.count)
        for (file, name) in SharedArt.names { XCTAssertNotNil(UIFont(name: name, size: 20), file) }
    }
    func testEveryWorldTransportHasVisiblePixelsInsideTransparentBounds() throws {
        for world in World.all {
            let livery = world.vehicle
            for kind in [livery.car, livery.bike, "BICYCLE"] {
                let image = VehicleArtwork.image(livery, kind: kind)
                let cg = try XCTUnwrap(image.cgImage)
                let width = cg.width, height = cg.height
                var pixels = [UInt8](repeating: 0, count: width * height * 4)
                pixels.withUnsafeMutableBytes { bytes in
                    let context = CGContext(data: bytes.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
                    context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
                }
                let opaque = stride(from: 3, to: pixels.count, by: 4).filter { pixels[$0] != 0 }.count
                XCTAssertGreaterThan(opaque, 100, "\(world.id) \(kind)")
                for x in 0..<width {
                    XCTAssertEqual(pixels[x * 4 + 3], 0)
                    XCTAssertEqual(pixels[((height - 1) * width + x) * 4 + 3], 0)
                }
                for y in 0..<height {
                    XCTAssertEqual(pixels[(y * width) * 4 + 3], 0)
                    XCTAssertEqual(pixels[(y * width + width - 1) * 4 + 3], 0)
                }
            }
        }
    }
}
