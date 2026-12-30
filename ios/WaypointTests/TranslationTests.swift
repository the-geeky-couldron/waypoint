import XCTest
@testable import Waypoint

final class TranslationTests: XCTestCase {
    func testEveryLanguageIsInTheApp() throws {
        for language in ["fr", "it", "es", "de", "pt", "hi", "pl", "zh-Hans"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
            let bundle = try XCTUnwrap(Bundle(path: path), language)
            for text in ["Done", "Choose a world", "Waiting for sensors", "Location access is disabled."] {
                XCTAssertNotEqual(bundle.localizedString(forKey: text, value: text, table: nil), text, "\(language): \(text)")
            }
            XCTAssertNotNil(bundle.path(forResource: "InfoPlist", ofType: "strings"), language)
        }
        XCTAssertTrue(Set(["en", "en-GB"]).isSubset(of: Bundle.main.localizations))
    }

    func testCountedAndNamedTextsFindTheirTranslation() throws {
        let german = try XCTUnwrap(Bundle(path: XCTUnwrap(Bundle.main.path(forResource: "de", ofType: "lproj"))))
        XCTAssertEqual(String(localized: "Focus: \(25) minutes", bundle: german), "Fokus: 25 Minuten")
        XCTAssertEqual(String(localized: "Searching for \("Bonn")", bundle: german), "Suche nach Bonn")
        XCTAssertEqual(tr("A text nobody translated"), "A text nobody translated")
    }
}
