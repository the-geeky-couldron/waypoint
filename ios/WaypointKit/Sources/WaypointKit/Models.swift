import Foundation

public struct Coordinate: Codable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    public init(latitude: Double, longitude: Double) {
        self.latitude = latitude
        self.longitude = longitude
    }

    public var isValid: Bool {
        latitude.isFinite && longitude.isFinite && (-90...90).contains(latitude) && (-180...180).contains(longitude)
    }

    public func distance(to other: Coordinate) -> Double {
        let radians = Double.pi / 180
        let lat = (other.latitude - latitude) * radians
        let lon = (other.longitude - longitude) * radians
        let a = pow(sin(lat / 2), 2) + cos(latitude * radians) * cos(other.latitude * radians) * pow(sin(lon / 2), 2)
        return 6_371_000 * 2 * atan2(sqrt(max(0, min(1, a))), sqrt(max(0, 1 - a)))
    }

    /// The direction of `other`, in degrees clockwise from north.
    public func bearing(to other: Coordinate) -> Double {
        let radians = Double.pi / 180, turn = (other.longitude - longitude) * radians
        let y = sin(turn) * cos(other.latitude * radians)
        let x = cos(latitude * radians) * sin(other.latitude * radians) - sin(latitude * radians) * cos(other.latitude * radians) * cos(turn)
        return (atan2(y, x) / radians + 360).truncatingRemainder(dividingBy: 360)
    }
}

public struct Place: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let address: String
    public let coordinate: Coordinate
    public let kind: String
    public let source: String

    public init(id: String, name: String, address: String, coordinate: Coordinate, kind: String = "place", source: String = "") {
        self.id = id
        self.name = name
        self.address = address
        self.coordinate = coordinate
        self.kind = kind
        self.source = source
    }

    private enum CodingKeys: String, CodingKey { case id, name, address, coordinate, kind, source }
    public func renamed(_ value: String) -> Self? {
        guard let name = QuestBook.title(value, limit: 80) else { return nil }
        return Self(id: id, name: name, address: address, coordinate: coordinate, kind: kind, source: source)
    }
    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        address = try values.decode(String.self, forKey: .address)
        coordinate = try values.decode(Coordinate.self, forKey: .coordinate)
        kind = try values.decodeIfPresent(String.self, forKey: .kind) ?? "place"
        source = try values.decodeIfPresent(String.self, forKey: .source) ?? ""
    }
}

public enum TravelMode: String, CaseIterable, Codable, Sendable {
    case car, motorcycle, bicycle, walk

    /// Shown while a route is being planned, worded whole because languages order it differently.
    public var findingRoute: String {
        switch self {
        case .car: return "Finding a driving route…"
        case .motorcycle: return "Finding a motorcycle route…"
        case .bicycle: return "Finding a cycling route…"
        case .walk: return "Finding a walking route…"
        }
    }
    public var title: String {
        switch self {
        case .car: return "Car"
        case .motorcycle: return "Motorcycle"
        case .bicycle: return "Bicycle"
        case .walk: return "Walk"
        }
    }

    public var costing: String {
        switch self {
        case .car: return "auto"
        case .motorcycle: return "motorcycle"
        case .bicycle: return "bicycle"
        case .walk: return "pedestrian"
        }
    }
}

/// Why a map service could not be reached. System text such as "TLS error" does not tell people what to try.
public enum ConnectionProblem: Equatable, Sendable {
    case clock, secure, unreachable, slow, failed

    public init(_ error: URLError) {
        switch error.code {
        case .serverCertificateHasBadDate, .serverCertificateNotYetValid: self = .clock
        case .secureConnectionFailed, .serverCertificateUntrusted, .serverCertificateHasUnknownRoot,
             .clientCertificateRejected, .clientCertificateRequired: self = .secure
        case .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed, .dataNotAllowed,
             .internationalRoamingOff, .callIsActive: self = .unreachable
        case .timedOut: self = .slow
        default: self = .failed
        }
    }

    public var message: String {
        switch self {
        case .clock: return "Couldn’t make a secure connection to the map service. Check that your phone’s date and time are correct."
        case .secure: return "Couldn’t make a secure connection to the map service. Try another network, or try again later."
        case .unreachable: return "Couldn’t reach the map service. Check your internet connection."
        case .slow: return "The map service took too long to respond. Try again."
        case .failed: return "The connection to the map service failed. Check your connection and try again."
        }
    }
}

public enum ServiceError: LocalizedError {
    case invalidResponse, invalidCoordinate, invalidQuery, noRoute, tooLarge, http(Int), connection(ConnectionProblem)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse: return "The map service returned an invalid response. Please try again."
        case .invalidCoordinate: return "A valid location is needed. Tap Locate and try again."
        case .invalidQuery: return "Use a place name or address of up to 256 characters."
        case .noRoute: return "No route found. Choose another destination."
        case .tooLarge: return "The map response is too large. Try a shorter route."
        case .http(429): return "Service is busy. Try again shortly."
        case .http: return "The map service is unavailable. Check your connection and try again."
        case .connection(let problem): return problem.message
        }
    }
}
