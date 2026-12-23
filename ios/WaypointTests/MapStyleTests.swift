import MapLibre
import UIKit
import XCTest
@testable import Waypoint

/// Loads every staged style in MapLibre itself and adds Waypoint's artwork, as the app does.
@MainActor
final class MapStyleTests: XCTestCase, @preconcurrency MLNMapViewDelegate {
    private var loaded: XCTestExpectation?
    private var problem: Error?
    private var style: MLNStyle?

    func mapView(_ mapView: MLNMapView, didFinishLoading style: MLNStyle) { self.style = style; loaded?.fulfill(); loaded = nil }
    func mapViewDidFailLoadingMap(_ mapView: MLNMapView, withError error: Error) { problem = error }

    func testEveryDayAndNightStyleLoadsWithItsArtwork() async throws {
        SharedArt.install()
        BundledGlyphProtocol.install()
        var styles = [String: (World, Bool)]()
        for world in World.all {
            for appearance in [world, world.at(night: true)] {
                for tilted in [false, true] { styles[appearance.styleName(tilted: tilted)] = (appearance, tilted) }
            }
        }
        XCTAssertGreaterThanOrEqual(styles.count, World.all.count * 2 - 1)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let map = MLNMapView(frame: window.bounds, styleURL: nil)
        map.delegate = self
        window.addSubview(map)
        window.isHidden = false
        for (name, (world, tilted)) in styles.sorted(by: { $0.key < $1.key }) {
            let expectation = expectation(description: name)
            style = nil
            loaded = expectation
            map.styleURL = try world.styleURL(tilted: tilted)
            await fulfillment(of: [expectation], timeout: 20)
            let style = try XCTUnwrap(self.style, name)
            MapArtwork.install(world, in: style)
            for image in ["poi-place", "nav-arrow", "nav-car", "destination-marker", "quest-marker"] + world.patterns.keys {
                XCTAssertNotNil(style.image(forName: image), "\(name) \(image)")
            }
            for layer in ["waypoint-essential-places", "waypoint-road-labels"] { XCTAssertNotNil(style.layer(withIdentifier: layer), "\(name) \(layer)") }
        }
        map.delegate = nil
        XCTAssertNil(problem)
    }
}
