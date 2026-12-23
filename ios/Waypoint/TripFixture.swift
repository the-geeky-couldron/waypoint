#if DEBUG
import Foundation
import WaypointKit

/// A short made-up trip for simulator tests, so they do not depend on public map services.
/// Every route goes due north or south first, then turns east or west onto Example Road.
enum TripFixture {
    static let destination = Place(id: "trip-fixture", name: "Example destination", address: "Public demonstration",
                                   coordinate: Coordinate(latitude: 51.502, longitude: -0.118))

    static var active: Bool { ["-waypoint-trip-fixture", "-waypoint-nearby-fixture"].contains { ProcessInfo.processInfo.arguments.contains($0) } }

    /// Six invented places in the archive format the app reads, the same file as in NearbyPlacesTests.
    private static let places = Data(base64Encoded:
        "UE1UaWxlcwN/AAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAJgAAAAAAAAAJwAAAAAAAAC/AAAAAAAAALkCAAAAAAAAAwAAAAAAAAADAAAAAAAAAAMAAAAAAAAAAQICAQ4OAAAAAAAAAAAAAA" +
        "AAAAAAAAAAAAAAAAAAAB+LCAAAAAAAAv9jZGBQZwQAXlyAVgUAAAAfiwgAAAAAAAL/Yz769Z2tHAcjI+NCxh7mHkZGBgYAGmK/rxMAAAAfiwgAAAAAAAL/k+KpYOJiLcpPTCnWaFCQamAEctkKchKT" +
        "U4uFRIW4GBgYGZmYmJlZWCQYlVg531n2WUkxZaZIseQl5qZKsaYX5ZcWSLEm5yQWF0ux5RdlpmfmKTFzMaYqiXAJ+ZYWH16ZqpDyqGGma0VqbkFOqhInF3tyaU5JaVGqEgcXW25pcWpprhIXF0d+WW" +
        "oRSBToBADsZFhVkQAAAB+LCAAAAAAAAv9FUb1u1EAQ9r/PkwvJ7R0HbOWsiIiEEvmiFIgKCSEooCHiATbe8Z2Fb8faXYuUFHmOPEQqnoYiT4CoKbAdHUwxo/l+NDMaPr0OIDYklT35nvOfYd8mbSNL" +
        "tOyILT3P94MgDKMojpMkTSeTLAN46os4+33044Q9YVNvz5/2kv3sERyMxN3x7XM2ZxPv0J8FLGQjeLP6xUdw7i+Cx+FyBO/Fnxc8qBWPtNwij9eGupbHZSOt5ZFUyvCwoZLH7YY08vQbXtna9cINdc" +
        "byhEy9rjWH1tC21qhLFCH4Uixh8e5abtsG87dUVYj5B+osigSiikgNtZQVCgaHq3ynvHQG0YkJJB9JK9ID+/LiIj8v8qKPMYl92MMH/RmZtZjD7BOdXnZ58ep1UZyuhixiCMluRfbMe4g3w1JXYgFs" +
        "N+ozWic7I7UTUwDzv+ut0rX/rGK0lmIGBzvre2kUajuc0ErzdeDVsOkXbck4VLtzRAapwkp2jRMpxOQ2aPoH/wXGa6m67wEAAB+LCAAAAAAAAv+T4qlg4mItyk9MKdZoUJDKAfLYCnISk1OLhYSFOB" +
        "gYGBmZmJiZJRiVWDk/KN0Ql2LKTJFiyUvMTZViTS/KLy2QYk3OSSwuVmLmYkxTEucSda1IzC3ISVXwSCxKyi8tUvDIL0nNUeLkYs/JT0nPzEtXYudizQCJAW0DAAm3GnR8AAAA")!
    private static func archive(_ request: URLRequest) throws -> Data {
        guard let range = request.value(forHTTPHeaderField: "Range") else {
            let url = "https://github.com/PimpinPumpkin/Vela/releases/download/places-overlays/example.pmtiles"
            return try JSONSerialization.data(withJSONObject: ["regions": [["bbox": [40, -10, 60, 10], "url": url] as [String: Any]]])
        }
        let ends = range.dropFirst(6).split(separator: "-").compactMap { Int($0) }
        guard ends.count == 2, ends[0] < places.count else { throw ServiceError.http(416) }
        return places.subdata(in: ends[0]..<min(ends[1] + 1, places.count))
    }

    static func load(_ request: URLRequest, limit: Int) async throws -> Data {
        guard !MapFixture.offline else { throw ServiceError.connection(ConnectionProblem(URLError(.notConnectedToInternet))) }
        guard let url = request.url else { throw ServiceError.invalidResponse }
        switch url.host {
        case "router.project-osrm.org":
            let numbers = url.lastPathComponent.split(whereSeparator: { ",;".contains($0) }).compactMap { Double($0) }
            guard numbers.count == 4 else { throw ServiceError.invalidResponse }
            return try route(from: Coordinate(latitude: numbers[1], longitude: numbers[0]), to: Coordinate(latitude: numbers[3], longitude: numbers[2]),
                             alternative: url.query?.contains("alternatives") == true)
        case "api.transitous.org":
            let ride: [String: Any] = ["mode": "BUS", "routeShortName": "12", "headsign": "Example Square", "startTime": "2026-12-23T08:05:00Z", "endTime": "2026-12-23T08:15:00Z",
                                       "from": ["name": "Example Stop"], "to": ["name": "Example Road"], "intermediateStops": [Any](), "realTime": true]
            return try JSONSerialization.data(withJSONObject: ["itineraries": [["startTime": "2026-12-23T08:00:00Z", "endTime": "2026-12-23T08:15:00Z", "transfers": 0, "legs": [ride]] as [String: Any]]])
        case "github.com": return try archive(request)
        case "photon.komoot.io": return Data(#"{"features":[]}"#.utf8)
        case "overpass-api.de":
            let road = [["lat": 51.4950, "lon": -0.12], ["lat": 51.5100, "lon": -0.12]]
            return try JSONSerialization.data(withJSONObject: ["elements": [["tags": ["maxspeed": "30"], "geometry": road]]])
        default: throw ServiceError.http(503)
        }
    }

    static func route(from start: Coordinate, to end: Coordinate, alternative: Bool = false) throws -> Data {
        let corner = Coordinate(latitude: end.latitude, longitude: start.longitude)
        let otherCorner = Coordinate(latitude: start.latitude, longitude: end.longitude)
        let north = end.latitude >= start.latitude, east = end.longitude >= start.longitude
        func step(_ type: String, _ modifier: String, _ name: String, _ line: [Coordinate]) -> [String: Any] {
            let distance = line[0].distance(to: line[line.count - 1])
            return ["distance": distance, "duration": distance / 10, "geometry": encode(line), "name": name, "mode": "driving", "driving_side": "left",
                    "intersections": [Any](), "maneuver": ["type": type, "modifier": modifier, "location": [line[0].longitude, line[0].latitude],
                                                         "bearing_before": 0, "bearing_after": 0] as [String: Any]]
        }
        let steps = [step("depart", "straight", "Example Avenue", [start, corner]),
                     step("turn", north == east ? "right" : "left", "Example Road", [corner, end]),
                     step("arrive", "straight", "Example Road", [end, end])]
        let otherSteps = [step("depart", "straight", "Sample Street", [start, otherCorner]), step("turn", north == east ? "left" : "right", "Sample Lane", [otherCorner, end]),
                          step("arrive", "straight", "Sample Lane", [end, end])]
        func answer(_ line: [Coordinate], _ steps: [[String: Any]], pace: Double) -> [String: Any] {
            let distance = line[0].distance(to: line[1]) + line[1].distance(to: line[2])
            return ["distance": distance, "duration": distance / pace, "geometry": encode(line),
                    "legs": [["distance": distance, "duration": distance / pace, "steps": steps] as [String: Any]]]
        }
        let routes = [answer([start, corner, end], steps, pace: 10)] + (alternative ? [answer([start, otherCorner, end], otherSteps, pace: 8)] : [])
        return try JSONSerialization.data(withJSONObject: ["code": "Ok", "routes": routes])
    }

    static func encode(_ line: [Coordinate]) -> String {
        var last = (0, 0), text = ""
        func append(_ value: Int) {
            var rest = value < 0 ? ~(value << 1) : value << 1
            while rest >= 32 { text.unicodeScalars.append(UnicodeScalar(UInt8((rest & 31) | 32) + 63)); rest >>= 5 }
            text.unicodeScalars.append(UnicodeScalar(UInt8(rest) + 63))
        }
        for point in line {
            let next = (Int((point.latitude * 1_000_000).rounded()), Int((point.longitude * 1_000_000).rounded()))
            append(next.0 - last.0); append(next.1 - last.1)
            last = next
        }
        return text
    }
}

/// A tiny made-up map for simulator tests: every tile holds the same triangle of water.
final class MapFixture: URLProtocol {
    static let active = ProcessInfo.processInfo.arguments.contains("-waypoint-map-fixture")
    static let offline = ProcessInfo.processInfo.arguments.contains("-waypoint-no-connection")
    private static let tile = Data(base64Encoded: "GjJ4AgoFd2F0ZXISFBICAAAYAyIMCQAAEoBAAP8/gEAPGgVjbGFzcyIHCgVvY2VhbiiAIA==")!

    override class func canInit(with request: URLRequest) -> Bool { active && ["http", "https"].contains(request.url?.scheme) }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        guard let url = request.url, !Self.offline else { client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet)); return }
        let source = #"{"tilejson":"3.0.0","minzoom":0,"maxzoom":14,"tiles":["https://tiles.openfreemap.org/planet/fixture/{z}/{x}/{y}.pbf"]}"#
        let style = #"{"version":8,"sources":{"openmaptiles":{"type":"vector","url":"https://tiles.openfreemap.org/planet"}},"layers":[{"id":"water","type":"fill","source":"openmaptiles","source-layer":"water"}]}"#
        let answer: Data?
        switch (url.host, url.path) {
        case ("tiles.openfreemap.org", "/planet"): answer = Data(source.utf8)
        case ("tiles.openfreemap.org", "/styles/liberty"): answer = Data(style.utf8)
        case ("tiles.openfreemap.org", let path) where path.hasSuffix(".pbf") && path.hasPrefix("/planet/"): answer = Self.tile
        default: answer = nil
        }
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: url, statusCode: answer == nil ? 404 : 200, httpVersion: "HTTP/1.1", headerFields: ["Cache-Control": "max-age=86400"])!, cacheStoragePolicy: .notAllowed)
        if let answer { client?.urlProtocol(self, didLoad: answer) }
        client?.urlProtocolDidFinishLoading(self)
    }
}
#endif
