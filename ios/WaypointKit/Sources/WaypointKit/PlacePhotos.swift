import Foundation

public struct PlacePhoto: Equatable, Sendable {
    public let image: URL, page: URL, title: String, author: String, license: String
    public var credit: String { "\(author.isEmpty ? title : author) · \(license)" }
}

/// Freely licensed photos from Wikimedia Commons, off until someone turns them on.
public enum PlacePhotos {
    static func url(for place: NearbyPlace) -> URL {
        var parts = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        parts.queryItems = [("action", "query"), ("generator", "geosearch"), ("ggscoord", "\(place.coordinate.latitude)|\(place.coordinate.longitude)"),
                            ("ggsradius", "250"), ("ggslimit", "12"), ("ggsnamespace", "6"), ("prop", "coordinates|imageinfo"),
                            ("iiprop", "url|extmetadata"), ("iiurlwidth", "640"), ("format", "json")].map { URLQueryItem(name: $0.0, value: $0.1) }
        return parts.url!
    }

    public static func find(for place: NearbyPlace, load: MapService.Loader = { try await MapService.download($0, limit: $1) }) async throws -> PlacePhoto? {
        best(in: try await load(MapService.request(url(for: place), timeout: 12), 2 << 20), for: place)
    }
    public static func image(_ photo: PlacePhoto, load: MapService.Loader = { try await MapService.download($0, limit: $1) }) async throws -> Data {
        try await load(MapService.request(photo.image, timeout: 12), 6 << 20)
    }

    /// The closest photo that is named after the place and says who may use it.
    static func best(in data: Data, for place: NearbyPlace) -> PlacePhoto? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let pages = (root["query"] as? [String: Any])?["pages"] as? [String: Any] else { return nil }
        let wanted = words(place.name)
        guard !wanted.isEmpty else { return nil }
        let matches = pages.values.compactMap { page -> (rank: Double, photo: PlacePhoto)? in
            guard let page = page as? [String: Any], let title = page["title"] as? String, title.count <= 300,
                  let info = (page["imageinfo"] as? [[String: Any]])?.first, let details = info["extmetadata"] as? [String: Any],
                  let image = (info["thumburl"] as? String).flatMap(trusted),
                  let point = (page["coordinates"] as? [[String: Any]])?.first,
                  let latitude = (point["lat"] as? NSNumber)?.doubleValue, let longitude = (point["lon"] as? NSNumber)?.doubleValue else { return nil }
            func detail(_ key: String) -> String { ((details[key] as? [String: Any])?["value"] as? String).map(plain) ?? "" }
            let license = String(detail("LicenseShortName").prefix(60)), distance = place.coordinate.distance(to: Coordinate(latitude: latitude, longitude: longitude))
            let name = title.hasPrefix("File:") ? String(title.dropFirst(5)) : title
            let shared = wanted.intersection(words((name as NSString).deletingPathExtension)).count
            guard !license.isEmpty, distance <= 250, shared >= max(1, (wanted.count + 1) / 2),
                  let path = title.replacingOccurrences(of: " ", with: "_").addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "_.-:"))),
                  let page = URL(string: "https://commons.wikimedia.org/wiki/" + path) else { return nil }
            return (distance - Double(shared) * 40, PlacePhoto(image: image, page: page, title: name, author: String(detail("Artist").prefix(90)), license: license))
        }
        return matches.min { ($0.rank, $0.photo.title) < ($1.rank, $1.photo.title) }?.photo
    }

    static func trusted(_ text: String) -> URL? {
        guard let parts = URLComponents(string: text), parts.scheme?.lowercased() == "https", parts.host?.lowercased() == "upload.wikimedia.org",
              parts.user == nil, parts.password == nil, [nil, 443].contains(parts.port) else { return nil }
        return parts.url
    }
    private static func words(_ text: String) -> Set<String> {
        Set(PlaceMatcher.normalize(text).split(separator: " ").map(String.init).filter { $0.count >= 3 }).subtracting(["the", "and", "for", "place", "file", "commons"])
    }
    /// Credits arrive as HTML. Only their words are kept.
    static func plain(_ html: String) -> String {
        var text = String(html.prefix(4000)).replacingOccurrences(of: "<[^>]*>", with: " ", options: .regularExpression)
        for (code, character) in ["&nbsp;": " ", "&quot;": "\"", "&#39;": "'", "&#039;": "'", "&lt;": "<", "&gt;": ">", "&amp;": "&"].sorted(by: { $0.key != "&amp;" && $1.key == "&amp;" }) {
            text = text.replacingOccurrences(of: code, with: character)
        }
        return clean(text.split(whereSeparator: \.isWhitespace).joined(separator: " "))
    }
}
