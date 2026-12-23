import Foundation

/// A map view chosen for offline use, with the same limits as Android.
public struct OfflineArea: Hashable, Sendable {
    public static let maxTiles = 3000, maxBytes = 50 << 20, maxZoom = 14
    private static let edge = 85.05112878
    public let bounds: MapBounds, zoom: Double
    public init(bounds: MapBounds, zoom: Double) { self.bounds = bounds; self.zoom = zoom }

    public var isValid: Bool { bounds.isValid && zoom.isFinite && bounds.south >= -Self.edge && bounds.north <= Self.edge }
    /// Two steps further out than the view, so the area still shows when zoomed out a little.
    public var minimumZoom: Int { min(max(Int(min(max(zoom, 0), 30).rounded(.down)) - 2, 0), Self.maxZoom - 2) }
    /// Exactly how many map tiles the area needs at the zooms that are saved.
    public var tiles: Int {
        guard isValid else { return 0 }
        return (minimumZoom...Self.maxZoom).reduce(0) { total, zoom in
            let first = TileAddress(Coordinate(latitude: bounds.north, longitude: bounds.west), zoom: zoom)
            let last = TileAddress(Coordinate(latitude: bounds.south, longitude: bounds.east), zoom: zoom)
            return total + (last.x - first.x + 1) * (last.y - first.y + 1)
        }
    }
    public var fits: Bool { (1...Self.maxTiles).contains(tiles) }
    public var center: Coordinate { Coordinate(latitude: (bounds.south + bounds.north) / 2, longitude: (bounds.west + bounds.east) / 2) }
}

public enum OfflinePlacesError: Error, Equatable { case tooManyPlaces, tooLarge, full }

/// Open place names saved with offline areas. They are looked up only on this phone.
public actor OfflinePlaces {
    public static let maxPack = 10 << 20, maxPacks = 100, maxTotal = 250 << 20
    struct Entry: Codable, Equatable { let id: UUID, bounds: MapBounds, bytes: Int }
    private struct Pack: Codable { let version: Int, bounds: MapBounds, places: [NearbyPlace] }

    private let directory: URL
    private var entries: [Entry]?

    public init(directory: URL) { self.directory = directory }

    /// Saves an area's names and returns their size.
    @discardableResult
    public func save(_ id: UUID, bounds: MapBounds, places: [NearbyPlace]) throws -> Int {
        guard bounds.isValid else { throw ServiceError.invalidCoordinate }
        var known = Set<String>()
        let kept = places.filter { $0.coordinate.isValid && bounds.contains($0.coordinate) && !$0.name.isEmpty && known.insert($0.id).inserted }
        guard kept.count <= NearbyPlaces.maxAreaPlaces else { throw OfflinePlacesError.tooManyPlaces }
        let data = try JSONEncoder().encode(Pack(version: 1, bounds: bounds, places: kept))
        guard data.count <= Self.maxPack else { throw OfflinePlacesError.tooLarge }
        let others = index().filter { $0.id != id }
        guard others.count < Self.maxPacks, others.reduce(data.count, { $0 + $1.bytes }) <= Self.maxTotal else { throw OfflinePlacesError.full }
        try prepare()
        try data.write(to: file(id), options: .atomic)
        do { try write(others + [Entry(id: id, bounds: bounds, bytes: data.count)]) } catch {
            try? FileManager.default.removeItem(at: file(id))
            throw error
        }
        return data.count
    }

    public func remove(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(id))
        if index().contains(where: { $0.id == id }) { try? write(index().filter { $0.id != id }) }
    }

    /// The size of an area's names, or nothing if they are not saved.
    public func bytes(_ id: UUID) -> Int? { index().first { $0.id == id }?.bytes }

    /// Nothing means this spot is outside every saved area; an empty list means it is inside one with no match.
    public func nearby(_ center: Coordinate, category: NearbyCategory, limit: Int = 36) -> [NearbyPlace]? {
        let packs = index().filter { $0.bounds.contains(center) }
        guard center.isValid, !packs.isEmpty else { return nil }
        var known = Set<String>()
        let found = packs.flatMap { read($0.id) }.filter { category.matches($0) && center.distance(to: $0.coordinate) <= NearbyPlaces.radius && known.insert($0.id).inserted }
        return Array(found.sorted { center.distance(to: $0.coordinate) < center.distance(to: $1.coordinate) }.prefix(limit))
    }

    public func search(_ query: String, near: Coordinate?) -> [Place] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        // One area at a time, so only one is ever unpacked in memory.
        return index().reduce([Place]()) { best, entry in
            PlaceMatcher.ranked(query, near: near, places: best + read(entry.id).map {
                Place(id: $0.id, name: $0.name, address: $0.address, coordinate: $0.coordinate, kind: $0.kind, source: "Downloaded map places · \($0.origin)")
            })
        }
    }

    private func read(_ id: UUID) -> [NearbyPlace] {
        guard let size = try? FileManager.default.attributesOfItem(atPath: file(id).path)[.size] as? Int, size <= Self.maxPack,
              let data = try? Data(contentsOf: file(id)), let pack = try? JSONDecoder().decode(Pack.self, from: data),
              pack.version == 1, pack.places.count <= NearbyPlaces.maxAreaPlaces else { return [] }
        return pack.places.filter { $0.coordinate.isValid && !$0.name.isEmpty }
    }
    private func index() -> [Entry] {
        if let entries { return entries }
        let stored = (try? Data(contentsOf: indexFile)).flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
        let found = stored.prefix(Self.maxPacks).filter { $0.bounds.isValid && FileManager.default.fileExists(atPath: file($0.id).path) }
        entries = Array(found)
        return entries!
    }
    private func write(_ new: [Entry]) throws {
        try JSONEncoder().encode(new).write(to: indexFile, options: .atomic)
        entries = new
    }
    /// Downloads can be fetched again, so they stay out of backups.
    private func prepare() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if canImport(Darwin)
        var folder = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #endif
    }
    private var indexFile: URL { directory.appendingPathComponent("index.json") }
    private func file(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".json") }
}

/// Saved names come first, so saved areas work without a signal. Otherwise the search service and the open names are asked together.
public struct PlaceSources: Sendable {
    private let saved: OfflinePlaces?, open: PlaceSearch.Provider, standard: PlaceSearch.Provider, timeout: Duration
    public init(saved: OfflinePlaces?, open: @escaping PlaceSearch.Provider, standard: @escaping PlaceSearch.Provider, timeout: Duration = .seconds(6)) {
        self.saved = saved; self.open = open; self.standard = standard; self.timeout = timeout
    }

    public func find(_ query: String, near: Coordinate?) async throws -> [Place] {
        if let local = await saved?.search(query, near: near), !local.isEmpty { return local }
        guard near != nil else { return try await standard(query, near) }
        async let names = PlaceSearch.lookup(open, query, near: near, timeout: timeout)
        let main: Result<[Place], Error>
        do { main = .success(try await standard(query, near)) } catch { main = .failure(error) }
        let extra = try? await names
        try Task.checkCancellation()
        guard let extra else { return try main.get() }
        return ((try? main.get()) ?? []) + extra
    }
}
