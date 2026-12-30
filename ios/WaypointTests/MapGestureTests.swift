import MapLibre
import SwiftUI
import XCTest
@testable import Waypoint

final class MapGestureTests: XCTestCase {
    /// While guiding, the traveller is drawn below the middle. A touch must not undo that, or the map jumps away from the finger.
    @MainActor func testAGestureDoesNotMoveTheMapUnderTheFinger() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let model = NavigationModel()
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        window.rootViewController = UIHostingController(rootView: WorldMap(model: model).ignoresSafeArea())
        window.isHidden = false
        defer { model.navigating = false; window.isHidden = true }
        func find(_ view: UIView) -> MLNMapView? {
            if let map = view as? MLNMapView { return map }
            for child in view.subviews { if let map = find(child) { return map } }
            return nil
        }
        var shown: MLNMapView?
        for _ in 0..<100 where shown == nil {
            try await Task.sleep(for: .milliseconds(100))
            shown = find(window).flatMap { $0.bounds.height > 0 ? $0 : nil }
        }
        let map = try XCTUnwrap(shown)
        model.navigating = true
        for _ in 0..<50 where map.contentInset.top == 0 { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertTrue(model.followLocation)
        XCTAssertGreaterThan(map.contentInset.top, 0, "guidance moves the traveller below the middle")
        let finger = CGPoint(x: map.bounds.midX, y: map.bounds.height * 0.6)
        // The map may still be moving to the current position, so wait until it has been still for a second.
        var place = map.convert(finger, toCoordinateFrom: map)
        var still = 0
        for _ in 0..<150 where still < 10 {
            try await Task.sleep(for: .milliseconds(100))
            let now = map.convert(place, toPointTo: map)
            still = hypot(now.x - finger.x, now.y - finger.y) < 0.5 ? still + 1 : 0
            place = map.convert(finger, toCoordinateFrom: map)
        }
        XCTAssertEqual(still, 10, "the map comes to rest")
        model.mapGestureStarted()
        XCTAssertFalse(model.followLocation)
        try await Task.sleep(for: .seconds(1))
        let now = map.convert(place, toPointTo: map)
        XCTAssertEqual(now.x, finger.x, accuracy: 2)
        XCTAssertEqual(now.y, finger.y, accuracy: 2)
    }
}
