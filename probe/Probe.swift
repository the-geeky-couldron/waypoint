import CoreLocation
import MapLibre
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import WaypointKit

/// Temporary. Writes what the app does to a file that the test and the build log can read.
enum Probe {
    private static let queue = DispatchQueue(label: "probe")
    private static let handle: FileHandle? = {
        let path = "/tmp/waypoint-probe/app.log"
        try? FileManager.default.createDirectory(atPath: "/tmp/waypoint-probe", withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        let handle = FileHandle(forWritingAtPath: path)
        handle?.seekToEndOfFile()
        return handle
    }()
    static func log(_ text: String) {
        let line = String(format: "%.2f ", ProcessInfo.processInfo.systemUptime) + text.replacingOccurrences(of: "\n", with: " / ") + "\n"
        queue.async { handle?.write(Data(line.utf8)) }
    }
    static func argument(_ name: String) -> String? {
        let all = ProcessInfo.processInfo.arguments
        guard let index = all.firstIndex(of: name), index + 1 < all.count else { return nil }
        return all[index + 1]
    }
    @MainActor private static weak var map: MLNMapView?
    @MainActor private static weak var model: NavigationModel?
    @MainActor private static var timer: Timer?
    @MainActor private static var banner = "", pasted = ""
    @MainActor static var anchor: CLLocationCoordinate2D?
    @MainActor static var finger = CGPoint.zero

    @MainActor static func begin(_ map: MLNMapView, _ model: NavigationModel) {
        self.map = map; self.model = model
        let touches = TouchLog(target: nil, action: nil)
        touches.cancelsTouchesInView = false
        touches.delaysTouchesEnded = false
        touches.delegate = touches
        map.addGestureRecognizer(touches)
        guard timer == nil else { return }
        let timer = Timer(timeInterval: 0.1, repeats: true) { _ in MainActor.assumeIsolated { tick() } }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }
    @MainActor private static func tick() {
        guard let map, let model else { return }
        let center = map.centerCoordinate
        log(String(format: "STATE %d %d %.3f %.1f %.1f %.6f %.6f", model.followLocation ? 1 : 0, model.navigating ? 1 : 0, map.zoomLevel, map.camera.pitch, map.camera.heading, center.latitude, center.longitude))
        if let anchor {
            let now = map.convert(anchor, toPointTo: map)
            log(String(format: "ANCHOR finger %.0f %.0f place %.0f %.0f", finger.x, finger.y, now.x, now.y))
        }
        let text = model.navigating ? "[\(model.instruction)] symbol=\(maneuverSymbol(model.instruction)) then=[\(model.followingInstruction ?? "-")]" : ""
        if text != banner { banner = text; if !text.isEmpty { log("BANNER \(text)") } }
        if let paste = try? String(contentsOfFile: "/tmp/waypoint-probe/paste.txt", encoding: .utf8), paste != pasted {
            pasted = paste
            UIPasteboard.general.string = paste
            log("PASTEBOARD [\(paste)]")
        }
    }
}

final class TouchLog: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var active = Set<UITouch>()
    private var middle: CGPoint {
        guard let view, !active.isEmpty else { return .zero }
        let points = active.map { $0.location(in: view) }
        return CGPoint(x: points.map(\.x).reduce(0, +) / CGFloat(points.count), y: points.map(\.y).reduce(0, +) / CGFloat(points.count))
    }
    private func hold() {
        guard let map = view as? MLNMapView else { return }
        Probe.finger = middle
        Probe.anchor = active.isEmpty ? nil : map.convert(middle, toCoordinateFrom: map)
    }
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        active.formUnion(touches); hold()
        for touch in touches { let p = touch.location(in: view); Probe.log(String(format: "TOUCH down %.0f %.0f", p.x, p.y)) }
    }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { Probe.finger = middle }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, "up") }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { lift(touches, "cancelled") }
    private func lift(_ touches: Set<UITouch>, _ how: String) {
        for touch in touches { let p = touch.location(in: view); Probe.log(String(format: "TOUCH %@ %.0f %.0f", how, p.x, p.y)) }
        active.subtract(touches); hold()
        if active.isEmpty { state = .failed }
    }
    override func reset() { active = []; Probe.anchor = nil }
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

extension View {
    func probed(_ name: String) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frame in
            Probe.log(String(format: "FRAME %@ %.1f %.1f %.1f %.1f", name, frame.minX, frame.minY, frame.width, frame.height))
        }
    }
}
