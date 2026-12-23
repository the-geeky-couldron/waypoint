import Foundation
import XCTest
@testable import WaypointKit

final class SpeedLimitTests: XCTestCase {
    private let point = Coordinate(latitude: 28.4950, longitude: 77.0890)

    func testReadsKilometresAndMilesAndIgnoresValuesWithoutANumber() {
        for (tag, expected) in [("50", 50), (" 60 km/h ", 60), ("30 mph", 48), ("50mph", 80), ("5", 5)] {
            XCTAssertEqual(SpeedLimit.kilometresPerHour(tag), expected, tag)
        }
        for tag in [nil, "", "none", "signals", "walk", "IN:urban", "50;70", "0", "500", "٥٠", "50 knots", "1000"] {
            XCTAssertNil(SpeedLimit.kilometresPerHour(tag), tag ?? "nil")
        }
    }

    func testDisplaysInTheChosenUnit() {
        XCTAssertEqual(SpeedLimit.display(50, imperial: false), 50)
        XCTAssertEqual(SpeedLimit.display(48, imperial: true), 30)
        XCTAssertEqual(SpeedLimit.display(113, imperial: true), 70)
    }

    func testChoosesTheNearestReadableRoadAndNothingFarAway() throws {
        func way(_ limit: String, _ latitude: Double) -> [String: Any] {
            ["tags": ["maxspeed": limit], "geometry": [["lat": latitude, "lon": 77.0889], ["lat": latitude, "lon": 77.0891]]]
        }
        func nearest(_ ways: [[String: Any]]) throws -> Int? {
            try SpeedLimit.nearest(in: JSONSerialization.data(withJSONObject: ["elements": ways]), to: point)
        }
        XCTAssertEqual(try nearest([way("30", 28.4951), way("80", 28.4950), way("signals", 28.4950)]), 80)
        XCTAssertNil(try nearest([way("50", 28.5)]))
        XCTAssertNil(try nearest([]))
        XCTAssertThrowsError(try SpeedLimit.nearest(in: Data("busy".utf8), to: point))
    }

    func testWarnsOnceAndStaysQuietUntilBackAtTheLimit() {
        var monitor = SpeedLimitMonitor()
        monitor.found(50, at: point)
        XCTAssertFalse(monitor.update(metresPerSecond: 14.2, at: 1))
        XCTAssertFalse(monitor.isOver)
        XCTAssertTrue(monitor.update(metresPerSecond: 15, at: 2))
        XCTAssertFalse(monitor.update(metresPerSecond: 15, at: 3))
        XCTAssertFalse(monitor.update(metresPerSecond: 14.2, at: 4))
        XCTAssertTrue(monitor.isOver, "A speed just above the limit must not flicker")
        XCTAssertFalse(monitor.update(metresPerSecond: 13.6, at: 5))
        XCTAssertFalse(monitor.isOver)
        XCTAssertFalse(monitor.update(metresPerSecond: 16, at: 20), "Spoken alerts are spaced a minute apart")
        XCTAssertTrue(monitor.isOver)
        _ = monitor.update(metresPerSecond: 10, at: 30)
        XCTAssertTrue(monitor.update(metresPerSecond: 16, at: 70))
        monitor.found(nil, at: point)
        XCTAssertFalse(monitor.isOver)
        XCTAssertFalse(monitor.update(metresPerSecond: 40, at: 200))
    }

    func testLookupsAreSpacedByTimeAndDistance() {
        var monitor = SpeedLimitMonitor()
        let farther = Coordinate(latitude: point.latitude + 0.001, longitude: point.longitude)
        XCTAssertTrue(monitor.shouldLookUp(from: point, at: 0))
        XCTAssertFalse(monitor.shouldLookUp(from: farther, at: 7))
        XCTAssertFalse(monitor.shouldLookUp(from: point, at: 44))
        XCTAssertTrue(monitor.shouldLookUp(from: farther, at: 44))
        XCTAssertFalse(monitor.shouldLookUp(from: farther, at: 60))
        XCTAssertTrue(monitor.shouldLookUp(from: farther, at: 89))
    }

    func testAFailedLookupKeepsTheSignOnlyNearby() {
        var monitor = SpeedLimitMonitor()
        monitor.found(50, at: point)
        monitor.lookupFailed(at: Coordinate(latitude: point.latitude + 0.002, longitude: point.longitude))
        XCTAssertEqual(monitor.limit, 50)
        monitor.lookupFailed(at: Coordinate(latitude: point.latitude + 0.004, longitude: point.longitude))
        XCTAssertNil(monitor.limit)
    }

    func testRequestSendsOnlyThePositionInAPostBody() throws {
        let request = try MapService.speedLimitRequest(at: point)
        XCTAssertEqual(request.url?.absoluteString, "https://overpass-api.de/api/interpreter")
        XCTAssertEqual(request.httpMethod, "POST")
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        XCTAssertEqual(body.removingPercentEncoding, "data=[out:json][timeout:8];way(around:25,28.49500,77.08900)[highway][maxspeed];out tags geom 8;")
        XCTAssertFalse(body.dropFirst(5).contains { "&=+;[]".contains($0) })
        XCTAssertThrowsError(try MapService.speedLimitRequest(at: Coordinate(latitude: .nan, longitude: 0)))
    }
}
