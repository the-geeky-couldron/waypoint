import Foundation
import XCTest
@testable import WaypointKit

/// Answers from the internet, links and files can hold anything. Each reader gets thousands of damaged versions of a
/// good example. It may refuse them, but it must never stop the app. The damage is the same in every run, so a
/// failure can be repeated. Android's `HostileInputTest` does the same.
final class HostileInputTests: XCTestCase {
    private var random = Repeatable(seed: 20261229)
    private let here = Coordinate(latitude: 51.5, longitude: -0.12)

    /// Values that most often break a reader: extremes, other types and characters with a meaning of their own.
    private static let strange = ["0", "-1", "1e308", "-1e308", "1e-320", "2147483648", "9223372036854775807", "-9223372036854775808", "99999999999999999999",
                                  "null", "true", "[]", "{}", "[[]]", #""""#, #""NaN""#, #""-0""#, #""\u0000""#, #""\ud800""#, #""%00%ff%""#, "\"" + String(repeating: "9", count: 400) + "\""]
    private static let value = try! NSRegularExpression(pattern: #""(?:[^"\\]|\\.)*"(?!\s*:)|-?[0-9][0-9.eE+-]*|true|false|null"#)

    private func damagedJSON(_ source: String) -> Data {
        var text = source
        for _ in 0..<Int.random(in: 1...3, using: &random) {
            let places = Self.value.matches(in: text, range: NSRange(text.startIndex..., in: text))
            guard let place = places.randomElement(using: &random), let range = Range(place.range, in: text) else { break }
            text.replaceSubrange(range, with: Self.strange.randomElement(using: &random)!)
        }
        return Data(text.utf8)
    }
    private func damagedText(_ source: String) -> String {
        var text = source
        for _ in 0..<Int.random(in: 1...4, using: &random) {
            let at = text.index(text.startIndex, offsetBy: Int.random(in: 0...text.count, using: &random))
            if Bool.random(using: &random) || text.isEmpty {
                let pieces = ["%", "%2", "%00", "+", "-", ",", ".", "@", "\\", "//", "?q=", "&q=", "#", "\u{0}", "\u{1F697}", "é", "٣", String(repeating: "9", count: 40), String(repeating: " ", count: 40)]
                text.insert(contentsOf: pieces.randomElement(using: &random)!, at: at)
            } else { text.removeSubrange(at..<(text.index(at, offsetBy: Int.random(in: 1...8, using: &random), limitedBy: text.endIndex) ?? text.endIndex)) }
        }
        return text
    }
    private func damagedBytes(_ source: [UInt8]) -> [UInt8] {
        var bytes = source
        for _ in 0..<Int.random(in: 1...4, using: &random) { bytes[Int.random(in: 0..<bytes.count, using: &random)] = Int.random(in: 0..<4, using: &random) == 0 ? 255 : UInt8.random(in: 0...255, using: &random) }
        return Int.random(in: 0..<4, using: &random) == 0 ? Array(bytes.prefix(Int.random(in: 0...bytes.count, using: &random))) : bytes
    }

    func testLinks() {
        let links = ["geo:51.5,-0.12?q=51.5,-0.12(Example)", "google.navigation:q=Example+Road&mode=d", "geo:0,0?q=Caf%C3%A9%20Example",
                     "https://www.google.com/maps/dir/?api=1&destination=51.5%2C-0.12", "https://maps.google.com/maps?q=Example%20Road", "https://maps.apple.com/?daddr=51.5,-0.12", "51.5, -0.12",
                     "12 Example Road, Example Town", "https://www.google.com/maps/place/Example+Place/@51.5,-0.1,17z/data=!3m1!4b1!4m2!3m1!3d51.5!4d-0.12"]
        for _ in 0..<4000 {
            let text = damagedText(links.randomElement(using: &random)!)
            for found in [NavigationSharing.parseText(text), NavigationImport.parse(text)] {
                if case .point(let point, _)? = found { XCTAssertTrue(point.isValid, text) }
            }
            _ = NavigationSharing.isDestinationInput(text)
        }
    }

    func testRouteAnswers() throws {
        let step = { (type: String, at: String, metres: String) in #"{"name":"Main Street","ref":"A1","distance":\#(metres),"duration":60.0,"driving_side":"left","maneuver":{"type":"\#(type)","modifier":"left","exit":2,"bearing_before":10,"bearing_after":190,"location":[\#(at),0.0]}}"# }
        let route = #"{"distance":111.0,"duration":60.0,"geometry":"???o}@","legs":[{"distance":111.0,"duration":60.0,"steps":[\#(step("depart", "0.0", "50.0")),\#(step("roundabout", "0.0005", "61.0")),\#(step("arrive", "0.001", "0.0"))]}]}"#
        let answer = #"{"code":"Ok","routes":[\#(route)]}"#
        XCTAssertEqual(try RoutePreparation.options(Data(answer.utf8)).count, 1)
        for _ in 0..<3000 {
            let data = damagedJSON(answer)
            _ = try? RoutePreparation.options(data, expectedOrigin: Coordinate(latitude: 0, longitude: 0), expectedDestination: Coordinate(latitude: 0, longitude: 0.001))
            _ = try? RoutePreparation.prepare(data, imperial: true)
        }
        for _ in 0..<4000 { if let points = try? RoutePreparation.decodePolyline6(damagedText("_izlhA~rlgdF_{geC~ywl@_kwzCn`{nI???o}@")) { XCTAssertTrue(points.allSatisfy(\.isValid)) } }
    }

    func testTransitSpeedLimitAndPlaceAnswers() throws {
        let leg = { (mode: String) in #"{"mode":"\#(mode)","startTime":"2026-11-09T07:45:00Z","endTime":"2026-11-09T07:52:00Z","from":{"name":"A"},"to":{"name":"B"},"distance":503.5,"routeShortName":"335","headsign":"Airport","realTime":true,"intermediateStops":[{},{}],"agencyName":"Example"}"# }
        let trips = #"{"itineraries":[{"startTime":"2026-11-09T07:45:00Z","endTime":"2026-11-09T08:20:00Z","transfers":1,"legs":[\#(leg("WALK")),\#(leg("BUS"))]}]}"#
        let limits = #"{"elements":[{"tags":{"maxspeed":"50"},"geometry":[{"lat":51.5,"lon":-0.1201},{"lat":51.5,"lon":-0.1199}]},{"tags":{"maxspeed":"30 mph"},"geometry":[{"lat":51.5001,"lon":-0.12}]}]}"#
        let found = #"{"features":[{"properties":{"osm_type":"N","osm_id":1,"name":"River Cafe","street":"Example Road","housenumber":"4","city":"Town","osm_value":"cafe"},"geometry":{"type":"Point","coordinates":[-0.12,51.5]}}]}"#
        XCTAssertEqual(try TransitTrip.decode(Data(trips.utf8)).count, 1)
        XCTAssertEqual(try SpeedLimit.nearest(in: Data(limits.utf8), to: here), 50)
        XCTAssertEqual(try MapService.decodePlaces(Data(found.utf8)).count, 1)
        for _ in 0..<3000 {
            if let trips = try? TransitTrip.decode(damagedJSON(trips)) { XCTAssertTrue(trips.allSatisfy { $0.minutes >= 0 }) }
            if let limit = try? SpeedLimit.nearest(in: damagedJSON(limits), to: here) { XCTAssertTrue((5...320).contains(limit), "\(limit)") }
            if let places = try? MapService.decodePlaces(damagedJSON(found)) { XCTAssertTrue(places.allSatisfy { $0.coordinate.isValid }) }
        }
    }

    func testReleasesAndSavedData() throws {
        let releases = #"[{"tag_name":"ios-v9.8.7","draft":false,"prerelease":false,"html_url":"https://github.com/the-geeky-couldron/waypoint/releases/tag/ios-v9.8.7"}]"#
        XCTAssertEqual(try IOSRelease.newerRelease(in: Data(releases.utf8), currentVersion: "1.0.0")?.version, "9.8.7")
        let regions = #"{"regions":[{"bbox":[40,-10,60,10],"url":"https://github.com/PimpinPumpkin/Vela/releases/download/places-overlays/example.pmtiles"}]}"#
        XCTAssertEqual(try NearbyPlaces.regions(Data(regions.utf8)).count, 1)
        let place = Place(id: "a", name: "Home", address: "1 Example Road", coordinate: here)
        let saved = String(decoding: try JSONEncoder().encode([place]), as: UTF8.self)
        XCTAssertEqual(StoredPlaces.decode(Data(saved.utf8)).count, 1)
        var book = QuestBook()
        let quest = Quest(title: "Example", notes: "Notes", place: place, hasFocus: true)
        try book.save(quest)
        XCTAssertTrue(book.startFocus(quest.id, uptime: 100, now: Date(timeIntervalSince1970: 1_790_000_000), bootID: "a"))
        let quests = String(decoding: try JSONEncoder().encode(book), as: UTF8.self)
        XCTAssertEqual(try QuestBook.restore(Data(quests.utf8)).quests.count, 1)
        for _ in 0..<3000 {
            if let release = try? IOSRelease.newerRelease(in: damagedJSON(releases), currentVersion: "1.0.0") { XCTAssertEqual(release.url.host, "github.com") }
            if let regions = try? NearbyPlaces.regions(damagedJSON(regions)) { XCTAssertTrue(regions.allSatisfy { $0.url.host == "github.com" }) }
            XCTAssertTrue(StoredPlaces.decode(damagedJSON(saved)).allSatisfy { $0.coordinate.isValid })
            if let book = try? QuestBook.restore(damagedJSON(quests)) {
                _ = book.focus?.secondsLeft(uptime: 200, now: Date(timeIntervalSince1970: 1_790_000_100), bootID: "a")
                _ = book.focusAlert(uptime: 200, now: Date(timeIntervalSince1970: 1_790_000_100), bootID: "b")
            }
        }
    }

    func testPlaceTilesAndPackedData() async throws {
        let address = TileAddress(here, zoom: 14), bytes = [UInt8](placeArchiveExample)
        let archive = PlaceArchive { offset, length in Array(bytes[Int(offset)..<min(Int(offset) + length, bytes.count)]) }
        let good = try await archive.tiles([address], zoom: 14)[address]
        let tile = try XCTUnwrap(good)
        XCTAssertFalse(PlaceTile.places(tile, address, zoom: 14).isEmpty)
        for _ in 0..<8000 { XCTAssertTrue(PlaceTile.places(damagedBytes(tile), address, zoom: 14).allSatisfy { $0.coordinate.isValid }) }
        let packed = try XCTUnwrap(bytes.indices.dropLast(2).first { bytes[$0] == 0x1F && bytes[$0 + 1] == 0x8B })
        let first = Array(bytes[packed...])
        for _ in 0..<4000 { if let data = Inflate.gunzip(damagedBytes(first), limit: 100_000) { XCTAssertLessThanOrEqual(data.count, 100_000) } }
    }
}
