// Follows Android's VelaNearbyPlaces, which is adapted from PimpinPumpkin/Vela.
// Copyright (C) 2026 Vela contributors. GNU General Public License, version 3 or later; see LICENSE.
import Foundation

public enum NearbyCategory: String, CaseIterable, Sendable {
    case all = "Explore", food = "Food", coffee = "Coffee", parks = "Parks", culture = "Culture", shopping = "Shopping",
         fuel = "Fuel", stays = "Stays", essentials = "Essentials"
    public var title: String { rawValue }

    public func matches(_ place: NearbyPlace) -> Bool {
        switch self {
        case .all: return place.group != "default"
        case .food: return place.group == "food"
        case .coffee:
            let kind = place.kind.lowercased()
            return place.group == "food" && ["coffee", "cafe", "tea", "bakery"].contains(where: kind.contains)
        case .parks: return place.group == "park"
        case .culture: return place.group == "culture"
        case .shopping: return place.group == "shop"
        case .fuel: return place.group == "fuel"
        case .stays: return place.group == "lodging"
        case .essentials: return ["health", "parking", "civic", "fuel"].contains(place.group)
        }
    }
}

public struct NearbyPlace: Codable, Hashable, Identifiable, Sendable {
    public let id: String, name: String, coordinate: Coordinate
    public let kind: String, group: String, address: String
    public let phone: String?, website: String?, hours: String?
    public let origin: String, prominence: Double

    public init(id: String, name: String, coordinate: Coordinate, kind: String, group: String, address: String = "",
                phone: String? = nil, website: String? = nil, hours: String? = nil, origin: String = "OpenStreetMap", prominence: Double = 0) {
        self.id = id; self.name = name; self.coordinate = coordinate; self.kind = kind; self.group = group; self.address = address
        self.phone = phone; self.website = website; self.hours = hours; self.origin = origin; self.prominence = prominence
    }
    public var place: Place { Place(id: id, name: name, address: address, coordinate: coordinate, kind: kind, source: "Vela open places · \(origin)") }

    /// Only a web page may open from place data.
    public var websiteURL: URL? {
        guard let website, let url = URL(string: website.contains("://") ? website : "https://" + website),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host?.isEmpty == false, url.user == nil else { return nil }
        return url
    }
    public var phoneURL: URL? {
        guard let digits = phone?.filter({ $0.isASCII && ($0.isNumber || $0 == "+") }), digits.count >= 3 else { return nil }
        return URL(string: "tel:" + digits)
    }

    /// How many pins suit a zoom level, so the map stays readable.
    public static func pinLimit(zoom: Double) -> Int {
        [(13.6, 0), (14.5, 4), (15.5, 8), (16.5, 14), (18, 24)].first { zoom < $0.0 }?.1 ?? 36
    }
    /// The map icon that suits this place, from the set every world draws.
    public var mapIcon: String {
        let kind = kind.lowercased()
        for (icon, words) in Self.icons where words.contains(where: kind.contains) { return icon }
        return ["food": "restaurant", "park": "park", "culture": "attraction", "fuel": "fuel", "lodging": "lodging", "health": "pharmacy",
                "parking": "parking", "civic": "information", "shop": "shop"][group] ?? "place"
    }
    private static let icons: [(String, [String])] = [
        ("cafe", ["coffee", "cafe", "café", "tea"]), ("bakery", ["bakery"]), ("fast_food", ["fast food", "fast_food", "burger"]),
        ("restaurant", ["restaurant", "food", "dining"]), ("hospital", ["hospital", "medical center", "medical centre"]), ("pharmacy", ["pharmacy", "chemist"]),
        ("clinic", ["clinic", "doctor", "dentist"]), ("fuel", ["fuel", "petrol", "gas station"]), ("ev_charging", ["charging", "ev station"]),
        ("parking", ["parking", "car park"]), ("lodging", ["hotel", "hostel", "lodging", "guest house"]), ("park", ["park", "garden", "playground"]),
        ("museum", ["museum", "gallery"]), ("attraction", ["attraction", "monument", "landmark", "castle"]),
        ("place_of_worship", ["worship", "church", "mosque", "temple", "synagogue"]), ("grocery", ["grocery", "supermarket", "market"]),
        ("mall", ["mall", "shopping centre", "shopping center"]), ("shop", ["shop"])]

    init?(_ properties: [String: String], at coordinate: Coordinate) {
        func text(_ key: String, _ limit: Int) -> String? {
            properties[key].map { String(clean($0).prefix(limit)) }.flatMap { $0.isEmpty ? nil : $0 }
        }
        guard coordinate.isValid, let name = text("name", 160) ?? text("name_en", 160) else { return nil }
        var address = [String]()
        for part in [text("addr", 240), text("loc", 240)].compactMap({ $0 }) where !address.contains(part) { address.append(part) }
        self.init(id: text("id", 256) ?? "vela:\(name):\(coordinate.latitude):\(coordinate.longitude)", name: name, coordinate: coordinate,
                  kind: text("class", 80) ?? "Place", group: text("group", 40)?.lowercased() ?? "default",
                  address: String(address.joined(separator: ", ").prefix(240)), phone: text("phone", 80), website: text("website", 300), hours: text("hours", 240),
                  origin: ["osm": "OpenStreetMap", "atp": "AllThePlaces"][properties["origin"]?.lowercased() ?? ""] ?? "Overture",
                  prominence: properties["prominence"].flatMap(Double.init).flatMap { $0.isFinite ? $0 : nil } ?? 0)
    }
}

public struct MapBounds: Codable, Hashable, Sendable {
    public let south: Double, west: Double, north: Double, east: Double
    public init(south: Double, west: Double, north: Double, east: Double) { self.south = south; self.west = west; self.north = north; self.east = east }
    public var isValid: Bool {
        [south, west, north, east].allSatisfy(\.isFinite) && south >= -90 && north <= 90 && west >= -180 && east <= 180 && south < north && west <= east
    }
    public func contains(_ point: Coordinate) -> Bool { (south...north).contains(point.latitude) && (west...east).contains(point.longitude) }
    func contains(_ other: MapBounds) -> Bool { other.south >= south && other.west >= west && other.north <= north && other.east <= east }
    var area: Double { (north - south) * (east - west) }
}

/// Reads open place names from regional archives. Only file ranges are requested; what is searched for stays on the phone.
public actor NearbyPlaces {
    public static let radius = 6000.0
    public static let maxAreaTiles = 4096, maxAreaPlaces = 5000
    private static let releases = "/PimpinPumpkin/Vela/releases/download/places-overlays/"
    private static let manifest = URL(string: "https://github.com\(releases)places-overlay-manifest.json")!
    struct Region: Equatable { let bounds: MapBounds, url: URL }

    private let load: MapService.Loader
    private let saved: OfflinePlaces?
    private var regions: (found: [Region], at: TimeInterval)?
    private var archives = [URL: PlaceArchive]()

    public init(saved: OfflinePlaces? = nil, load: @escaping MapService.Loader = { try await MapService.download($0, limit: $1) }) { self.saved = saved; self.load = load }

    public func nearby(_ center: Coordinate, category: NearbyCategory, limit: Int = 36) async throws -> [NearbyPlace] {
        if let local = await saved?.nearby(center, category: category, limit: limit) { return local }
        let found = try await around(center, enough: limit) { category.matches($0) }
        func rank(_ place: NearbyPlace) -> Double { center.distance(to: place.coordinate) - min(max(place.prominence, 0), 9.5) * 12 }
        return Array(found.sorted { (rank($0), $0.name.lowercased()) < (rank($1), $1.name.lowercased()) }.prefix(limit))
    }

    public func search(_ query: String, near center: Coordinate) async throws -> [Place] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (2...256).contains(term.count) else { return [] }
        let found = try await around(center, enough: .max) { PlaceMatcher.score(term, $0.place) >= 0.52 }
        return Array(PlaceMatcher.ranked(term, near: center, places: found.map(\.place)).prefix(12))
    }

    /// Everything open in an area chosen for offline use.
    public func places(in bounds: MapBounds, progress: @Sendable (Double) async -> Void = { _ in }) async throws -> [NearbyPlace] {
        guard bounds.isValid else { throw ServiceError.invalidCoordinate }
        guard let region = try await catalogue().filter({ $0.bounds.contains(bounds) }).min(by: { $0.bounds.area < $1.bounds.area }) else { throw PlaceArchiveError.noRegion }
        // Its own reader, so an area always has the whole download allowance.
        let archive = open(region), zoom = try await archive.header().maxZoom
        let first = TileAddress(Coordinate(latitude: bounds.north, longitude: bounds.west), zoom: zoom)
        let last = TileAddress(Coordinate(latitude: bounds.south, longitude: bounds.east), zoom: zoom)
        guard (last.x - first.x + 1) * (last.y - first.y + 1) <= Self.maxAreaTiles else { throw PlaceArchiveError.areaTooLarge }
        let wanted = (first.x...last.x).flatMap { x in (first.y...last.y).map { TileAddress(x: x, y: $0) } }
        var places = [String: NearbyPlace]()
        for start in stride(from: 0, to: wanted.count, by: 128) {
            for (tile, bytes) in try await archive.tiles(Array(wanted[start..<min(start + 128, wanted.count)]), zoom: zoom) {
                for place in PlaceTile.places(bytes, tile, zoom: zoom) where bounds.contains(place.coordinate) && places[place.id] == nil { places[place.id] = place }
            }
            guard places.count <= Self.maxAreaPlaces else { throw PlaceArchiveError.tooManyPlaces }
            await progress(Double(min(start + 128, wanted.count)) / Double(wanted.count))
        }
        return places.values.sorted { $0.id < $1.id }
    }

    private func around(_ center: Coordinate, enough: Int, _ accept: (NearbyPlace) -> Bool) async throws -> [NearbyPlace] {
        guard center.isValid else { throw ServiceError.invalidCoordinate }
        guard let region = try await catalogue().filter({ $0.bounds.contains(center) }).min(by: { $0.bounds.area < $1.bounds.area }) else { throw PlaceArchiveError.noRegion }
        let archive = archives[region.url] ?? open(region)
        archives = [region.url: archive]
        // The download allowance is for one look around, not for a whole day of them.
        await archive.renewBudget()
        let zoom = try await archive.header().maxZoom, middle = TileAddress(center, zoom: zoom), size = 1 << zoom
        var found = [String: NearbyPlace]()
        // Outwards in rings: the first three together, then one at a time until there is enough.
        for radius in 2...8 {
            let ring = middle.ring(radius, filled: radius == 2, size: size)
            for (tile, bytes) in try await archive.tiles(ring, zoom: zoom) {
                for place in PlaceTile.places(bytes, tile, zoom: zoom) where found.count < 512 && found[place.id] == nil {
                    if center.distance(to: place.coordinate) <= Self.radius, accept(place) { found[place.id] = place }
                }
            }
            if found.count >= enough { break }
        }
        return Array(found.values)
    }

    private func open(_ region: Region) -> PlaceArchive {
        let load = load
        return PlaceArchive { offset, length in
            var request = MapService.request(region.url, timeout: 16)
            request.setValue("bytes=\(offset)-\(offset + UInt64(length) - 1)", forHTTPHeaderField: "Range")
            return [UInt8](try await load(request, length))
        }
    }

    private func catalogue() async throws -> [Region] {
        let now = ElapsedClock.now
        if let regions, now - regions.at < 6 * 3600 { return regions.found }
        let found = try Self.regions(try await load(MapService.request(Self.manifest, timeout: 16), 2 << 20))
        regions = (found, now)
        return found
    }

    static func regions(_ data: Data) throws -> [Region] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let items = root["regions"] as? [Any], (1...1000).contains(items.count) else { throw ServiceError.invalidResponse }
        let regions = items.compactMap { item -> Region? in
            guard let item = item as? [String: Any], let box = (item["bbox"] as? [Any])?.compactMap({ ($0 as? NSNumber)?.doubleValue }), box.count == 4,
                  let url = (item["url"] as? String).flatMap(trusted) else { return nil }
            let bounds = MapBounds(south: box[0], west: box[1], north: box[2], east: box[3])
            return bounds.isValid ? Region(bounds: bounds, url: url) : nil
        }
        guard !regions.isEmpty else { throw ServiceError.invalidResponse }
        return regions
    }

    /// Archives may only come from the release the app knows, over HTTPS.
    static func trusted(_ text: String) -> URL? {
        guard text.count <= 2048, let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https", parts.host?.lowercased() == "github.com",
              parts.user == nil, parts.password == nil, [nil, 443].contains(parts.port), parts.query == nil, parts.fragment == nil, parts.path.hasPrefix(releases) else { return nil }
        let name = parts.path.dropFirst(releases.count).split(separator: "/", omittingEmptySubsequences: false)
        return name.contains { ["", ".", ".."].contains($0) } ? nil : parts.url
    }
}

/// Decodes the points of a vector tile's `places` layer.
enum PlaceTile {
    private static let maxFeatures = 4096, maxEntries = 4096, maxLayer = 2 << 20, maxEntry = 4 << 10, maxTags = 256

    static func places(_ tile: [UInt8], _ address: TileAddress, zoom: Int) -> [NearbyPlace] {
        var reader = Varints(tile)
        while reader.hasMore, let (field, wire) = reader.tag() {
            guard field == 3, wire == 2 else { reader.skip(wire: wire); continue }
            guard let range = reader.field() else { return [] }
            if let places = layer(tile, range, address, zoom) { return places }
        }
        return []
    }

    private static func layer(_ tile: [UInt8], _ range: Range<Int>, _ address: TileAddress, _ zoom: Int) -> [NearbyPlace]? {
        var reader = Varints(tile, range), name = "", extent = 4096.0, used = 0
        var features = [Range<Int>](), keys = [String](), values = [String?]()
        while reader.hasMore, let (field, wire) = reader.tag() {
            if field == 5, wire == 0 { extent = Double(reader.next()); continue }
            guard (1...4).contains(field), wire == 2 else { reader.skip(wire: wire); continue }
            guard let part = reader.field() else { return nil }
            used += part.count
            guard used <= maxLayer else { return nil }
            switch field {
            case 1: name = String(decoding: tile[part], as: UTF8.self)
            case 2: features.append(part)
            case 3: keys.append(String(decoding: tile[part], as: UTF8.self))
            default: values.append(value(tile, part))
            }
            guard features.count <= maxFeatures, keys.count <= maxEntries, values.count <= maxEntries, field == 2 || part.count <= maxEntry else { return nil }
        }
        guard reader.valid, name == "places", (1...65_536).contains(extent) else { return nil }
        return features.compactMap { feature(tile, $0, keys, values, extent, address, zoom) }
    }

    private static func value(_ tile: [UInt8], _ range: Range<Int>) -> String? {
        var reader = Varints(tile, range)
        guard let (field, wire) = reader.tag() else { return nil }
        func bits(_ count: Int) -> UInt64? {
            range.upperBound - reader.index >= count ? tile[reader.index..<reader.index + count].reversed().reduce(UInt64(0)) { $0 << 8 | UInt64($1) } : nil
        }
        switch wire {
        case 0:
            let number = reader.next()
            guard reader.valid else { return nil }
            return field == 6 ? "\(signed(number))" : field == 7 ? "\(number != 0)" : "\(number)"
        case 1: return bits(8).map { "\(Double(bitPattern: $0))" }
        case 2: return reader.field().map { String(decoding: tile[$0], as: UTF8.self) }
        default: return bits(4).map { "\(Float(bitPattern: UInt32($0)))" }
        }
    }

    private static func signed(_ value: UInt64) -> Int64 { Int64(bitPattern: value >> 1) ^ -Int64(bitPattern: value & 1) }

    private static func feature(_ tile: [UInt8], _ range: Range<Int>, _ keys: [String], _ values: [String?], _ extent: Double, _ address: TileAddress, _ zoom: Int) -> NearbyPlace? {
        var reader = Varints(tile, range), tags = [Int](), shape = [UInt64](), point = false
        while reader.hasMore, let (field, wire) = reader.tag() {
            if field == 3, wire == 0 { point = reader.next() == 1; continue }
            guard field == 2 || field == 4, wire == 2 else { reader.skip(wire: wire); continue }
            guard let part = reader.field() else { return nil }
            var numbers = Varints(tile, part)
            while numbers.hasMore {
                let number = numbers.next()
                if field == 2 { tags.append(Int(min(number, UInt64(Int32.max)))) } else if shape.count < 3 { shape.append(number) }
                guard tags.count <= maxTags else { return nil }
            }
            guard numbers.valid else { return nil }
        }
        guard reader.valid, point, shape.count == 3, shape[0] & 7 == 1, max(shape[1], shape[2]) < 1 << 32 else { return nil }
        let size = Double(1 << zoom)
        let x = (Double(address.x) + Double(signed(shape[1])) / extent) / size, y = (Double(address.y) + Double(signed(shape[2])) / extent) / size
        var properties = [String: String]()
        for index in stride(from: 0, to: tags.count - 1, by: 2) where keys.indices.contains(tags[index]) && values.indices.contains(tags[index + 1]) {
            if let value = values[tags[index + 1]], value != "null" { properties[keys[tags[index]]] = value }
        }
        return NearbyPlace(properties, at: Coordinate(latitude: atan(sinh(.pi * (1 - 2 * y))) * 180 / .pi, longitude: x * 360 - 180))
    }
}
