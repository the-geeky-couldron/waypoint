import ImageIO
import UIKit
import WaypointKit

/// Pictures of quest characters: small square copies, without the location and other details of the original.
struct QuestPhotos: Sendable {
    enum Problem: Error { case size, picture }
    static let side = 384
    let folder: URL
    private func file(_ name: String) -> URL? { Quest.isPhotoName(name) ? folder.appending(path: name) : nil }

    func image(_ name: String) -> UIImage? { file(name).flatMap { UIImage(contentsOfFile: $0.path) } }
    func remove(_ name: String?) { if let file = name.flatMap(file) { try? FileManager.default.removeItem(at: file) } }
    /// Removes pictures no quest uses. Recent ones may belong to a quest that is still being written.
    func clean(keeping used: Set<String>, now: Date = Date()) {
        for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where !used.contains(name) {
            guard let file = file(name), let changed = try? FileManager.default.attributesOfItem(atPath: file.path)[.modificationDate] as? Date else { continue }
            if now.timeIntervalSince(changed) > 7 * 24 * 3600 { try? FileManager.default.removeItem(at: file) }
        }
    }
    /// Keeps the centre of a photo and returns its name.
    func keep(_ data: Data) throws -> String {
        guard data.count <= 16 * 1024 * 1024 else { throw Problem.size }
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let facts = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = facts[kCGImagePropertyPixelWidth] as? Int, let height = facts[kCGImagePropertyPixelHeight] as? Int,
              (1...16000).contains(width), (1...16000).contains(height) else { throw Problem.picture }
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 1024] as [CFString: Any]
        guard let upright = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { throw Problem.picture }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let side = CGFloat(Self.side), scale = side / CGFloat(min(upright.width, upright.height))
        let size = CGSize(width: CGFloat(upright.width) * scale, height: CGFloat(upright.height) * scale)
        let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).jpegData(withCompressionQuality: 0.88) { context in
            UIColor.white.setFill()
            context.fill(CGRect(x: 0, y: 0, width: side, height: side))
            UIImage(cgImage: upright).draw(in: CGRect(x: (side - size.width) / 2, y: (side - size.height) / 2, width: size.width, height: size.height))
        }
        let name = UUID().uuidString + ".jpg"
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try square.write(to: folder.appending(path: name), options: .atomic)
        return name
    }
}
