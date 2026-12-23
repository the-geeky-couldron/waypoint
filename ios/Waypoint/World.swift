import SwiftUI
import WaypointKit

struct VehicleLivery: Decodable, Hashable {
    let car: String
    let bike: String
    let body: String
    let trim: String
    let pixel: Bool
    let wire: Bool
}
struct MapArt: Decodable, Hashable {
    let tilt: Double
    let zoom: Double
    let routeWidth: Double
    let poiScale: Double
    let marker: String
    let player: String
    let lightLabels: Bool
}

struct World: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let accentHex: String
    let routeHex: String
    let groundHex: String
    let inspiration: String
    let vehicle: VehicleLivery
    let voice: WorldVoice
    let titleTypeface: String
    let readingTypeface: String
    let mapFont: [String]
    let mapArt: MapArt
    let routeDash: [Double]
    /// Images the map styles repeat, with the scale each was drawn at.
    let patterns: [String: Int]
    let hudPalette: WorldTheme
    let nightPalette: WorldTheme
    /// Set by the Map appearance preference; not part of the staged catalogue.
    private(set) var night = false

    private enum CodingKeys: String, CodingKey {
        case id, title, subtitle, accentHex, routeHex, groundHex, inspiration, vehicle, voice, titleTypeface, readingTypeface
        case mapFont, mapArt, routeDash, patterns, hudPalette, nightPalette
    }

    var accent: Color { Color(hex: accentHex) }
    var routeColor: UIColor { UIColor(hex: routeHex) }

    static let all: [World] = {
        guard let url = Bundle.main.url(forResource: "worlds", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let worlds = try? JSONDecoder().decode([World].self, from: data), !worlds.isEmpty else {
            preconditionFailure("The world catalogue is missing. Run scripts/prepare_ios.py before building.")
        }
        return worlds
    }()

    func at(night: Bool) -> World {
        var world = self
        world.night = MapStyleName.usesNight(world: id, night: night)
        return world
    }

    /// Artwork file name for the current appearance.
    var artFile: String { night ? id + "_night" : id }

    func styleName(tilted: Bool) -> String { MapStyleName.file(world: id, night: night, tilted: tilted) }

    func styleURL(tilted: Bool = false) throws -> URL {
        guard let url = Bundle.main.url(forResource: styleName(tilted: tilted), withExtension: "json", subdirectory: "styles") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return url
    }
}

extension UIColor {
    convenience init(hex: String) {
        let value = UInt32(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        self.init(red: CGFloat((value >> 16) & 255) / 255,
                  green: CGFloat((value >> 8) & 255) / 255,
                  blue: CGFloat(value & 255) / 255, alpha: 1)
    }
}

extension Color {
    init(hex: String) { self.init(uiColor: UIColor(hex: hex)) }
}
