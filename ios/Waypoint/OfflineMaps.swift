import MapLibre
import Observation
import WaypointKit

/// Map areas and open place names kept on this iPhone.
@MainActor @Observable final class OfflineMaps {
    struct Region: Identifiable {
        let id: UUID, name: String, center: String, bounds: MapBounds, wantsPlaces: Bool, created: Date
        var complete = false, active = false
        var progress: Double?
        var tiles: UInt64 = 0, bytes: UInt64 = 0
        var problem: String?
        var placesBytes: Int?, placesProgress: Double?, placesProblem: String?
        var working: Bool { active || placesProgress != nil }
        var ready: Bool { complete && (!wantsPlaces || placesBytes != nil) }
    }
    /// Stored inside MapLibre's own record of each area.
    private struct Details: Codable { let id: UUID, name: String, bounds: MapBounds, places: Bool, created: Date }

    /// The bundled styles use this provider's tiles. MapLibre can only save an area from a style on the web.
    private static let style = URL(string: "https://tiles.openfreemap.org/styles/liberty")!

    private(set) var regions = [Region]()
    private(set) var preparing: String?
    var notice: String?
    var totalBytes: Int64 { regions.reduce(0) { $0 + Int64($1.bytes) + Int64($1.placesBytes ?? 0) } }

    @ObservationIgnored private let places: OfflinePlaces
    @ObservationIgnored private let source: NearbyPlaces
    @ObservationIgnored private var packs = [UUID: MLNOfflinePack]()
    @ObservationIgnored private var placeTasks = [UUID: Task<Void, Never>]()
    @ObservationIgnored private var observers = [NSObjectProtocol]()
    @ObservationIgnored private var storage: NSKeyValueObservation?

    init(places: OfflinePlaces, source: NearbyPlaces) { self.places = places; self.source = source }

    /// Reads what is saved. Called when the screen first opens, so the map database is not touched at launch.
    func open() {
        guard storage == nil else { return }
        for name in [NSNotification.Name.MLNOfflinePackProgressChanged, .MLNOfflinePackError] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                guard let pack = note.object as? MLNOfflinePack else { return }
                let failed = note.name == .MLNOfflinePackError
                MainActor.assumeIsolated { self?.update(pack, failed: failed) }
            })
        }
        storage = MLNOfflineStorage.shared.observe(\.packs, options: [.initial]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.reload() }
        }
    }

    private func reload() {
        guard let stored = MLNOfflineStorage.shared.packs else { return }
        for pack in stored {
            guard pack.state != .invalid, let details = Self.details(pack), packs[details.id] == nil else { continue }
            add(pack, details)
            pack.requestProgress()
        }
    }
    private func add(_ pack: MLNOfflinePack, _ details: Details) {
        guard packs[details.id] == nil else { return }
        packs[details.id] = pack
        let area = OfflineArea(bounds: details.bounds, zoom: 14)
        regions.append(Region(id: details.id, name: details.name, center: Self.label(area), bounds: details.bounds, wantsPlaces: details.places, created: details.created))
        regions.sort { $0.created > $1.created }
        guard details.places else { return }
        Task {
            let bytes = await places.bytes(details.id)
            change(details.id) { $0.placesBytes = bytes }
        }
    }

    static func label(_ area: OfflineArea) -> String {
        String(format: "%.4f, %.4f", locale: Locale(identifier: "en_US_POSIX"), area.center.latitude, area.center.longitude)
    }
    private static func details(_ pack: MLNOfflinePack) -> Details? { try? JSONDecoder().decode(Details.self, from: pack.context) }
    private func change(_ id: UUID, _ edit: (inout Region) -> Void) {
        if let index = regions.firstIndex(where: { $0.id == id }) { edit(&regions[index]) }
    }

    func save(_ area: OfflineArea, name: String, places wanted: Bool) {
        guard area.fits, preparing == nil else { return }
        open()
        let title = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
        let details = Details(id: UUID(), name: title.isEmpty ? tr("Saved area") : title, bounds: area.bounds, places: wanted, created: .now)
        guard let context = try? JSONEncoder().encode(details) else { return }
        let corners = MLNCoordinateBounds(sw: CLLocationCoordinate2D(latitude: area.bounds.south, longitude: area.bounds.west),
                                          ne: CLLocationCoordinate2D(latitude: area.bounds.north, longitude: area.bounds.east))
        let region = MLNTilePyramidOfflineRegion(styleURL: Self.style, bounds: corners, fromZoomLevel: Double(area.minimumZoom), toZoomLevel: Double(OfflineArea.maxZoom))
        preparing = details.name
        notice = nil
        MLNOfflineStorage.shared.addPack(for: region, withContext: context) { [weak self] pack, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.preparing = nil
                guard let pack else { self.notice = "Waypoint couldn't prepare this map area. Check your connection and try again."; return }
                self.add(pack, details)
                self.resume(details.id)
            }
        }
    }

    func resume(_ id: UUID) {
        guard let pack = packs[id], let region = regions.first(where: { $0.id == id }) else { return }
        change(id) { $0.problem = nil; $0.placesProblem = nil }
        if !region.complete { change(id) { $0.active = true }; pack.resume() }
        if region.wantsPlaces, region.placesBytes == nil { savePlaces(region) }
    }
    func pause(_ id: UUID) {
        packs[id]?.suspend()
        placeTasks.removeValue(forKey: id)?.cancel()
        change(id) { $0.active = false; $0.placesProgress = nil }
    }

    func remove(_ id: UUID, because reason: String? = nil) {
        guard let pack = packs[id] else { return }
        pause(id)
        MLNOfflineStorage.shared.removePack(pack) { [weak self] error in
            DispatchQueue.main.async {
                guard let self else { return }
                guard error == nil else { self.notice = "Waypoint couldn't remove this map area. Try again."; return }
                self.packs[id] = nil
                self.regions.removeAll { $0.id == id }
                if let reason { self.notice = reason }
                Task { await self.places.remove(id) }
            }
        }
    }

    private func update(_ pack: MLNOfflinePack, failed: Bool) {
        guard pack.state != .invalid, let id = Self.details(pack)?.id, let known = packs[id] else { return }
        if failed {
            known.suspend()
            change(id) { $0.active = false; $0.problem = "Download paused. Check your connection, then resume it." }
            return
        }
        let progress = pack.progress
        if progress.countOfBytesCompleted > UInt64(OfflineArea.maxBytes) || progress.countOfTilesCompleted > UInt64(OfflineArea.maxTiles) {
            remove(id, because: "This area exceeded the 3,000 tile or 50 MB limit. Zoom in and try again.")
            return
        }
        change(id) {
            $0.complete = pack.state == .complete
            $0.active = pack.state == .active
            $0.tiles = progress.countOfTilesCompleted
            $0.bytes = progress.countOfBytesCompleted
            // Until every file is known the total still grows, so no percentage is shown.
            let exact = progress.countOfResourcesExpected > 0 && progress.maximumResourcesExpected == progress.countOfResourcesExpected
            $0.progress = $0.complete ? 1 : exact ? Double(progress.countOfResourcesCompleted) / Double(progress.countOfResourcesExpected) : nil
            if $0.complete { $0.problem = nil }
        }
    }

    private func savePlaces(_ region: Region) {
        guard placeTasks[region.id] == nil else { return }
        let id = region.id, source = source, places = places
        change(id) { $0.placesProgress = 0 }
        placeTasks[id] = Task { [weak self] in
            var problem: String?, bytes: Int?
            do {
                let found = try await source.places(in: region.bounds) { done in await self?.change(id) { if $0.placesProgress != nil { $0.placesProgress = done } } }
                try Task.checkCancellation()
                bytes = try await places.save(id, bounds: region.bounds, places: found)
            } catch PlaceArchiveError.noRegion { problem = "Open place names do not cover this whole area yet." }
            catch PlaceArchiveError.areaTooLarge, PlaceArchiveError.tooManyPlaces, OfflinePlacesError.tooManyPlaces, OfflinePlacesError.tooLarge { problem = "This area has too many places to save. Zoom in and try again." }
            catch OfflinePlacesError.full { problem = "Place storage is full. Remove an area and try again." }
            catch { problem = "Open place names couldn't be saved. Resume the area to try again." }
            guard let self else { return }
            // Paused or removed meanwhile: keep nothing half finished.
            if Task.isCancelled || self.packs[id] == nil { if bytes != nil { await places.remove(id) }; return }
            self.placeTasks[id] = nil
            self.change(id) { $0.placesProgress = nil; $0.placesBytes = bytes; $0.placesProblem = problem }
        }
    }
}
