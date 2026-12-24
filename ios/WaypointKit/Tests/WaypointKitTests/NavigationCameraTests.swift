import XCTest
@testable import WaypointKit

/// The same cases as Android's NavigationCameraPolicyTest, so that both apps frame the road alike.
final class NavigationCameraTests: XCTestCase {
    func testFasterRoadsShowMoreOfWhatIsAhead() {
        for (speed, zoom) in [(-1, 17.2), (0, 17.2), (5.5, 17.2), (14, 16.6), (18, 16.25), (22, 15.9), (31, 15.2), (80, 15.2), (.nan, 17.2)] {
            XCTAssertEqual(NavigationCamera.speedZoom(speed), zoom, accuracy: 0.001, "\(speed) m/s")
        }
    }
    func testATurnBringsTheMapCloserAsItApproaches() throws {
        func turn(_ metres: Double) throws -> Double { try XCTUnwrap(NavigationCamera.zoom(toShowTurn: metres, latitude: 22, mapHeight: 800, cardBottom: 150)) }
        func zoom(_ metres: Double) throws -> Double { NavigationCamera.zoom(mode: .car, speed: 14, turn: try turn(metres)) }
        XCTAssertEqual(try turn(200) - turn(400), 1, accuracy: 0.001, "half the distance is one zoom level closer")
        XCTAssertEqual(try zoom(1400), 16.6, accuracy: 0.001, "a turn that is still far off changes nothing")
        XCTAssertEqual(try zoom(100), 17.6, accuracy: 0.001)
        XCTAssertGreaterThan(try zoom(400), 16.6)
        XCTAssertLessThan(try zoom(400), 17.6)
        XCTAssertEqual(NavigationCamera.zoom(mode: .car, speed: 31, turn: 20), 16.4, accuracy: 0.001, "a motorway exit stays in view")
    }
    func testWalkingAndCyclingKeepASteadyZoom() {
        for speed in [0.0, 1.4, 9] {
            XCTAssertEqual(NavigationCamera.zoom(mode: .walk, speed: speed, turn: nil), 17.8)
            XCTAssertEqual(NavigationCamera.zoom(mode: .bicycle, speed: speed, turn: nil), 17.2)
        }
        XCTAssertEqual(NavigationCamera.zoom(mode: .walk, speed: 1.4, turn: 25), 17.8, "walking is already closer than a turn needs")
        XCTAssertEqual(NavigationCamera.zoom(mode: .motorcycle, speed: 14, turn: nil), 16.6, accuracy: 0.001)
    }
    func testATurnThatCannotBeShownChangesNothing() {
        XCTAssertNil(NavigationCamera.zoom(toShowTurn: 0, latitude: 22, mapHeight: 800, cardBottom: 150))
        XCTAssertNil(NavigationCamera.zoom(toShowTurn: .nan, latitude: 22, mapHeight: 800, cardBottom: 150))
        XCTAssertNil(NavigationCamera.zoom(toShowTurn: 100, latitude: 22, mapHeight: 200, cardBottom: 150), "no room above the traveller")
        XCTAssertEqual(NavigationCamera.zoom(mode: .car, speed: 0, turn: .nan), 17.2)
    }
}
