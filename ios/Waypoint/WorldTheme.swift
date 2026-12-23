import CoreText
import SwiftUI

/// The phone palette and typography shared with the Android world HUDs.
struct WorldTheme: Decodable, Hashable {
    let panelHex: String
    let foregroundHex: String
    let accentHex: String
    let mutedHex: String
    let panelOpacity: Double
    var panel: Color { Color(hex: panelHex).opacity(panelOpacity) }
    var foreground: Color { Color(hex: foregroundHex) }
    var accent: Color { Color(hex: accentHex) }
    var muted: Color { Color(hex: mutedHex) }
}

enum SharedArt {
    static let names: [String: String] = {
        guard let url = Bundle.main.url(forResource: "font-names", withExtension: "json"),
              let data = try? Data(contentsOf: url), let names = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return names
    }()
    static func install() {
        for name in names.keys {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf", subdirectory: "fonts")
                ?? Bundle.main.url(forResource: name, withExtension: "otf", subdirectory: "fonts") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
    static func font(_ file: String, _ size: CGFloat) -> Font { .custom(names[file] ?? "Helvetica", size: size, relativeTo: .body) }
    private static let images = NSCache<NSString, UIImage>()
    static func image(_ name: String) -> UIImage? {
        if let image = images.object(forKey: name as NSString) { return image }
        for ext in ["png", "jpg"] {
            if let url = Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "ui"), let image = UIImage(contentsOfFile: url.path) {
                images.setObject(image, forKey: name as NSString)
                return image
            }
        }
        return nil
    }
}

extension World {
    var theme: WorldTheme { night ? nightPalette : hudPalette }
    /// Text on a button filled with the accent, which is pale in many worlds.
    var buttonInk: Color { Color(hex: theme.panelHex) }
    var titleFontFile: String { titleTypeface }
    var hudFontFile: String { readingTypeface }
    func font(_ size: CGFloat, title: Bool = false) -> Font { SharedArt.font(title ? titleFontFile : hudFontFile, size) }
    /// Whether the map itself is pale, so the clock and battery above it need dark ink.
    var lightMap: Bool {
        guard !night || id == "nier" else { return false }
        var white: CGFloat = 0
        UIColor(hex: groundHex).getWhite(&white, alpha: nil)
        return white > 0.55
    }
    var lightInterface: Bool {
        let rgb = UInt32(theme.foregroundHex, radix: 16) ?? 0xFFFFFF
        return (0.2126 * Double((rgb >> 16) & 255) + 0.7152 * Double((rgb >> 8) & 255) + 0.0722 * Double(rgb & 255)) / 255 < 0.45
    }
    var artZoom: Double { mapArt.zoom }
    var artTilt: Double { mapArt.tilt > 0 ? mapArt.tilt : 45 }
    var defaultTilted: Bool { mapArt.tilt > 0 }
    var hudBorder: Color? {
        switch id {
        case "division": return Color(hex: "9E7651")
        case "sea_chart", "aincrad": return Color(hex: "8C7956")
        case "dos_atlas", "retro_quest": return theme.accent
        case "counter_strike", "field_ops": return theme.muted
        case "defcon": return theme.accent
        case "stalker": return Color(hex: "879080")
        case "nier": return theme.muted
        case "hogwarts", "kingdom", "assassin": return Color(hex: "9D8A5F")
        case "bridges", "starfield": return Color(hex: "698E9F")
        case "hyrule": return Color(hex: "A9935B")
        case "lands_between": return Color(hex: "93876A")
        case "skyrim": return Color(hex: "829298")
        case "night_city": return Color(hex: "965150")
        case "green_terminal": return Color(hex: "6BAD59")
        case "pixel": return Color(hex: "92968A")
        default: return nil
        }
    }
}

struct AtlasShape: Shape {
    var cut: CGFloat = 0
    var round: CGFloat = 0
    var reverseCut = false
    var allCorners = false
    func path(in rect: CGRect) -> Path {
        if round > 0 { return Path(roundedRect: rect, cornerRadius: round) }
        var p = Path()
        if allCorners {
            p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.minY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + cut))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut)); p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX + cut, y: rect.maxY)); p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - cut))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut)); p.closeSubpath()
            return p
        }
        p.move(to: CGPoint(x: rect.minX + cut, y: rect.minY)); p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - cut)); p.addLine(to: CGPoint(x: rect.maxX - cut, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY)); p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + cut)); p.closeSubpath()
        return reverseCut ? p.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: rect.minX + rect.maxX, ty: 0)) : p
    }
}

extension World {
    var panelShape: AtlasShape {
        let cut: CGFloat = ["night_city", "heat", "spider"].contains(id) ? 10 : ["division", "field_ops"].contains(id) ? 8 : id == "stalker" ? 4 : 0
        let round: CGFloat = id == "home_console" ? 12 : id == "aincrad" ? 4 : ["ctos", "horizon", "old_west", "rivia"].contains(id) ? 3 : 0
        return AtlasShape(cut: cut, round: round, reverseCut: ["division", "field_ops"].contains(id), allCorners: id == "stalker")
    }
}

extension View {
    func atlasPanel(_ world: World) -> some View {
        let shape = world.panelShape
        return foregroundStyle(world.theme.foreground).background(world.theme.panel, ignoresSafeAreaEdges: []).clipShape(shape)
            .overlay(shape.stroke(world.hudBorder ?? .clear, lineWidth: world.id == "pixel" ? 2 : 1))
    }
}
