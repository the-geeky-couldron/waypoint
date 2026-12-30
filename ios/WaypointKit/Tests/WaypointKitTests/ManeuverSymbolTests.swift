import XCTest
@testable import WaypointKit

final class ManeuverSymbolTests: XCTestCase {
    func testDirectionsHaveTheirOwnSymbols() {
        XCTAssertEqual(maneuverSymbol("Turn left onto Example Road"), "arrow.turn.up.left")
        XCTAssertEqual(maneuverSymbol("Keep slight right"), "arrow.turn.up.right")
        XCTAssertEqual(maneuverSymbol("Head north onto Example Road"), "arrow.up")
        XCTAssertEqual(maneuverSymbol("Continue uturn onto Example Road"), "arrow.uturn.down")
        XCTAssertEqual(maneuverSymbol("At the roundabout, take exit 2 onto Example Road"), "arrow.triangle.2.circlepath")
        XCTAssertEqual(maneuverSymbol("You have arrived at your destination"), "flag.checkered")
    }

    func testRoadNamesAreNotDirections() {
        XCTAssertEqual(maneuverSymbol("Turn right onto Left Bank Road"), "arrow.turn.up.right")
        XCTAssertEqual(maneuverSymbol("Take the exit right onto Left Bank Road"), "arrow.turn.up.right")
        XCTAssertEqual(maneuverSymbol("Continue onto Wright Street"), "arrow.up")
        XCTAssertEqual(maneuverSymbol("Continue straight onto Brighton Road"), "arrow.up")
        XCTAssertEqual(maneuverSymbol("Turn left onto Arrivals Road"), "arrow.turn.up.left")
        XCTAssertEqual(maneuverSymbol("Turn right onto Roundabout Way"), "arrow.turn.up.right")
    }

    /// The text the app writes itself, because the routing servers send no directions of their own.
    func testGeneratedInstructionsKeepTheirDirection() {
        let step: [String: Any] = ["name": "Left Bank Road", "maneuver": ["type": "turn", "modifier": "right"]]
        XCTAssertEqual(maneuverSymbol(RoutePreparation.instruction(for: step)), "arrow.turn.up.right")
        let ahead: [String: Any] = ["name": "Wright Street", "maneuver": ["type": "new name", "modifier": "straight"]]
        XCTAssertEqual(maneuverSymbol(RoutePreparation.instruction(for: ahead)), "arrow.up")
    }
}
