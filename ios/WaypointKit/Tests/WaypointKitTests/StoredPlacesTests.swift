import Foundation
import XCTest
@testable import WaypointKit

final class StoredPlacesTests: XCTestCase {
    private func place(_ id: String, latitude: Double = 50) -> Place {
        Place(id: id, name: "Example \(id)", address: "Example address", coordinate: Coordinate(latitude: latitude, longitude: 10))
    }

    func testOneDamagedPlaceDoesNotHideTheOthers() throws {
        let stored = #"[{"id":"a","name":"A","address":"","coordinate":{"latitude":50,"longitude":10}},{"id":"b"},7,null,"# +
            #"{"id":"c","name":"C","address":"","coordinate":{"latitude":95,"longitude":10}},"# +
            #"{"id":"a","name":"Again","address":"","coordinate":{"latitude":1,"longitude":1}},"# +
            #"{"id":"d","name":"D","address":"","coordinate":{"latitude":51,"longitude":11}}]"#
        XCTAssertEqual(StoredPlaces.decode(Data(stored.utf8)).map(\.id), ["a", "d"])
        XCTAssertEqual(StoredPlaces.decode(Data("not json".utf8)), [])
        let places = [place("a"), place("b")]
        XCTAssertEqual(StoredPlaces.decode(try JSONEncoder().encode(places)), places)
    }

    func testUndoReturnsAPlaceToItsPositionOnce() {
        let places = [place("a"), place("c")]
        XCTAssertEqual(places.restoring(place("b"), at: 1).map(\.id), ["a", "b", "c"])
        XCTAssertEqual(places.restoring(place("b"), at: 9).map(\.id), ["a", "c", "b"])
        XCTAssertEqual(places.restoring(place("c"), at: 0).map(\.id), ["a", "c"])
        XCTAssertEqual([Place]().restoring(place("b"), at: 3).map(\.id), ["b"])
    }

    func testOnlyOpenQuestsWithAPlaceArePinned() throws {
        var book = QuestBook()
        let long = Quest(title: String(repeating: "Example ", count: 8), place: place("a"))
        let done = Quest(title: "Finished", place: place("b"))
        for quest in [long, done, Quest(title: "No place")] { try book.save(quest) }
        book.complete(done.id)
        XCTAssertEqual(book.mapPins.map(\.id), [long.id])
        XCTAssertEqual(book.mapPins[0].title, "Example Example Example Example Example…")
        XCTAssertEqual(QuestPin.toOpen([long.id, long.id]), long.id)
        XCTAssertNil(QuestPin.toOpen([long.id, done.id]))
        XCTAssertNil(QuestPin.toOpen([]))
    }
}
