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
        model.navigating = true
        model.followLocation = true
        func find(_ view: UIView) -> MLNMapView? {
            if let map = view as? MLNMapView { return map }
            for child in view.subviews { if let map = find(child) { return map } }
            return nil
        }
        var shown: MLNMapView?
        for _ in 0..<100 where shown == nil {
            try await Task.sleep(for: .milliseconds(100))
            shown = find(window).flatMap { $0.contentInset.top > 0 ? $0 : nil }
        }
        let map = try XCTUnwrap(shown, "guidance moves the traveller below the middle")
        let finger = CGPoint(x: map.bounds.midX, y: map.bounds.height * 0.6)
        let place = map.convert(finger, toCoordinateFrom: map)
        model.mapGestureStarted()
        XCTAssertFalse(model.followLocation)
        try await Task.sleep(for: .seconds(1))
        let now = map.convert(place, toPointTo: map)
        XCTAssertEqual(now.x, finger.x, accuracy: 2)
        XCTAssertEqual(now.y, finger.y, accuracy: 2)
    }
}
