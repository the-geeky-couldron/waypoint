import AVFoundation
import Darwin
import Foundation
import Observation
import WaypointKit

@MainActor @Observable final class QuestModel {
    private(set) var book = QuestBook()
    var problem: String?
    var now = Date()
    /// Alerts make no sound while someone is being guided.
    var quiet = false { didSet { if quiet != oldValue { remind() } } }
    /// Opens a quest whose alert was tapped.
    @ObservationIgnored var open: (UUID) -> Void = { _ in }
    let photos: QuestPhotos
    private let file: URL
    private let reminders = QuestReminders()
    @ObservationIgnored private var chime: AVAudioPlayer?
    @ObservationIgnored private var chimed = Set<UUID>()
    static let bootID: String = {
        var boot = timeval(), size = MemoryLayout<timeval>.size
        if sysctlbyname("kern.boottime", &boot, &size, nil, 0) == 0 { return "\(boot.tv_sec):\(boot.tv_usec)" }
        return UUID().uuidString
    }()
    init(directory: URL? = nil) {
        var directory = directory ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-waypoint-ui-testing") {
            directory = directory.appendingPathComponent("UITests")
            if !ProcessInfo.processInfo.arguments.contains("-waypoint-preserve-preferences") { try? FileManager.default.removeItem(at: directory) }
        }
        #endif
        file = directory.appendingPathComponent("waypoint-quests.json")
        photos = QuestPhotos(folder: directory.appendingPathComponent("QuestPhotos"))
        if FileManager.default.fileExists(atPath: file.path) {
            do { book = try QuestBook.restore(Data(contentsOf: file)) }
            catch { problem = "Saved quests could not be read. The stored file has been kept." }
        }
        reminders.start { [weak self] choice, quest in
            switch choice {
            case .open: self?.open(quest)
            case .complete: self?.complete(quest)
            case .snooze: _ = self?.change { $0.snooze(quest, at: Date()) }; self?.reminders.clear(quest)
            }
        }
        guard problem == nil else { return }
        photos.clean(keeping: Set(book.quests.compactMap(\.photo)))
        tick()
        remind()
    }
    private func remind() { reminders.sync(book, quiet: quiet, uptime: ElapsedClock.now, now: Date(), bootID: Self.bootID) }
    /// Moves the shown time on and ends a timer that has run out.
    func tick() {
        now = Date()
        guard let focus = book.focus, focus.status == .running, focus.secondsLeft(uptime: ElapsedClock.now, now: now, bootID: Self.bootID) == 0 else { return }
        _ = change { $0.settleFocus(uptime: ElapsedClock.now, now: now, bootID: Self.bootID) }
    }
    @discardableResult func change(_ edit: (inout QuestBook) throws -> Void) -> Bool {
        guard problem == nil else { return false }
        var next = book
        do {
            try edit(&next)
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try JSONEncoder().encode(next)
            _ = try QuestBook.restore(data)
            try data.write(to: file, options: .atomic)
            book = next
            remind()
            return true
        } catch { problem = "The quest change could not be saved. Your previous quests have been kept."; return false }
    }
    func quest(_ id: UUID) -> Quest? { book.quests.first { $0.id == id } }
    func save(_ quest: Quest) -> Bool {
        let before = self.quest(quest.id)?.photo
        guard change({ try $0.save(quest) }) else { return false }
        if before != quest.photo { photos.remove(before) }
        return true
    }
    func complete(_ id: UUID) {
        tick()
        if change({ $0.complete(id) }) { reminders.clear(id) }
    }
    func undo(_ id: UUID) { if change({ $0.reopen(id) }) { chimed.remove(id) } }
    func delete(_ id: UUID) {
        let photo = quest(id)?.photo
        guard change({ $0.delete(id) }) else { return }
        photos.remove(photo)
        reminders.clear(id)
    }
    /// Plays a world's short sound once for each reward. The ring switch silences it.
    func celebrate(_ rewards: Set<UUID>, world: String) {
        guard book.showProgress, book.sound, !rewards.isSubset(of: chimed) else { return }
        chimed.formUnion(rewards)
        guard let url = Bundle.main.url(forResource: world, withExtension: "wav", subdirectory: "quest-sounds") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        chime = try? AVAudioPlayer(contentsOf: url)
        chime?.volume = 0.35
        chime?.play()
    }
    func startFocus(_ id: UUID, alerts: Bool) {
        _ = change { _ = $0.startFocus(id, alerts: alerts, uptime: ElapsedClock.now, now: Date(), bootID: Self.bootID) }
    }
    var focusSeconds: Int {
        Int(ceil(book.focus?.secondsLeft(uptime: ElapsedClock.now, now: now, bootID: Self.bootID) ?? 0))
    }
    func pauseFocus() { _ = change { $0.focus?.pause(uptime: ElapsedClock.now, now: Date(), bootID: Self.bootID) } }
    func resumeFocus() { _ = change { $0.focus?.resume(uptime: ElapsedClock.now, now: Date(), bootID: Self.bootID) } }
    func finishFocus(_ confirmed: Bool) { _ = change { $0.finishFocus(confirm: confirmed, uptime: ElapsedClock.now, now: Date(), bootID: Self.bootID) } }
}
