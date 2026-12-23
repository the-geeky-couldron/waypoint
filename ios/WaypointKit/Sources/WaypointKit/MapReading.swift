import Foundation

/// A round distance for the map's scale bar.
public struct MapScale: Equatable, Sendable {
    public let metres: Double
    public let label: String
    /// How much of the bar's full width this distance takes.
    public let fraction: Double

    /// The largest 1, 2 or 5 step that fits in `available` metres.
    public init?(available: Double, imperial: Bool) {
        guard available.isFinite, available > 0 else { return nil }
        let mile = 1609.344
        let (size, unit): (Double, String) = imperial ? (available >= mile ? (mile, "mi") : (0.3048, "ft")) : (available >= 1000 ? (1000, "km") : (1, "m"))
        let units = available / size, power = pow(10, floor(log10(units))), leading = units / power
        let step = (leading >= 5 ? 5 : leading >= 2 ? 2 : 1) * power
        metres = step * size
        label = (step >= 1 ? String(Int(step)) : String(format: "%g", locale: Locale(identifier: "en_US_POSIX"), step)) + " " + unit
        fraction = min(1, metres / available)
    }
}

/// Moves the drawn position onto the road beside it. Guidance keeps using the measured position.
public enum RoadSnap {
    /// A little more room when GPS is less sure, but never enough to jump to the next street.
    public static func limit(accuracy: Double) -> Double { max(4, accuracy.isFinite && accuracy > 0 ? min(accuracy * 0.7, 7) : 0) }

    /// The nearest point on a road within `limit` metres. Roads that cross the direction of travel are left out.
    public static func nearest(to position: Coordinate, roads: [[Coordinate]], heading: Double?, limit: Double, maximumTurn: Double = 55) -> Coordinate? {
        guard position.isValid, limit.isFinite, limit > 0 else { return nil }
        let north = 111_320.0, east = north * max(cos(position.latitude * .pi / 180), 1e-4)
        func offset(_ point: Coordinate) -> (x: Double, y: Double) {
            (turn(from: position.longitude, to: point.longitude) * east, (point.latitude - position.latitude) * north)
        }
        var best: (gap: Double, point: Coordinate)?
        for road in roads {
            for (start, end) in zip(road, road.dropFirst()) where start.isValid && end.isValid {
                let a = offset(start), b = offset(end), dx = b.x - a.x, dy = b.y - a.y, length = dx * dx + dy * dy
                guard length >= 0.04 else { continue }
                if let heading, heading.isFinite {
                    // A road can be driven both ways.
                    let difference = abs(turn(from: heading, to: start.bearing(to: end)))
                    guard min(difference, 180 - difference) <= maximumTurn else { continue }
                }
                let along = max(0, min(1, -(a.x * dx + a.y * dy) / length)), gap = hypot(a.x + dx * along, a.y + dy * along)
                guard gap < best?.gap ?? .infinity else { continue }
                best = (gap, Coordinate(latitude: start.latitude + (end.latitude - start.latitude) * along,
                                        longitude: turn(from: 0, to: start.longitude + turn(from: start.longitude, to: end.longitude) * along)))
            }
        }
        return best.flatMap { $0.gap <= limit ? $0.point : nil }
    }
    /// The shorter way round between two angles, from -180 to 180.
    private static func turn(from start: Double, to end: Double) -> Double { (end - start).remainder(dividingBy: 360) }
}

/// Holds the drawn position still while GPS drifts around someone who has stopped.
public struct SteadyPosition: Sendable {
    private var stable: Coordinate?
    private var candidate: Coordinate?
    public init() {}

    /// Call once for every new reading. Speed and accuracy may be negative when unknown.
    public mutating func update(_ point: Coordinate, walking: Bool, speed: Double, accuracy: Double) -> Coordinate {
        guard let anchor = stable, !(speed.isFinite && speed >= (walking ? 0.25 : 0.8)) else { return settle(point) }
        let accuracy = accuracy.isFinite ? max(0, accuracy) : 0
        if anchor.distance(to: point) <= max(4, min(accuracy * 0.75, 9)) { candidate = nil; return anchor }
        // Without a speed, a second reading in the same place shows that the move is real.
        if let candidate, candidate.distance(to: point) <= min(max(accuracy * 0.6, 3), 7) { return settle(point) }
        candidate = point
        return anchor
    }
    private mutating func settle(_ point: Coordinate) -> Coordinate { stable = point; candidate = nil; return point }
}
