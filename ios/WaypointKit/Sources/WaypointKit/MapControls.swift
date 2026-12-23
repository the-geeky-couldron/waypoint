import Foundation

/// How large the controls over the map are. Everything stays at least 44 points to tap.
public enum MapControlSize: String, CaseIterable, Sendable {
    case compact, standard, large
    public var title: String {
        switch self {
        case .compact: return "Compact"
        case .standard: return "Standard"
        case .large: return "Large"
        }
    }
}

/// A side for the map tools. Original keeps each world's own arrangement.
public enum MapControlSide: String, CaseIterable, Sendable {
    case original, left, right
    public var title: String {
        switch self {
        case .original: return "Original"
        case .left: return "Left"
        case .right: return "Right"
        }
    }
    /// Whether a world's layout has to be mirrored to bring its tools to this side.
    public func mirrors(toolsOnLeft: Bool) -> Bool { self == .left ? !toolsOnLeft : self == .right && toolsOnLeft }
}

/// Makes a style's map names larger on larger screens. The original sizes are kept, so changes never add up.
public struct MapLabelSizes {
    public static let defaultStrength = 30
    private let sizes: [String: Any]

    public init(style: Data) {
        let layers = ((try? JSONSerialization.jsonObject(with: style)) as? [String: Any])?["layers"] as? [[String: Any]] ?? []
        sizes = layers.reduce(into: [:]) { sizes, layer in
            guard layer["type"] as? String == "symbol", let id = layer["id"] as? String, let layout = layer["layout"] as? [String: Any],
                  layout["text-field"] != nil, let size = layout["text-size"], Self.scaled(size, by: 1) != nil else { return }
            sizes[id] = size
        }
    }
    public static func scale(enabled: Bool, longestSide: Double, strength: Int) -> Double {
        guard enabled else { return 1 }
        let longest = longestSide.isFinite && longestSide > 0 ? longestSide : 400
        let boost = 0.1 + min(max((longest - 400) / 1000, 0), 0.6)
        return 1 + (boost * Double(min(max(strength, 0), 100))).rounded() / 100
    }
    /// Much larger road names are allowed to touch others, or most would disappear.
    public static func roadNamesMayOverlap(_ scale: Double) -> Bool { scale >= 1.15 }
    /// Text sizes by layer, as style expressions.
    public func sizes(scale: Double) -> [String: Any] { sizes.compactMapValues { Self.scaled($0, by: scale) } }

    private static func scaled(_ size: Any, by scale: Double) -> Any? {
        if let number = size as? NSNumber { return number.doubleValue * scale }
        guard var stops = size as? [Any], stops.count >= 7, stops.count % 2 == 1, stops[0] as? String == "interpolate", stops[2] as? [String] == ["zoom"] else { return nil }
        for index in stride(from: 4, to: stops.count, by: 2) {
            if let number = stops[index] as? NSNumber { stops[index] = number.doubleValue * scale } else { stops[index] = ["*", stops[index], scale] as [Any] }
        }
        return stops
    }
}
