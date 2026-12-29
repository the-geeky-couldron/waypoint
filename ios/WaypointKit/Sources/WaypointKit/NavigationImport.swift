import Foundation

/// A shared destination is a proposal until the user confirms it in the app.
public enum NavigationImport: Equatable, Sendable {
    case point(Coordinate, label: String)
    case search(String)
    case link(URL)

    public var title: String {
        switch self { case .point(_, let label): return label; case .search(let query): return query; case .link: return "Shared map link" }
    }
    static func looksLikeCoordinates(_ text: String) -> Bool {
        guard let comma = text.firstIndex(of: ",") else { return false }
        let first = text[..<comma].trimmingCharacters(in: .whitespacesAndNewlines)
        guard first.range(of: #"^[+\-0-9.]+$"#, options: .regularExpression) != nil else { return false }
        // Signed or decimal latitudes and compact malformed pairs like “50,bad” stay local.
        guard first.allSatisfy(\.isNumber) else { return true }
        let second = text[text.index(after: comma)...]
        if !second.contains(where: \.isWhitespace), !second.contains(",") { return true }
        // Match the numeric longitude before any pin label, even while the label is incomplete.
        let longitude = second.prefix { $0 != "(" }.trimmingCharacters(in: .whitespacesAndNewlines)
        return longitude.allSatisfy { $0.isNumber || "+-.".contains($0) }
    }

    public static func parse(_ value: String) -> Self? {
        guard value.count <= 4096, let colon = value.firstIndex(of: ":") else { return nil }
        let scheme = String(value[..<colon])
        guard ["geo", "google.navigation"].contains(scheme) else { return nil }
        let raw = String(value[value.index(after: colon)...].split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0])
        guard !raw.hasPrefix("//") else { return nil }
        let pieces = raw.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
        let parameters = scheme == "google.navigation" ? raw : pieces.count > 1 ? String(pieces[1]) : ""
        let queries = parameters.split(separator: "&").filter { $0.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first == "q" }
        guard queries.count <= 1 else { return nil }
        let encoded: String
        if let query = queries.first { encoded = String(query.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).last ?? "").replacingOccurrences(of: "+", with: " ") }
        else { guard scheme == "geo" else { return nil }; encoded = String(pieces[0]) }
        guard let decoded = encoded.removingPercentEncoding else { return nil }
        let text = decoded.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 256, !text.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        let pattern = #"^([+-]?[0-9]{1,3}(?:\.[0-9]{1,12})?),\s*([+-]?[0-9]{1,3}(?:\.[0-9]{1,12})?)(?:\s*\(([^()]{1,120})\))?$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        if let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let latRange = Range(match.range(at: 1), in: text), let lonRange = Range(match.range(at: 2), in: text),
           let lat = Double(text[latRange]), let lon = Double(text[lonRange]) {
            let point = Coordinate(latitude: lat, longitude: lon)
            guard point.isValid else { return nil }
            let label = Range(match.range(at: 3), in: text).map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) } ?? ""
            return .point(point, label: label.isEmpty ? "Dropped pin" : label)
        }
        guard !looksLikeCoordinates(text) else { return nil }
        return .search(text)
    }
}
