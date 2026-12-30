import CoreLocation
import XCTest

final class WaypointUITests: XCTestCase {
    func testFirstLaunchWorldSelectionAndMapPanels() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing"]
        app.launch()
        XCTAssertTrue(app.buttons["Skip introduction"].waitForExistence(timeout: 15))
        let welcome = XCTAttachment(screenshot: app.screenshot())
        welcome.name = "Welcome"
        welcome.lifetime = .keepAlways
        add(welcome)

        app.buttons["Skip introduction"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Open map"].tap()
        XCTAssertTrue(app.buttons["Worlds"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Explore map"].exists)
        app.buttons["Worlds"].tap()
        let oldWest = app.buttons["OLD WEST, Red Dead Redemption 2"]
        XCTAssertTrue(oldWest.waitForExistence(timeout: 5))
        oldWest.tap()
        XCTAssertTrue(app.buttons["Search places"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Locate"].exists)
        app.buttons["Search places"].tap()
        XCTAssertTrue(app.searchFields.firstMatch.waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["Saved"].tap()
        XCTAssertTrue(app.navigationBars["Your places"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.switches["Spoken directions"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.switches["Speed limit warning"].exists)
        let version = app.descendants(matching: .any).matching(identifier: "app-version").firstMatch
        reveal(app, version, toTap: false)
        XCTAssertTrue(version.waitForExistence(timeout: 5))
        XCTAssertEqual(version.label, "Version " + (Bundle(for: Self.self).infoDictionary?["CFBundleShortVersionString"] as? String ?? "is missing"))
        reveal(app, app.buttons["Replay introduction"], up: true).tap()
        XCTAssertTrue(app.buttons["Skip introduction"].waitForExistence(timeout: 5))
        app.buttons["Skip introduction"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Continue"].tap()
        app.buttons["Open map"].tap()
        XCTAssertTrue(app.buttons["Search places"].waitForExistence(timeout: 5))
        let map = XCTAttachment(screenshot: app.screenshot())
        map.name = "Themed map"
        map.lifetime = .keepAlways
        add(map)
    }
    func testLargeTextDestinationKeepsPrimaryActionReachable() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-route-layout-fixture", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        let preview = app.buttons["Preview route"]
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertTrue(preview.isHittable)
        app.swipeUp()
        XCTAssertTrue(preview.isHittable)
    }
    func testLargestTextKeepsRouteAndGuidanceControlsReachable() {
        continueAfterFailure = false
        let start = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        let app = previewTrip(from: start, arguments: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for name in ["Clear destination", "Settings", "Locate", "Start navigation"] { XCTAssertTrue(app.buttons[name].isHittable, name) }
        keepScreenshot(app, "Largest text, route")
        standStill(at: start, in: app)
        app.buttons["Start navigation"].tap()
        XCTAssertTrue(app.buttons["End navigation"].waitForExistence(timeout: 15))
        for name in ["End navigation", "Mute guidance", "Settings", "Locate"] { XCTAssertTrue(app.buttons[name].isHittable, name) }
        keepScreenshot(app, "Largest text, guidance")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        let sideways = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in app.frame.width > app.frame.height }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [sideways], timeout: 10), .completed)
        Thread.sleep(forTimeInterval: 1)
        for name in ["End navigation", "Mute guidance", "Settings", "Locate"] { XCTAssertTrue(app.buttons[name].isHittable, "\(name), sideways") }
        let directions = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'Show route steps'")).firstMatch
        XCTAssertLessThan(directions.frame.maxY, app.buttons["Locate"].frame.minY, "the whole direction shows without scrolling")
        keepScreenshot(app, "Largest text, guidance sideways")
    }
    func testQuestsExplicitCompletionUndoAndSavedRenameSurviveRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-places-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 10))
        app.buttons["Quests"].tap()
        app.buttons["Add a quest"].tap()
        let title = app.textFields["Quest title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("Example task")
        app.buttons["Add quest"].tap()
        XCTAssertTrue(app.buttons["Complete quest"].waitForExistence(timeout: 5))
        app.buttons["Complete quest"].tap()
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        keepScreenshot(app, "Quest reward")
        XCTAssertFalse(quest(app, "Example task").exists, "completed quests leave the active list")
        app.buttons["Undo"].tap()
        XCTAssertTrue(quest(app, "Example task").waitForExistence(timeout: 5))
        app.buttons["Done"].tap()
        app.buttons["Saved"].tap()
        let place = app.buttons["place-public-museum"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        place.press(forDuration: 1.2)
        app.buttons["Rename"].tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5))
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: "Example public museum".count) + "Example work")
        app.alerts.buttons["Save name"].tap()
        app.terminate()
        app.launchArguments += ["-waypoint-preserve-preferences"]
        app.launch()
        app.buttons["Saved"].tap()
        let renamed = app.buttons["place-public-museum"]
        XCTAssertTrue(renamed.waitForExistence(timeout: 5))
        XCTAssertTrue(renamed.label.contains("Example work"))
        app.buttons["Done"].tap()
        app.buttons["Quests"].tap()
        XCTAssertTrue(quest(app, "Example task").waitForExistence(timeout: 5))
        quest(app, "Example task").tap()
        XCTAssertTrue(app.buttons["Complete quest"].waitForExistence(timeout: 5))
    }
    private func quest(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }
    func testAFocusSessionAlertsAndEarnsItsReward() {
        continueAfterFailure = false
        // It waits for a real one-minute timer on top of a long set of taps.
        executionTimeAllowance = 600
        let app = XCUIApplication(), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro"]
        app.launch()
        XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 10))
        app.buttons["Quests"].tap()
        app.buttons["Focus session"].tap()
        let title = app.textFields["Quest title"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        title.tap(); title.typeText("Short read\n")
        let fewer = reveal(app, app.steppers.buttons["Decrement"].firstMatch)
        reveal(app, app.buttons["15 min"]).tap()
        for _ in 0..<14 { fewer.tap() }
        XCTAssertTrue(app.staticTexts["Focus: 1 minutes"].exists, app.debugDescription)
        reveal(app, app.buttons["Companion"]).tap()
        keepScreenshot(app, "Quest editor")
        app.buttons["Add quest"].tap()
        XCTAssertTrue(app.staticTexts["01:00"].waitForExistence(timeout: 5))
        app.switches["Alert me when time is up"].switches.firstMatch.tap()
        // The question appears only while nobody has answered it on this simulator.
        let ask = app.buttons["Allow notifications"]
        if ask.waitForExistence(timeout: 3) {
            ask.tap()
            let allow = springboard.buttons["Allow"]
            XCTAssertTrue(allow.waitForExistence(timeout: 10))
            keepScreenshot(springboard, "Alert question")
            allow.tap()
        }
        XCTAssertTrue(app.staticTexts["Alerts are ready. Your phone’s sound and Do Not Disturb settings still apply."].waitForExistence(timeout: 5))
        reveal(app, app.buttons["Start focus"]).tap()
        XCTAssertTrue(app.buttons["Finish early"].waitForExistence(timeout: 5))
        keepScreenshot(app, "Focus session")
        // The alert has to come from the phone, not from the open app.
        XCUIDevice.shared.press(.home)
        // The simulator's home screen can stall when it first appears, and looking at it then fails the test.
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "Most of the focus time")], timeout: 35)
        let alert = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Short read'")).firstMatch
        if !alert.waitForExistence(timeout: 60) {
            // The simulator sometimes delivers an alert without showing its banner, so look where a person would.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.002))
                .press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.9)))
        }
        XCTAssertTrue(alert.waitForExistence(timeout: 30), springboard.debugDescription)
        keepScreenshot(springboard, "Focus alert")
        alert.tap()
        XCTAssertTrue(app.staticTexts["Time well spent"].waitForExistence(timeout: 15))
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["Your rewards and quest settings"].tap()
        XCTAssertTrue(app.staticTexts["Complete your first quest to earn First step."].waitForExistence(timeout: 5))
        keepScreenshot(app, "Quest journey")
    }
    func testUpgradeNotesAppearOnceAndStayDismissedAfterRelaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-upgrade-fixture"]
        app.launch()
        XCTAssertTrue(app.navigationBars["What's new"].waitForExistence(timeout: 15))
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments += ["-waypoint-preserve-preferences"]
        app.launch()
        XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.navigationBars["What's new"].exists)
    }
    func testRemovedPlaceCanBeRestored() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-places-fixture"]
        app.launch()
        app.buttons["Saved"].tap()
        let place = app.buttons["place-public-museum"]
        XCTAssertTrue(place.waitForExistence(timeout: 10))
        place.swipeLeft()
        app.buttons["Delete"].tap()
        XCTAssertTrue(place.waitForNonExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(place.waitForExistence(timeout: 5))
    }
    func testTappingAQuestPinOpensThatQuest() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-places-fixture", "-waypoint-quest-fixture"]
        // Without location access the map stays on the fixture, whichever test ran before.
        app.resetAuthorizationStatus(for: .location)
        app.launch()
        XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 10))
        // The map starts centred on the fixture, so the pin's tip is in the middle of the screen.
        let pin = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: -14))
        let selected = app.navigationBars["Your quest"]
        for _ in 0..<6 where !selected.exists {
            pin.tap()
            _ = selected.waitForExistence(timeout: 3)
        }
        keepScreenshot(app, "Quest from map pin")
        XCTAssertTrue(selected.exists)
        XCTAssertTrue(app.staticTexts["Visit the museum"].exists)
    }
    func testDayAndNightMapsLoadInSeveralWorlds() {
        for (world, appearance) in [("los_santos", "light"), ("los_santos", "dark"), ("old_west", "light"), ("old_west", "dark"),
                                    ("division", "dark"), ("hyrule", "light"), ("pixel", "light"), ("nier", "dark")] {
            let app = XCUIApplication()
            app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-world", world, "-mapAppearance", appearance]
            app.launch()
            XCTAssertTrue(app.buttons["Quests"].waitForExistence(timeout: 15), world)
            XCTAssertFalse(app.buttons["Retry map"].waitForExistence(timeout: 8), "\(world) \(appearance)")
            keepScreenshot(app, "Map \(world) \(appearance)")
            app.terminate()
        }
    }

    /// Drives a made-up route in the simulator: permission, preview, guidance, a wrong turn, the background and arrival.
    // Two halves, so that neither runs into the time limit of a single test.
    func testMapButtonsStayApartInTheFirstWorlds() throws { let worlds = try worldIDs(); try checkMapButtons(in: worlds.prefix(worlds.count / 2)) }
    func testMapButtonsStayApartInTheOtherWorlds() throws { let worlds = try worldIDs(); try checkMapButtons(in: worlds.dropFirst(worlds.count / 2)) }
    private func worldIDs() throws -> [String] {
        let catalogue = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Generated/worlds.json")
        let worlds = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: catalogue)) as? [[String: Any]])
        return worlds.compactMap { $0["id"] as? String }
    }
    private func checkMapButtons(in worlds: ArraySlice<String>) throws {
        let app = XCUIApplication()
        XCTAssertGreaterThan(worlds.count, 10)
        for world in worlds {
            app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-world", world, "-mapAppearance", "light"]
            app.launch()
            XCTAssertTrue(app.buttons["Map key"].waitForExistence(timeout: 10), world)
            let clashes = try clashingButtons(app)
            XCTAssertEqual(clashes, [], world)
            if !clashes.isEmpty { keepScreenshot(app, "Buttons in \(world)") }
        }
        // Every world shares one layout in landscape.
        defer { XCUIDevice.shared.orientation = .portrait }
        XCUIDevice.shared.orientation = .landscapeLeft
        XCTAssertTrue(app.buttons["Map key"].waitForExistence(timeout: 5))
        XCTAssertGreaterThan(app.frame.width, app.frame.height)
        XCTAssertEqual(try clashingButtons(app), [], "landscape")
        keepScreenshot(app, "Landscape buttons")
    }
    private func clashingButtons(_ app: XCUIApplication) throws -> [String] {
        var buttons = [(name: String, frame: CGRect)]()
        func collect(_ element: XCUIElementSnapshot) {
            if element.elementType == .button, !element.frame.isEmpty { buttons.append((element.label, element.frame)) } else { element.children.forEach(collect) }
        }
        let screen = try app.snapshot()
        collect(screen)
        XCTAssertGreaterThan(buttons.count, 6)
        var clashes = buttons.filter { !screen.frame.insetBy(dx: -1, dy: -1).contains($0.frame) }.map { "\($0.name) is off the screen" }
        for (index, button) in buttons.enumerated() {
            for other in buttons[(index + 1)...] {
                let shared = button.frame.intersection(other.frame)
                if !shared.isNull, shared.width > 2, shared.height > 2 { clashes.append("\(button.name) \(Self.describe(button.frame)) covers \(other.name) \(Self.describe(other.frame))") }
            }
        }
        return clashes
    }
    func testMapKeyNamesThePlacesOfThisWorld() {
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-world", "old_west", "-mapAppearance", "light"]
        app.launch()
        XCTAssertTrue(app.buttons["Map key"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Map scale: '")).firstMatch.waitForExistence(timeout: 20))
        app.buttons["Map key"].tap()
        XCTAssertTrue(app.staticTexts["TRAIL LEDGER"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'RIDING TRAIL'")).firstMatch.exists)
        let saloon = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Saloon' AND label CONTAINS 'Pubs'")).firstMatch
        for _ in 0..<8 where !saloon.exists { app.swipeUp() }
        XCTAssertTrue(saloon.exists)
        keepScreenshot(app, "Map key")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Map key"].waitForExistence(timeout: 5))
    }
    func testPortraitNavigationMapDragPausesFollowingUntilLocate() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
        let start = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        let app = previewTrip(from: start)
        standStill(at: start, in: app)
        app.buttons["Start navigation"].tap()
        let turn = guidance(app, "Turn right onto Example Road")
        XCTAssertTrue(turn.waitForExistence(timeout: 15))
        let locate = app.buttons["Locate"]
        XCTAssertTrue(locate.isSelected)

        // Drag across the exposed map, not the guidance banner or route controls.
        let frame = app.frame
        XCTAssertLessThan(frame.width, frame.height)
        let y = ((turn.frame.maxY + locate.frame.minY) / 2 - frame.minY) / frame.height
        let left = app.coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: y))
        let right = app.coordinate(withNormalizedOffset: CGVector(dx: 0.75, dy: y))
        let began = ProcessInfo.processInfo.systemUptime
        left.press(forDuration: 0.1, thenDragTo: right, withVelocity: .slow, thenHoldForDuration: 0.2)
        XCTAssertFalse(locate.isSelected)

        // Wait for the speed gauge to confirm the new fix (36 km/h or 22 mph).
        place(at: CLLocationCoordinate2D(latitude: 51.5001, longitude: -0.12), course: 0, speed: 10)
        let speed = app.staticTexts.matching(NSPredicate(format: "label == '36' OR label == '22'")).firstMatch
        XCTAssertTrue(speed.waitForExistence(timeout: 3))
        XCTAssertFalse(locate.isSelected)
        locate.tap()
        XCTAssertTrue(locate.isSelected)
        XCTAssertLessThan(ProcessInfo.processInfo.systemUptime - began, 8, "Locate must resume before automatic recentering")
    }
    func testNavigationGuidesReroutesSurvivesBackgroundAndArrives() {
        continueAfterFailure = false
        let start = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        let corner = CLLocationCoordinate2D(latitude: 51.502, longitude: -0.12)
        let missed = CLLocationCoordinate2D(latitude: 51.5038, longitude: -0.12)
        let end = CLLocationCoordinate2D(latitude: 51.502, longitude: -0.118)
        let app = previewTrip(from: start)
        keepScreenshot(app, "Route preview")
        standStill(at: start, in: app)
        app.buttons["Start navigation"].tap()

        let turnRight = guidance(app, "Turn right onto Example Road")
        XCTAssertTrue(turnRight.waitForExistence(timeout: 15), app.debugDescription)
        travel(from: start, to: CLLocationCoordinate2D(latitude: 51.5012, longitude: -0.12), course: 0)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'speed limit'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Then '")).firstMatch.exists, app.debugDescription)
        keepScreenshot(app, "Guidance")

        travel(from: CLLocationCoordinate2D(latitude: 51.5012, longitude: -0.12), to: corner, course: 0)
        travel(from: corner, to: missed, course: 0)
        let turnLeft = guidance(app, "Turn left onto Example Road")
        for _ in 0..<15 where !turnLeft.exists { place(at: missed, course: 0, speed: 5); _ = turnLeft.waitForExistence(timeout: 1) }
        XCTAssertTrue(turnLeft.exists, app.debugDescription)
        keepScreenshot(app, "Rerouted")

        XCUIDevice.shared.press(.home)
        travel(from: missed, to: CLLocationCoordinate2D(latitude: 51.5026, longitude: -0.12), course: 180)
        app.activate()
        XCTAssertTrue(app.buttons["End navigation"].waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(turnLeft.exists, app.debugDescription)

        travel(from: CLLocationCoordinate2D(latitude: 51.5026, longitude: -0.12), to: corner, course: 180)
        travel(from: corner, to: end, course: 90)
        let arrived = app.staticTexts["You have arrived at your destination."]
        for _ in 0..<15 where !arrived.exists { place(at: end, course: 90, speed: 1); _ = arrived.waitForExistence(timeout: 1) }
        XCTAssertTrue(arrived.exists, app.debugDescription)
        XCTAssertFalse(app.buttons["End navigation"].exists)
        keepScreenshot(app, "Arrived")
    }

    func testOtherRoutesAndTransitCanBeChosen() {
        continueAfterFailure = false
        let start = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        let app = previewTrip(from: start)
        let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alternative'")).firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 10), app.debugDescription)
        XCTAssertTrue(other.label.contains("Sample"), other.label)
        XCTAssertFalse(other.isSelected)
        other.tap()
        XCTAssertTrue(other.isSelected)
        keepScreenshot(app, "Other route chosen")
        // A warning about an old position would move the buttons.
        standStill(at: start, in: app)
        app.buttons["Bus & transit"].tap()
        XCTAssertTrue(app.staticTexts["Take Bus 12 toward Example Square"].waitForExistence(timeout: 10), app.debugDescription)
        keepScreenshot(app, "Transit")
        app.buttons["Done"].tap()
        standStill(at: start, in: app)
        app.buttons["Start navigation"].tap()
        XCTAssertTrue(guidance(app, "Turn left onto Sample Lane").waitForExistence(timeout: 15), app.debugDescription)
    }

    /// Opens the made-up trip, allows location and waits for its route.
    func testNearbyPlacesShowDetailsAndBecomeTheDestination() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-nearby-fixture"]
        app.resetAuthorizationStatus(for: .location)
        app.launch()
        XCTAssertTrue(app.buttons["Explore nearby places"].waitForExistence(timeout: 15))
        app.buttons["Explore nearby places"].tap()
        func row(_ name: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name + ",")).firstMatch }
        XCTAssertTrue(row("Example Coffee House").waitForExistence(timeout: 10), app.debugDescription)
        keepScreenshot(app, "Nearby places")
        app.buttons["Parks"].tap()
        XCTAssertTrue(row("Example Gardens").waitForExistence(timeout: 5))
        XCTAssertFalse(row("Example Coffee House").exists)
        // The shorter list leaves room for the photo setting.
        let photos = app.switches.firstMatch
        XCTAssertTrue(photos.waitForExistence(timeout: 5), app.debugDescription)
        XCTAssertEqual(photos.value as? String, "0", "photos stay off until someone asks")
        app.buttons["Coffee"].tap()
        XCTAssertTrue(row("Example Coffee House").waitForExistence(timeout: 5))
        row("Example Coffee House").tap()
        XCTAssertTrue(app.navigationBars["Place details"].waitForExistence(timeout: 5))
        app.buttons["Save Example Coffee House"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Remove Example Coffee House from saved places"].firstMatch.waitForExistence(timeout: 5))
        keepScreenshot(app, "Place details")
        app.buttons["Directions"].tap()
        XCTAssertTrue(app.buttons["Preview route"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Example Coffee House"].exists)
        keepScreenshot(app, "Place pins")
    }
    func testMenusWorkWhileReadingsArrive() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-trip-fixture", "-waypoint-busy-location", "-world", "los_santos", "-mapAppearance", "light"]
        app.launch()
        let clear = app.buttons["Clear destination"]
        XCTAssertTrue(clear.waitForExistence(timeout: 15))
        choose(app, "Travel mode", "Bicycle")
        clear.tap()
        app.buttons["Settings"].firstMatch.tap()
        for (size, side) in [("Large", "Left"), ("Standard", "Right")] {
            choose(app, "Size", size)
            choose(app, "Side", side)
        }
        keepScreenshot(app, "Menus while readings arrive")
    }
    func testCursorAndMapControlsCanBeChanged() {
        continueAfterFailure = false
        place(at: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12), course: 0, speed: 0)
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-nearby-fixture", "-world", "division", "-mapAppearance", "light"]
        app.launch()
        let locate = app.buttons["Locate"].firstMatch
        XCTAssertTrue(locate.waitForExistence(timeout: 15))
        XCTAssertGreaterThan(locate.frame.midX, app.frame.midX)
        let width = locate.frame.width
        locate.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        place(at: CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12), course: 0, speed: 0)

        app.buttons["Settings"].firstMatch.tap()
        reveal(app, app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Position cursor'")).firstMatch).tap()
        app.buttons["Car"].tap()
        let use = app.buttons["Use this model"]
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: use)
        // Macs without a graphics chip take far longer than a phone to draw the model.
        waitForExpectations(timeout: 45)
        use.tap()
        XCTAssertTrue(app.buttons["Selected"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.switches["Replace the position cursor"].value as? String, "1")
        keepScreenshot(app, "Position cursor")
        app.navigationBars.buttons.firstMatch.tap()
        choose(app, "Size", "Large")
        choose(app, "Side", "Left")
        keepScreenshot(app, "Map settings")
        app.buttons["Done"].firstMatch.tap()
        XCTAssertTrue(locate.waitForExistence(timeout: 5))
        XCTAssertLessThan(locate.frame.midX, app.frame.midX, "the tools moved to the left")
        XCTAssertGreaterThan(locate.frame.width, width, "and grew")
        locate.tap()
        Thread.sleep(forTimeInterval: 3)
        keepScreenshot(app, "Car cursor and left controls")
    }
    /// Scrolls a little at a time and stops after each drag, so that no row is passed without being seen.
    @discardableResult
    private func reveal(_ app: XCUIApplication, _ element: XCUIElement, up: Bool = false, toTap: Bool = true) -> XCUIElement {
        let high = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.42)), low = app.coordinate(withNormalizedOffset: CGVector(dx: 0.03, dy: 0.78))
        for _ in 0..<24 {
            if isShown(app, element, toTap: toTap) { break }
            (up ? high : low).press(forDuration: 0.05, thenDragTo: up ? low : high, withVelocity: .fast, thenHoldForDuration: 0.1)
        }
        return element
    }
    /// Xcode fails a test that asks whether a row can be tapped before iOS has placed it, so its position comes first.
    private func isShown(_ app: XCUIApplication, _ element: XCUIElement, toTap: Bool) -> Bool {
        for _ in 0..<5 {
            guard element.exists else { return false }
            let frame = element.frame
            if !frame.isEmpty, frame.midX.isFinite, frame.midY.isFinite {
                let screen = app.frame
                // Clear of the title bar and the bottom edge, where a row is only partly visible.
                guard frame.midY > screen.height * 0.13, frame.midY < screen.height * 0.95 else { return false }
                return !toTap || element.isHittable
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }
    /// Adds what was on the screen to the first failure of a test.
    override func record(_ issue: XCTIssue) {
        var issue = issue
        // Xcode also reports warnings from its own and the system's code here, which do not fail a test.
        if !explained, !["Automation type mismatch", "[Internal]"].contains(where: issue.compactDescription.contains) {
            explained = true
            let app = XCUIApplication()
            if app.state == .runningForeground, let screen = try? app.snapshot() {
                var names = [String]()
                func collect(_ element: XCUIElementSnapshot) {
                    if !element.label.isEmpty { names.append("\(element.elementType.rawValue):\(element.label.prefix(60)) \(Self.describe(element.frame))") }
                    element.children.forEach(collect)
                }
                collect(screen)
                // The whole screen, because a picture of an app that is still opening would be a failure of its own.
                let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                picture.name = "Failed \(name)"
                picture.lifetime = .keepAlways
                add(picture)
                issue.compactDescription += "\nOn the screen:\n" + names.prefix(60).joined(separator: "\n")
            }
        }
        super.record(issue)
    }
    private var explained = false
    private static func describe(_ frame: CGRect) -> String { "[\(Int(frame.minX)) \(Int(frame.minY)) \(Int(frame.width))x\(Int(frame.height))]" }
    private func choose(_ app: XCUIApplication, _ setting: String, _ value: String) {
        reveal(app, app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", setting + ",")).firstMatch).tap()
        let option = app.buttons[value].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5), app.debugDescription)
        option.tap()
        let chosen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label ENDSWITH %@", setting, value)).firstMatch
        XCTAssertTrue(chosen.waitForExistence(timeout: 5), "\(setting) did not change to \(value)")
    }
    func testSavedAreaWorksWithoutAConnection() {
        continueAfterFailure = false
        let app = XCUIApplication(), fixture = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-nearby-fixture", "-waypoint-map-fixture"]
        app.launchArguments = fixture
        app.resetAuthorizationStatus(for: .location)
        app.launch()
        openOfflineMaps(app)
        app.buttons["Choose an area"].tap()
        let download = app.buttons["Download area"]
        XCTAssertTrue(download.waitForExistence(timeout: 10))
        expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: download)
        waitForExpectations(timeout: 10)
        keepScreenshot(app, "Offline area")
        download.tap()
        let ready = app.staticTexts["Ready offline"]
        XCTAssertTrue(ready.waitForExistence(timeout: 90), app.debugDescription)
        keepScreenshot(app, "Offline area saved")
        app.terminate()

        app.launchArguments = fixture + ["-waypoint-preserve-preferences", "-waypoint-no-connection"]
        app.launch()
        XCTAssertTrue(app.buttons["Search places"].firstMatch.waitForExistence(timeout: 15))
        keepScreenshot(app, "Map without a connection")
        app.buttons["Search places"].firstMatch.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("Example Coffee")
        XCTAssertTrue(app.staticTexts["Example Coffee House"].waitForExistence(timeout: 15), app.debugDescription)
        keepScreenshot(app, "Search without a connection")
        app.terminate()
        app.launch()
        openOfflineMaps(app)
        XCTAssertTrue(ready.waitForExistence(timeout: 15), app.debugDescription)
        app.buttons["Remove Saved area"].tap()
        app.buttons["Remove"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Nothing saved yet"].waitForExistence(timeout: 15))
    }
    private func openOfflineMaps(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 15))
        app.buttons["Settings"].firstMatch.tap()
        reveal(app, app.buttons["Offline maps"]).tap()
        XCTAssertTrue(app.navigationBars["Offline maps"].waitForExistence(timeout: 5))
    }
    func testAppFollowsTheChosenLanguage() {
        continueAfterFailure = false
        // The words to look for: Skip introduction, Settings, Spoken directions.
        for (language, words) in [("de", ["Einführung überspringen", "Einstellungen", "Gesprochene Anweisungen"]),
                                  ("hi", ["परिचय छोड़ें", "सेटिंग", "बोले गए निर्देश"]),
                                  ("pl", ["Pomiń wprowadzenie", "Ustawienia", "Wskazówki głosowe"]),
                                  ("zh-Hans", ["跳过介绍", "设置", "语音指引"])] {
            let app = XCUIApplication()
            app.launchArguments = ["-waypoint-ui-testing", "-AppleLanguages", "(\(language))"]
            app.launch()
            XCTAssertTrue(app.buttons[words[0]].waitForExistence(timeout: 15), language)
            keepScreenshot(app, "Welcome \(language)")
            app.terminate()
            app.launchArguments = ["-waypoint-ui-testing", "-waypoint-route-layout-fixture", "-AppleLanguages", "(\(language))"]
            app.launch()
            XCTAssertTrue(app.buttons[words[1]].firstMatch.waitForExistence(timeout: 15), language)
            keepScreenshot(app, "Destination \(language)")
            app.buttons[words[1]].firstMatch.tap()
            XCTAssertTrue(app.switches[words[2]].waitForExistence(timeout: 5), language)
            keepScreenshot(app, "Settings \(language)")
            app.terminate()
        }
    }
    private func previewTrip(from start: CLLocationCoordinate2D, arguments: [String] = []) -> XCUIApplication {
        place(at: start, course: 0, speed: 0)
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro", "-waypoint-trip-fixture", "-world", "los_santos", "-mapAppearance", "light"] + arguments
        app.launch()
        let preview = app.buttons["Preview route"]
        XCTAssertTrue(preview.waitForExistence(timeout: 15))
        preview.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        let begin = app.buttons["Start navigation"]
        for _ in 0..<15 where !begin.exists {
            place(at: start, course: 0, speed: 0)
            if preview.exists && preview.isHittable { preview.tap() }
            _ = begin.waitForExistence(timeout: 2)
        }
        XCTAssertTrue(begin.exists, app.debugDescription)
        return app
    }
    private func guidance(_ app: XCUIApplication, _ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }
    private var reported: CLLocationCoordinate2D?
    /// A phone that stands still keeps reporting its position, but the simulator drops a report that equals
    /// the one before. So a repeated position is moved by about a metre.
    private func place(at wanted: CLLocationCoordinate2D, course: Double, speed: Double) {
        var coordinate = wanted
        if let reported, reported.latitude == wanted.latitude, reported.longitude == wanted.longitude { coordinate.latitude += 0.00001 }
        reported = coordinate
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: coordinate, altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5,
                                                                      course: course, speed: speed, timestamp: Date()))
    }
    /// The app refuses to start from a position older than 15 seconds, which a slow Mac can take between two steps.
    private func standStill(at coordinate: CLLocationCoordinate2D, in app: XCUIApplication) {
        for _ in 0..<2 {
            place(at: coordinate, course: 0, speed: 0)
            Thread.sleep(forTimeInterval: 1)
        }
        XCTAssertTrue(app.staticTexts["GPS position is stale. Waiting for a fresh location."].waitForNonExistence(timeout: 10), app.debugDescription)
    }
    private func travel(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D, course: Double, speed: Double = 11) {
        let length = CLLocation(latitude: start.latitude, longitude: start.longitude).distance(from: CLLocation(latitude: end.latitude, longitude: end.longitude))
        let seconds = max(1, Int((length / speed).rounded(.up)))
        for second in 1...seconds {
            let part = Double(second) / Double(seconds)
            place(at: CLLocationCoordinate2D(latitude: start.latitude + (end.latitude - start.latitude) * part,
                                             longitude: start.longitude + (end.longitude - start.longitude) * part), course: course, speed: speed)
            Thread.sleep(forTimeInterval: 1)
        }
    }
    private func keepScreenshot(_ app: XCUIApplication, _ name: String) {
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }
}
