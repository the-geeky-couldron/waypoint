import UIKit
import UserNotifications
import WaypointKit
import XCTest
@testable import Waypoint

final class QuestAlertTests: XCTestCase {
    private var folder = FileManager.default.temporaryDirectory
    override func setUp() { folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    @MainActor func testWaitingAlertsFollowTheQuests() async throws {
        let center = UNUserNotificationCenter.current(), now = Date()
        // Provisional access needs no answer from a person.
        _ = try await center.requestAuthorization(options: [.provisional, .alert, .sound])
        var book = QuestBook(), later = Quest(title: "Call home"), past = Quest(title: "Old"), read = Quest(title: "Read", focusMinutes: 10)
        later.reminder = now.addingTimeInterval(3600)
        past.reminder = now.addingTimeInterval(-60)
        read.hasFocus = true
        for quest in [later, past, read] { try book.save(quest) }
        XCTAssertTrue(book.startFocus(read.id, alerts: true, uptime: 100, now: now, bootID: "boot"))
        let reminders = QuestReminders()
        reminders.sync(book, quiet: false, uptime: 100, now: now, bootID: "boot")
        var waiting = await center.pendingNotificationRequests()
        XCTAssertEqual(Set(waiting.map(\.identifier)), [QuestReminders.reminder(later.id), QuestReminders.focus(read.id)])
        XCTAssertTrue(waiting.allSatisfy { $0.content.sound != nil && $0.content.userInfo["quest"] is String })
        let due = try XCTUnwrap(waiting.first { $0.content.title == "Call home" }?.trigger as? UNCalendarNotificationTrigger).nextTriggerDate()
        XCTAssertEqual(try XCTUnwrap(due).timeIntervalSince(now), 3600, accuracy: 2)
        let focus = try XCTUnwrap(waiting.first { $0.content.title == "Read" }?.trigger as? UNTimeIntervalNotificationTrigger)
        XCTAssertEqual(focus.timeInterval, 600, accuracy: 0.001, "the alert is due when the focus time ends")
        reminders.sync(book, quiet: true, uptime: 100, now: now, bootID: "boot")
        waiting = await center.pendingNotificationRequests()
        XCTAssertEqual(waiting.count, 2)
        XCTAssertTrue(waiting.allSatisfy { $0.content.sound == nil }, "silent during guidance")
        book.complete(later.id); book.delete(read.id)
        reminders.sync(book, quiet: false, uptime: 100, now: now, bootID: "boot")
        waiting = await center.pendingNotificationRequests()
        XCTAssertEqual(waiting.count, 0)
    }
    /// The app can still be running when the time is up. It must then leave the alert for the phone to show.
    @MainActor func testAnAlertThatIsDueIsNotTakenAway() async throws {
        let center = UNUserNotificationCenter.current(), now = Date()
        _ = try await center.requestAuthorization(options: [.provisional, .alert, .sound])
        var book = QuestBook(), read = Quest(title: "Read", focusMinutes: 10), call = Quest(title: "Call home")
        read.hasFocus = true
        call.reminder = now.addingTimeInterval(3600)
        for quest in [read, call] { try book.save(quest) }
        XCTAssertTrue(book.startFocus(read.id, alerts: true, uptime: 100, now: now, bootID: "boot"))
        let reminders = QuestReminders(), focus = QuestReminders.focus(read.id), reminder = QuestReminders.reminder(call.id)
        func waiting(_ book: QuestBook, uptime: TimeInterval, now: Date) async -> Set<String> {
            reminders.sync(book, quiet: false, uptime: uptime, now: now, bootID: "boot")
            return Set(await center.pendingNotificationRequests().map(\.identifier))
        }
        var ids = await waiting(book, uptime: 100, now: now)
        XCTAssertEqual(ids, [focus, reminder])
        var settled = book
        settled.settleFocus(uptime: 700, now: now, bootID: "boot")
        XCTAssertEqual(settled.focus?.status, .finished)
        ids = await waiting(settled, uptime: 700, now: call.reminder!.addingTimeInterval(1))
        XCTAssertEqual(ids, [focus, reminder], "both are due and not shown yet")
        book.focus?.pause(uptime: 400, now: now, bootID: "boot")
        ids = await waiting(book, uptime: 400, now: now)
        XCTAssertEqual(ids, [reminder], "a paused timer has no alert")
        book.focus?.resume(uptime: 500, now: now, bootID: "boot")
        ids = await waiting(book, uptime: 500, now: now)
        XCTAssertEqual(ids, [focus, reminder])
        book.finishFocus(confirm: false, uptime: 500, now: now, bootID: "boot")
        book.delete(call.id)
        ids = await waiting(book, uptime: 500, now: now)
        XCTAssertEqual(ids, [])
    }
    func testPhotosBecomeSmallSquaresAndOldOnesAreRemoved() throws {
        let photos = QuestPhotos(folder: folder), format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let wide = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 300), format: format).jpegData(withCompressionQuality: 1) { context in
            UIColor.red.setFill(); context.fill(CGRect(x: 0, y: 0, width: 900, height: 300))
            UIColor.blue.setFill(); context.fill(CGRect(x: 300, y: 0, width: 300, height: 300))
        }
        let name = try photos.keep(wide), image = try XCTUnwrap(photos.image(name))
        XCTAssertEqual(image.size, CGSize(width: 384, height: 384))
        var pixel = [UInt8](repeating: 0, count: 4)
        let context = try XCTUnwrap(CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(try XCTUnwrap(image.cgImage), in: CGRect(x: 0, y: 0, width: 1, height: 1))
        XCTAssertGreaterThan(pixel[2], 180, "only the blue centre is kept")
        XCTAssertLessThan(pixel[0], 80)
        XCTAssertThrowsError(try photos.keep(Data("not a photo".utf8)))
        XCTAssertThrowsError(try photos.keep(Data(count: 16 * 1024 * 1024 + 1)))
        XCTAssertNil(photos.image("../secret.jpg"))
        let used = try photos.keep(wide), week = Date().addingTimeInterval(8 * 24 * 3600)
        photos.clean(keeping: [used])
        XCTAssertNotNil(photos.image(name), "it may belong to a quest still being written")
        photos.clean(keeping: [used], now: week)
        XCTAssertNil(photos.image(name)); XCTAssertNotNil(photos.image(used))
    }
    func testEveryWorldHasACompletionSound() {
        for world in World.all { XCTAssertNotNil(Bundle.main.url(forResource: world.id, withExtension: "wav", subdirectory: "quest-sounds"), world.id) }
    }
}
