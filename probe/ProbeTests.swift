import CoreLocation
import XCTest

/// Temporary. Runs pull request 154's four phone checks and writes what happened to /tmp/waypoint-probe.
final class ProbeTests: XCTestCase {
    private static let out = "/tmp/waypoint-probe", log = "/tmp/waypoint-probe/app.log"
    private static var shots = 0
    private let welcomeCenter = CLLocationCoordinate2D(latitude: 37.80763, longitude: -122.47483)
    private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        executionTimeAllowance = 1800
        try? FileManager.default.createDirectory(atPath: Self.out + "/shots", withIntermediateDirectories: true)
        XCUIDevice.shared.orientation = .portrait
        note("########## \(name)")
    }
    override func tearDown() {
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
        let copy = Self.out + "/app-" + name.filter { $0.isLetter || $0.isNumber } + ".log"
        try? FileManager.default.removeItem(atPath: copy)
        try? FileManager.default.moveItem(atPath: Self.log, toPath: copy)
    }

    // MARK: Check 1, map gestures

    func test1GesturesInPortrait() { gestures(landscape: false) }
    func test2GesturesInLandscape() { gestures(landscape: true) }

    private func gestures(landscape: Bool) {
        let side = landscape ? "landscape" : "portrait"
        let start = CLLocationCoordinate2D(latitude: 51.5, longitude: -0.12)
        launch(["-waypoint-trip-fixture", "-world", "los_santos", "-mapAppearance", "light"], at: start)
        guard preview(at: start) else { return }
        if landscape { XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2) }
        still(at: start)
        app.buttons["Start navigation"].tap()
        guard app.buttons["End navigation"].waitForExistence(timeout: 15) else { check(false, "\(side): navigation started"); return }
        for _ in 0..<5 { place(start); Thread.sleep(forTimeInterval: 1) }
        shot("\(side) following")
        guard let banner = frame("banner"), let controls = frame("controls"), let actions = frame("actions") else { check(false, "\(side): panels found"); return }
        let screen = app.frame
        // The part of the map that no panel covers.
        let free = landscape ? CGRect(x: actions.minX + 10, y: actions.maxY + 16, width: actions.width - 20, height: screen.height - actions.maxY - 60)
            : CGRect(x: 40, y: banner.maxY + 16, width: screen.width - 80, height: controls.minY - banner.maxY - 32)
        note("\(side): screen \(text(screen)) banner \(text(banner)) controls \(text(controls)) actions \(text(actions)) open map \(text(free))")
        let c = CGPoint(x: free.midX, y: free.midY), w = free.width, h = free.height
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: free.minX + w * x, y: free.minY + h * y) }

        for (name, from, to) in [("one-finger pan right", at(0.2, 0.5), at(0.8, 0.5)), ("one-finger pan down", at(0.5, 0.15), at(0.5, 0.85))] {
            measure("\(side) \(name)", at: start) {
                self.point(from).press(forDuration: 0.1, thenDragTo: self.point(to), withVelocity: .slow, thenHoldForDuration: 0.3)
            } result: { before, after in
                let moved = CLLocation(latitude: before.lat, longitude: before.lon).distance(from: CLLocation(latitude: after.lat, longitude: after.lon))
                return (moved > 15, String(format: "map moved %.0f m", moved))
            }
        }
        measure("\(side) pinch out", at: start) { self.fingers([(CGPoint(x: c.x - 25, y: c.y), CGPoint(x: c.x - w * 0.45, y: c.y)), (CGPoint(x: c.x + 25, y: c.y), CGPoint(x: c.x + w * 0.45, y: c.y))], landscape) } result: { before, after in
            (after.zoom - before.zoom > 0.5, String(format: "zoom %.2f to %.2f", before.zoom, after.zoom))
        }
        measure("\(side) pinch in", at: start) { self.fingers([(CGPoint(x: c.x - w * 0.45, y: c.y), CGPoint(x: c.x - 25, y: c.y)), (CGPoint(x: c.x + w * 0.45, y: c.y), CGPoint(x: c.x + 25, y: c.y))], landscape) } result: { before, after in
            (before.zoom - after.zoom > 0.5, String(format: "zoom %.2f to %.2f", before.zoom, after.zoom))
        }
        for (name, from, to) in [("down", 0.1, 0.9), ("up", 0.9, 0.1)] as [(String, CGFloat, CGFloat)] {
            measure("\(side) two-finger drag \(name)", at: start) { self.fingers([(CGPoint(x: c.x - 40, y: free.minY + h * from), CGPoint(x: c.x - 40, y: free.minY + h * to)), (CGPoint(x: c.x + 40, y: free.minY + h * from), CGPoint(x: c.x + 40, y: free.minY + h * to))], landscape) } result: { before, after in
                (abs(after.pitch - before.pitch) > 5, String(format: "tilt %.0f to %.0f degrees", before.pitch, after.pitch))
            }
        }
        // The fault that started this pull request: a swipe on the directions moved the panel, which then sprang back.
        let begin = uptime
        point(CGPoint(x: banner.midX, y: banner.midY)).press(forDuration: 0.05, thenDragTo: point(CGPoint(x: banner.midX, y: banner.midY + 110)), withVelocity: .slow, thenHoldForDuration: 0.2)
        Thread.sleep(forTimeInterval: 1.5)
        let shift = drift(since: begin)
        check(shift < 1, String(format: "\(side) swipe on the directions panel: panels moved %.1f pt", shift))
        check(app.buttons["End navigation"].exists && !app.navigationBars.firstMatch.exists, "\(side) swipe on the directions panel: no sheet opened")
        shot("\(side) end")
    }

    private func measure(_ name: String, at here: CLLocationCoordinate2D, _ act: () -> Void, result: (State, State) -> (Bool, String)) {
        for _ in 0..<12 where states().last?.follow != true { place(here); Thread.sleep(forTimeInterval: 1) }
        guard let before = states().last else { check(false, "\(name): the app reports its camera"); return }
        let begin = uptime
        act()
        Thread.sleep(forTimeInterval: 0.4)
        let seen = lines(since: begin)
        guard let up = seen.last(where: { $0.text.hasPrefix("TOUCH") && !$0.text.hasPrefix("TOUCH down") })?.time else { check(false, "\(name): the touch reached the map"); shot("\(name) failed"); return }
        let settled = seen.last(where: { $0.text == "GESTURE end" })?.time ?? up
        note("\(name): touches " + seen.filter { $0.text.hasPrefix("TOUCH") || $0.text.hasPrefix("GESTURE") }.map { String(format: "%.1f s ", $0.time - begin) + $0.text }.joined(separator: ", "))
        let path = seen.filter { $0.text.hasPrefix("ANCHOR") }
        if !path.isEmpty { note("\(name): place under the finger " + stride(from: 0, to: path.count, by: max(1, path.count / 8)).map { String(path[$0].text.dropFirst(7)) }.joined(separator: " | ")) }
        guard let after = states(since: settled).first else { check(false, "\(name): camera after the gesture"); return }
        let (worked, detail) = result(before, after)
        check(worked, "\(name): \(detail)")
        check(!after.follow, "\(name): following paused")
        shot("\(name)")
        // New positions keep arriving, as on a drive.
        var resumed: TimeInterval?
        while resumed == nil, uptime - settled < 14 {
            place(here); Thread.sleep(forTimeInterval: 0.7)
            resumed = states(since: settled).first(where: \.follow)?.time
        }
        let kept = states(since: settled).prefix { !$0.follow }
        if let first = kept.first, let last = kept.last {
            let slid = CLLocation(latitude: first.lat, longitude: first.lon).distance(from: CLLocation(latitude: last.lat, longitude: last.lon))
            check(slid < 3 && abs(first.zoom - last.zoom) < 0.05 && abs(first.pitch - last.pitch) < 1, String(format: "\(name): map stayed put until then (moved %.1f m, zoom %.2f to %.2f, tilt %.0f to %.0f)", slid, first.zoom, last.zoom, first.pitch, last.pitch))
        }
        check(resumed.map { (7.5...10.5).contains($0 - up) } ?? false, "\(name): following resumed " + (resumed.map { String(format: "%.1f s after release", $0 - up) } ?? "never"))
        for _ in 0..<3 { place(here); Thread.sleep(forTimeInterval: 1) }
        if let back = states().last { check(abs(back.pitch - before.pitch) < 2 && abs(back.zoom - before.zoom) < 0.3, String(format: "\(name): view restored (zoom %.2f, tilt %.0f)", back.zoom, back.pitch)) }
        let shift = drift(since: begin)
        check(shift < 1, String(format: "\(name): panels moved %.1f pt", shift))
    }
    /// The largest move of any panel since the given time, against where it stood just before.
    private func drift(since begin: TimeInterval) -> CGFloat {
        var most: CGFloat = 0
        for panel in ["header", "banner", "controls", "actions"] {
            let all = frames(panel)
            guard let rest = all.last(where: { $0.0 < begin })?.1 else { continue }
            for (time, now) in all where time >= begin {
                let moved = max(abs(now.minX - rest.minX), abs(now.minY - rest.minY))
                if moved >= 1 { note(String(format: "   \(panel) at %.1f s: \(text(rest)) to \(text(now))", time - begin)) }
                most = max(most, moved)
            }
        }
        return most
    }

    // MARK: Check 2, larger text with real places

    func test3LargerText() {
        let start = CLLocationCoordinate2D(latitude: 47.62040, longitude: -122.34910)
        for (size, name) in [("UICTContentSizeCategoryL", "standard text"), ("UICTContentSizeCategoryXXXL", "largest standard text"), ("UICTContentSizeCategoryAccessibilityXXXL", "largest accessibility text")] {
            launch(["-world", "los_santos", "-mapAppearance", "light", "-probe-destination", "47.60970;-122.34220;Pike Place Market;85 Pike Street, Seattle", "-UIPreferredContentSizeCategoryName", size], at: start)
            guard app.buttons["Preview route"].waitForExistence(timeout: 20) else { check(false, "\(name): place details shown"); continue }
            both { side in
                self.layout("\(name), \(side), place details", ["Preview route", "Save destination", "Clear destination", "Locate", "Map tilt", "Settings", "Worlds"])
                let link = self.app.descendants(matching: .any)["Open in Google Maps"].firstMatch
                for _ in 0..<6 where !(link.exists && link.isHittable) { if let card = self.frame("details") { self.point(CGPoint(x: card.midX, y: card.maxY - 20)).press(forDuration: 0.05, thenDragTo: self.point(CGPoint(x: card.midX, y: card.minY + 10))) } }
                self.check(link.exists && link.isHittable, "\(name), \(side), place details: the last row can be reached")
            }
            guard preview(at: start) else { continue }
            let other = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alternative'")).firstMatch
            both { side in
                self.layout("\(name), \(side), route choices", ["Start navigation", "Route steps", "Save destination", "Clear destination", "Locate", "Settings"])
                if other.exists { other.tap(); self.check(other.isSelected, "\(name), \(side), route choices: the other route can be chosen [\(other.label)]") } else { self.note("\(name), \(side): only one route offered") }
            }
            still(at: start)
            app.buttons["Start navigation"].tap()
            guard app.buttons["End navigation"].waitForExistence(timeout: 15) else { check(false, "\(name): navigation started"); shot("\(name) no navigation"); continue }
            both { side in
                for step in 0..<4 { self.place(CLLocationCoordinate2D(latitude: start.latitude + Double(step) * 0.00002, longitude: start.longitude), course: 0, speed: 12); Thread.sleep(forTimeInterval: 1) }
                self.layout("\(name), \(side), speed gauge", ["End navigation", "Route steps", "Mute guidance", "Locate", "Map tilt", "Settings"])
                let speeds = ["43", "km/h"].filter { !self.app.staticTexts[$0].exists }
                self.check(speeds.isEmpty, "\(name), \(side), speed gauge: shows 43 km/h" + (speeds.isEmpty ? "" : ", missing \(speeds)"))
                let units = self.app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'km/h'")).allElementsBoundByIndex.map(\.label)
                self.check(units.count == 1, "\(name), \(side), speed gauge: speed is shown once \(units)")
            }
        }
    }
    private func both(_ body: (String) -> Void) {
        body("portrait")
        XCUIDevice.shared.orientation = .landscapeLeft; Thread.sleep(forTimeInterval: 2)
        body("landscape")
        XCUIDevice.shared.orientation = .portrait; Thread.sleep(forTimeInterval: 2)
    }
    private func layout(_ name: String, _ buttons: [String]) {
        Thread.sleep(forTimeInterval: 1)
        shot(name)
        let screen = CGRect(origin: .zero, size: app.frame.size)
        let landscape = screen.width > screen.height
        var missing = [String]()
        for button in buttons {
            let found = app.buttons[button].firstMatch
            if !found.exists { missing.append("\(button) is not there") } else if !found.isHittable { missing.append("\(button) cannot be tapped") }
        }
        check(missing.isEmpty, "\(name): every button can be tapped" + (missing.isEmpty ? "" : " except: " + missing.joined(separator: ", ")))
        let panels = (landscape ? ["header", "banner", "controls", "details", "actions"] : ["top", "controls", "details", "actions"]).compactMap { panel -> (String, CGRect)? in
            guard panel != "details" || app.buttons["Clear destination"].exists, panel != "banner" || app.buttons["End navigation"].exists else { return nil }
            return frame(panel).map { (panel, $0) }
        }
        var clashes = [String]()
        for (index, one) in panels.enumerated() {
            if !screen.insetBy(dx: -1, dy: -1).contains(one.1) { clashes.append("\(one.0) leaves the screen \(text(one.1))") }
            for other in panels[(index + 1)...] where one.1.intersection(other.1).height > 2 && one.1.intersection(other.1).width > 2 { clashes.append("\(one.0) \(text(one.1)) covers \(other.0) \(text(other.1))") }
        }
        check(clashes.isEmpty, "\(name): panels do not overlap" + (clashes.isEmpty ? "" : ": " + clashes.joined(separator: "; ")))
        note("   " + panels.map { "\($0.0) \(text($0.1))" }.joined(separator: ", "))
    }

    // MARK: Check 3, pasted destinations and numbered addresses with the real search services

    private let pasted = ["  37.8029, -122.4484  ", "geo:37.8029,-122.4484?q=37.8029,-122.4484(Palace of Fine Arts)", "google.navigation:q=37.8029,-122.4484",
                          "https://www.google.com/maps/search/?api=1&query=37.8029%2C-122.4484", "See you here: https://www.google.com/maps/place/Palace+of+Fine+Arts"]
    private let addresses = ["75001, Paris", "10, Downing Street, London", "221B Baker Street, London", "1600 Pennsylvania Avenue NW, Washington"]

    func test4Search() {
        launch(["-world", "los_santos", "-mapAppearance", "light"], at: welcomeCenter)
        allowLocation()
        for value in pasted {
            guard openSearch() else { return }
            let begin = uptime
            paste(value)
            Thread.sleep(forTimeInterval: 3)
            check(providers(since: begin).isEmpty, "search, pasted [\(value)]: nothing sent to a search service" + sent(since: begin))
            let open = app.buttons["Open destination"].firstMatch
            check(open.exists, "search, pasted [\(value)]: offers to open the destination")
            if value == pasted[0] || value == pasted[4] { shot("search pasted \(value == pasted[0] ? "coordinates" : "link in a message")") }
            guard open.exists else { app.buttons["Done"].firstMatch.tap(); continue }
            open.tap()
            let confirm = app.alerts.buttons["Open destination"]
            guard confirm.waitForExistence(timeout: 5) else { check(false, "search, pasted [\(value)]: asks before opening"); continue }
            let question = app.alerts.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " / ")
            for _ in 0..<2 { place(welcomeCenter); Thread.sleep(forTimeInterval: 0.5) }
            confirm.tap()
            if app.buttons["Clear destination"].waitForExistence(timeout: 6) {
                check(true, "search, pasted [\(value)]: opened as [\(app.staticTexts["Shared destination"].exists ? "shared destination" : "?")] after asking [\(question)]")
                check(app.buttons["Start navigation"].waitForExistence(timeout: 25), "search, pasted [\(value)]: a route was found")
                app.buttons["Clear destination"].tap()
            } else if app.searchFields.firstMatch.waitForExistence(timeout: 5) {
                Thread.sleep(forTimeInterval: 4)
                check(true, "search, pasted [\(value)]: a named place opens the search, field=[\(app.searchFields.firstMatch.value as? String ?? "")]" + sent(since: begin))
                app.buttons["Done"].firstMatch.tap()
            } else { check(false, "search, pasted [\(value)]: opened"); shot("search pasted failed") }
        }
        for value in addresses {
            guard openSearch() else { return }
            let begin = uptime
            paste(value)
            let found = result(since: begin)
            check(!app.buttons["Open destination"].exists, "search, address [\(value)]: not taken for coordinates")
            check(found.contains("RESULT") && !found.contains(" 0 places"), "search, address [\(value)]: \(found)")
            if value == addresses[0] { shot("search numbered address") }
            app.buttons["Done"].firstMatch.tap()
        }
    }

    func test5QuestPlacePicker() {
        launch(["-world", "los_santos", "-mapAppearance", "light"], at: welcomeCenter)
        allowLocation()
        app.buttons["Quests"].firstMatch.tap()
        app.buttons["Add a quest"].firstMatch.tap()
        let title = app.textFields["Quest title"]
        guard title.waitForExistence(timeout: 8) else { check(false, "quest editor opened"); return }
        title.tap(); title.typeText("Example task")
        if app.buttons["Add details"].exists { app.buttons["Add details"].tap() }
        let choose = app.buttons["Choose a place"].firstMatch
        for _ in 0..<5 where !(choose.exists && choose.isHittable) { app.swipeUp() }
        guard choose.exists else { check(false, "quest editor offers a place"); shot("quest editor failed"); return }
        choose.tap()
        guard app.searchFields.firstMatch.waitForExistence(timeout: 8) else { check(false, "quest place picker opened"); return }
        for value in pasted {
            let begin = uptime
            paste(value)
            Thread.sleep(forTimeInterval: 3)
            check(providers(since: begin).isEmpty, "quest picker, pasted [\(value)]: nothing sent to a search service" + sent(since: begin))
            note("   shown: " + app.staticTexts.allElementsBoundByIndex.prefix(8).map(\.label).joined(separator: " | "))
            if value == pasted[0] { shot("quest picker pasted coordinates") }
        }
        for value in addresses {
            let begin = uptime
            paste(value)
            let found = result(since: begin)
            check(found.contains("RESULT") && !found.contains(" 0 places"), "quest picker, address [\(value)]: \(found)")
            if value == addresses[0] { shot("quest picker numbered address") }
        }
        let place = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Washington'")).firstMatch
        if place.waitForExistence(timeout: 3) {
            let label = place.label
            place.tap()
            check(app.buttons["Change place"].firstMatch.waitForExistence(timeout: 5), "quest picker: the found address becomes the quest's place [\(label)]")
            shot("quest with an address")
        } else { check(false, "quest picker: a found address can be chosen") }
    }
    private func openSearch() -> Bool {
        let search = app.buttons["Search places"].firstMatch
        guard search.waitForExistence(timeout: 10) else { check(false, "search button is there"); shot("no search button"); return false }
        search.tap()
        return app.searchFields.firstMatch.waitForExistence(timeout: 8)
    }
    private func paste(_ value: String) {
        try? value.write(toFile: Self.out + "/paste.txt", atomically: true, encoding: .utf8)
        Thread.sleep(forTimeInterval: 0.6)
        let field = app.searchFields.firstMatch
        field.tap()
        let clear = field.buttons.firstMatch
        if clear.exists { clear.tap(); if !app.keyboards.firstMatch.exists { field.tap() } }
        func command() -> XCUIElement? { [app.menuItems["Paste"], app.buttons["Paste"], app.staticTexts["Paste"]].map(\.firstMatch).first { $0.exists } }
        for attempt in 0..<4 {
            if attempt % 2 == 0 { field.press(forDuration: 1.3) } else { field.tap() }
            let begin = uptime
            while command() == nil, uptime - begin < 2 { Thread.sleep(forTimeInterval: 0.2) }
            if let found = command() { found.tap(); return }
        }
        note("   no Paste command, so the text was typed: \(app.menuItems.allElementsBoundByIndex.map(\.label))")
        field.typeText(value)
    }
    private func providers(since begin: TimeInterval) -> [String] { lines(since: begin).map(\.text).filter { $0.hasPrefix("PROVIDER") } }
    private func sent(since begin: TimeInterval) -> String {
        let all = lines(since: begin).map(\.text).filter { text in ["PROVIDER", "SEARCH", "RESULT", "REFUSED"].contains { text.hasPrefix($0) } }
        return all.isEmpty ? "" : " {" + all.joined(separator: "; ") + "}"
    }
    private func result(since begin: TimeInterval) -> String {
        while uptime - begin < 40 {
            Thread.sleep(forTimeInterval: 1)
            if let done = lines(since: begin).last(where: { $0.text.hasPrefix("RESULT") || $0.text.hasPrefix("REFUSED") }) { Thread.sleep(forTimeInterval: 1); return done.text }
        }
        return "no answer in 40 s" + sent(since: begin)
    }

    // MARK: Check 4, a real ramp and exit near the Golden Gate Bridge

    func test6ExitsMetricRecordedVoice() { drive(imperial: false, themed: true) }
    func test7ExitsImperialRecordedVoice() { drive(imperial: true, themed: true) }
    func test8ExitsMetricPlainVoice() { drive(imperial: false, themed: false) }
    func test9ExitsImperialPlainVoice() { drive(imperial: true, themed: false) }

    private func drive(imperial: Bool, themed: Bool) {
        let name = "exits, \(imperial ? "imperial" : "metric"), \(themed ? "recorded" : "plain") voice"
        let trip = Self.trip.map { CLLocationCoordinate2D(latitude: $0.0, longitude: $0.1) }
        launch(["-waypoint-preserve-preferences", "-world", "los_santos", "-mapAppearance", "light", "-imperial", imperial ? "<true/>" : "<false/>", "-themedVoice", themed ? "<true/>" : "<false/>", "-voice", "<true/>",
                "-probe-destination", "37.80290;-122.44840;Palace of Fine Arts;San Francisco"], at: trip[0])
        guard preview(at: trip[0]) else { return }
        shot("\(name) preview")
        still(at: trip[0])
        let begin = uptime
        app.buttons["Start navigation"].tap()
        guard app.buttons["End navigation"].waitForExistence(timeout: 15) else { check(false, "\(name): navigation started"); return }
        var travelled = 0.0, leg = 0, into = 0.0, pictured = Set<String>()
        while travelled < 2560, leg < trip.count - 1 {
            let speed = travelled < 330 ? 13.0 : travelled < 2100 ? 22.0 : 15.0
            var left = speed
            while left > 0, leg < trip.count - 1 {
                let length = max(0.01, CLLocation(latitude: trip[leg].latitude, longitude: trip[leg].longitude).distance(from: CLLocation(latitude: trip[leg + 1].latitude, longitude: trip[leg + 1].longitude)))
                if into + left < length { into += left; left = 0 } else { left -= length - into; into = 0; leg += 1 }
            }
            guard leg < trip.count - 1 else { break }
            let a = trip[leg], b = trip[leg + 1], length = CLLocation(latitude: a.latitude, longitude: a.longitude).distance(from: CLLocation(latitude: b.latitude, longitude: b.longitude)), part = into / max(0.01, length)
            let east = (b.longitude - a.longitude) * cos(a.latitude * .pi / 180), north = b.latitude - a.latitude
            place(CLLocationCoordinate2D(latitude: a.latitude + (b.latitude - a.latitude) * part, longitude: a.longitude + (b.longitude - a.longitude) * part), course: (atan2(east, north) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360), speed: speed)
            travelled += speed
            Thread.sleep(forTimeInterval: 1)
            if let banner = lines(since: begin).last(where: { $0.text.hasPrefix("BANNER") })?.text {
                for cue in ["Take the ramp", "Take the exit"] where banner.hasPrefix("BANNER [\(cue)") && !pictured.contains(cue) { pictured.insert(cue); shot("\(name) \(cue)") }
            }
        }
        let all = lines(since: begin)
        for line in all where ["BANNER", "SAY", "CLIPS", "VOICE", "SPEECH", "SOUND"].contains(where: { line.text.hasPrefix($0) }) { note(String(format: "   %5.1f s ", line.time - begin) + line.text) }
        let banners = all.filter { $0.text.hasPrefix("BANNER") }.map(\.text), said = all.filter { $0.text.hasPrefix("SAY") }.map(\.text)
        check(banners.contains { $0.hasPrefix("BANNER [Take the ramp left") }, "\(name): banner says to take the ramp on the left")
        check(banners.contains { $0.hasPrefix("BANNER [Take the exit slight right") }, "\(name): banner says to take the exit on the right")
        for cue in ["Take the ramp left", "Take the exit slight right"] {
            check(said.contains { $0.contains("[\(cue)") }, "\(name): speaks [\(cue)] at the turn")
            let ahead = imperial ? "In 600 feet, \(cue)" : "In 180 metres, \(cue)"
            if cue.contains("exit") { check(said.contains { $0.lowercased().contains(ahead.lowercased()) }, "\(name): speaks [\(ahead)] beforehand") }
        }
        check(!said.contains { $0.lowercased().contains(imperial ? "metres" : "feet") }, "\(name): no distance in the other unit")
        check(all.contains { $0.text.hasPrefix(themed ? "SOUND ended" : "SPEECH ended") }, "\(name): sound played to its end")
        check(!all.contains { $0.text.hasPrefix("BANNER [Rerout") }, "\(name): no detour on the way")
    }

    // MARK: Helpers

    private struct State { let time: TimeInterval, follow: Bool, navigating: Bool, zoom, pitch, heading, lat, lon: Double }
    private func lines(since begin: TimeInterval = 0) -> [(time: TimeInterval, text: String)] {
        ((try? String(contentsOfFile: Self.log, encoding: .utf8)) ?? "").split(separator: "\n").compactMap { line in
            guard let space = line.firstIndex(of: " "), let time = Double(line[..<space]), time >= begin else { return nil }
            return (time, String(line[line.index(after: space)...]))
        }
    }
    private func states(since begin: TimeInterval? = nil) -> [State] {
        lines(since: begin ?? uptime - 1.5).compactMap { line in
            let part = line.text.split(separator: " ")
            guard part.count == 8, part[0] == "STATE" else { return nil }
            let n = part[3...].compactMap { Double($0) }
            return n.count == 5 ? State(time: line.time, follow: part[1] == "1", navigating: part[2] == "1", zoom: n[0], pitch: n[1], heading: n[2], lat: n[3], lon: n[4]) : nil
        }
    }
    private func frames(_ panel: String) -> [(TimeInterval, CGRect)] {
        lines().compactMap { line in
            let part = line.text.split(separator: " ")
            guard part.count == 6, part[0] == "FRAME", part[1] == panel else { return nil }
            let n = part[2...].compactMap { Double($0) }
            return n.count == 4 ? (line.time, CGRect(x: n[0], y: n[1], width: n[2], height: n[3])) : nil
        }
    }
    private func frame(_ panel: String) -> CGRect? { frames(panel).last?.1 }
    private func text(_ r: CGRect) -> String { String(format: "(%.0f,%.0f %.0fx%.0f)", r.minX, r.minY, r.width, r.height) }
    private func note(_ text: String) {
        print("PROBE \(text)")
        let path = Self.out + "/results.txt"
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        if let handle = FileHandle(forWritingAtPath: path) { handle.seekToEndOfFile(); handle.write(Data((text + "\n").utf8)); try? handle.close() }
    }
    private func check(_ ok: Bool, _ text: String) { note((ok ? "PASS " : "FAIL ") + text) }
    private func shot(_ name: String) {
        Self.shots += 1
        let device = Int(max(app.frame.width, app.frame.height))
        let file = String(format: "%03d ", Self.shots) + "\(device) " + String(name.map { $0.isLetter || $0.isNumber || " ,-".contains($0) ? $0 : "_" })
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: Self.out + "/shots/\(file).png"))
    }
    private func point(_ p: CGPoint) -> XCUICoordinate { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y)) }

    private func launch(_ arguments: [String], at here: CLLocationCoordinate2D) {
        app.terminate()
        try? FileManager.default.removeItem(atPath: Self.log)
        try? FileManager.default.removeItem(atPath: Self.out + "/paste.txt")
        place(here)
        app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launchArguments = ["-waypoint-ui-testing", "-waypoint-skip-intro"] + arguments
        app.launch()
    }
    private func allow() {
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 8) { allow.tap() }
    }
    private func allowLocation() {
        let locate = app.buttons["Locate"].firstMatch
        guard locate.waitForExistence(timeout: 20) else { check(false, "the map opened"); return }
        locate.tap(); allow()
        for _ in 0..<4 { place(welcomeCenter); Thread.sleep(forTimeInterval: 1) }
    }
    private func preview(at start: CLLocationCoordinate2D) -> Bool {
        let preview = app.buttons["Preview route"], begin = app.buttons["Start navigation"]
        guard preview.waitForExistence(timeout: 20) else { check(false, "place details shown"); shot("no preview"); return false }
        place(start); preview.tap(); allow()
        for _ in 0..<20 where !begin.exists {
            place(start)
            if preview.exists && preview.isHittable { preview.tap() }
            _ = begin.waitForExistence(timeout: 3)
        }
        check(begin.exists, "a route was found")
        if !begin.exists { shot("no route") }
        return begin.exists
    }
    private func still(at here: CLLocationCoordinate2D) { for _ in 0..<2 { place(here); Thread.sleep(forTimeInterval: 1) } }
    private var reported: CLLocationCoordinate2D?
    private func place(_ wanted: CLLocationCoordinate2D, course: Double = 0, speed: Double = 0) {
        var coordinate = wanted
        if let reported, reported.latitude == wanted.latitude, reported.longitude == wanted.longitude { coordinate.latitude += 0.00001 }
        reported = coordinate
        XCUIDevice.shared.location = XCUILocation(location: CLLocation(coordinate: coordinate, altitude: 10, horizontalAccuracy: 5, verticalAccuracy: 5, course: course, speed: speed, timestamp: Date()))
    }

    /// Several fingers at once. XCTest offers no public way to drag two fingers side by side, so this uses the call behind its own gestures.
    private func fingers(_ paths: [(CGPoint, CGPoint)], _ landscape: Bool, seconds: Double = 0.9) {
        let begin = uptime
        synthesize(paths, orientation: landscape ? 3 : 1, seconds: seconds)
        Thread.sleep(forTimeInterval: 0.3)
        let landed = lines(since: begin).filter { $0.text.hasPrefix("TOUCH down") }.map { $0.text.split(separator: " ").compactMap { Double($0) } }
        let near = landed.contains { p in p.count == 2 && paths.contains { abs($0.0.x - p[0]) < 30 && abs($0.0.y - p[1]) < 30 } }
        guard landscape, !near else { return }
        note("   landscape touches landed at \(landed), so they are sent again in portrait coordinates")
        for _ in 0..<11 { Thread.sleep(forTimeInterval: 1) }
        let width = min(app.frame.width, app.frame.height)
        func turned(_ p: CGPoint) -> CGPoint { CGPoint(x: width - p.y, y: p.x) }
        synthesize(paths.map { (turned($0.0), turned($0.1)) }, orientation: 1, seconds: seconds)
    }
    private func synthesize(_ paths: [(CGPoint, CGPoint)], orientation: Int, seconds: Double) {
        typealias RecordInit = @convention(c) (NSObject, Selector, NSString, Int) -> Unmanaged<NSObject>
        typealias PathInit = @convention(c) (NSObject, Selector, CGPoint, Double) -> Unmanaged<NSObject>
        typealias Move = @convention(c) (NSObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (NSObject, Selector, Double) -> Void
        typealias Done = @convention(block) (ObjCBool, NSError?) -> Void
        typealias Send = @convention(c) (NSObject, Selector, NSObject, @escaping Done) -> Void
        guard let recordClass = NSClassFromString("XCSynthesizedEventRecord") as? NSObject.Type, let pathClass = NSClassFromString("XCPointerEventPath") as? NSObject.Type else { note("   no event classes"); return }
        func make(_ type: AnyClass) -> NSObject { (type as AnyObject).perform(NSSelectorFromString("alloc")).takeUnretainedValue() as! NSObject }
        let startRecord = NSSelectorFromString("initWithName:interfaceOrientation:"), startPath = NSSelectorFromString("initForTouchAtPoint:offset:")
        let move = NSSelectorFromString("moveToPoint:atOffset:"), lift = NSSelectorFromString("liftUpAtOffset:"), add = NSSelectorFromString("addPointerEventPath:")
        guard recordClass.instancesRespond(to: startRecord), recordClass.instancesRespond(to: add), pathClass.instancesRespond(to: startPath), pathClass.instancesRespond(to: move), pathClass.instancesRespond(to: lift) else {
            note("   event methods changed: \(methods(recordClass)) \(methods(pathClass))"); return
        }
        let blank = make(recordClass)
        let record = unsafeBitCast(blank.method(for: startRecord), to: RecordInit.self)(blank, startRecord, "Probe", orientation).takeRetainedValue()
        for (from, to) in paths {
            let empty = make(pathClass)
            let path = unsafeBitCast(empty.method(for: startPath), to: PathInit.self)(empty, startPath, from, 0).takeRetainedValue()
            let steps = 45
            for step in 1...steps {
                let part = CGFloat(step) / CGFloat(steps)
                unsafeBitCast(path.method(for: move), to: Move.self)(path, move, CGPoint(x: from.x + (to.x - from.x) * part, y: from.y + (to.y - from.y) * part), 0.1 + seconds * Double(part))
            }
            unsafeBitCast(path.method(for: lift), to: Lift.self)(path, lift, 0.1 + seconds + 0.25)
            _ = record.perform(add, with: path)
        }
        let source = NSSelectorFromString("eventSynthesizer"), send = NSSelectorFromString("synthesizeEvent:completion:")
        guard XCUIDevice.shared.responds(to: source), let synthesizer = XCUIDevice.shared.perform(source)?.takeUnretainedValue() as? NSObject, synthesizer.responds(to: send) else {
            note("   no event sender: \(methods(recordClass)) \(methods(type(of: XCUIDevice.shared)))"); return
        }
        let sent = expectation(description: "touches sent")
        let done: Done = { ok, error in
            if !ok.boolValue { print("PROBE    touches refused: \(error?.localizedDescription ?? "no reason")") }
            sent.fulfill()
        }
        unsafeBitCast(synthesizer.method(for: send), to: Send.self)(synthesizer, send, record, done)
        wait(for: [sent], timeout: 20)
    }
    private func methods(_ type: AnyClass) -> [String] {
        var count: UInt32 = 0
        guard let list = class_copyMethodList(type, &count) else { return [] }
        defer { free(list) }
        return (0..<Int(count)).map { NSStringFromSelector(method_getName(list[$0])) }
    }

    /// The driving route from the Golden Gate Bridge Welcome Center to the Palace of Fine Arts, from OpenStreetMap data.
    private static let trip: [(Double, Double)] = [(37.807628,-122.474832),(37.807599,-122.474877),(37.807563,-122.474936),(37.807547,-122.474963),(37.807486,-122.475021),(37.807410,-122.475144),(37.806968,-122.475784),(37.806895,-122.475853),(37.806860,-122.475882),(37.806854,-122.475886),(37.806852,-122.475888),(37.806804,-122.475918),(37.806726,-122.475837),(37.806465,-122.475560),(37.806430,-122.475522),(37.806425,-122.475517),(37.806407,-122.475497),(37.806337,-122.475421),(37.806370,-122.475336),(37.806386,-122.475279),(37.806397,-122.475223),(37.806400,-122.475200),(37.806403,-122.475176),(37.806405,-122.475152),(37.806406,-122.475127),(37.806407,-122.475096),(37.806407,-122.475067),(37.806405,-122.475040),(37.806403,-122.475016),(37.806364,-122.474780),(37.806234,-122.474640),(37.806157,-122.474559),(37.806038,-122.474435),(37.805940,-122.474333),(37.805857,-122.474245),(37.805745,-122.474126),(37.805652,-122.474025),(37.805600,-122.473967),(37.805555,-122.473919),(37.805461,-122.473814),(37.805357,-122.473698),(37.805263,-122.473591),(37.805168,-122.473479),(37.805073,-122.473368),(37.804981,-122.473256),(37.804887,-122.473142),(37.804795,-122.473027),(37.804705,-122.472911),(37.804616,-122.472793),(37.804529,-122.472674),(37.804442,-122.472551),(37.804400,-122.472491),(37.804313,-122.472363),(37.803916,-122.471693),(37.803875,-122.471624),(37.803834,-122.471553),(37.803795,-122.471484),(37.803756,-122.471415),(37.803719,-122.471346),(37.803681,-122.471271),(37.803646,-122.471199),(37.803611,-122.471126),(37.803578,-122.471052),(37.803546,-122.470982),(37.803517,-122.470917),(37.803484,-122.470844),(37.803455,-122.470775),(37.803414,-122.470683),(37.803373,-122.470584),(37.803332,-122.470485),(37.803288,-122.470377),(37.803238,-122.470250),(37.803187,-122.470116),(37.803135,-122.469974),(37.803089,-122.469848),(37.803046,-122.469721),(37.803007,-122.469603),(37.802966,-122.469478),(37.802927,-122.469351),(37.802889,-122.469224),(37.802857,-122.469111),(37.802822,-122.468987),(37.802786,-122.468851),(37.802752,-122.468715),(37.802720,-122.468577),(37.802687,-122.468431),(37.802657,-122.468292),(37.802630,-122.468160),(37.802605,-122.468034),(37.802580,-122.467909),(37.802573,-122.467873),(37.802247,-122.466176),(37.802220,-122.466045),(37.802144,-122.465708),(37.802060,-122.465272),(37.801953,-122.464734),(37.801615,-122.463052),(37.801574,-122.462803),(37.801539,-122.462541),(37.801514,-122.462283),(37.801501,-122.462033),(37.801497,-122.461788),(37.801503,-122.461517),(37.801514,-122.461339),(37.801522,-122.461250),(37.801539,-122.461085),(37.801561,-122.460913),(37.801585,-122.460759),(37.801613,-122.460606),(37.801647,-122.460445),(37.801679,-122.460314),(37.801712,-122.460186),(37.801756,-122.460038),(37.801800,-122.459896),(37.801839,-122.459776),(37.801989,-122.459326),(37.802252,-122.458537),(37.802378,-122.458159),(37.802494,-122.457809),(37.802541,-122.457662),(37.802682,-122.457172),(37.802753,-122.456845),(37.802829,-122.456479),(37.802915,-122.455942),(37.802972,-122.455445),(37.802960,-122.454534),(37.802952,-122.454250),(37.802954,-122.454127),(37.802942,-122.453700),(37.802935,-122.453497),(37.802931,-122.453335),(37.802927,-122.453241),(37.802923,-122.453149),(37.802919,-122.453090),(37.802914,-122.453022),(37.802906,-122.452928),(37.802896,-122.452832),(37.802876,-122.452682),(37.802864,-122.452600),(37.802850,-122.452520),(37.802836,-122.452439),(37.802824,-122.452377),(37.802823,-122.452368),(37.802819,-122.452351),(37.802802,-122.452289),(37.802768,-122.452157),(37.802863,-122.452039),(37.802964,-122.451908),(37.803083,-122.451746),(37.803188,-122.451594),(37.803293,-122.451437),(37.803367,-122.451320),(37.803423,-122.451225),(37.803433,-122.451208),(37.803446,-122.451182),(37.803513,-122.451061),(37.803577,-122.450944),(37.803613,-122.450873),(37.803647,-122.450804),(37.803681,-122.450733),(37.803714,-122.450662),(37.803746,-122.450590),(37.803778,-122.450519),(37.803809,-122.450446),(37.803839,-122.450373),(37.803868,-122.450300),(37.803897,-122.450226),(37.803925,-122.450154),(37.803953,-122.450078),(37.803979,-122.450003),(37.804004,-122.449928),(37.804027,-122.449858),(37.804062,-122.449747),(37.804016,-122.449724),(37.803992,-122.449712),(37.803885,-122.449658),(37.803876,-122.449705),(37.803863,-122.449755),(37.803853,-122.449792),(37.803824,-122.449886),(37.803795,-122.449971),(37.803729,-122.450151),(37.803685,-122.450262),(37.803625,-122.450404),(37.803581,-122.450506),(37.803538,-122.450605),(37.803523,-122.450630),(37.803505,-122.450646),(37.803485,-122.450652),(37.803465,-122.450650),(37.803445,-122.450638),(37.803431,-122.450621),(37.803417,-122.450596),(37.803380,-122.450520),(37.803337,-122.450441),(37.803299,-122.450379),(37.803268,-122.450331),(37.803226,-122.450269),(37.803184,-122.450214),(37.803148,-122.450167),(37.803106,-122.450117),(37.803063,-122.450069),(37.803009,-122.450014),(37.802953,-122.449959),(37.802890,-122.449900),(37.802875,-122.449888),(37.802857,-122.449877),(37.802840,-122.449871),(37.802823,-122.449863),(37.802808,-122.449851),(37.802797,-122.449837),(37.802788,-122.449816),(37.802781,-122.449796),(37.802777,-122.449770),(37.802777,-122.449746),(37.802790,-122.449619),(37.802743,-122.449607),(37.802711,-122.449599)]
}
