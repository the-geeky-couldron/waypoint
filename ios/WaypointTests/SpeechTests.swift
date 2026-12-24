import AVFoundation
import WaypointKit
import XCTest
@testable import Waypoint

final class SpeechTests: XCTestCase {
    @MainActor func testADirectionIsRenderedWithItsWorldsEffect() async throws {
        let world = try XCTUnwrap(World.all.first { $0.id == "skyrim" }), effect = try XCTUnwrap(world.voice.effect)
        let voice = EffectVoice(), finished = expectation(description: "finished")
        let ready = expectation(description: "ready")
        voice.prepare(utterance("Ready")) { ready.fulfill() }
        XCTAssertFalse(voice.isBusy, "waking the voice is not speech")
        await fulfillment(of: [ready], timeout: 60)
        voice.onFinish = { finished.fulfill() }
        voice.speak(utterance("Turn left"), effect: effect, volume: 100) { XCTFail("spoken plainly instead"); finished.fulfill() }
        XCTAssertTrue(voice.isBusy)
        await fulfillment(of: [finished], timeout: 30)
        XCTAssertFalse(voice.isBusy)
    }
    @MainActor func testANewDirectionReplacesTheOneBefore() async throws {
        let effect = try XCTUnwrap(World.all[0].voice.effect), voice = EffectVoice(), finished = expectation(description: "finished once")
        voice.onFinish = { finished.fulfill() }
        voice.speak(utterance("Turn left"), effect: effect, volume: 100) { XCTFail("the replaced direction came back") }
        voice.speak(utterance("Turn right"), effect: effect, volume: 100) { finished.fulfill() }
        await fulfillment(of: [finished], timeout: 30)
        voice.speak(utterance("Continue"), effect: effect, volume: 100) { XCTFail("a stopped direction was spoken") }
        voice.stop()
        XCTAssertFalse(voice.isBusy)
        try await Task.sleep(for: .seconds(1))
        XCTAssertFalse(voice.isBusy)
    }
    @MainActor func testTheArrivalLineOutlastsGuidance() async throws {
        let world = try XCTUnwrap(World.all.first { $0.id == "los_santos" })
        let speaker = WorldSpeechSynthesizer { SpeechContext(world: world, distance: 0, themed: true, imperial: false, volume: 100) }
        speaker.speak(utterance("You have arrived at your destination"))
        for _ in 0..<100 where !speaker.isSpeaking { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(speaker.isSpeaking)
        speaker.finishing = true
        speaker.stopSpeaking(at: .immediate)
        XCTAssertTrue(speaker.isSpeaking)
        speaker.finishing = false
        speaker.stopSpeaking(at: .immediate)
        XCTAssertFalse(speaker.isSpeaking)
    }
    private func utterance(_ text: String) -> AVSpeechUtterance { AVSpeechUtterance(string: text) }
}
