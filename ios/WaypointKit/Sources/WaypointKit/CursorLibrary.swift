import Foundation

/// Cursors people import. Only Waypoint's own checked copies are kept, and they are never backed up.
/// An id is an included file name, or `custom/` and the name of an imported file.
public struct CursorLibrary: Sendable {
    public static let limit = 12
    private static let prefix = "custom/"
    private static let pattern = "^[a-f0-9-]{36}~[^/\\\\]{1,40}\\.(png|glb)$"
    let directory: URL
    public init(directory: URL) { self.directory = directory }

    public static func isImported(_ id: String) -> Bool { id.hasPrefix(prefix) }
    public static func isPicture(_ id: String) -> Bool { isImported(id) && id.hasSuffix(".png") }
    public static func title(_ id: String) -> String {
        if id == "Waypoint.glb" { return "Car" }
        let name = (id.split(separator: "/").last.map(String.init) ?? id) as NSString
        let title = name.deletingPathExtension
        return isImported(id) ? title.split(separator: "~", maxSplits: 1).last.map(String.init) ?? title : title
    }
    /// The original file name, kept readable but safe inside Waypoint's own file name.
    static func label(_ name: String?) -> String {
        let title = ((name ?? "") as NSString).deletingPathExtension
        let safe = title.map { $0.isLetter || $0.isNumber || "_()-".contains($0) ? $0 : " " }
        let words = String(safe).split(separator: " ").joined(separator: " ")
        return words.isEmpty ? "Cursor" : String(words.prefix(40)).trimmingCharacters(in: .whitespaces)
    }

    /// Imported ids, oldest first.
    public func list() -> [String] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        var known = [(name: String, saved: Date)]()
        for file in files where file.lastPathComponent.range(of: Self.pattern, options: .regularExpression) != nil {
            let saved = try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
            known.append((file.lastPathComponent, saved ?? .distantPast))
        }
        known.sort { ($0.saved, $0.name) < ($1.saved, $1.name) }
        return known.map { Self.prefix + $0.name }
    }
    public func file(_ id: String) -> URL? {
        let name = String(id.dropFirst(Self.prefix.count))
        guard Self.isImported(id), name.range(of: Self.pattern, options: .regularExpression) != nil else { return nil }
        return directory.appendingPathComponent(name)
    }
    /// Saves content that was already checked. Returns its id.
    public func add(_ content: Data, named name: String?) throws -> String {
        guard list().count < Self.limit else { throw CursorProblem.limit }
        guard content.count <= CursorModel.maxBytes else { throw CursorProblem.size }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        #if canImport(Darwin)
        var folder = directory, values = URLResourceValues()
        values.isExcludedFromBackup = true
        try folder.setResourceValues(values)
        #endif
        // A label can hold characters of several bytes, and a file name has a limit in bytes.
        var label = Self.label(name)
        while label.utf8.count > 180 { label.removeLast() }
        let file = "\(UUID().uuidString.lowercased())~\(label).\(CursorModel.isGLB(content) ? "glb" : "png")"
        try content.write(to: directory.appendingPathComponent(file), options: .atomic)
        return Self.prefix + file
    }
    public func remove(_ id: String) { if let file = file(id) { try? FileManager.default.removeItem(at: file) } }
}
