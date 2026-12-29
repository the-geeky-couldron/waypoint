import XCTest
@testable import WaypointKit

/// The same cases as Android's ClipPlanTest.
final class ClipPlanTests: XCTestCase {
    private let all: Set<String> = {
        let metres = [20, 30, 40, 50, 60, 70, 80, 90, 100, 120, 140, 150, 160, 180, 200, 250, 300, 350, 400, 450, 500, 600, 700, 800, 900].map { "dist_m_\($0)" }
        let kilometres = ["1", "1p5", "2", "3", "4", "5", "10"].map { "dist_km_" + $0 }
        let feet = [50, 100, 150, 200, 250, 300, 400, 500, 600, 800].map { "dist_ft_\($0)" }
        let miles = ["0p1", "0p2", "0p25", "0p3", "0p4", "0p5", "0p6", "0p7", "0p75", "0p8", "0p9", "1", "1p5", "2", "3", "5"].map { "dist_mi_" + $0 }
        return Set(metres + kilometres + feet + miles + ["dist_now", "man_left", "man_right", "man_slight_left", "man_slight_right", "man_straight", "man_uturn",
            "man_roundabout", "man_roundabout_1", "man_roundabout_2", "man_roundabout_3", "man_roundabout_4", "man_exit_right", "man_keep_left",
            "evt_arrive", "evt_arrive_left", "evt_reroute", "catch_1"])
    }()
    private func plan(_ text: String, trigger: Double? = nil, imperial: Bool = false) -> [String]? {
        ClipPlan.plan(text, available: all, triggerMetres: trigger, imperial: imperial)
    }

    func testRampDirectionComesFromTheManoeuvreNotTheRoadName() {
        XCTAssertEqual(plan("Take the exit right onto Left Bank Road"), ["dist_now", "man_exit_right"])
        XCTAssertNil(plan("Take the ramp onto Right Lane"))
    }

    func testDistancesAreTheRealOnesAndStreetNamesAreDropped() {
        XCTAssertEqual(plan("In 200 meters, turn left onto Baker Street"), ["dist_m_200", "man_left"])
        XCTAssertEqual(plan("In 180 meters, Turn right"), ["dist_m_180", "man_right"])
        XCTAssertEqual(plan("In 350 meters, turn left"), ["dist_m_350", "man_left"])
        XCTAssertEqual(plan("In 120 meters, bear right"), ["dist_m_120", "man_slight_right"])
        XCTAssertEqual(plan("In 500 feet, turn right"), ["dist_ft_500", "man_right"])
        XCTAssertEqual(plan("In 250 feet, turn left"), ["dist_ft_250", "man_left"])
        XCTAssertEqual(plan("In 0.3 miles, turn left"), ["dist_mi_0p3", "man_left"])
        XCTAssertEqual(plan("In half a mile, continue straight"), ["dist_mi_0p5", "man_straight"])
        XCTAssertEqual(plan("In a quarter mile, turn right"), ["dist_mi_0p25", "man_right"])
        XCTAssertEqual(plan("Continue straight for 1.5 kilometers"), ["dist_km_1p5", "man_straight"])
        XCTAssertEqual(plan("In 2 km, turn right"), ["dist_km_2", "man_right"])
        XCTAssertEqual(plan("In 0.5 kilometers, turn left"), ["dist_m_500", "man_left"])
    }
    func testRoundaboutsUTurnsAndArrival() {
        XCTAssertEqual(plan("In 180 meters, At the roundabout, take exit 2 onto Grand Trunk Road"), ["dist_m_180", "man_roundabout_2"])
        XCTAssertEqual(plan("At the roundabout, take the 3rd exit"), ["dist_now", "man_roundabout_3"])
        XCTAssertEqual(plan("In 1 kilometer, take the second exit at the roundabout"), ["dist_km_1", "man_roundabout_2"])
        XCTAssertEqual(plan("Make a U-turn"), ["dist_now", "man_uturn"])
        XCTAssertEqual(plan("You have arrived. Your destination is on the left.")?.first, "evt_arrive_left")
    }
    func testTheTriggerDistanceIsUsedWhenTheTextHasNone() {
        XCTAssertEqual(plan("Turn left", trigger: 196), ["dist_m_200", "man_left"])
        XCTAssertEqual(plan("Turn left", trigger: 163), ["dist_m_160", "man_left"])
        XCTAssertEqual(plan("Turn right onto Elm Street", trigger: 150, imperial: true), ["dist_ft_500", "man_right"])
        XCTAssertEqual(plan("Turn right", trigger: 76, imperial: true), ["dist_ft_250", "man_right"])
        XCTAssertEqual(plan("Turn left", trigger: 410, imperial: true), ["dist_mi_0p25", "man_left"])
        XCTAssertEqual(plan("Turn left", trigger: 20), ["dist_now", "man_left"])
        XCTAssertEqual(plan("Turn left", trigger: 1100), ["dist_km_1", "man_left"])
    }
    func testWhatHasNoClipIsSpokenNormally() {
        XCTAssertNil(plan("Gibberish with no direction at all"))
        XCTAssertNil(ClipPlan.plan("Turn left", available: ["dist_now"]))
    }
    func testAWholeSentenceIsPreferred() {
        let whole = all.union(["comb_m_200__left", "comb_m_180__roundabout_2"])
        XCTAssertEqual(ClipPlan.plan("In 200 meters, turn left onto Baker Street", available: whole), ["comb_m_200__left"])
        XCTAssertEqual(ClipPlan.plan("In 180 meters, take exit 2 at the roundabout", available: whole), ["comb_m_180__roundabout_2"])
        XCTAssertEqual(ClipPlan.plan("In 120 meters, turn right", available: whole), ["dist_m_120", "man_right"])
    }

    func testRecordingsAlternateAndArrivalIsSaidOnce() {
        var library = ClipLibrary(names: ["comb_m_200__left__1", "comb_m_200__left__2", "man_left", "evt_arrive", "catch_1"])
        guard case .play(let first) = library.choose("In 200 meters, turn left", triggerMetres: 200, imperial: false, at: 0, chance: { false }),
              case .play(let second) = library.choose("In 200 meters, turn left", triggerMetres: 200, imperial: false, at: 60, chance: { false }) else { return XCTFail() }
        XCTAssertEqual(Set(first + second), ["comb_m_200__left__1", "comb_m_200__left__2"])
        XCTAssertEqual(library.choose("You have arrived", triggerMetres: nil, imperial: false, at: 100, chance: { false }), .play(["evt_arrive"]))
        XCTAssertEqual(library.choose("You have arrived", triggerMetres: nil, imperial: false, at: 110, chance: { false }), .alreadySaid)
        XCTAssertEqual(library.choose("You have arrived", triggerMetres: nil, imperial: false, at: 120, chance: { false }), .play(["evt_arrive"]))
        XCTAssertEqual(library.choose("Slow down", triggerMetres: nil, imperial: false, at: 130, chance: { false }), .speak)
        var empty = ClipLibrary(names: [])
        XCTAssertEqual(empty.choose("Turn left", triggerMetres: nil, imperial: false, at: 0), .speak)
    }
    func testCatchphrasesNeedRoomAndTimeBetweenThem() {
        var library = ClipLibrary(names: ["comb_m_200__left", "dist_now", "man_left", "catch_1"])
        func clips(_ metres: Double, at now: TimeInterval) -> [String] {
            if case .play(let clips) = library.choose("Turn left", triggerMetres: metres, imperial: false, at: now, chance: { true }) { return clips }
            return []
        }
        XCTAssertEqual(clips(20, at: 0), ["dist_now", "man_left"])
        XCTAssertEqual(clips(200, at: 1), ["comb_m_200__left", "catch_1"])
        XCTAssertEqual(clips(200, at: 30), ["comb_m_200__left"])
        XCTAssertEqual(clips(200, at: 47), ["comb_m_200__left", "catch_1"])
    }
}
