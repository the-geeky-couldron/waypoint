import Foundation
import XCTest
@testable import WaypointKit

final class QuestsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    func testCompletionIsExplicitAndDuplicateActionsDoNotDuplicateXP() throws {
        var book = QuestBook(); let quest = Quest(title: "Example task")
        try book.save(quest)
        XCTAssertEqual(book.xp, 0); XCTAssertNil(book.quests[0].completedAt)
        XCTAssertTrue(book.complete(quest.id)); XCTAssertFalse(book.complete(quest.id))
        XCTAssertEqual(book.xp, 20); XCTAssertEqual(book.rewards.count, 1)
        book.reopen(quest.id); XCTAssertEqual(book.xp, 0); XCTAssertNil(book.quests[0].completedAt)
        XCTAssertTrue(book.complete(quest.id)); XCTAssertEqual(book.xp, 20)
    }
    func testDeletedCompletedQuestKeepsAnonymousRewardAndRestores() throws {
        var book = QuestBook(); let quest = Quest(title: "Example task", notes: "Private note")
        try book.save(quest); book.complete(quest.id); book.delete(quest.id)
        let data = try JSONEncoder().encode(book)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("Private note"))
        let restored = try QuestBook.restore(data)
        XCTAssertTrue(restored.quests.isEmpty); XCTAssertEqual(restored.xp, 20)
    }
    func testTitlesNotesCoordinatesAndDurationsAreValidated() throws {
        XCTAssertNil(QuestBook.title(" ")); XCTAssertNil(QuestBook.title("bad\nname"))
        XCTAssertNil(QuestBook.title(String(repeating: "a", count: 161)))
        XCTAssertEqual(QuestBook.title(" Example "), "Example")
        var book = QuestBook()
        XCTAssertThrowsError(try book.save(Quest(title: "Example", focusMinutes: 0)))
        XCTAssertThrowsError(try book.save(Quest(title: "Example", notes: String(repeating: "a", count: 4001))))
        XCTAssertNoThrow(try book.save(Quest(title: "Example", notes: String(repeating: "a", count: 4000))))
        XCTAssertThrowsError(try book.save(Quest(title: "Example", place: Place(id: "invalid", name: "Invalid", address: "", coordinate: Coordinate(latitude: 91, longitude: 0)))))
    }
    func testTimerUsesMonotonicTimeAndNeverCompletesTaskAutomatically() throws {
        var book = QuestBook(); let quest = Quest(title: "Focus", focusMinutes: 10)
        try book.save(quest)
        XCTAssertTrue(book.startFocus(quest.id, uptime: 100, now: now, bootID: "boot"))
        XCTAssertEqual(book.focus?.secondsLeft(uptime: 110, now: now.addingTimeInterval(99_999), bootID: "boot"), 590)
        book.finishFocus(confirm: true, uptime: 700, now: now, bootID: "boot")
        XCTAssertTrue(book.quests[0].focusFinished); XCTAssertNil(book.quests[0].completedAt); XCTAssertEqual(book.xp, 0)
        book.complete(quest.id); XCTAssertEqual(book.xp, 30)
        book.reopen(quest.id); XCTAssertEqual(book.xp, 0); XCTAssertEqual(book.focusedCount, 0)
    }
    func testEarlyFinishAndShortSessionsDoNotEarnFocusBonus() throws {
        var book = QuestBook(); let quest = Quest(title: "Early", focusMinutes: 25)
        try book.save(quest); _ = book.startFocus(quest.id, uptime: 0, now: now, bootID: "boot")
        book.finishFocus(confirm: false, uptime: 20, now: now, bootID: "boot")
        XCTAssertNil(book.focus); XCTAssertFalse(book.quests[0].focusFinished)
        book.complete(quest.id); XCTAssertEqual(book.xp, 20)
        let short = Quest(title: "Short", focusMinutes: 1)
        try book.save(short); _ = book.startFocus(short.id, uptime: 0, now: now, bootID: "boot")
        book.finishFocus(confirm: true, uptime: 60, now: now, bootID: "boot")
        book.complete(short.id); XCTAssertEqual(book.xp, 40)
    }
    func testOnlyOneFocusAndPauseResumePreserveRemainingTime() throws {
        var book = QuestBook(); let first = Quest(title: "First"), second = Quest(title: "Second")
        try book.save(first); try book.save(second)
        XCTAssertTrue(book.startFocus(first.id, uptime: 100, now: now, bootID: "boot"))
        XCTAssertFalse(book.startFocus(second.id, uptime: 100, now: now, bootID: "boot"))
        book.focus?.pause(uptime: 110, now: now, bootID: "boot")
        XCTAssertEqual(book.focus?.secondsLeft(uptime: 999, now: now, bootID: "boot"), 1490)
        book.focus?.resume(uptime: 1000, now: now, bootID: "boot")
        XCTAssertEqual(book.focus?.secondsLeft(uptime: 1010, now: now, bootID: "boot"), 1480)
        var changed = first; changed.focusMinutes = 10
        XCTAssertThrowsError(try book.save(changed))
    }
    func testEditingDurationAfterShortFocusCannotIncreaseEarnedCredit() throws {
        var book = QuestBook(); let short = Quest(title: "Short", focusMinutes: 1), next = Quest(title: "Next")
        try book.save(short); try book.save(next)
        _ = book.startFocus(short.id, uptime: 0, now: now, bootID: "boot")
        book.finishFocus(confirm: true, uptime: 60, now: now, bootID: "boot")
        _ = book.startFocus(next.id, uptime: 61, now: now, bootID: "boot")
        var changed = try XCTUnwrap(book.quests.first(where: { $0.id == short.id }))
        changed.focusMinutes = 25; changed.focusCreditMinutes = 25
        try book.save(changed); book.complete(short.id)
        XCTAssertEqual(book.xp, 20)
    }
    func testRestoredTimerAfterRebootNeedsConfirmationForCredit() throws {
        var book = QuestBook(); let quest = Quest(title: "Restored", focusMinutes: 10)
        try book.save(quest); _ = book.startFocus(quest.id, uptime: 100, now: now, bootID: "before")
        var restored = try QuestBook.restore(JSONEncoder().encode(book))
        XCTAssertEqual(restored.focus?.secondsLeft(uptime: 10, now: now.addingTimeInterval(1000), bootID: "after"), 0)
        XCTAssertFalse(restored.quests[0].focusFinished); XCTAssertEqual(restored.xp, 0)
        restored.finishFocus(confirm: true, uptime: 10, now: now.addingTimeInterval(1000), bootID: "after")
        XCTAssertTrue(restored.quests[0].focusFinished); XCTAssertNil(restored.quests[0].completedAt)
    }
    func testTimerThatRunsOutCountsUnlessThePhoneRestarted() throws {
        var book = QuestBook(); let quest = Quest(title: "Read", focusMinutes: 10)
        try book.save(quest)
        XCTAssertTrue(book.startFocus(quest.id, alerts: true, uptime: 100, now: now, bootID: "boot"))
        XCTAssertEqual(book.focus?.alerts, true)
        var restarted = book
        book.settleFocus(uptime: 699, now: now, bootID: "boot")
        XCTAssertEqual(book.focus?.status, .running)
        book.settleFocus(uptime: 700, now: now, bootID: "boot")
        XCTAssertEqual(book.focus?.status, .finished)
        XCTAssertTrue(book.quests[0].focusFinished); XCTAssertNil(book.quests[0].completedAt)
        restarted.settleFocus(uptime: 5, now: now.addingTimeInterval(601), bootID: "next")
        XCTAssertEqual(restarted.focus?.status, .needsConfirmation)
        XCTAssertFalse(restarted.quests[0].focusFinished)
        restarted.finishFocus(confirm: true, uptime: 5, now: now, bootID: "next")
        XCTAssertTrue(restarted.quests[0].focusFinished)
    }
    func testTheFocusAlertStaysOnceTheTimeIsUp() throws {
        var quest = Quest(title: "Read", focusMinutes: 10), book = QuestBook()
        let now = Date()
        quest.hasFocus = true
        try book.save(quest)
        XCTAssertEqual(book.focusAlert(uptime: 0, now: now, bootID: "boot"), .none)
        XCTAssertTrue(book.startFocus(quest.id, alerts: true, uptime: 100, now: now, bootID: "boot"))
        XCTAssertEqual(book.focusAlert(uptime: 400, now: now, bootID: "boot"), .schedule(after: 300))
        XCTAssertEqual(book.focusAlert(uptime: 700, now: now, bootID: "boot"), .leave, "due now, before the app has noticed")
        var settled = book
        settled.settleFocus(uptime: 700, now: now, bootID: "boot")
        XCTAssertEqual(settled.focusAlert(uptime: 701, now: now, bootID: "boot"), .leave, "the app noticed first")
        var restarted = book
        restarted.settleFocus(uptime: 5, now: now.addingTimeInterval(601), bootID: "another boot")
        XCTAssertEqual(restarted.focusAlert(uptime: 6, now: now.addingTimeInterval(602), bootID: "another boot"), .leave)
        var paused = book
        paused.focus?.pause(uptime: 400, now: now, bootID: "boot")
        XCTAssertEqual(paused.focusAlert(uptime: 700, now: now, bootID: "boot"), .none)
        paused.focus?.resume(uptime: 800, now: now, bootID: "boot")
        XCTAssertEqual(paused.focusAlert(uptime: 800, now: now, bootID: "boot"), .schedule(after: 300))
        var early = book
        early.finishFocus(confirm: true, uptime: 400, now: now, bootID: "boot")
        XCTAssertEqual(early.focusAlert(uptime: 400, now: now, bootID: "boot"), .none)
        settled.complete(quest.id)
        XCTAssertEqual(settled.focusAlert(uptime: 701, now: now, bootID: "boot"), .none, "nothing left to ask")
        var silent = QuestBook()
        try silent.save(quest)
        XCTAssertTrue(silent.startFocus(quest.id, alerts: false, uptime: 100, now: now, bootID: "boot"))
        XCTAssertEqual(silent.focusAlert(uptime: 400, now: now, bootID: "boot"), .none)
    }
    func testRemindersEndWithTheQuestAndCanBeSnoozed() throws {
        var book = QuestBook(), quest = Quest(title: "Call home")
        quest.reminder = now
        try book.save(quest)
        book.snooze(quest.id, at: now)
        XCTAssertEqual(book.quests[0].reminder, now.addingTimeInterval(600))
        book.complete(quest.id)
        XCTAssertNil(book.quests[0].reminder)
        book.snooze(quest.id, at: now)
        XCTAssertNil(book.quests[0].reminder)
    }
    func testCharactersAndPhotosAreValidated() throws {
        var book = QuestBook(), quest = Quest(title: "Example")
        quest.characterName = "  Robin "; quest.portrait = .guide; quest.photo = UUID().uuidString + ".jpg"
        try book.save(quest)
        XCTAssertEqual(book.quests[0].characterName, "Robin")
        for photo in ["../../secret.jpg", "photo.jpg", UUID().uuidString, UUID().uuidString + ".png"] {
            quest.photo = photo
            XCTAssertThrowsError(try book.save(quest), photo)
        }
        quest.photo = nil; quest.characterName = String(repeating: "a", count: 61)
        XCTAssertThrowsError(try book.save(quest))
    }
    func testLevelsOpenFramesAndRewardsAreShownOnce() throws {
        var book = QuestBook()
        XCTAssertEqual(book.questsToNextLevel, 5); XCTAssertEqual(book.frames, [.simple])
        let quests = (0..<5).map { Quest(title: "Quest \($0)") }
        for quest in quests { try book.save(quest); book.complete(quest.id) }
        XCTAssertEqual(book.level, 2); XCTAssertEqual(book.frames, [.simple, .scout]); XCTAssertEqual(book.levelProgress, 0)
        book.frame = .scout
        XCTAssertEqual(book.frame, .scout)
        XCTAssertEqual(book.newRewards.count, 5)
        book.markPresented(Set(quests.map(\.id)))
        XCTAssertEqual(book.newRewards.count, 0)
        book.reopen(quests[0].id)
        XCTAssertEqual(book.frame, .simple, "the level is gone, so its frame is too")
        XCTAssertEqual(book.questsToNextLevel, 1)
        book.complete(quests[0].id)
        XCTAssertEqual(book.newRewards.map(\.questID), [quests[0].id])
        book.frame = .wayfinder
        XCTAssertEqual(book.frame, .simple)
    }
    func testQuestsFromEarlierVersionsStillOpen() throws {
        let saved = """
        {"quests":[{"id":"6B1F4B9E-0C5B-4C5E-9B0A-2F6D1C3E4A5B","title":"Old quest","notes":"","focusMinutes":25,"focusFinished":false}],
         "rewards":[{"questID":"7B1F4B9E-0C5B-4C5E-9B0A-2F6D1C3E4A5B","focused":true}],"showProgress":true}
        """
        let book = try QuestBook.restore(Data(saved.utf8))
        XCTAssertTrue(book.quests[0].hasFocus); XCTAssertTrue(book.sound); XCTAssertEqual(book.frame, .simple)
        XCTAssertEqual(book.xp, 30); XCTAssertEqual(book.newRewards, [])
    }
    func testSavedPlaceRenamePreservesIdentityAndCoordinates() throws {
        let place = Place(id: "example", name: "Original", address: "Example town", coordinate: Coordinate(latitude: 51.5, longitude: 0), kind: "station", source: "Example provider")
        let named = try XCTUnwrap(place.renamed(" Work "))
        XCTAssertEqual(named.name, "Work"); XCTAssertEqual(named.id, place.id); XCTAssertEqual(named.coordinate, place.coordinate)
        XCTAssertEqual(named.address, place.address); XCTAssertEqual(named.source, place.source); XCTAssertEqual(named.kind, place.kind)
        XCTAssertNil(place.renamed(" ")); XCTAssertNil(place.renamed(String(repeating: "x", count: 81)))
        XCTAssertNil(place.renamed("bad\nname"))
    }
}
