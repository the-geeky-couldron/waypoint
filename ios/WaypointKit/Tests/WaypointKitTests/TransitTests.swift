import Foundation
import XCTest
@testable import WaypointKit

final class TransitTests: XCTestCase {
    private func leg(_ mode: String, _ start: String, _ end: String, _ extra: [String: Any] = [:]) -> [String: Any] {
        ["mode": mode, "startTime": start, "endTime": end, "from": ["name": "A"], "to": ["name": "B"]].merging(extra) { $1 }
    }
    private func plan(_ trips: [[String: Any]]) throws -> Data { try JSONSerialization.data(withJSONObject: ["itineraries": trips]) }
    private let start = "2026-12-23T08:00:00Z", middle = "2026-12-23T08:05:30Z", end = "2026-12-23T08:20:00Z"

    func testReadsRidesWalksAndStops() throws {
        let ride = leg("bus", middle, end, ["routeShortName": "12", "headsign": "Centre\nSquare", "realTime": true, "intermediateStops": [[:], [:]]])
        let trips = try TransitTrip.decode(plan([["startTime": start, "endTime": end, "transfers": 1, "legs": [leg("WALK", start, middle, ["distance": 410.7]), ride]]]))
        let trip = try XCTUnwrap(trips.first)
        XCTAssertEqual(trip.minutes, 20)
        XCTAssertEqual(trip.transfers, 1)
        XCTAssertEqual(trip.legs[0].minutes, 6)
        XCTAssertEqual(trip.legs[0].metres, 410)
        XCTAssertTrue(trip.legs[0].isWalk)
        XCTAssertEqual(trip.rides.map(\.kind), [.bus])
        XCTAssertEqual(trip.rides[0].line, "12")
        XCTAssertEqual(trip.rides[0].stops, 3)
        XCTAssertTrue(trip.rides[0].liveTimes)
        XCTAssertFalse(try XCTUnwrap(trip.rides[0].headsign).contains("\n"))
    }
    func testWalkOnlyAnswerIsKeptOnlyWhenNothingRides() throws {
        let walk: [String: Any] = ["startTime": start, "endTime": end, "legs": [leg("WALK", start, end)]]
        let ride: [String: Any] = ["startTime": start, "endTime": end, "legs": [leg("TRAM", start, end)]]
        XCTAssertEqual(try TransitTrip.decode(plan([walk])).count, 1)
        XCTAssertEqual(try TransitTrip.decode(plan([walk, ride])).map { $0.rides.count }, [1])
        XCTAssertEqual(try TransitTrip.decode(plan(Array(repeating: ride, count: 9))).count, 4)
    }
    func testSkipsDamagedTripsAndRejectsOtherAnswers() throws {
        let backwards: [String: Any] = ["startTime": end, "endTime": start, "legs": [leg("BUS", start, end)]]
        XCTAssertEqual(try TransitTrip.decode(plan([backwards, ["startTime": start, "endTime": end], [:]])), [])
        XCTAssertEqual(try TransitTrip.decode(Data("{}".utf8)), [])
        XCTAssertThrowsError(try TransitTrip.decode(Data("<html>".utf8)))
    }
    func testRequestSendsOnlyTheTwoPlaces() throws {
        let url = try MapService.transitURL(from: Coordinate(latitude: 51.5, longitude: -0.12), to: Coordinate(latitude: 51.51, longitude: -0.1))
        XCTAssertEqual(url.host, "api.transitous.org")
        XCTAssertEqual(url.query, "fromPlace=51.5,-0.12&toPlace=51.51,-0.1&numItineraries=4&transitModes=TRANSIT")
        XCTAssertThrowsError(try MapService.transitURL(from: Coordinate(latitude: 91, longitude: 0), to: Coordinate(latitude: 0, longitude: 0)))
    }
}
