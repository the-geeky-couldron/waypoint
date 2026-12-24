import Foundation

/// One stretch of a public-transport trip: a walk, or a ride on a numbered line.
public struct TransitLeg: Equatable, Sendable {
    public enum Kind: String, Sendable { case walk, bus, tram, metro, train, ferry, flight, other }
    public let mode: String
    public let line, headsign: String?
    public let from, to: String
    public let departs, arrives: Date
    public let minutes: Int
    public let metres, stops: Int?
    public let liveTimes: Bool

    /// Getting to a stop under your own power, however the planner labels it.
    public var isWalk: Bool { ["WALK", "BIKE", "CAR"].contains(mode) }
    public var kind: Kind {
        switch mode {
        case "WALK": .walk
        case "BUS", "COACH", "TROLLEYBUS", "NIGHT_BUS": .bus
        case "TRAM", "CABLE_CAR", "FUNICULAR": .tram
        case "SUBWAY", "METRO": .metro
        case "RAIL", "HIGHSPEED_RAIL", "LONG_DISTANCE", "REGIONAL_RAIL", "REGIONAL_FAST_RAIL", "SUBURBAN", "NIGHT_RAIL": .train
        case "FERRY": .ferry
        case "AIRPLANE": .flight
        default: .other
        }
    }
}

public struct TransitTrip: Equatable, Sendable {
    public let departs, arrives: Date
    public let minutes, transfers: Int
    public let legs: [TransitLeg]
    public var rides: [TransitLeg] { legs.filter { !$0.isWalk } }

    /// Reads a MOTIS (Transitous) plan. A walk-only answer is kept only when nothing else exists,
    /// so the sheet can say the place is close enough to walk.
    public static func decode(_ data: Data, limit: Int = 4) throws -> [TransitTrip] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ServiceError.invalidResponse }
        let trips = (root["itineraries"] as? [Any] ?? []).prefix(12).compactMap { trip($0 as? [String: Any]) }
        let withRides = trips.filter { !$0.rides.isEmpty }
        return Array((withRides.isEmpty ? trips : withRides).prefix(limit))
    }

    private static func trip(_ json: [String: Any]?) -> TransitTrip? {
        guard let json, let start = time(json["startTime"]), let end = time(json["endTime"]), end >= start else { return nil }
        let legs = (json["legs"] as? [Any] ?? []).prefix(24).compactMap { leg($0 as? [String: Any]) }
        guard !legs.isEmpty else { return nil }
        return TransitTrip(departs: start, arrives: end, minutes: max(1, minutes(from: start, to: end)),
                           transfers: max(0, json["transfers"] as? Int ?? 0), legs: legs)
    }

    private static func leg(_ json: [String: Any]?) -> TransitLeg? {
        guard let json, let departs = time(json["startTime"]), let arrives = time(json["endTime"]) else { return nil }
        let mode = text(json["mode"], limit: 40)?.uppercased() ?? "TRANSIT"
        let distance = (json["distance"] as? Double).flatMap { (0...40_000_000).contains($0) ? Int($0) : nil }
        func stop(_ key: String) -> String? { text((json[key] as? [String: Any])?["name"]) }
        return TransitLeg(mode: mode, line: text(json["routeShortName"], limit: 24) ?? text(json["displayName"], limit: 24),
                          headsign: text(json["headsign"]), from: stop("from") ?? "Start", to: stop("to") ?? "Destination",
                          departs: departs, arrives: arrives, minutes: minutes(from: departs, to: arrives), metres: distance,
                          stops: (json["intermediateStops"] as? [Any]).map { $0.count + 1 }, liveTimes: json["realTime"] as? Bool ?? false)
    }

    private static func minutes(from start: Date, to end: Date) -> Int { Int((max(0, end.timeIntervalSince(start)) / 60).rounded(.up)) }
    private static func text(_ value: Any?, limit: Int = 80) -> String? {
        guard let value = value as? String else { return nil }
        let cleaned = clean(String(value.prefix(limit)))
        return cleaned.isEmpty ? nil : cleaned
    }
    private static func time(_ value: Any?) -> Date? {
        guard let value = value as? String, value.count <= 40 else { return nil }
        let format = ISO8601DateFormatter()
        if let date = format.date(from: value) { return date }
        format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return format.date(from: value)
    }
}
