import Foundation

public struct MapService: Sendable {
    public typealias Loader = @Sendable (_ request: URLRequest, _ limit: Int) async throws -> Data
    private let load: Loader

    public init(load: @escaping Loader = { try await MapService.download($0, limit: $1) }) { self.load = load }

    /// Request URLs carry coordinates and search text, so nothing is cached on disk and no cookies are kept.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        return URLSession(configuration: configuration)
    }()

    public func search(_ query: String, near: Coordinate?) async throws -> [Place] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 256 else { return [] }
        var components = URLComponents(string: "https://photon.komoot.io/api/")!
        components.queryItems = [URLQueryItem(name: "q", value: trimmed),
                                 URLQueryItem(name: "limit", value: "8"),
                                 URLQueryItem(name: "lang", value: "en")]
        if let near, near.isValid {
            components.queryItems! += [URLQueryItem(name: "lat", value: String(near.latitude)),
                                       URLQueryItem(name: "lon", value: String(near.longitude))]
        }
        return try Self.decodePlaces(await fetch(components.url!, limit: 2 * 1024 * 1024, timeout: 9))
    }

    public func routeData(from: Coordinate, to: Coordinate, mode: TravelMode, imperial: Bool = false) async throws -> Data {
        func route(_ url: URL) async throws -> Data {
            try RoutePreparation.prepare(await fetch(url, limit: 8 * 1024 * 1024), expectedOrigin: from, expectedDestination: to, imperial: imperial)
        }
        let url = try Self.routeURL(from: from, to: to, mode: mode)
        do { return try await route(url) } catch let primary as ServiceError {
            // Valhalla also routes cars. An answer such as "no route" is final; only a failed connection falls back.
            guard case .connection = primary, mode == .car else { throw primary }
            do { return try await route(Self.valhallaURL(from: from, to: to, mode: mode)) }
            catch ServiceError.connection { throw primary }
        }
    }

    /// Up to three different ways to go. `secondProvider` also asks Valhalla for car routes when OSRM offers few,
    /// and is off for the checks that repeat while driving because that server limits requests.
    public func routeOptions(from: Coordinate, to: Coordinate, mode: TravelMode, imperial: Bool = false, secondProvider: Bool = true) async throws -> [RouteOption] {
        func options(_ url: URL) async throws -> [RouteOption] {
            try RoutePreparation.options(await fetch(url, limit: 8 * 1024 * 1024), expectedOrigin: from, expectedDestination: to, imperial: imperial)
        }
        let valhalla = try Self.valhallaURL(from: from, to: to, mode: mode, alternates: 2)
        guard mode == .car else { return RouteChoice.worthOffering(try await options(valhalla)) }
        var found: [RouteOption]
        do { found = try await options(Self.routeURL(from: from, to: to, mode: mode, alternatives: true)) } catch let primary as ServiceError {
            guard case .connection = primary, secondProvider else { throw primary }
            do { return RouteChoice.worthOffering(try await options(valhalla)) } catch ServiceError.connection { throw primary }
        }
        if secondProvider, found.count < RouteChoice.limit {
            do {
                for extra in try await options(valhalla) where found.count < RouteChoice.limit {
                    if !found.contains(where: { RouteChoice.sameWay($0.points, extra.points) }) { found.append(extra) }
                }
            } catch is CancellationError { throw CancellationError() } catch {}
        }
        return RouteChoice.worthOffering(found)
    }

    /// Public-transport trips from Transitous, which merges open timetable feeds. Asked for only when the sheet is opened.
    public func transit(from: Coordinate, to: Coordinate) async throws -> [TransitTrip] {
        try TransitTrip.decode(await fetch(Self.transitURL(from: from, to: to), limit: 4 * 1024 * 1024, timeout: 30))
    }

    public static func transitURL(from: Coordinate, to: Coordinate) throws -> URL {
        guard from.isValid, to.isValid else { throw ServiceError.invalidCoordinate }
        var components = URLComponents(string: "https://api.transitous.org/api/v1/plan")!
        components.queryItems = [URLQueryItem(name: "fromPlace", value: "\(from.latitude),\(from.longitude)"),
                                 URLQueryItem(name: "toPlace", value: "\(to.latitude),\(to.longitude)"),
                                 URLQueryItem(name: "numItineraries", value: "4"), URLQueryItem(name: "transitModes", value: "TRANSIT")]
        return components.url!
    }

    /// The posted limit from OpenStreetMap through the public Overpass API. Sends only the current position.
    public func speedLimit(at point: Coordinate) async throws -> Int? {
        try SpeedLimit.nearest(in: await load(Self.speedLimitRequest(at: point), 512 * 1024), to: point)
    }

    public static func speedLimitRequest(at point: Coordinate) throws -> URLRequest {
        guard point.isValid else { throw ServiceError.invalidCoordinate }
        let position = String(format: "%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), point.latitude, point.longitude)
        let query = "[out:json][timeout:8];way(around:25,\(position))[highway][maxspeed];out tags geom 8;"
        var request = request(URL(string: "https://overpass-api.de/api/interpreter")!, timeout: 12)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(("data=" + query.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!).utf8)
        return request
    }

    public static func routeURL(from: Coordinate, to: Coordinate, mode: TravelMode, alternatives: Bool = false) throws -> URL {
        guard from.isValid, to.isValid else { throw ServiceError.invalidCoordinate }
        if mode == .car {
            return URL(string: "https://router.project-osrm.org/route/v1/driving/\(from.longitude),\(from.latitude);\(to.longitude),\(to.latitude)?overview=full&geometries=polyline6&steps=true\(alternatives ? "&alternatives=3" : "")")!
        }
        return try valhallaURL(from: from, to: to, mode: mode)
    }

    static func valhallaURL(from: Coordinate, to: Coordinate, mode: TravelMode, alternates: Int = 0) throws -> URL {
        guard from.isValid, to.isValid else { throw ServiceError.invalidCoordinate }
        let payload: [String: Any] = [
            "locations": [["lat": from.latitude, "lon": from.longitude], ["lat": to.latitude, "lon": to.longitude]],
            "costing": mode.costing, "format": "osrm", "shape_format": "polyline6", "alternates": alternates,
            "units": "kilometers", "language": "en-US"
        ]
        let json = try JSONSerialization.data(withJSONObject: payload)
        var components = URLComponents(string: "https://valhalla1.openstreetmap.de/route")!
        components.queryItems = [URLQueryItem(name: "json", value: String(decoding: json, as: UTF8.self))]
        return components.url!
    }

    public static func decodePlaces(_ data: Data) throws -> [Place] {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = root["features"] as? [[String: Any]], features.count <= 8 else {
            throw ServiceError.invalidResponse
        }
        var ids = Set<String>()
        return try features.compactMap { feature in
            guard let geometry = feature["geometry"] as? [String: Any],
                  let point = geometry["coordinates"] as? [Double], point.count == 2,
                  let properties = feature["properties"] as? [String: Any] else { throw ServiceError.invalidResponse }
            let coordinate = Coordinate(latitude: point[1], longitude: point[0])
            guard coordinate.isValid else { throw ServiceError.invalidCoordinate }
            let name = clean(properties["name"] as? String ?? properties["street"] as? String ?? "Dropped pin")
            let address = ["housenumber", "street", "district", "city", "country"].compactMap {
                properties[$0] as? String
            }.map(clean).filter { !$0.isEmpty }.joined(separator: ", ")
            let id = "\(properties["osm_type"] ?? "point"):\(properties["osm_id"] ?? "\(point[0]),\(point[1])")"
            guard ids.insert(id).inserted else { return nil }
            return Place(id: id, name: name, address: address, coordinate: coordinate,
                         kind: clean(properties["osm_value"] as? String ?? "place"), source: "Photon · OpenStreetMap")
        }
    }

    private func fetch(_ url: URL, limit: Int, timeout: TimeInterval = 25) async throws -> Data {
        try await load(Self.request(url, timeout: timeout), limit)
    }

    static func request(_ url: URL, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: timeout)
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0"
        request.setValue("WaypointiOS/\(version) (https://github.com/the-geeky-couldron/waypoint)", forHTTPHeaderField: "User-Agent")
        return request
    }

    public static func download(_ request: URLRequest, limit: Int) async throws -> Data {
        do {
            let (bytes, response) = try await session.bytes(for: request)
            guard let response = response as? HTTPURLResponse else { throw ServiceError.invalidResponse }
            // A server that ignores the range would send the whole file.
            let expected = request.value(forHTTPHeaderField: "Range") == nil ? 200 : 206
            guard response.statusCode == expected else { throw ServiceError.http(response.statusCode) }
            guard response.expectedContentLength <= limit else { throw ServiceError.tooLarge }
            var data = Data()
            for try await byte in bytes {
                try Task.checkCancellation()
                guard data.count < limit else { throw ServiceError.tooLarge }
                data.append(byte)
            }
            return data
        } catch let error as URLError {
            if error.code == .cancelled { throw CancellationError() }
            throw ServiceError.connection(ConnectionProblem(error))
        }
    }
}

func clean(_ text: String) -> String {
    String(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(200))
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
