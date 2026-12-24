import Foundation

public struct Quest: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public var notes: String
    public var place: Place?
    public var focusMinutes: Int
    public var focusFinished: Bool
    public var focusCreditMinutes: Int? = nil
    public var completedAt: Date?
    // Optional, so quests saved by earlier versions still open.
    public var reminder: Date?
    public var characterName: String?
    public var portrait: Portrait?
    public var photo: String?
    private var timer: Bool?
    /// Earlier versions offered the timer on every quest.
    public var hasFocus: Bool { get { timer ?? true } set { timer = newValue } }
    public init(id: UUID = UUID(), title: String, notes: String = "", place: Place? = nil, focusMinutes: Int = 25, hasFocus: Bool = false) {
        self.id = id; self.title = title; self.notes = notes; self.place = place
        self.focusMinutes = focusMinutes; focusFinished = false; timer = hasFocus
    }
    public enum Portrait: String, Codable, CaseIterable, Sendable { case scout, guide, companion }
    /// Photos are saved under names made here, so nothing else can point outside their folder.
    public static func isPhotoName(_ name: String) -> Bool { name.hasSuffix(".jpg") && UUID(uuidString: String(name.dropLast(4))) != nil }
    var isValid: Bool {
        QuestBook.title(title) != nil && notes.count <= Self.noteLimit && (characterName?.count ?? 0) <= Self.nameLimit && (1...180).contains(focusMinutes)
            && place?.coordinate.isValid != false && photo.map(Self.isPhotoName) != false && reminder?.timeIntervalSince1970.isFinite != false
    }
    public static let titleLimit = 160, noteLimit = 4000, nameLimit = 60
}

/// A frame around the avatar, opened by levels.
public enum QuestFrame: String, Codable, CaseIterable, Sendable {
    case simple, scout, explorer, wayfinder
    public var level: Int { switch self { case .simple: 1; case .scout: 2; case .explorer: 5; case .wayfinder: 10 } }
}

/// An open quest with a place, shown on the map while browsing.
public struct QuestPin: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let coordinate: Coordinate

    /// One quest under the finger opens directly; several at the same spot open the quest list instead.
    public static func toOpen(_ ids: [UUID]) -> UUID? {
        let unique = Set(ids)
        return unique.count == 1 ? unique.first : nil
    }
}

public struct QuestReward: Codable, Equatable, Sendable {
    public let questID: UUID
    public let focused: Bool
    /// False until the reward has been shown. Rewards from earlier versions have been.
    public var presented: Bool?
    public var xp: Int { 20 + (focused ? 10 : 0) }
}

public struct FocusClock: Codable, Equatable, Sendable {
    public enum Status: String, Codable, Sendable { case running, paused, needsConfirmation, finished }
    public let questID: UUID
    public var remaining: TimeInterval
    public var startedUptime: TimeInterval
    public var deadline: Date
    public var bootID: String
    public var status: Status
    public var alerts: Bool?
    public init(questID: UUID, seconds: TimeInterval, uptime: TimeInterval, now: Date, bootID: String, alerts: Bool = false) {
        self.alerts = alerts
        self.questID = questID; remaining = seconds; startedUptime = uptime
        deadline = now.addingTimeInterval(seconds); self.bootID = bootID; status = .running
    }
    public func secondsLeft(uptime: TimeInterval, now: Date, bootID: String) -> TimeInterval {
        guard status == .running else { return max(0, remaining) }
        if self.bootID == bootID { return max(0, remaining - max(0, uptime - startedUptime)) }
        return max(0, min(remaining, deadline.timeIntervalSince(now)))
    }
    public mutating func pause(uptime: TimeInterval, now: Date, bootID: String) {
        remaining = secondsLeft(uptime: uptime, now: now, bootID: bootID)
        status = remaining == 0 ? .needsConfirmation : .paused
    }
    public mutating func resume(uptime: TimeInterval, now: Date, bootID: String) {
        guard status == .paused else { return }
        startedUptime = uptime; deadline = now.addingTimeInterval(remaining); self.bootID = bootID; status = .running
    }
}

public struct QuestBook: Codable, Equatable, Sendable {
    public private(set) var quests = [Quest]()
    public private(set) var rewards = [QuestReward]()
    public var focus: FocusClock?
    public var showProgress = true
    private var silent: Bool?
    private var chosenFrame: QuestFrame?
    public init() {}
    public var sound: Bool { get { silent != true } set { silent = !newValue } }
    public var frames: [QuestFrame] { QuestFrame.allCases.filter { level >= $0.level } }
    /// Undoing quests can lower the level again, so the choice is checked every time.
    public var frame: QuestFrame { get { chosenFrame.flatMap { frames.contains($0) ? $0 : nil } ?? .simple } set { chosenFrame = newValue } }
    public var levelProgress: Double { Double(xp % 100) / 100 }
    public var questsToNextLevel: Int { (100 - xp % 100 + 19) / 20 }
    public var newRewards: [QuestReward] { rewards.filter { $0.presented == false } }
    public mutating func markPresented(_ ids: Set<UUID>) {
        for index in rewards.indices where ids.contains(rewards[index].questID) { rewards[index].presented = true }
    }
    public var xp: Int { rewards.reduce(0) { $0 + $1.xp } }
    public var level: Int { 1 + xp / 100 }
    public var focusedCount: Int { rewards.filter(\.focused).count }
    public var mapPins: [QuestPin] {
        quests.compactMap { quest in
            guard quest.completedAt == nil, let place = quest.place, place.coordinate.isValid else { return nil }
            let title = quest.title.count > 40 ? quest.title.prefix(39).trimmingCharacters(in: .whitespaces) + "…" : quest.title
            return QuestPin(id: quest.id, title: title, coordinate: place.coordinate)
        }
    }
    public static func title(_ value: String, limit: Int = 160) -> String? {
        let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, cleaned.count <= limit, !cleaned.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        return cleaned
    }
    public mutating func save(_ quest: Quest) throws {
        guard let title = Self.title(quest.title), quest.isValid else { throw ServiceError.invalidResponse }
        var quest = quest; quest.title = title
        quest.notes = quest.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        quest.characterName = quest.characterName.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.flatMap { $0.isEmpty ? nil : $0 }
        if let index = quests.firstIndex(where: { $0.id == quest.id }) {
            quest.completedAt = quests[index].completedAt
            quest.focusFinished = quests[index].focusFinished
            quest.focusCreditMinutes = quests[index].focusCreditMinutes
            guard focus?.questID != quest.id || quests[index].focusMinutes == quest.focusMinutes else { throw ServiceError.invalidResponse }
            quests[index] = quest
        } else {
            guard quests.count < 500 else { throw ServiceError.tooLarge }
            quest.completedAt = nil; quest.focusFinished = false; quest.focusCreditMinutes = nil; quests.insert(quest, at: 0)
        }
    }
    @discardableResult public mutating func complete(_ id: UUID, at now: Date = Date()) -> Bool {
        guard let index = quests.firstIndex(where: { $0.id == id }), quests[index].completedAt == nil else { return false }
        quests[index].completedAt = now
        quests[index].reminder = nil
        if !rewards.contains(where: { $0.questID == id }) { rewards.append(QuestReward(questID: id, focused: quests[index].focusFinished && (quests[index].focusCreditMinutes ?? 0) >= 10, presented: false)) }
        if focus?.questID == id { focus = nil }
        return true
    }
    public mutating func reopen(_ id: UUID) {
        guard let index = quests.firstIndex(where: { $0.id == id }) else { return }
        quests[index].completedAt = nil
        rewards.removeAll { $0.questID == id }
    }
    public mutating func delete(_ id: UUID) {
        quests.removeAll { $0.id == id }
        if focus?.questID == id { focus = nil }
    }
    /// Reminds again in ten minutes.
    public mutating func snooze(_ id: UUID, at now: Date) {
        guard let index = quests.firstIndex(where: { $0.id == id && $0.completedAt == nil }) else { return }
        quests[index].reminder = now.addingTimeInterval(600)
    }
    /// Ends a timer that ran out. Across a restart the time is only estimated, so the person confirms it.
    public mutating func settleFocus(uptime: TimeInterval, now: Date, bootID: String) {
        guard var clock = focus, clock.status == .running, clock.secondsLeft(uptime: uptime, now: now, bootID: bootID) == 0 else { return }
        if clock.bootID == bootID { return finishFocus(confirm: true, uptime: uptime, now: now, bootID: bootID) }
        clock.remaining = 0; clock.status = .needsConfirmation; focus = clock
    }
    /// What the phone should do now with the alert for the end of a focus timer.
    public enum FocusAlert: Equatable, Sendable {
        case none, schedule(after: TimeInterval)
        /// The time is up, so the phone may be about to show the alert. Taking it away now would lose it.
        case leave
    }
    public func focusAlert(uptime: TimeInterval, now: Date, bootID: String) -> FocusAlert {
        guard let focus, focus.alerts == true, quests.contains(where: { $0.id == focus.questID && $0.completedAt == nil }) else { return .none }
        switch focus.status {
        case .paused: return .none
        case .finished, .needsConfirmation: return .leave
        case .running:
            let left = focus.secondsLeft(uptime: uptime, now: now, bootID: bootID)
            return left > 0 ? .schedule(after: left) : .leave
        }
    }
    public mutating func startFocus(_ id: UUID, alerts: Bool = false, uptime: TimeInterval, now: Date, bootID: String) -> Bool {
        guard focus == nil || focus?.status == .finished,
              let quest = quests.first(where: { $0.id == id }), quest.completedAt == nil else { return false }
        focus = FocusClock(questID: id, seconds: Double(quest.focusMinutes * 60), uptime: uptime, now: now, bootID: bootID, alerts: alerts)
        return true
    }
    public mutating func finishFocus(confirm: Bool, uptime: TimeInterval, now: Date, bootID: String) {
        guard var clock = focus else { return }
        let expired = clock.secondsLeft(uptime: uptime, now: now, bootID: bootID) == 0
        guard expired, confirm else { focus = nil; return }
        clock.remaining = 0; clock.status = .finished; focus = clock
        if let index = quests.firstIndex(where: { $0.id == clock.questID }) { quests[index].focusFinished = true; quests[index].focusCreditMinutes = quests[index].focusMinutes }
    }
    public static func restore(_ data: Data) throws -> Self {
        guard data.count <= 10_000_000 else { throw ServiceError.tooLarge }
        let book = try JSONDecoder().decode(Self.self, from: data)
        guard book.quests.count <= 500, book.rewards.count <= 100_000,
              Set(book.quests.map(\.id)).count == book.quests.count,
              Set(book.rewards.map(\.questID)).count == book.rewards.count,
              book.quests.allSatisfy(\.isValid) else { throw ServiceError.invalidResponse }
        if let focus = book.focus {
            guard book.quests.contains(where: { $0.id == focus.questID }), focus.remaining.isFinite, (0...10_800).contains(focus.remaining), focus.startedUptime.isFinite, focus.startedUptime >= 0 else { throw ServiceError.invalidResponse }
        }
        return book
    }
}
