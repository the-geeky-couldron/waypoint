import MapLibre
import UIKit

/// Player, destination and discovery markers follow the Android cartography.
enum MapArtwork {
    struct Category: Decodable, Identifiable { let id: String; let label: String; let group: String }
    private struct IconSheet: Decodable {
        let columns: Int
        let cell: Int
        let categories: [Category]
        let liberty: [String: String]
    }
    /// The kinds of places the map can show.
    static var categories: [Category] { sheet?.categories ?? [] }
    private static let sheet: IconSheet? = Bundle.main.url(forResource: "categories", withExtension: "json", subdirectory: "poi")
        .flatMap { try? Data(contentsOf: $0) }.flatMap { try? JSONDecoder().decode(IconSheet.self, from: $0) }
    /// Widths on the map in points, before a layer's own zoom scale: Android's, from Cartography.kt.
    static let placeWidth: CGFloat = 40, playerWidth: CGFloat = 48
    private static let destinationWidth: CGFloat = 44, questWidth: CGFloat = 30, unknownWidth: CGFloat = 40

    static func install(_ world: World, in style: MLNStyle) {
        for (id, icon) in placeIcons(world) { style.setImage(icon, forName: "poi-" + id) }
        for (name, scale) in world.patterns {
            if let image = file(name, folder: "patterns")?.cgImage {
                style.setImage(UIImage(cgImage: image, scale: CGFloat(scale), orientation: .up), forName: name)
            }
        }
        style.setImage(player(world), forName: "nav-arrow")
        style.setImage(unknown(world), forName: "position-uncertain")
        style.setImage(destination(world), forName: "destination-marker")
        style.setImage(quest(world), forName: "quest-marker")
        for (name, kind) in [("nav-car", world.vehicle.car), ("nav-motorcycle", world.vehicle.bike), ("nav-bicycle", "BICYCLE")] {
            style.setImage(VehicleArtwork.image(world.vehicle, kind: kind), forName: name)
        }
    }

    /// Every place category in this world's own icons, cut from the sheet Android uses.
    static func placeIcons(_ world: World) -> [String: UIImage] {
        guard let sheet, let source = file(world.artFile, folder: "poi")?.cgImage, let atlas = decoded(source) else { return [:] }
        var icons = [String: UIImage]()
        for (index, id) in sheet.categories.map(\.id).enumerated() {
            let cell = CGRect(x: index % sheet.columns * sheet.cell, y: index / sheet.columns * sheet.cell, width: sheet.cell, height: sheet.cell)
            if let icon = atlas.cropping(to: cell) { icons[id] = sized(icon, placeWidth) }
        }
        if world.id == "liberty" {
            for (id, name) in sheet.liberty {
                guard let icon = file(name, folder: "poi/liberty_blips")?.cgImage else { continue }
                icons[id] = sized(icon, placeWidth)
            }
        }
        return icons
    }
    private static func file(_ name: String, folder: String) -> UIImage? {
        Bundle.main.url(forResource: name, withExtension: "png", subdirectory: folder).flatMap { UIImage(contentsOfFile: $0.path) }
    }
    /// Decodes a sheet once, so cutting its icons does not decode the whole PNG for each of them.
    private static func decoded(_ image: CGImage) -> CGImage? {
        let context = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return context?.makeImage()
    }
    private static func ink(_ w: World) -> UIColor {
        switch w.mapArt.marker {
        case "PHOSPHOR": return UIColor(hex: "A4F780")
        case "TECH", "SHEIKAH": return UIColor(hex: "7DDDEC")
        case "GOLD": return UIColor(hex: "ECD797")
        default: return .white
        }
    }
    /// The same pixels, `width` points wide on the map.
    static func sized(_ image: CGImage, _ width: CGFloat) -> UIImage {
        UIImage(cgImage: image, scale: CGFloat(image.width) / width, orientation: .up)
    }
    /// Draws in design units, with two pixels for each so that the marker stays sharp.
    private static func render(_ width: CGFloat, _ height: CGFloat, on map: CGFloat, draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat(); format.scale = 2
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { draw($0.cgContext) }
        return image.cgImage.map { sized($0, map) } ?? image
    }
    static func player(_ w: World) -> UIImage {
        if w.id == "night_city", let image = file("player_night_city", folder: "markers")?.cgImage { return sized(image, playerWidth) }
        return render(96, 104, on: playerWidth) { c in
            let p = UIBezierPath()
            switch w.mapArt.player {
            case "TEARDROP":
                p.move(to: CGPoint(x: 48, y: 8)); p.addCurve(to: CGPoint(x: 19, y: 70), controlPoint1: CGPoint(x: 28, y: 34), controlPoint2: CGPoint(x: 12, y: 47)); p.addCurve(to: CGPoint(x: 77, y: 70), controlPoint1: CGPoint(x: 28, y: 99), controlPoint2: CGPoint(x: 71, y: 99)); p.addCurve(to: CGPoint(x: 48, y: 8), controlPoint1: CGPoint(x: 83, y: 47), controlPoint2: CGPoint(x: 68, y: 34)); p.close()
                UIColor.black.setStroke(); p.lineWidth = 10; p.stroke(); UIColor.white.setFill(); p.fill(); c.setFillColor(UIColor.black.cgColor); c.fillEllipse(in: CGRect(x: 32, y: 49, width: 32, height: 32))
            case "PIXEL":
                c.setShouldAntialias(false); c.setFillColor(UIColor.black.cgColor)
                for r in [CGRect(x: 38,y: 8,width: 20,height: 20),CGRect(x: 30,y: 28,width: 36,height: 58),CGRect(x: 22,y: 44,width: 52,height: 30)] { c.fill(r) }
                c.setFillColor(UIColor.white.cgColor); c.fill(CGRect(x: 42,y: 16,width: 12,height: 62)); c.fill(CGRect(x: 30,y: 52,width: 36,height: 14))
            case "RING":
                c.setFillColor(UIColor.black.cgColor); c.fillEllipse(in: CGRect(x: 21,y: 27,width: 54,height: 54)); c.setStrokeColor(ink(w).cgColor); c.setLineWidth(5); c.strokeEllipse(in: CGRect(x: 26,y: 32,width: 44,height: 44))
                c.setFillColor(ink(w).cgColor); c.fillEllipse(in: CGRect(x: 42,y: 48,width: 12,height: 12)); p.move(to: CGPoint(x: 48,y: 9)); p.addLine(to: CGPoint(x: 39,y: 29)); p.addLine(to: CGPoint(x: 57,y: 29)); p.close(); ink(w).setFill(); p.fill()
            default:
                p.move(to: CGPoint(x: 48,y: 9)); p.addLine(to: CGPoint(x: 81,y: 87)); p.addLine(to: CGPoint(x: 48,y: 68)); p.addLine(to: CGPoint(x: 15,y: 87)); p.close()
                UIColor.black.setStroke(); p.lineWidth = 9; p.lineJoinStyle = .round; p.stroke(); ink(w).setFill(); ink(w).setStroke(); p.lineWidth = 7
                if w.mapArt.player == "CHEVRON" { p.stroke() } else { p.fill() }
            }
        }
    }
    static func unknown(_ w: World) -> UIImage {
        render(64, 64, on: unknownWidth) { c in
            let p = UIBezierPath()
            for points in [[CGPoint(x:25,y:11),CGPoint(x:11,y:11),CGPoint(x:11,y:25)],[CGPoint(x:39,y:11),CGPoint(x:53,y:11),CGPoint(x:53,y:25)],[CGPoint(x:11,y:39),CGPoint(x:11,y:53),CGPoint(x:25,y:53)],[CGPoint(x:53,y:39),CGPoint(x:53,y:53),CGPoint(x:39,y:53)]] { p.move(to: points[0]); p.addLine(to: points[1]); p.addLine(to: points[2]) }
            UIColor.black.setStroke(); p.lineWidth = 9; p.stroke(); ink(w).setStroke(); p.lineWidth = 5; p.stroke()
        }
    }
    static func destination(_ w: World) -> UIImage {
        guard let image = file(w.artFile, folder: "markers")?.cgImage else { return unknown(w) }
        return sized(image, destinationWidth)
    }
    static func quest(_ w: World) -> UIImage {
        render(72, 92, on: questWidth) { c in
            let outline = UIColor(hex: "10191D")
            let pin = UIBezierPath()
            pin.move(to: CGPoint(x: 36, y: 88))
            pin.addCurve(to: CGPoint(x: 6, y: 35), controlPoint1: CGPoint(x: 28, y: 70), controlPoint2: CGPoint(x: 6, y: 58))
            pin.addCurve(to: CGPoint(x: 36, y: 5), controlPoint1: CGPoint(x: 6, y: 17), controlPoint2: CGPoint(x: 19, y: 5))
            pin.addCurve(to: CGPoint(x: 66, y: 35), controlPoint1: CGPoint(x: 53, y: 5), controlPoint2: CGPoint(x: 66, y: 17))
            pin.addCurve(to: CGPoint(x: 36, y: 88), controlPoint1: CGPoint(x: 66, y: 58), controlPoint2: CGPoint(x: 44, y: 70))
            pin.close()
            w.routeColor.setFill(); pin.fill()
            outline.setStroke(); pin.lineWidth = 5; pin.lineJoinStyle = .round; pin.stroke()
            c.setFillColor(UIColor.white.cgColor); c.fillEllipse(in: CGRect(x: 16, y: 15, width: 40, height: 40))
            outline.setFill(); UIBezierPath(roundedRect: CGRect(x: 32, y: 21, width: 8, height: 18), cornerRadius: 3).fill()
            c.setFillColor(outline.cgColor); c.fillEllipse(in: CGRect(x: 31.5, y: 41.5, width: 9, height: 9))
        }
    }
}
