import Foundation
import XCTest
@testable import WaypointKit

final class OfflinePlacesTests: XCTestCase {
    private let area = MapBounds(south: 51.4, west: -0.2, north: 51.6, east: 0)
    private let folder = FileManager.default.temporaryDirectory.appendingPathComponent("offline-places-\(UUID().uuidString)")
    override func tearDown() { try? FileManager.default.removeItem(at: folder) }

    private func place(_ id: String, _ name: String, _ latitude: Double = 51.5, _ longitude: Double = -0.1, group: String = "food", kind: String = "cafe") -> NearbyPlace {
        NearbyPlace(id: id, name: name, coordinate: Coordinate(latitude: latitude, longitude: longitude), kind: kind, group: group, address: "1 Example Street", phone: "+44 20 0000 0000")
    }

    func testSavedNamesAreFoundWithoutTheNetworkAndSurviveARestart() async throws {
        let id = UUID(), store = OfflinePlaces(directory: folder)
        let bytes = try await store.save(id, bounds: area, places: [place("a", "Example Coffee House"), place("a", "Repeated"), place("b", "Example Gardens", 51.501, group: "park", kind: "park"),
                                                                   place("c", "Outside", 52), place("d", "")])
        let reopened = OfflinePlaces(directory: folder)
        let size = await reopened.bytes(id)
        XCTAssertEqual(size, bytes)
        let offline = NearbyPlaces(saved: reopened) { _, _ in XCTFail("nothing is downloaded inside a saved area"); throw ServiceError.http(500) }
        let here = Coordinate(latitude: 51.5, longitude: -0.1)
        let all = try await offline.nearby(here, category: .all), parks = try await offline.nearby(here, category: .parks), fuel = try await offline.nearby(here, category: .fuel)
        XCTAssertEqual(all.map(\.id), ["a", "b"])
        XCTAssertEqual(all.first?.phone, "+44 20 0000 0000")
        XCTAssertEqual(parks.map(\.id), ["b"])
        XCTAssertEqual(fuel, [], "covered, with nothing of that kind")
        let elsewhere = await reopened.nearby(Coordinate(latitude: 48, longitude: 2), category: .all)
        XCTAssertNil(elsewhere)
        let found = await reopened.search("coffee", near: nil)
        XCTAssertEqual(found.map(\.name), ["Example Coffee House"])
        XCTAssertEqual(found.first?.source, "Downloaded map places · OpenStreetMap")

        await reopened.remove(id)
        let gone = await reopened.bytes(id), after = await OfflinePlaces(directory: folder).search("coffee", near: nil)
        XCTAssertNil(gone); XCTAssertTrue(after.isEmpty)
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path), ["index.json"])
    }

    func testDamagedAndOversizedPacksAreRefused() async throws {
        let id = UUID(), store = OfflinePlaces(directory: folder)
        do { try await store.save(id, bounds: area, places: (0...5000).map { place("\($0)", "Example \($0)") }); XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? OfflinePlacesError, .tooManyPlaces) }
        do { try await store.save(id, bounds: area, places: (0..<5000).map { place("\($0)", String(repeating: "x", count: 2500)) }); XCTFail("expected an error") }
        catch { XCTAssertEqual(error as? OfflinePlacesError, .tooLarge) }
        do { try await store.save(id, bounds: MapBounds(south: 1, west: 1, north: 0, east: 0), places: []); XCTFail("expected an error") } catch {}
        try await store.save(id, bounds: area, places: [place("a", "Example Coffee House")])
        try Data("{\"version\":1".utf8).write(to: folder.appendingPathComponent(id.uuidString + ".json"))
        let damaged = await store.search("coffee", near: nil)
        XCTAssertTrue(damaged.isEmpty)
        try Data("not json".utf8).write(to: folder.appendingPathComponent("index.json"))
        let lost = await OfflinePlaces(directory: folder).bytes(id)
        XCTAssertNil(lost)
    }

    func testAreaLimitsMatchAndroid() {
        let view = OfflineArea(bounds: MapBounds(south: 51.48, west: -0.16, north: 51.52, east: -0.08), zoom: 13.7)
        XCTAssertEqual(view.minimumZoom, 11)
        // Zoom 11: 1 x 1, 12: 1 x 2, 13: 3 x 2, 14: 5 x 4 tiles are checked by counting them one by one.
        var expected = 0
        for zoom in 11...14 {
            var tiles = Set<TileAddress>()
            for latitude in stride(from: 51.48, through: 51.52, by: 0.0005) { for longitude in stride(from: -0.16, through: -0.08, by: 0.0005) { tiles.insert(TileAddress(Coordinate(latitude: latitude, longitude: longitude), zoom: zoom)) } }
            tiles.insert(TileAddress(Coordinate(latitude: 51.52, longitude: -0.08), zoom: zoom)); tiles.insert(TileAddress(Coordinate(latitude: 51.48, longitude: -0.08), zoom: zoom))
            tiles.insert(TileAddress(Coordinate(latitude: 51.52, longitude: -0.16), zoom: zoom))
            expected += Set(tiles.map(\.x)).count * Set(tiles.map(\.y)).count
        }
        XCTAssertEqual(view.tiles, expected)
        XCTAssertTrue(view.fits)
        XCTAssertFalse(OfflineArea(bounds: MapBounds(south: 40, west: -10, north: 60, east: 10), zoom: 5).fits)
        XCTAssertEqual(OfflineArea(bounds: MapBounds(south: 0, west: 170, north: 1, east: -170), zoom: 9).tiles, 0, "across the date line")
        XCTAssertEqual(OfflineArea(bounds: area, zoom: .infinity).minimumZoom, 12)
        XCTAssertFalse(OfflineArea(bounds: area, zoom: .nan).isValid)
    }

    func testSearchAsksBothSourcesAndSurvivesEither() async throws {
        let near = Coordinate(latitude: 51.5, longitude: -0.1)
        let good: @Sendable (String) -> PlaceSearch.Provider = { name in { _, _ in [Place(id: name, name: name, address: "", coordinate: near)] } }
        let bad: PlaceSearch.Provider = { _, _ in throw ServiceError.http(503) }
        let slow: PlaceSearch.Provider = { _, _ in try await Task.sleep(for: .seconds(20)); return [] }
        let both = try await PlaceSources(saved: nil, open: good("open"), standard: good("standard")).find("a", near: near)
        XCTAssertEqual(both.map(\.id), ["standard", "open"])
        let openOnly = try await PlaceSources(saved: nil, open: good("open"), standard: bad).find("a", near: near)
        XCTAssertEqual(openOnly.map(\.id), ["open"])
        let standardOnly = try await PlaceSources(saved: nil, open: slow, standard: good("standard"), timeout: .milliseconds(50)).find("a", near: near)
        XCTAssertEqual(standardOnly.map(\.id), ["standard"])
        do { _ = try await PlaceSources(saved: nil, open: bad, standard: bad).find("a", near: near); XCTFail("expected an error") } catch { guard case ServiceError.http(503) = error else { return XCTFail("\(error)") } }
        let anywhere = try await PlaceSources(saved: nil, open: { _, _ in XCTFail("needs a position"); return [] }, standard: good("standard")).find("a", near: nil)
        XCTAssertEqual(anywhere.map(\.id), ["standard"])
        let store = OfflinePlaces(directory: folder)
        try await store.save(UUID(), bounds: area, places: [place("a", "Example Coffee House")])
        let saved = try await PlaceSources(saved: store, open: bad, standard: bad).find("example coffee", near: near)
        XCTAssertEqual(saved.map(\.id), ["a"], "works without a connection")
    }
}

final class PlacePhotosTests: XCTestCase {
    private let museum = NearbyPlace(id: "a", name: "Example City Museum", coordinate: Coordinate(latitude: 51.5, longitude: -0.12), kind: "museum", group: "culture")

    private func page(_ title: String, latitude: Double = 51.5, image: String = "https://upload.wikimedia.org/a.jpg", license: String = "CC BY-SA 4.0") -> [String: Any] {
        ["title": title, "coordinates": [["lat": latitude, "lon": -0.12]],
         "imageinfo": [["thumburl": image, "extmetadata": ["LicenseShortName": ["value": license], "Artist": ["value": "<a href=\"//x\">Example &amp; Co</a>"]]] as [String: Any]]]
    }
    private func best(_ pages: [[String: Any]]) throws -> PlacePhoto? {
        let keyed = Dictionary(uniqueKeysWithValues: pages.enumerated().map { ("\($0.offset)", $0.element) })
        return PlacePhotos.best(in: try JSONSerialization.data(withJSONObject: ["query": ["pages": keyed]]), for: museum)
    }

    func testOnlyAMatchingLicensedNearbyPhotoIsUsed() throws {
        let photo = try XCTUnwrap(best([page("File:Example City Museum, front.jpg"), page("File:Example City Museum.jpg", latitude: 51.5015), page("File:Some street.jpg")]))
        XCTAssertEqual(photo.title, "Example City Museum, front.jpg")
        XCTAssertEqual(photo.credit, "Example & Co · CC BY-SA 4.0")
        XCTAssertEqual(photo.page.absoluteString, "https://commons.wikimedia.org/wiki/File:Example_City_Museum%2C_front.jpg")
        XCTAssertNil(try best([page("File:Some street.jpg")]))
        XCTAssertNil(try best([page("File:Example City Museum.jpg", latitude: 51.51)]))
        XCTAssertNil(try best([page("File:Example City Museum.jpg", license: "")]))
        for image in ["http://upload.wikimedia.org/a.jpg", "https://upload.wikimedia.org.example.org/a.jpg", "https://a@upload.wikimedia.org/a.jpg", "https://upload.wikimedia.org:8443/a.jpg"] {
            XCTAssertNil(try best([page("File:Example City Museum.jpg", image: image)]), image)
        }
        XCTAssertNil(PlacePhotos.best(in: Data("[]".utf8), for: museum))
    }

    func testPhotoSearchSendsOnlyThePosition() {
        let url = PlacePhotos.url(for: museum).absoluteString
        XCTAssertTrue(url.hasPrefix("https://commons.wikimedia.org/w/api.php?"))
        XCTAssertFalse(url.contains("Museum"))
        XCTAssertEqual(museum.mapIcon, "museum")
        XCTAssertEqual([12, 13.6, 15, 16, 17, 18, 22].map(NearbyPlace.pinLimit(zoom:)), [0, 4, 8, 14, 24, 36, 36])
        XCTAssertEqual(NearbyPlace(id: "", name: "", coordinate: museum.coordinate, kind: "Other", group: "health").mapIcon, "pharmacy")
        XCTAssertEqual(NearbyPlace(id: "", name: "", coordinate: museum.coordinate, kind: "Other", group: "x").mapIcon, "place")
    }
}
