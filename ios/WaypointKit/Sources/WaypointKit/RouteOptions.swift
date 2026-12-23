import Foundation

/// A route ready for guidance, with what the route chips and map labels need.
public struct RouteOption: Equatable, Sendable {
    public let data: Data
    public let points: [Coordinate]
    public let metres, seconds: Double
    /// The road covering the most distance, for "via" labels.
    public let mainRoad: String?

    init(data: Data) throws {
        guard let route = try JSONSerialization.jsonObject(with: data) as? [String: Any], let geometry = route["geometry"] as? String,
              let metres = route["distance"] as? Double, let seconds = route["duration"] as? Double else { throw ServiceError.invalidResponse }
        self.data = data
        self.metres = metres
        self.seconds = seconds
        points = try RoutePreparation.decodePolyline6(geometry)
        let steps = (route["legs"] as? [[String: Any]] ?? []).flatMap { $0["steps"] as? [[String: Any]] ?? [] }
        mainRoad = steps.compactMap { step -> (String, Double)? in
            let road = clean(step["name"] as? String ?? "")
            return road.isEmpty ? nil : (road, step["distance"] as? Double ?? 0)
        }.max { $0.1 < $1.1 }?.0
    }
}

/// Android's rules for which routes are worth offering.
public enum RouteChoice {
    public static let limit = 3
    /// Time between background checks for another way while guiding, and the distance left below which they stop.
    public static let refreshDelay: TimeInterval = 25
    public static let minimumRemaining = 1500.0

    /// The share of sample points along `other` lying within `tolerance` metres of a vertex of `route`.
    public static func overlap(_ route: [Coordinate], _ other: [Coordinate], tolerance: Double = 120) -> Double {
        guard !route.isEmpty, !other.isEmpty else { return 0 }
        let samples = 24
        let near = (0..<samples).filter { sample in
            let point = other[sample * (other.count - 1) / (samples - 1)]
            return route.contains { $0.distance(to: point) <= tolerance }
        }
        return Double(near.count) / Double(samples)
    }
    public static func sameWay(_ route: [Coordinate], _ other: [Coordinate]) -> Bool { overlap(route, other) >= 0.85 }

    /// A way that takes far longer than the best one is a detour, not a choice. The provider's first route always stays.
    static func worthOffering(_ options: [RouteOption]) -> [RouteOption] {
        guard let best = options.map(\.seconds).min() else { return [] }
        return options.enumerated().filter { $0.offset == 0 || $0.element.seconds <= best * 1.6 }.map(\.element)
    }
    /// Other ways from here while guiding, compared with the time left on the current route.
    public static func whileGuiding(_ options: [RouteOption], ahead: [Coordinate], secondsLeft: Double) -> [RouteOption] {
        Array(options.filter { !sameWay(ahead, $0.points) && $0.seconds <= secondsLeft * 1.6 + 300 }.prefix(2))
    }
    /// The fresh route that best follows a picked one, so guidance starts at the traveller and not behind them.
    public static func following(_ picked: RouteOption, in fresh: [RouteOption], from position: Coordinate) -> RouteOption? {
        if let best = fresh.max(by: { overlap(picked.points, $0.points) < overlap(picked.points, $1.points) }),
           overlap(picked.points, best.points) >= 0.6 { return best }
        return picked.points.first.map { $0.distance(to: position) <= 150 } == true ? picked : nil
    }

    /// Whole minutes slower (or, if negative, faster) than the chosen route, rounded away from zero.
    public static func minutesSlower(_ seconds: Double, than base: Double) -> Int {
        let gap = (seconds - base) / 60
        return Int(gap >= 0 ? gap.rounded(.up) : gap.rounded(.down))
    }
}
