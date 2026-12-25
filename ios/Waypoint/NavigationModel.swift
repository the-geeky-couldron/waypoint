import Combine
import CoreLocation
import FerrostarCore
import FerrostarCoreFFI
import Observation
import SwiftUI
import WaypointKit

struct RoutingProvider: CustomRouteProvider {
    let mode: TravelMode
    var imperial = false
    var onFailure: (@Sendable () async -> Void)?

    func getRoutes(userLocation: UserLocation, waypoints: [Waypoint]) async throws -> [Route] {
        guard let destination = waypoints.last else { throw ServiceError.noRoute }
        let origin = userLocation.coordinates
        do {
            let data = try await NavigationModel.mapService.routeData(
                from: Coordinate(latitude: origin.lat, longitude: origin.lng),
                to: Coordinate(latitude: destination.coordinate.lat, longitude: destination.coordinate.lng), mode: mode, imperial: imperial)
            try Task.checkCancellation()
            return [try Self.route(data, from: origin, to: destination.coordinate)]
        } catch {
            if !Task.isCancelled { await onFailure?() }
            throw error
        }
    }
    static func route(_ data: Data, from: GeographicCoordinate, to: GeographicCoordinate) throws -> Route {
        try createRouteFromOsrmRoute(routeData: data, waypoints: [Waypoint(coordinate: from, kind: .break), Waypoint(coordinate: to, kind: .break)], polylinePrecision: 6)
    }
}

@MainActor @Observable
final class NavigationModel: NSObject {
    /// The chosen world in its current day or night appearance.
    var world: World {
        get { selectedWorld.at(night: night) }
        set { selectedWorld = newValue }
    }
    private var selectedWorld: World {
        didSet { UserDefaults.standard.set(selectedWorld.id, forKey: "world"); cameraRequest = UUID() }
    }
    var mapAppearance = MapAppearance(rawValue: UserDefaults.standard.string(forKey: "mapAppearance") ?? "") ?? .automatic {
        didSet { UserDefaults.standard.set(mapAppearance.rawValue, forKey: "mapAppearance"); refreshAppearance() }
    }
    private(set) var night = false
    func refreshAppearance() {
        let night = mapAppearance.isNight()
        if self.night != night { self.night = night }
    }
    var saved: [Place] {
        didSet { persist(saved, key: "saved") }
    }
    var recent: [Place] {
        didSet { persist(recent, key: "recent") }
    }
    var mode: TravelMode {
        didSet { UserDefaults.standard.set(mode.rawValue, forKey: "mode"); location.mode = mode }
    }
    var destination: Place?
    var route: Route? { didSet { if route == nil { routeOptions = []; driveAlternatives = []; chosenOption = nil } } }
    /// A way to go that can be picked from the chips or on the map.
    struct OfferedRoute: Identifiable { let id = UUID(); let option: RouteOption; let route: Route }
    private(set) var routeOptions: [OfferedRoute] = []
    private(set) var driveAlternatives: [OfferedRoute] = []
    private(set) var chosenOption: UUID?
    private(set) var switchingRoute = false
    /// Routes drawn quietly beside the chosen one.
    var otherRoutes: [OfferedRoute] {
        if navigating { return driveAlternatives }
        return routeOptions.count < 2 ? [] : routeOptions.filter { $0.id != chosenOption }
    }
    @ObservationIgnored private var routeOrigin: Coordinate?
    @ObservationIgnored private var alternativesTask: Task<Void, Never>?
    @ObservationIgnored private var switchTask: Task<Void, Never>?
    var navigation: NavigationState?
    var navigating = false { didSet { quests.quiet = navigating } }
    var routing = false
    var message: String?
    var fix: CLLocation?
    var locationProblem: String?
    var gpsStale = false
    var cameraRequest = UUID()
    var followLocation = true
    @ObservationIgnored private var followPolicy = MapFollowPolicy()
    private var tiltOverride = UserDefaults.standard.object(forKey: "tilted") as? Bool
    var tilted: Bool {
        get { tiltOverride ?? world.defaultTilted }
        set { tiltOverride = newValue; UserDefaults.standard.set(newValue, forKey: "tilted"); cameraRequest = UUID() }
    }
    var muted = false
    var mapError: String?
    var mapReloadRequest = UUID()
    var city = "Map preview"
    var pendingImport: NavigationImport?
    var questPlaceDraft: Place?
    /// Set when a quest pin is tapped. No ID means several quests share the spot.
    var questRequest: QuestRequest?
    struct QuestRequest: Equatable { let id = UUID(); let quest: UUID? }
    func openQuests(_ quest: UUID?) { questRequest = QuestRequest(quest: quest) }
    /// Open places drawn as pins: the nearby screen's results while it is open, otherwise those around the map.
    var placePins: [NearbyPlace] { navigating ? [] : nearbyResults ?? Array(browsePlaces.prefix(pinLimit)) }
    var nearbyResults: [NearbyPlace]?
    private var browsePlaces = [NearbyPlace]()
    private var pinLimit = 0
    var showPlacePins = UserDefaults.standard.object(forKey: "openPlacePins") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showPlacePins, forKey: "openPlacePins"); refreshPlacePins() }
    }
    var placePhotos = UserDefaults.standard.bool(forKey: "placePhotos") {
        didSet { UserDefaults.standard.set(placePhotos, forKey: "placePhotos") }
    }
    /// When off, a map that follows turns with the traveller.
    var northUp = UserDefaults.standard.bool(forKey: "northUp") {
        didSet { UserDefaults.standard.set(northUp, forKey: "northUp") }
    }
    var controlSize = UserDefaults.standard.string(forKey: "controlSize").flatMap(MapControlSize.init) ?? .standard {
        didSet { UserDefaults.standard.set(controlSize.rawValue, forKey: "controlSize") }
    }
    var controlSide = UserDefaults.standard.string(forKey: "controlSide").flatMap(MapControlSide.init) ?? .original {
        didSet { UserDefaults.standard.set(controlSide.rawValue, forKey: "controlSide") }
    }
    /// Map names that grow with the screen.
    var largerNames = UserDefaults.standard.bool(forKey: "largerNames") {
        didSet { UserDefaults.standard.set(largerNames, forKey: "largerNames") }
    }
    var nameStrength = UserDefaults.standard.object(forKey: "nameStrength") as? Int ?? MapLabelSizes.defaultStrength {
        didSet { UserDefaults.standard.set(nameStrength, forKey: "nameStrength") }
    }
    let cursors: Cursors
    /// Set when a place pin is tapped.
    var nearbyRequest: NearbyPlace?
    @ObservationIgnored private(set) var mapCenter: Coordinate?
    @ObservationIgnored private var pinsAt: (center: Coordinate, time: TimeInterval)?
    @ObservationIgnored private var pinsTask: Task<Void, Never>?
    let offline = OfflineMaps(places: NavigationModel.offlinePlaces, source: NavigationModel.nearbyPlaces)
    /// While someone frames an area to save, the map lies flat with north up.
    var choosingArea = false { didSet { if choosingArea { followLocation = false; chosenArea = nil } else { followPolicy.resume() } } }
    private(set) var chosenArea: OfflineArea?
    private(set) var removedPlace: (place: Place, index: Int)?
    let quests = QuestModel()
    var availableUpdate: IOSRelease?
    var updateStatus: String?
    static let arrival = "You have arrived at your destination."
    /// Where the destination card starts on the screen, so that a route is framed above it.
    @ObservationIgnored var cardTop: CGFloat?
    var checkingUpdates = false
    @ObservationIgnored private var lastUpdateCheck = UserDefaults.standard.object(forKey: "lastUpdateCheck") as? Date
    var headingDegrees: Double?
    var headingSource: HeadingSource = .none
    var imperial = UserDefaults.standard.bool(forKey: "imperial") {
        didSet { UserDefaults.standard.set(imperial, forKey: "imperial") }
    }
    var voiceEnabled = UserDefaults.standard.object(forKey: "voice") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(voiceEnabled, forKey: "voice")
            if navigating && muted == voiceEnabled { core?.spokenInstructionObserver.toggleMute(); muted = !voiceEnabled }
        }
    }
    var themedVoice = UserDefaults.standard.object(forKey: "themedVoice") as? Bool ?? true {
        didSet { UserDefaults.standard.set(themedVoice, forKey: "themedVoice") }
    }
    /// From 0 to 100, on top of the iPhone's own volume.
    var voiceVolume = UserDefaults.standard.object(forKey: "voiceVolume") as? Int ?? 100 {
        didSet { UserDefaults.standard.set(voiceVolume, forKey: "voiceVolume") }
    }
    var speedWarning = UserDefaults.standard.object(forKey: "speedWarning") as? Bool ?? true {
        didSet { UserDefaults.standard.set(speedWarning, forKey: "speedWarning"); if !speedWarning { clearSpeedLimit() } }
    }
    /// The posted limit in km/h, shown only while driving with guidance.
    private(set) var speedLimit: Int?
    private(set) var overSpeedLimit = false
    @ObservationIgnored private var speedMonitor = SpeedLimitMonitor()
    @ObservationIgnored private var speedTask: Task<Void, Never>?
    @ObservationIgnored private var speaker: WorldSpeechSynthesizer?
    var favoriteWorlds = UserDefaults.standard.stringArray(forKey: "favoriteWorlds") ?? ["los_santos"] {
        didSet { UserDefaults.standard.set(favoriteWorlds, forKey: "favoriteWorlds") }
    }
    @ObservationIgnored private let geocoder = CLGeocoder()
    @ObservationIgnored private var geocodedLocation: CLLocation?
    @ObservationIgnored private var geocoding = false
    var showWelcome = !UserDefaults.standard.bool(forKey: "onboarded")

    @ObservationIgnored let location = LocationSource()
    @ObservationIgnored private var core: FerrostarCore?
    @ObservationIgnored private var subscriptions = Set<AnyCancellable>()
    @ObservationIgnored private var coreSubscriptions = Set<AnyCancellable>()
    @ObservationIgnored private var routingTask: Task<Void, Never>?
    @ObservationIgnored private var requestID = UUID()
    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var importID = UUID()
    @ObservationIgnored private var searchService: PlaceSearch?

    nonisolated private static let loader: MapService.Loader = {
        #if DEBUG
        if TripFixture.active { return TripFixture.load }
        #endif
        return { try await MapService.download($0, limit: $1) }
    }()
    nonisolated static let mapService = MapService(load: loader)
    nonisolated static let offlinePlaces = OfflinePlaces(directory: URL.applicationSupportDirectory.appending(path: "OfflinePlaces"))
    nonisolated static let nearbyPlaces = NearbyPlaces(saved: offlinePlaces, load: loader)
    private static let preferenceKeys = ["world", "onboarded", "saved", "recent", "mode", "releaseNotesSeen", "favoriteWorlds", "voice", "themedVoice",
                                         "imperial", "tilted", "referral", "searchAliases", "lastUpdateCheck", "mapAppearance", "speedWarning", "voiceVolume", "openPlacePins", "placePhotos",
                                         "cursorModel", "cursorEnabled", "cursorTurns", "northUp", "controlSize", "controlSide", "largerNames", "nameStrength"]

    static var releaseID: String {
        AppPreferences.releaseID(version: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0",
                                 build: Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0")
    }
    var releaseNotesPending = false
    func markReleaseNotesSeen() {
        AppPreferences.markReleaseSeen(Self.releaseID, in: .standard)
        releaseNotesPending = false
    }

    func search(_ query: String, expanded: Bool = false) async throws -> PlaceSearchResult {
        if searchService == nil {
            let values = UserDefaults.standard.dictionary(forKey: "searchAliases") as? [String: String] ?? [:]
            let sources = PlaceSources(saved: Self.offlinePlaces, open: { query, near in
                guard let near else { return [] }
                return try await Self.nearbyPlaces.search(query, near: near)
            },
            standard: { try await Self.mapService.search($0, near: $1) })
            searchService = PlaceSearch(primary: { try await sources.find($0, near: $1) },
                fallback: { try await ApplePlaceSearch.find($0, near: $1) }, aliases: SearchAliases(values))
        }
        return try await searchService!.search(query, near: coordinate, local: saved + recent, expanded: expanded)
    }

    override init() {
        let defaults = UserDefaults.standard
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-waypoint-ui-testing") && !ProcessInfo.processInfo.arguments.contains("-waypoint-preserve-preferences") {
            for key in Self.preferenceKeys { defaults.removeObject(forKey: key) }
            if ProcessInfo.processInfo.arguments.contains("-waypoint-upgrade-fixture") {
                defaults.set(true, forKey: "onboarded")
                defaults.set("0.2.0.5", forKey: "releaseNotesSeen")
            }
        }
        #endif
        let existingInstall = Self.preferenceKeys.contains { defaults.object(forKey: $0) != nil }
        selectedWorld = World.all.first { $0.id == defaults.string(forKey: "world") } ?? World.all[0]
        saved = Self.restore("saved")
        recent = Self.restore("recent")
        mode = AppPreferences.travelMode(in: defaults)
        cursors = Cursors()
        super.init()
        quests.open = { [weak self] in self?.openQuests($0) }
        refreshAppearance()
        location.mode = mode
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-waypoint-ui-testing") && !ProcessInfo.processInfo.arguments.contains("-waypoint-preserve-preferences") {
            showWelcome = !defaults.bool(forKey: "onboarded")
            favoriteWorlds = ["los_santos"]
            imperial = false
            voiceEnabled = true
            tiltOverride = nil
            defaults.removeObject(forKey: "tilted")
            (showPlacePins, placePhotos, northUp, largerNames) = (true, false, false, false)
            (controlSize, controlSide, nameStrength) = (.standard, .original, MapLabelSizes.defaultStrength)
        }
        #endif
        releaseNotesPending = AppPreferences.prepareReleaseNotice(Self.releaseID, existingInstall: existingInstall, in: defaults)
        location.$fix.receive(on: DispatchQueue.main).sink { [weak self] in
            if self?.fix == nil && $0 != nil { self?.cameraRequest = UUID() }
            self?.fix = $0
            self?.gpsStale = $0.map { !LocationUpdateWatchdog.isFresh($0.timestamp) } ?? false
            if let fix = $0 { self?.updateCity(fix); self?.updateSpeedLimit(fix) }
        }.store(in: &subscriptions)
        location.$headingDegrees.receive(on: DispatchQueue.main).sink { [weak self] in self?.headingDegrees = $0 }.store(in: &subscriptions)
        location.$headingSource.receive(on: DispatchQueue.main).sink { [weak self] in self?.headingSource = $0 }.store(in: &subscriptions)
        location.$problem.receive(on: DispatchQueue.main).sink { [weak self] problem in
            guard let self else { return }
            self.locationProblem = problem
            if self.location.authorizationStatus == .denied || self.location.authorizationStatus == .restricted {
                self.stop()
            }
        }.store(in: &subscriptions)
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-waypoint-route-layout-fixture") {
            showWelcome = false
            releaseNotesPending = false
            select(Place(id: "layout-fixture", name: String(repeating: "Example public demonstration destination ", count: 5), address: String(repeating: "Example address for layout testing. ", count: 12), coordinate: Coordinate(latitude: 51.5, longitude: -0.12)))
        }
        if ProcessInfo.processInfo.arguments.contains("-waypoint-trip-fixture") { select(TripFixture.destination) }
        if ProcessInfo.processInfo.arguments.contains("-waypoint-skip-intro") { showWelcome = false; releaseNotesPending = false }
        if ProcessInfo.processInfo.arguments.contains("-waypoint-busy-location") {
            // Ten readings a second, as a phone sends them. The simulator reports only a position that changes.
            Task { [weak self] in
                while let self {
                    self.fix = CLLocation(coordinate: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12), altitude: 10, horizontalAccuracy: .random(in: 3...9), verticalAccuracy: 5, timestamp: Date())
                    try? await Task.sleep(for: .milliseconds(100))
                }
            }
        }
        if ProcessInfo.processInfo.arguments.contains("-waypoint-places-fixture") && !ProcessInfo.processInfo.arguments.contains("-waypoint-preserve-preferences") {
            let museum = Place(id: "public-museum", name: "Example public museum", address: "Public demonstration", coordinate: Coordinate(latitude: 51.5, longitude: -0.12))
            saved = [museum]
            if ProcessInfo.processInfo.arguments.contains("-waypoint-quest-fixture") { _ = quests.save(Quest(title: "Visit the museum", place: museum)) }
        }
        #endif
    }

    var coordinate: Coordinate? {
        fix.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
    }

    var hasFreshFix: Bool {
        guard let fix else { return false }
        return LocationUpdateWatchdog.isFresh(fix.timestamp) && (0...65).contains(fix.horizontalAccuracy) && locationProblem == nil
    }

    var bearing: Double? { headingSource == .course ? headingDegrees : routeBearing ?? headingDegrees }
    /// The direction of travel, when it is known well enough to tell one road at a junction from another.
    var roadHeading: Double? { (navigating ? routeBearing : nil) ?? (headingSource == .course ? headingDegrees : nil) }
    /// How many metres the scale bar's full width covers.
    var scaleMetres: Double?
    var fixLabel: String {
        if let fix, hasFreshFix { return "GPS ±\(Int(fix.horizontalAccuracy.rounded())) m · \(tr(mode.title))" }
        return tr(fix == nil ? "Map preview" : "Finding GPS") + " · " + tr(mode.title)
    }
    var speedText: String {
        guard hasFreshFix, let fix, fix.speed >= 0 else { return "—" }
        return "\(Int((fix.speed * (imperial ? 2.23694 : 3.6)).rounded()))"
    }
    func distanceText(_ metres: Double) -> String {
        if imperial { return metres < 1609.344 ? "\(Int((metres * 3.28084).rounded())) ft" : String(format: "%.1f mi", locale: .current, metres / 1609.344) }
        return metres < 1000 ? "\(Int(metres.rounded())) m" : String(format: "%.1f km", locale: .current, metres / 1000)
    }
    func clearPlaces() { saved = []; recent = []; removedPlace = nil }
    func toggleFavorite(_ world: World) {
        if favoriteWorlds.contains(world.id) { favoriteWorlds.removeAll { $0 == world.id } }
        else { favoriteWorlds.append(world.id) }
    }
    private func updateCity(_ fix: CLLocation) {
        guard hasFreshFix, !geocoding, geocodedLocation.map({ fix.distance(from: $0) > 1000 && fix.timestamp.timeIntervalSince($0.timestamp) > 30 }) ?? true else { return }
        geocoding = true
        geocodedLocation = fix
        city = city == "Map preview" ? "Current location" : city
        geocoder.reverseGeocodeLocation(fix) { [weak self] places, _ in
            Task { @MainActor in
                self?.geocoding = false
                if let place = places?.first { self?.city = place.locality ?? place.subAdministrativeArea ?? place.administrativeArea ?? "Current location" }
            }
        }
    }

    var duration: Double { navigation?.currentProgress?.durationRemaining ?? route?.steps.reduce(0) { $0 + $1.duration } ?? 0 }
    var distance: Double { navigation?.currentProgress?.distanceRemaining ?? route?.distance ?? 0 }
    /// Metres to the next turn, for bringing the map closer to it.
    var metresToTurn: Double? {
        if case .deviation = navigation?.currentDeviation { return nil }
        return navigation?.currentProgress?.distanceToNextManeuver
    }
    var instruction: String {
        if navigation?.isCalculatingNewRoute == true { return tr("Finding a new route") }
        if case .deviation = navigation?.currentDeviation { return tr("Checking your position for a new route") }
        return navigation?.currentVisualInstruction?.primaryContent.text
            ?? navigation?.currentStep?.instruction ?? tr("Follow the route")
    }

    /// The turn after the one being shown, so that quick successions are no surprise.
    var followingInstruction: String? {
        guard navigating, hasFreshFix, let navigation, !navigation.isCalculatingNewRoute, let steps = navigation.remainingSteps, steps.count > 2 else { return nil }
        if case .deviation = navigation.currentDeviation { return nil }
        return steps[1].visualInstructions.first?.primaryContent.text
    }

    func finishWelcome() {
        UserDefaults.standard.set(true, forKey: "onboarded")
        showWelcome = false
    }

    func locate() {
        location.request()
        followPolicy.resume()
        followLocation = true
        cameraRequest = UUID()
    }

    func mapGestureStarted() {
        followPolicy.gestureStarted(at: ElapsedClock.now)
        followLocation = false
    }
    func mapGestureEnded() { followPolicy.gestureEnded(at: ElapsedClock.now) }
    func refreshFollow() {
        if !choosingArea, followPolicy.shouldFollow(navigating: navigating, hasDestination: destination != nil, at: ElapsedClock.now), !followLocation {
            followLocation = true
            cameraRequest = UUID()
        }
    }

    func mapMoved(to center: Coordinate, zoom: Double, bounds: MapBounds) {
        mapCenter = center
        if choosingArea { chosenArea = OfflineArea(bounds: bounds, zoom: zoom) }
        let limit = NearbyPlace.pinLimit(zoom: zoom)
        if pinLimit != limit { pinLimit = limit }
        refreshPlacePins()
    }
    /// Looks for places again once the map has moved about a mile, and stays quiet for a while after finding none.
    func refreshPlacePins() {
        guard showPlacePins, !showWelcome else {
            pinsTask?.cancel()
            pinsAt = nil
            if !browsePlaces.isEmpty { browsePlaces = [] }
            return
        }
        guard !navigating, !routing, !choosingArea, nearbyResults == nil, pinLimit > 0, let center = mapCenter else { return }
        let now = ElapsedClock.now
        if let pinsAt, pinsAt.center.distance(to: center) < 1600, !browsePlaces.isEmpty || now - pinsAt.time < 60 { return }
        pinsTask?.cancel()
        pinsTask = Task {
            do { try await Task.sleep(for: .milliseconds(380)) } catch { return }
            pinsAt = (center, now)
            // Without a connection the last pins stay.
            guard let found = try? await Self.nearbyPlaces.nearby(center, category: .all), !Task.isCancelled else { return }
            browsePlaces = found
        }
    }

    func retryMap() {
        mapError = nil
        mapReloadRequest = UUID()
    }

    func offerImport(_ value: String) {
        cancelImport()
        guard !navigating else { message = "End your current navigation before opening a shared destination."; return }
        guard let proposal = NavigationSharing.parseText(value) else { message = "This destination link is invalid or unsupported. Paste the address instead."; return }
        pendingImport = proposal
    }
    func acceptImport(_ proposal: NavigationImport, openSearch: @escaping @MainActor (String) -> Void) {
        guard !navigating else { return }
        cancelImport()
        let ticket = importID
        func apply(_ proposal: NavigationImport) {
            guard !navigating else { return }
            switch proposal {
            case .point(let coordinate, let label): select(Place(id: "shared:\(UUID().uuidString)", name: label, address: "Shared destination", coordinate: coordinate)); preview()
            case .search(let query): openSearch(query)
            case .link: break
            }
        }
        guard case .link(let url) = proposal else { apply(proposal); return }
        message = "Opening the shared map link…"
        importTask = Task { [weak self] in
            do {
                let resolved = try await NavigationSharing.resolve(url)
                try Task.checkCancellation()
                guard let self, self.importID == ticket, !self.navigating else { return }
                self.importTask = nil
                self.message = nil
                if let resolved { apply(resolved) }
                else { self.message = "That link did not identify a supported destination. Paste the address instead." }
            } catch {
                guard let self, self.importID == ticket, !Task.isCancelled else { return }
                self.message = "The shared link could not be opened. Try again or paste the address."
            }
        }
    }
    private func cancelImport() { importID = UUID(); importTask?.cancel(); importTask = nil }

    func checkForUpdate(quiet: Bool = false) async {
        guard !checkingUpdates, !navigating else { return }
        if quiet && lastUpdateCheck.map({ Date().timeIntervalSince($0) < 86_400 }) == true { return }
        checkingUpdates = true
        defer { checkingUpdates = false }
        do {
            var request = URLRequest(url: ProjectLinks.releaseAPI, timeoutInterval: 20)
            request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            request.setValue("Waypoint-iOS", forHTTPHeaderField: "User-Agent")
            let (bytes, response) = try await URLSession.shared.bytes(for: request)
            guard let response = response as? HTTPURLResponse, response.statusCode == 200, response.expectedContentLength <= 2_000_000 else { throw ServiceError.invalidResponse }
            var data = Data()
            for try await byte in bytes { guard data.count < 2_000_000 else { throw ServiceError.tooLarge }; data.append(byte) }
            let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
            availableUpdate = try IOSRelease.newerRelease(in: data, currentVersion: version)
            lastUpdateCheck = Date()
            UserDefaults.standard.set(lastUpdateCheck, forKey: "lastUpdateCheck")
            updateStatus = availableUpdate.map { String(localized: "Version \($0.version) is available.") } ?? tr("You're up to date")
        } catch { if !quiet { updateStatus = tr("The update check failed. Try again later or open iOS releases.") } }
    }

    func select(_ place: Place) {
        guard !navigating else { return }
        cancelImport()
        cancelRoute()
        destination = place
        route = nil
        message = nil
        followLocation = false
        cameraRequest = UUID()
    }

    func changeMode(_ mode: TravelMode) {
        guard !navigating else { return }
        self.mode = mode
        cancelRoute()
        route = nil
    }

    func preview() {
        guard let destination else { return }
        cancelImport()
        guard hasFreshFix, let userLocation = location.lastLocation else {
            locate()
            message = "Waiting for a precise GPS position. Tap Preview route again when Locate has found you."
            return
        }
        cancelRoute()
        route = nil
        routing = true
        message = nil
        let id = UUID()
        requestID = id
        let provider = RoutingProvider(mode: mode, imperial: imperial, onFailure: { [weak self] in
            await self?.rerouteFailed(request: id)
        })
        let policy = GuidancePolicy(mode: mode)
        let config = SwiftNavigationControllerConfig(
            waypointAdvance: .waypointWithinRange(policy.waypointRadius),
            stepAdvanceCondition: stepAdvanceDistanceEntryAndExit(
                distanceToEndOfStep: 30, distanceAfterEndOfStep: 5, minimumHorizontalAccuracy: 32),
            arrivalStepAdvanceCondition: stepAdvanceDistanceToEndOfStep(distance: policy.arrivalDistance, minimumHorizontalAccuracy: 32),
            routeDeviationTracking: .staticThreshold(minimumHorizontalAccuracy: policy.deviationAccuracy, maxAcceptableDeviation: policy.deviationDistance),
            snappedLocationCourseFiltering: .snapToRoute
        )
        let speaker = WorldSpeechSynthesizer { @MainActor [weak self] in
            SpeechContext(world: self?.world ?? World.all[0], distance: self?.navigation?.currentProgress?.distanceToNextManeuver ?? 0,
                          themed: self?.themedVoice ?? false, imperial: self?.imperial ?? false, volume: self?.voiceVolume ?? 100)
        }
        self.speaker = speaker
        if voiceEnabled { speaker.prepare() }
        let engine = FerrostarCore(routeProvider: .customProvider(provider), locationProvider: location,
                                  navigationControllerConfig: config, networkSession: URLSession.shared,
                                  spokenInstructionObserver: SpokenInstructionObserver(synthesizer: speaker, isMuted: !voiceEnabled))
        engine.minimumTimeBeforeRecalculation = GuidancePolicy.recalculationDelay
        engine.minimumMovementBeforeRecalculation = GuidancePolicy.recalculationMovement
        engine.delegate = self
        core = engine
        coreSubscriptions.removeAll()
        engine.$state.receive(on: DispatchQueue.main).sink { [weak self] state in
            guard let self, self.navigating else { return }
            self.navigation = state
            if case .complete = state?.tripState {
                self.stop(arrived: true)
                self.message = Self.arrival
            }
        }.store(in: &coreSubscriptions)
        engine.$route.receive(on: DispatchQueue.main).sink { [weak self] route in
            if let route { self?.route = route }
        }.store(in: &coreSubscriptions)
        routingTask = Task { [weak self, mode, imperial] in
            do {
                let origin = Coordinate(latitude: userLocation.coordinates.lat, longitude: userLocation.coordinates.lng)
                let options = try await Self.mapService.routeOptions(from: origin, to: destination.coordinate, mode: mode, imperial: imperial)
                let offered = try Self.offer(options, from: origin, to: destination.coordinate)
                try Task.checkCancellation()
                guard let self, self.requestID == id, let first = offered.first else { return }
                self.routeOrigin = origin
                self.route = first.route
                self.routeOptions = offered
                self.chosenOption = first.id
                self.routing = false
                self.followLocation = false
                self.cameraRequest = UUID()
            } catch {
                guard let self, self.requestID == id, !Task.isCancelled else { return }
                self.routing = false
                self.message = error.localizedDescription
            }
        }
    }

    private static func offer(_ options: [RouteOption], from: Coordinate, to: Coordinate) throws -> [OfferedRoute] {
        try options.map { OfferedRoute(option: $0, route: try RoutingProvider.route($0.data, from: .init(lat: from.latitude, lng: from.longitude), to: .init(lat: to.latitude, lng: to.longitude))) }
    }
    private var position: Coordinate? {
        hasFreshFix ? fix.map { Coordinate(latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) } : nil
    }
    /// The chosen route from the traveller onwards.
    var routeAhead: [Coordinate] {
        guard case let .navigating(index, _, snapped, steps, _, _, _, _, _, _, _)? = navigation?.tripState, let first = steps.first else {
            return route?.geometry.map { Coordinate(latitude: $0.lat, longitude: $0.lng) } ?? []
        }
        let here = Coordinate(latitude: snapped.coordinates.lat, longitude: snapped.coordinates.lng)
        return RouteLine.ahead(on: first.geometry.map { Coordinate(latitude: $0.lat, longitude: $0.lng) }, from: here, hint: index.map { Int(min($0, 1_000_000)) })
            + steps.dropFirst().flatMap(\.geometry).map { Coordinate(latitude: $0.lat, longitude: $0.lng) }
    }
    /// The direction of the road being followed, for when GPS has no course yet.
    private var routeBearing: Double? {
        if case .deviation = navigation?.currentDeviation { return nil }
        guard navigating, case let .navigating(index, _, snapped, steps, _, _, _, _, _, _, _)? = navigation?.tripState, let first = steps.first else { return nil }
        return RouteLine.bearing(on: first.geometry.map { Coordinate(latitude: $0.lat, longitude: $0.lng) },
                                 at: Coordinate(latitude: snapped.coordinates.lat, longitude: snapped.coordinates.lng), hint: index.map { Int(min($0, 1_000_000)) })
    }

    /// Picks another route before the trip, or switches to one during it.
    func choose(_ id: UUID) {
        if navigating { switchRoute(to: id); return }
        guard !routing, let picked = routeOptions.first(where: { $0.id == id }) else { return }
        route = picked.route
        chosenOption = id
        cameraRequest = UUID()
    }

    private func watchAlternatives() {
        alternativesTask?.cancel()
        alternativesTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            while !Task.isCancelled, self?.navigating == true {
                await self?.refreshAlternatives()
                try? await Task.sleep(for: .seconds(RouteChoice.refreshDelay))
            }
        }
    }
    private func refreshAlternatives() async {
        guard let position, let destination, let progress = navigation?.currentProgress, let current = route, !switchingRoute,
              navigation?.isCalculatingNewRoute != true else { return }
        guard progress.distanceRemaining >= RouteChoice.minimumRemaining else { driveAlternatives = []; return }
        guard let options = try? await Self.mapService.routeOptions(from: position, to: destination.coordinate, mode: mode, imperial: imperial, secondProvider: false) else { return }
        let others = RouteChoice.whileGuiding(options, ahead: routeAhead, secondsLeft: progress.durationRemaining)
        guard navigating, !Task.isCancelled, route == current, let offered = try? Self.offer(others, from: position, to: destination.coordinate) else { return }
        driveAlternatives = offered
    }
    private func switchRoute(to id: UUID) {
        guard !switchingRoute, let picked = driveAlternatives.first(where: { $0.id == id }), let destination else { return }
        switchingRoute = true
        message = "Switching route…"
        switchTask = Task { [weak self, mode, imperial] in
            defer { self?.switchingRoute = false }
            do {
                // The picked line began at an older position, so ask again from here and take the route that follows it.
                guard let position = self?.position else { throw ServiceError.noRoute }
                let fresh = try await Self.mapService.routeOptions(from: position, to: destination.coordinate, mode: mode, imperial: imperial, secondProvider: false)
                guard let best = RouteChoice.following(picked.option, in: fresh, from: position) else { throw ServiceError.noRoute }
                let route = try RoutingProvider.route(best.data, from: .init(lat: position.latitude, lng: position.longitude),
                                                      to: .init(lat: destination.coordinate.latitude, lng: destination.coordinate.longitude))
                try Task.checkCancellation()
                guard let self, self.navigating, self.destination?.id == destination.id, let core = self.core else { return }
                try core.startNavigation(route: route)
                self.driveAlternatives = []
                self.message = "Route changed."
            } catch {
                if !Task.isCancelled { self?.message = "Couldn’t switch routes." }
            }
        }
    }

    func start() {
        if !navigating, let position, let routeOrigin, route != nil, position.distance(to: routeOrigin) > 100 {
            preview()
            message = "Updating the route from your current position. Start when it’s ready."
            return
        }
        guard let route, let core, hasFreshFix else {
            message = "Wait for a precise GPS position before starting navigation."
            return
        }
        do {
            cancelImport()
            location.navigating = true
            navigating = true
            if core.spokenInstructionObserver.isMuted == voiceEnabled { core.spokenInstructionObserver.toggleMute() }
            muted = core.spokenInstructionObserver.isMuted
            try core.startNavigation(route: route)
            watchAlternatives()
            followPolicy.resume()
            followLocation = true
            cameraRequest = UUID()
            UIApplication.shared.isIdleTimerDisabled = true
            if let destination {
                recent = Array(([destination] + recent.filter { $0.id != destination.id }).prefix(20))
            }
        } catch {
            navigating = false
            location.navigating = false
            message = "Navigation could not start. Preview the route and try again."
        }
    }

    func stop(arrived: Bool = false) {
        cancelImport()
        cancelRoute()
        navigating = false
        alternativesTask?.cancel(); alternativesTask = nil
        switchTask?.cancel(); switchTask = nil
        coreSubscriptions.removeAll()
        // The arrival line is still being spoken, so its speaker stays until something else ends it.
        speaker?.finishing = arrived
        core?.stopNavigation()
        core = nil
        if !arrived { speaker?.stopSpeaking(at: .immediate); speaker = nil }
        clearSpeedLimit()
        location.navigating = false
        navigation = nil
        route = nil
        muted = false
        UIApplication.shared.isIdleTimerDisabled = false
        location.startUpdating()
    }

    func clearDestination() {
        stop()
        destination = nil
        followPolicy.resume()
        followLocation = true
        cameraRequest = UUID()
    }

    /// Asks for the posted limit now and then, and warns once when the driver is clearly over it.
    private func updateSpeedLimit(_ fix: CLLocation) {
        guard navigating, speedWarning, mode == .car else { clearSpeedLimit(); return }
        guard hasFreshFix else { return }
        let point = Coordinate(latitude: fix.coordinate.latitude, longitude: fix.coordinate.longitude), now = ElapsedClock.now
        if speedTask == nil, speedMonitor.shouldLookUp(from: point, at: now) {
            speedTask = Task { [weak self] in
                var found: Int?? = .none
                do { found = .some(try await Self.mapService.speedLimit(at: point)) } catch {}
                guard let self, !Task.isCancelled else { return }
                self.speedTask = nil
                if let limit = found { self.speedMonitor.found(limit, at: point) } else { self.speedMonitor.lookupFailed(at: point) }
                self.showSpeedLimit()
            }
        }
        let alert = speedMonitor.update(metresPerSecond: fix.speed, at: now)
        showSpeedLimit()
        if alert, voiceEnabled, let limit = speedMonitor.limit {
            speaker?.announce("Speed limit \(SpeedLimit.display(limit, imperial: imperial)). Slow down.")
        }
    }
    private func showSpeedLimit() {
        if speedLimit != speedMonitor.limit { speedLimit = speedMonitor.limit }
        if overSpeedLimit != speedMonitor.isOver { overSpeedLimit = speedMonitor.isOver }
    }
    private func clearSpeedLimit() {
        speedTask?.cancel(); speedTask = nil
        speedMonitor = SpeedLimitMonitor()
        showSpeedLimit()
    }

    func removeSaved(_ place: Place) {
        guard let index = saved.firstIndex(where: { $0.id == place.id }) else { return }
        removedPlace = (saved[index], index)
        saved.remove(at: index)
    }
    func undoRemoval() {
        guard let removed = removedPlace else { return }
        saved = saved.restoring(removed.place, at: removed.index)
        removedPlace = nil
    }
    func forgetRemoval() { removedPlace = nil }
    func toggleSaved(_ place: Place) {
        if saved.contains(where: { $0.id == place.id }) { saved.removeAll { $0.id == place.id } }
        else { saved = Array(([place] + saved).prefix(200)) }
    }
    func renameSaved(_ id: String, name: String) -> Bool {
        guard let index = saved.firstIndex(where: { $0.id == id }), let place = saved[index].renamed(name) else { return false }
        saved[index] = place
        if destination?.id == id { destination = place }
        recent = recent.map { $0.id == id ? place : $0 }
        return true
    }

    func toggleMute() {
        voiceEnabled.toggle()
    }

    func sceneChanged(_ phase: ScenePhase) {
        if phase == .background { location.setForeground(false) }
        if phase == .active { location.setForeground(true) }
    }

    func checkGPS() {
        gpsStale = fix.map { !LocationUpdateWatchdog.isFresh($0.timestamp) } ?? false
        location.refreshIfNeeded()
    }

    private func cancelRoute() {
        requestID = UUID()
        routingTask?.cancel()
        routingTask = nil
        routing = false
    }

    private func rerouteFailed(request: UUID) {
        guard requestID == request, navigating else { return }
        message = "Couldn't update the route. Keeping the current route; another attempt will follow as you move."
    }

    private func persist(_ places: [Place], key: String) {
        if let data = try? JSONEncoder().encode(places) { UserDefaults.standard.set(data, forKey: key) }
    }

    private static func restore(_ key: String) -> [Place] {
        UserDefaults.standard.data(forKey: key).map(StoredPlaces.decode) ?? []
    }
}

extension NavigationModel: FerrostarCoreDelegate {
    nonisolated func core(_ core: FerrostarCore, didStartWith route: Route) {}

    nonisolated func core(_ core: FerrostarCore, correctiveActionForDeviation deviation: DeviationKind,
              remainingWaypoints waypoints: [Waypoint]) -> CorrectiveAction {
        // Ferrostar 0.59 invokes synchronous deviation decisions on the main queue.
        MainActor.assumeIsolated {
            self.core === core && navigating && hasFreshFix ? .getNewRoutes(waypoints: waypoints) : .doNothing
        }
    }

    nonisolated func core(_ core: FerrostarCore, loadedAlternateRoutes routes: [Route]) {
        Task { @MainActor [weak self] in
            guard let self, self.core === core, self.navigating, let route = routes.first else { return }
            do { try core.startNavigation(route: route); self.message = nil }
            catch { self.message = "Could not start the recalculated route. Stop and preview again when safe." }
        }
    }
}
