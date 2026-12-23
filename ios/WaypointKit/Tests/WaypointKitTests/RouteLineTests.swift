import XCTest
@testable import WaypointKit

final class RouteLineTests: XCTestCase {
    private func at(_ latitude: Double, _ longitude: Double) -> Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
    private var corner: [Coordinate] { [at(51.5, -0.12), at(51.502, -0.12), at(51.502, -0.118)] }

    func testLineStartsAtTheTravellerAndNeverGoesBack() {
        let here = at(51.5012, -0.12)
        XCTAssertEqual(RouteLine.ahead(on: corner, from: here), [here, corner[1], corner[2]])
        XCTAssertEqual(RouteLine.ahead(on: corner, from: here, hint: 0), [here, corner[1], corner[2]])
        XCTAssertEqual(RouteLine.ahead(on: corner, from: here, hint: 1), [here, corner[1], corner[2]])
        XCTAssertEqual(RouteLine.ahead(on: [], from: here), [here])
    }
    func testDirectionFollowsTheIncomingRoadUntilTheTurn() throws {
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: corner, at: at(51.5012, -0.12))), 0, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: corner, at: corner[1])), 0, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: corner, at: at(51.502, -0.119))), 90, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: corner.reversed(), at: at(51.502, -0.119))), 270, accuracy: 0.1)
    }
    func testRepeatedPointsHaveNoDirectionAndHintsStayInRange() {
        XCTAssertNil(RouteLine.bearing(on: [corner[0], corner[0]], at: corner[0]))
        XCTAssertNil(RouteLine.bearing(on: [corner[0]], at: corner[0]))
        for hint in [-5, 0, 2, 99] { XCTAssertNotNil(RouteLine.bearing(on: corner, at: corner[2], hint: hint)) }
    }
    func testARouteThatReturnsAlongTheSameRoadKeepsItsDirection() throws {
        let outAndBack = [at(51.5, -0.12), at(51.501, -0.12), at(51.502, -0.12), at(51.503, -0.12), at(51.502, -0.12), at(51.501, -0.12), at(51.5, -0.12)]
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: outAndBack, at: at(51.5005, -0.12), hint: 0)), 0, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(RouteLine.bearing(on: outAndBack, at: at(51.5005, -0.12), hint: 5)), 180, accuracy: 0.1)
    }
}
