import Foundation
import XCTest
@testable import WaypointKit

/// A small made-up archive, written by the PMTiles rules with a nested, compressed directory and six invented places near London.
let placeArchiveExample = Data(base64Encoded:
        "UE1UaWxlcwN/AAAAAAAAABkAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAJgAAAAAAAAAJwAAAAAAAAC/AAAAAAAAALkCAAAAAAAAAwAAAAAAAAADAAAAAAAAAAMAAAAAAAAAAQICAQ4OAAAAAAAAAAAAAA" +
        "AAAAAAAAAAAAAAAAAAAB+LCAAAAAAAAv9jZGBQZwQAXlyAVgUAAAAfiwgAAAAAAAL/Yz769Z2tHAcjI+NCxh7mHkZGBgYAGmK/rxMAAAAfiwgAAAAAAAL/k+KpYOJiLcpPTCnWaFCQamAEctkKchKT" +
        "U4uFRIW4GBgYGZmYmJlZWCQYlVg531n2WUkxZaZIseQl5qZKsaYX5ZcWSLEm5yQWF0ux5RdlpmfmKTFzMaYqiXAJ+ZYWH16ZqpDyqGGma0VqbkFOqhInF3tyaU5JaVGqEgcXW25pcWpprhIXF0d+WW" +
        "oRSBToBADsZFhVkQAAAB+LCAAAAAAAAv9FUb1u1EAQ9r/PkwvJ7R0HbOWsiIiEEvmiFIgKCSEooCHiATbe8Z2Fb8faXYuUFHmOPEQqnoYiT4CoKbAdHUwxo/l+NDMaPr0OIDYklT35nvOfYd8mbSNL" +
        "tOyILT3P94MgDKMojpMkTSeTLAN46os4+33044Q9YVNvz5/2kv3sERyMxN3x7XM2ZxPv0J8FLGQjeLP6xUdw7i+Cx+FyBO/Fnxc8qBWPtNwij9eGupbHZSOt5ZFUyvCwoZLH7YY08vQbXtna9cINdc" +
        "byhEy9rjWH1tC21qhLFCH4Uixh8e5abtsG87dUVYj5B+osigSiikgNtZQVCgaHq3ynvHQG0YkJJB9JK9ID+/LiIj8v8qKPMYl92MMH/RmZtZjD7BOdXnZ58ep1UZyuhixiCMluRfbMe4g3w1JXYgFs" +
        "N+ozWic7I7UTUwDzv+ut0rX/rGK0lmIGBzvre2kUajuc0ErzdeDVsOkXbck4VLtzRAapwkp2jRMpxOQ2aPoH/wXGa6m67wEAAB+LCAAAAAAAAv+T4qlg4mItyk9MKdZoUJDKAfLYCnISk1OLhYSFOB" +
        "gYGBmZmJiZJRiVWDk/KN0Ql2LKTJFiyUvMTZViTS/KLy2QYk3OSSwuVmLmYkxTEucSda1IzC3ISVXwSCxKyi8tUvDIL0nNUeLkYs/JT0nPzEtXYudizQCJAW0DAAm3GnR8AAAA")!

private let london = Coordinate(latitude: 51.5, longitude: -0.12)
private let archiveURL = "https://github.com/PimpinPumpkin/Vela/releases/download/places-overlays/example.pmtiles"

/// Serves the archive by range, as the real host does, and counts what is asked for.
private actor Host {
    private(set) var ranges = [ClosedRange<Int>](), catalogues = 0
    var catalogue = #"{"regions":[{"bbox":[-60,-170,70,170],"url":"\#(archiveURL)?wrong"},{"bbox":[40,-10,60,10],"url":"\#(archiveURL)"}]}"#
    var data = placeArchiveExample
    func cut() { data = data.prefix(200) }
    func answer(_ request: URLRequest, _ limit: Int) throws -> Data {
        XCTAssertEqual(request.url?.host, "github.com")
        guard let range = request.value(forHTTPHeaderField: "Range") else { catalogues += 1; return Data(catalogue.utf8) }
        let parts = range.replacingOccurrences(of: "bytes=", with: "").split(separator: "-").compactMap { Int($0) }
        XCTAssertEqual(parts[1] - parts[0] + 1, limit)
        ranges.append(parts[0]...parts[1])
        return data.subdata(in: min(parts[0], data.count)..<min(parts[1] + 1, data.count))
    }
}

final class NearbyPlacesTests: XCTestCase {
    private func service(_ host: Host) -> NearbyPlaces { NearbyPlaces { try await host.answer($0, $1) } }

    func testNearbyPlacesAreSortedAndFiltered() async throws {
        let host = Host(), places = service(host)
        let all = try await places.nearby(london, category: .all)
        XCTAssertEqual(all.map(\.name), ["Example Coffee House", "Example Restaurant", "Example Gardens", "Musée d’Exemple"], "too far and unsorted places are left out")
        XCTAssertLessThan(all[0].coordinate.distance(to: Coordinate(latitude: 51.5001, longitude: -0.1202)), 2)
        XCTAssertEqual(all[0].address, "1 Example Street, London")
        XCTAssertEqual([all[0].origin, all[1].origin, all[3].origin], ["OpenStreetMap", "AllThePlaces", "Overture"])
        XCTAssertEqual(all[0].websiteURL?.absoluteString, "https://example.org")
        XCTAssertEqual(all[0].phoneURL?.absoluteString, "tel:+442000000000")
        for (category, names) in [(NearbyCategory.coffee, ["Example Coffee House"]), (.parks, ["Example Gardens"]), (.culture, ["Musée d’Exemple"]), (.stays, []), (.fuel, [])] {
            let found = try await places.nearby(london, category: category)
            XCTAssertEqual(found.map(\.name), names, category.title)
        }
        let catalogues = await host.catalogues, headers = await host.ranges.filter { $0.lowerBound == 0 }
        XCTAssertEqual(catalogues, 1)
        XCTAssertEqual(headers.count, 1, "the directory is kept between looks")
    }

    func testSearchStaysOnThePhone() async throws {
        let host = Host()
        let found = try await service(host).search("musee exemple", near: london)
        XCTAssertEqual(found.map(\.name), ["Musée d’Exemple"])
        XCTAssertEqual(found.first?.source, "Vela open places · Overture")
        let none = try await service(host).search("x", near: london)
        XCTAssertTrue(none.isEmpty)
    }

    func testAnAreaGivesEveryPlaceInsideIt() async throws {
        let area = MapBounds(south: 51.499, west: -0.121, north: 51.504, east: -0.114)
        let found = try await service(Host()).places(in: area)
        XCTAssertEqual(found.map(\.id), ["a", "b", "c", "d"])
        for (bounds, expected) in [(MapBounds(south: 45, west: 0, north: 55, east: 9), PlaceArchiveError.areaTooLarge),
                                   (MapBounds(south: 10, west: 0, north: 11, east: 1), .noRegion)] {
            do { _ = try await service(Host()).places(in: bounds); XCTFail("\(expected)") } catch { XCTAssertEqual(error as? PlaceArchiveError, expected) }
        }
    }

    func testDamagedArchivesFailInsteadOfGuessing() async {
        let host = Host()
        await host.cut()
        do { _ = try await service(host).nearby(london, category: .all); XCTFail("expected an error") } catch { XCTAssertEqual(error as? PlaceArchiveError, .unreadable) }
        do { _ = try await service(Host()).nearby(Coordinate(latitude: -40, longitude: 175), category: .all); XCTFail("expected an error") } catch { XCTAssertEqual(error as? PlaceArchiveError, .noRegion) }
        // Every byte changed in turn may lose places but must never crash or hang.
        for index in stride(from: 0, to: placeArchiveExample.count, by: 7) {
            var damaged = [UInt8](placeArchiveExample)
            damaged[index] ^= 0x55
            let bytes = damaged
            let archive = PlaceArchive { offset, length in
                guard offset < UInt64(bytes.count) else { return [] }
                return Array(bytes[Int(offset)..<min(Int(offset) + length, bytes.count)])
            }
            let tile = TileAddress(london, zoom: 14)
            if let tiles = try? await archive.tiles([tile], zoom: 14), let data = tiles[tile] { _ = PlaceTile.places(data, tile, zoom: 14) }
        }
    }

    func testReadingStopsAtTheBudget() async {
        let archive = PlaceArchive(budget: 127) { offset, length in Array([UInt8](placeArchiveExample)[Int(offset)..<Int(offset) + length]) }
        do { _ = try await archive.tiles([TileAddress(london, zoom: 14)], zoom: 14); XCTFail("expected an error") } catch { XCTAssertEqual(error as? PlaceArchiveError, .tooMuchData) }
    }

    func testTileNumbersFollowThePMTilesOrder() {
        XCTAssertEqual([(0, 0), (0, 1), (1, 1), (1, 0)].map { TileAddress(x: $0.0, y: $0.1).id(zoom: 1) }, [1, 2, 3, 4])
        XCTAssertEqual(TileAddress(x: 0, y: 0).id(zoom: 0), 0)
        XCTAssertEqual(TileAddress(x: 3423, y: 1763).id(zoom: 12), 19_078_479)
        XCTAssertEqual(TileAddress(london, zoom: 14), TileAddress(x: 8186, y: 5448))
        XCTAssertEqual(TileAddress(Coordinate(latitude: 90, longitude: 180), zoom: 3), TileAddress(x: 7, y: 0))
    }

    func testOnlyTheKnownReleaseIsTrusted() {
        XCTAssertNotNil(NearbyPlaces.trusted(archiveURL))
        for text in ["http" + archiveURL.dropFirst(5), archiveURL + "?a=1", archiveURL + "#a", archiveURL.replacingOccurrences(of: "example", with: "../../x"),
                     archiveURL.replacingOccurrences(of: "github.com", with: "github.com.example.org"), archiveURL.replacingOccurrences(of: "github.com", with: "a@github.com"),
                     "https://github.com/PimpinPumpkin/Vela/releases/download/places-overlays/", "https://github.com/other/app/releases/download/x.pmtiles"] {
            XCTAssertNil(NearbyPlaces.trusted(text), text)
        }
        let place = { (site: String, phone: String) in NearbyPlace(id: "a", name: "A", coordinate: london, kind: "x", group: "food", phone: phone, website: site) }
        for site in ["javascript:alert(1)", "file:///etc/hosts", "https://user@example.org", "https://"] { XCTAssertNil(place(site, "").websiteURL, site) }
        XCTAssertNil(place("", "none").phoneURL)
    }

    func testUnpacksGzip() {
        let packed = [
            "H4sIAAAAAAAC/wMAAAAAAAAAAAA=",
            "H4sIAAAAAAAC/0sEAEO+t+gBAAAA",
            "H4sIAAAAAAAC/+3GsQ0AIAgAsFd4zZEFHEyI33uI7dRZd3fWiREREREREZGf8gA3y9BVEA4AAA==",
            "H4sIAAAAAAAC/wEsAdP+RCCCPP3m8cJrMPkOx90B5Ih1NKIPCw0Ew27YDnHg/XewdnDrlAvVM1+XParYYZuR/8kR9XzO1Fi7vyzgN1PJvfoP8BadyVdWdAZmds+wtOuJAsRCadoc9rpm0/i21LEAqeoOdVpcLoIQJCoI5wePf4k4XrCUI1VRglaLluik/vI6DJ/Fr9dghDeBa90KcwnLShJS5Npw5nIPyqTaHphAbBicJCeemFHVgUIEE2/rVxPBZrEyad1j/DXHl/8Ips2QCVBmp0Wt222IMcKw+HghFCtEVlVtiaqCvK2uOpV4+kU1pBTQJcJLQK46wSdyKYi6lzrqjTcXlwYHLtM6FGB611I75lV7UTTewZaB9KEzaqIUDQWXo+bIoMwgIKLpOYBu8LaEXWqdZX64KY8tCkH+ViwBAAA="]
        let expected: [[UInt8]] = [[], Array("a".utf8), Array(String(repeating: "waypoint ", count: 400).utf8)]
        let unpacked = packed.map { Inflate.gunzip([UInt8](Data(base64Encoded: $0)!), limit: 10_000) }
        XCTAssertEqual(unpacked[0], expected[0]); XCTAssertEqual(unpacked[1], expected[1]); XCTAssertEqual(unpacked[2], expected[2])
        XCTAssertEqual(unpacked[3]?.count, 300, "data that does not compress")
        XCTAssertNil(Inflate.gunzip([UInt8](Data(base64Encoded: packed[2])!), limit: 3599), "stops at the limit")
        XCTAssertNil(Inflate.gunzip([UInt8](Data(base64Encoded: packed[2])!.dropLast(6)), limit: 10_000), "cut off")
    }
}
