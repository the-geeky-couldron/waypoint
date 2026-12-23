import Foundation

/// Automatic follows the clock; Light and Dark keep one map appearance at every hour.
public enum MapAppearance: String, CaseIterable, Codable, Sendable {
    case automatic, light, dark

    public var title: String {
        switch self {
        case .automatic: return "Automatic"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    /// Automatic is dark from 19:00 until 06:00, as on Android.
    public func isNight(at date: Date = Date(), calendar: Calendar = .current) -> Bool {
        switch self {
        case .automatic:
            let hour = calendar.component(.hour, from: date)
            return hour >= 19 || hour < 6
        case .light: return false
        case .dark: return true
        }
    }
}

public enum MapStyleName {
    /// Machine Atlas keeps its paper palette and markers after dark.
    public static func usesNight(world: String, night: Bool) -> Bool { night && world != "nier" }

    /// The Dark Zone has a separate raised map for the tilted view.
    public static func file(world: String, night: Bool, tilted: Bool) -> String {
        (world == "division" && tilted ? "division_holo" : world) + (usesNight(world: world, night: night) ? "_night" : "")
    }
}
