import Foundation
import XCTest
@testable import WaypointKit

final class RouteOptionsTests: XCTestCase {
    private let start = Coordinate(latitude: 50, longitude: 10), end = Coordinate(latitude: 50, longitude: 10.1)

    /// A route that bows `bend` degrees north between the two ends.
    private func line(_ bend: Double) -> [Coordinate] {
        (0...40).map { Coordinate(latitude: 50 + bend * sin(Double($0) / 40 * .pi), longitude: 10 + 0.1 * Double($0) / 40) }
    }
    private func encode(_ points: [Coordinate]) -> String {
        var last = (0, 0), text = ""
        func add(_ value: Int) {
            var rest = value < 0 ? ~(value << 1) : value << 1
            while rest >= 32 { text.unicodeScalars.append(UnicodeScalar(UInt8((rest & 31) | 32) + 63)); rest >>= 5 }
            text.unicodeScalars.append(UnicodeScalar(UInt8(rest) + 63))
        }
        for point in points {
            let next = (Int((point.latitude * 1e6).rounded()), Int((point.longitude * 1e6).rounded()))
            add(next.0 - last.0); add(next.1 - last.1); last = next
        }
        return text
    }
    private func route(_ bend: Double, _ seconds: Double, road: String = "Example Road") -> [String: Any] {
        func step(_ type: String, _ at: Coordinate, _ metres: Double, _ name: String) -> [String: Any] {
            ["distance": metres, "duration": 1.0, "name": name, "maneuver": ["type": type, "location": [at.longitude, at.latitude]]]
        }
        return ["distance": 7200.0, "duration": seconds, "geometry": encode(line(bend)),
                "legs": [["steps": [step("depart", start, 200, "Side Street"), step("turn", start, 7000, road), step("arrive", end, 0, "")]]]]
    }
    private func answer(_ routes: [[String: Any]]) -> Data { try! JSONSerialization.data(withJSONObject: ["code": "Ok", "routes": routes]) }

    private actor Log { var hosts = [String](); func add(_ host: String) { hosts.append(host) } }
    private func service(osrm: Result<Data, ServiceError>, valhalla: Result<Data, ServiceError>, log: Log = Log()) -> MapService {
        MapService { request, _ in
            let host = request.url?.host ?? ""
            await log.add(host)
            return try (host == "router.project-osrm.org" ? osrm : valhalla).get()
        }
    }

    func testSecondProviderAddsOnlyRoutesThatTakeOtherRoads() async throws {
        let service = service(osrm: .success(answer([route(0, 600)])), valhalla: .success(answer([route(0.0002, 610), route(0.02, 700, road: "Hill Road")])))
        let options = try await service.routeOptions(from: start, to: end, mode: .car)
        XCTAssertEqual(options.map(\.seconds), [600, 700])
        XCTAssertEqual(options.map(\.mainRoad), ["Example Road", "Hill Road"])
    }
    func testChecksWhileDrivingStayWithOneProvider() async throws {
        let log = Log()
        let service = service(osrm: .success(answer([route(0, 600)])), valhalla: .success(answer([route(0.02, 700)])), log: log)
        let options = try await service.routeOptions(from: start, to: end, mode: .car, secondProvider: false)
        XCTAssertEqual(options.count, 1)
        let hosts = await log.hosts
        XCTAssertEqual(hosts, ["router.project-osrm.org"])
    }
    func testLongDetoursAndDamagedAlternativesAreLeftOut() async throws {
        let osrm = answer([route(0, 600), ["geometry": "~"], route(0.03, 1200)])
        let options = try await service(osrm: .success(osrm), valhalla: .failure(.http(429))).routeOptions(from: start, to: end, mode: .car)
        XCTAssertEqual(options.map(\.seconds), [600])
    }
    func testConnectionFailureUsesTheOtherProviderButNoRouteIsFinal() async throws {
        let failure = ServiceError.connection(ConnectionProblem(URLError(.timedOut)))
        let options = try await service(osrm: .failure(failure), valhalla: .success(answer([route(0, 650)]))).routeOptions(from: start, to: end, mode: .car)
        XCTAssertEqual(options.map(\.seconds), [650])
        do {
            _ = try await service(osrm: .success(Data(#"{"code":"NoRoute"}"#.utf8)), valhalla: .success(answer([route(0, 650)]))).routeOptions(from: start, to: end, mode: .car)
            XCTFail("No route is an answer, not a failure to connect")
        } catch {}
    }
    func testSwitchingFollowsThePickedRouteFromHere() throws {
        let picked = try XCTUnwrap(RoutePreparation.options(answer([route(0.02, 700)])).first)
        let fresh = try RoutePreparation.options(answer([route(0, 600), route(0.0205, 690)]))
        XCTAssertEqual(RouteChoice.following(picked, in: fresh, from: end)?.seconds, 690)
        XCTAssertEqual(RouteChoice.following(picked, in: [fresh[0]], from: start), picked)
        XCTAssertNil(RouteChoice.following(picked, in: [fresh[0]], from: end))
        XCTAssertEqual(RouteChoice.whileGuiding(fresh, ahead: line(0), secondsLeft: 500).map(\.seconds), [690])
        XCTAssertEqual(RouteChoice.whileGuiding(fresh, ahead: line(0), secondsLeft: 200), [])
    }
    func testMinutesRoundAwayFromZeroLikeAndroid() {
        XCTAssertEqual(RouteChoice.minutesSlower(661, than: 600), 2)
        XCTAssertEqual(RouteChoice.minutesSlower(539, than: 600), -2)
        XCTAssertEqual(RouteChoice.minutesSlower(600, than: 600), 0)
    }
}
