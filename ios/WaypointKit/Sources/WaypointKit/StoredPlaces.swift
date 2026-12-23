import Foundation

public enum StoredPlaces {
    private struct Entry: Decodable {
        let place: Place?
        init(from decoder: Decoder) throws { place = try? Place(from: decoder) }
    }

    /// Reads places one by one, so a damaged entry cannot take the others with it.
    public static func decode(_ data: Data) -> [Place] {
        var ids = Set<String>()
        return ((try? JSONDecoder().decode([Entry].self, from: data)) ?? []).compactMap(\.place)
            .filter { $0.coordinate.isValid && ids.insert($0.id).inserted }
    }
}

public extension Array where Element == Place {
    /// Puts a removed place back where it was, unless it has been saved again since.
    func restoring(_ place: Place, at index: Int) -> [Place] {
        guard !contains(where: { $0.id == place.id }) else { return self }
        var places = self
        places.insert(place, at: Swift.min(Swift.max(0, index), count))
        return places
    }
}
