import Foundation
import XCTest
@testable import WaypointKit

final class MapAppearanceTests: XCTestCase {
    func testAutomaticIsDarkFromSevenUntilSix() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 0))
        let midnight = Date(timeIntervalSince1970: 1_700_000_000 - 1_700_000_000.truncatingRemainder(dividingBy: 86_400))
        for hour in 0..<24 {
            let time = midnight.addingTimeInterval(Double(hour) * 3600)
            XCTAssertEqual(MapAppearance.automatic.isNight(at: time, calendar: calendar), hour >= 19 || hour < 6, "\(hour)")
            XCTAssertFalse(MapAppearance.light.isNight(at: time, calendar: calendar))
            XCTAssertTrue(MapAppearance.dark.isNight(at: time, calendar: calendar))
        }
    }

    func testStyleFilesMatchAndroidIncludingTheDarkZoneAndMachineAtlas() {
        XCTAssertEqual(MapStyleName.file(world: "old_west", night: false, tilted: true), "old_west")
        XCTAssertEqual(MapStyleName.file(world: "old_west", night: true, tilted: false), "old_west_night")
        XCTAssertEqual(MapStyleName.file(world: "division", night: false, tilted: false), "division")
        XCTAssertEqual(MapStyleName.file(world: "division", night: true, tilted: false), "division_night")
        XCTAssertEqual(MapStyleName.file(world: "division", night: false, tilted: true), "division_holo")
        XCTAssertEqual(MapStyleName.file(world: "division", night: true, tilted: true), "division_holo_night")
        XCTAssertEqual(MapStyleName.file(world: "nier", night: true, tilted: true), "nier")
    }
}
