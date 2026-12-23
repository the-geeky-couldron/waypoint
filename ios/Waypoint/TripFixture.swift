#if DEBUG
import Foundation
import WaypointKit

/// A short made-up trip for simulator tests, so they do not depend on public map services.
/// Every route goes due north or south first, then turns east or west onto Example Road.
enum TripFixture {
    static let destination = Place(id: "trip-fixture", name: "Example destination", address: "Public demonstration",
                                   coordinate: Coordinate(latitude: 51.502, longitude: -0.118))

    static func load(_ request: URLRequest, limit: Int) async throws -> Data {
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
#endif
