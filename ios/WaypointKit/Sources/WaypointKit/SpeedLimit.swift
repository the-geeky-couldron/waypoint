import Foundation

public enum SpeedLimit {
    private static let milesToKilometres = 1.609344

    /// Reads an OpenStreetMap `maxspeed` value as km/h, or nil when it carries no plain number.
    public static func kilometresPerHour(_ tag: String?) -> Int? {
        guard let text = tag?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), text.count <= 16 else { return nil }
        let digits = text.prefix { $0.isASCII && $0.isNumber }
        guard (1...3).contains(digits.count), let value = Int(digits), (5...200).contains(value) else { return nil }
        let limit: Int
        switch text.dropFirst(digits.count).trimmingCharacters(in: .whitespaces) {
        case "", "km/h", "kmh", "kph": limit = value
        case "mph": limit = Int((Double(value) * milesToKilometres).rounded())
        default: return nil
        }
        return (5...200).contains(limit) ? limit : nil
    }

    /// The limit in the driver's chosen unit. Signs in miles use steps of five.
    public static func display(_ limit: Int, imperial: Bool) -> Int {
        imperial ? Int((Double(limit) / milesToKilometres / 5).rounded()) * 5 : limit
    }

    /// The nearest road with a readable limit in an Overpass `out tags geom` response.
    public static func nearest(in data: Data, to point: Coordinate, within metres: Double = 30) throws -> Int? {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ServiceError.invalidResponse }
        var best: (gap: Double, limit: Int)?
        for way in (root["elements"] as? [[String: Any]] ?? []).prefix(20) {
            guard let limit = kilometresPerHour((way["tags"] as? [String: Any])?["maxspeed"] as? String) else { continue }
            let line = (way["geometry"] as? [[String: Any]] ?? []).prefix(2000).compactMap { node -> Coordinate? in
                guard let latitude = node["lat"] as? Double, let longitude = node["lon"] as? Double else { return nil }
                let coordinate = Coordinate(latitude: latitude, longitude: longitude)
                return coordinate.isValid ? coordinate : nil
            }
            let gap = distance(from: point, to: line)
            if gap <= metres, gap < best?.gap ?? .infinity { best = (gap, limit) }
        }
        return best?.limit
    }

    static func distance(from point: Coordinate, to line: [Coordinate]) -> Double {
        guard let first = line.first else { return .infinity }
        guard line.count > 1 else { return point.distance(to: first) }
        let perLatitude = 111_320.0, perLongitude = perLatitude * cos(point.latitude * .pi / 180)
        let points = line.map { (x: ($0.longitude - point.longitude) * perLongitude, y: ($0.latitude - point.latitude) * perLatitude) }
        return zip(points, points.dropFirst()).reduce(Double.infinity) { best, pair in
            let dx = pair.1.x - pair.0.x, dy = pair.1.y - pair.0.y, length = dx * dx + dy * dy
            let along = length == 0 ? 0 : min(1, max(0, (-pair.0.x * dx - pair.0.y * dy) / length))
            return min(best, hypot(pair.0.x + along * dx, pair.0.y + along * dy))
        }
    }
}

/// Keeps the posted limit near the driver and decides when to warn. Lookups never block guidance.
public struct SpeedLimitMonitor: Sendable {
    public private(set) var limit: Int?
    public private(set) var isOver = false
    private var askedAt: TimeInterval?
    private var askedFrom: Coordinate?
    private var knownAt: Coordinate?
    private var lastAlert: TimeInterval?
    private let tolerance = 3.0
    private let alertGap = 60.0

    public init() {}

    /// Whether a new lookup is due: after 60 m and 8 seconds, or after 45 seconds.
    public mutating func shouldLookUp(from point: Coordinate, at now: TimeInterval) -> Bool {
        if let askedAt, let askedFrom {
            let waited = now - askedAt
            guard waited >= 45 || (waited >= 8 && askedFrom.distance(to: point) >= 60) else { return false }
        }
        askedAt = now
        askedFrom = point
        return true
    }

    public mutating func found(_ limit: Int?, at point: Coordinate) {
        self.limit = limit
        knownAt = limit == nil ? nil : point
        if limit == nil { isOver = false }
    }

    /// A failed lookup keeps the last sign for a short stretch only, because the road may have changed.
    public mutating func lookupFailed(at point: Coordinate) {
        if knownAt.map({ $0.distance(to: point) > 300 }) ?? true { found(nil, at: point) }
    }

    /// Returns true once when a spoken alert is due. The warning stays until the speed is back at the limit.
    public mutating func update(metresPerSecond: Double, at now: TimeInterval) -> Bool {
        guard let limit else { isOver = false; return false }
        let speed = max(0, metresPerSecond.isFinite ? metresPerSecond : 0) * 3.6
        let wasOver = isOver
        isOver = speed > Double(limit) + (wasOver ? 0 : tolerance)
        guard isOver, !wasOver, lastAlert.map({ now - $0 >= alertGap }) ?? true else { return false }
        lastAlert = now
        return true
    }
}
