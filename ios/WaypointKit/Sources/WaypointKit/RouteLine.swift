import Foundation

/// Where a traveller is along a route's shape.
public enum RouteLine {
    /// The first of the segments nearest to `point`, by the index of its start. Near a turn this is the incoming road.
    /// `hint` keeps the search beside the guidance engine's position, so a route that crosses itself stays on the right pass.
    static func segment(of line: [Coordinate], nearest point: Coordinate, hint: Int? = nil) -> Int? {
        guard line.count > 1 else { return nil }
        let all = 0..<(line.count - 1)
        let range = hint.map { max(0, min($0, line.count - 2) - 1)..<min(line.count - 1, max(0, $0) + 2) }.flatMap { $0.isEmpty ? nil : $0 } ?? all
        let width = cos(point.latitude * .pi / 180)
        func offset(_ other: Coordinate) -> (Double, Double) { ((other.longitude - point.longitude) * width, other.latitude - point.latitude) }
        var best: (index: Int, distance: Double)?
        for index in range where line[index] != line[index + 1] {
            let a = offset(line[index]), b = offset(line[index + 1]), dx = b.0 - a.0, dy = b.1 - a.1
            let along = max(0, min(1, -(a.0 * dx + a.1 * dy) / (dx * dx + dy * dy)))
            let distance = hypot(a.0 + dx * along, a.1 + dy * along)
            if distance < (best?.distance ?? .infinity) - 1e-9 { best = (index, distance) }
        }
        return best?.index
    }

    /// The rest of the line from `point`, without the part already travelled.
    public static func ahead(on line: [Coordinate], from point: Coordinate, hint: Int? = nil) -> [Coordinate] {
        guard let index = segment(of: line, nearest: point, hint: hint) else { return [point] }
        return [point] + line[(index + 1)...]
    }

    /// The direction of the road under `point`, in degrees clockwise from north.
    public static func bearing(on line: [Coordinate], at point: Coordinate, hint: Int? = nil) -> Double? {
        guard let index = segment(of: line, nearest: point, hint: hint) else { return nil }
        let radians = Double.pi / 180, a = line[index], b = line[index + 1], turn = (b.longitude - a.longitude) * radians
        let y = sin(turn) * cos(b.latitude * radians)
        let x = cos(a.latitude * radians) * sin(b.latitude * radians) - sin(a.latitude * radians) * cos(b.latitude * radians) * cos(turn)
        return (atan2(y, x) / radians + 360).truncatingRemainder(dividingBy: 360)
    }
}
