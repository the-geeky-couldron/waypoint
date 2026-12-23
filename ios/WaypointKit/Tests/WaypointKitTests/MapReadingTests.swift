import XCTest
@testable import WaypointKit

final class MapReadingTests: XCTestCase {
    func testScaleUsesTheLargestRoundDistanceThatFits() throws {
        let near = try XCTUnwrap(MapScale(available: 950, imperial: false)), far = try XCTUnwrap(MapScale(available: 1200, imperial: false))
        XCTAssertEqual(near.label, "500 m"); XCTAssertEqual(near.metres, 500, accuracy: 0.001); XCTAssertEqual(near.fraction, 500 / 950, accuracy: 0.001)
        XCTAssertEqual(far.label, "1 km"); XCTAssertEqual(far.metres, 1000, accuracy: 0.001)
        XCTAssertEqual(MapScale(available: 300 * 0.3048, imperial: true)?.label, "200 ft")
        XCTAssertEqual(MapScale(available: 3 * 1609.344, imperial: true)?.label, "2 mi")
        XCTAssertEqual(MapScale(available: 7_000_000, imperial: false)?.label, "5000 km")
        XCTAssertEqual(MapScale(available: 0.3, imperial: false)?.label, "0.2 m")
        for value in [0, -1, .nan, .infinity] { XCTAssertNil(MapScale(available: value, imperial: false)) }
    }

    func testPositionMovesOnlyToACloseRoad() throws {
        let road = [Coordinate(latitude: 51.5, longitude: -0.101), Coordinate(latitude: 51.5, longitude: -0.099)]
        let position = Coordinate(latitude: 51.500045, longitude: -0.1)
        let snapped = try XCTUnwrap(RoadSnap.nearest(to: position, roads: [road], heading: nil, limit: 6))
        XCTAssertEqual(snapped.latitude, 51.5, accuracy: 1e-9); XCTAssertEqual(snapped.longitude, -0.1, accuracy: 1e-9)
        XCTAssertNil(RoadSnap.nearest(to: position, roads: [road], heading: nil, limit: 3))
        XCTAssertNil(RoadSnap.nearest(to: position, roads: [[], [position], [position, position]], heading: nil, limit: 6))
        XCTAssertEqual([-1, 5, 8, 100, .nan].map(RoadSnap.limit), [4, 4, 5.6, 7, 4])
    }
    func testTheRoadBeingDrivenWinsAtAJunction() throws {
        let eastWest = [Coordinate(latitude: 0.00001, longitude: -0.001), Coordinate(latitude: 0.00001, longitude: 0.001)]
        let northSouth = [Coordinate(latitude: 0.001, longitude: 0), Coordinate(latitude: -0.001, longitude: 0)]
        let position = Coordinate(latitude: 0.00002, longitude: 0.00004)
        XCTAssertEqual(try XCTUnwrap(RoadSnap.nearest(to: position, roads: [eastWest, northSouth], heading: nil, limit: 8)).latitude, 0.00001, accuracy: 1e-10)
        let snapped = try XCTUnwrap(RoadSnap.nearest(to: position, roads: [eastWest, northSouth], heading: 0, limit: 8))
        XCTAssertEqual(snapped.longitude, 0, accuracy: 1e-10); XCTAssertEqual(snapped.latitude, position.latitude, accuracy: 1e-10)
    }
    func testRoadsAcrossTheDateLineWork() throws {
        let road = [Coordinate(latitude: 0, longitude: 179.999), Coordinate(latitude: 0, longitude: -179.999)]
        let snapped = try XCTUnwrap(RoadSnap.nearest(to: Coordinate(latitude: 0.00002, longitude: -179.9999), roads: [road], heading: 90, limit: 5))
        XCTAssertTrue(snapped.isValid); XCTAssertEqual(snapped.longitude, -179.9999, accuracy: 1e-9)
    }

    private let start = Coordinate(latitude: 51.5, longitude: -0.1)
    private func east(_ metres: Double) -> Coordinate { Coordinate(latitude: 51.5, longitude: -0.1 + metres / (111_320 * cos(51.5 * .pi / 180))) }
    func testDriftDoesNotMoveSomeoneWhoHasStopped() {
        var steady = SteadyPosition()
        XCTAssertEqual(steady.update(start, walking: false, speed: 0, accuracy: 8), start)
        for metres in [2.0, -3, 5, -5.5] { XCTAssertEqual(steady.update(east(metres), walking: false, speed: -1, accuracy: 8), start) }
    }
    func testASecondReadingConfirmsAMoveWithoutSpeed() {
        var steady = SteadyPosition()
        _ = steady.update(start, walking: false, speed: 0, accuracy: 3)
        XCTAssertEqual(steady.update(east(12), walking: false, speed: -1, accuracy: 3), start)
        XCTAssertEqual(steady.update(east(13), walking: false, speed: -1, accuracy: 3), east(13))
    }
    func testRealMovementIsShownAtOnce() {
        var steady = SteadyPosition()
        _ = steady.update(start, walking: false, speed: 0, accuracy: 8)
        XCTAssertEqual(steady.update(east(1), walking: false, speed: 1, accuracy: 8), east(1))
        XCTAssertEqual(steady.update(east(2), walking: false, speed: 0.3, accuracy: 8), east(1))
        XCTAssertEqual(steady.update(east(2), walking: true, speed: 0.3, accuracy: 8), east(2))
    }
}
