import AVFoundation
import WaypointKit
import XCTest
@testable import Waypoint

final class ClipPlayerTests: XCTestCase {
    func testEveryRecordingOpensOnIOS() throws {
        let names = ClipPlayer.names("los_santos")
        XCTAssertGreaterThan(names.count, 600)
        for name in names {
            let player = try AVAudioPlayer(contentsOf: XCTUnwrap(ClipPlayer.url(name, world: "los_santos"), name))
            XCTAssertGreaterThan(player.duration, 0.2, name)
            // Two of Android's recordings last 15 and 18 seconds; the staging tests compare every length with its original.
            XCTAssertLessThan(player.duration, 18, name)
        }
    }

    /// Reads the sound itself, so a file that opens but cannot be decoded is caught too.
    func testRecordingsDecodeToSound() throws {
        for name in ["evt_arrive", "man_left", "dist_m_200"] {
            let clip = try XCTUnwrap(ClipPlayer.names("los_santos").first { $0.hasPrefix(name) }, name)
            let file = try AVAudioFile(forReading: XCTUnwrap(ClipPlayer.url(clip, world: "los_santos")))
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length)))
            try file.read(into: buffer)
            let samples = UnsafeBufferPointer(start: try XCTUnwrap(buffer.floatChannelData)[0], count: Int(buffer.frameLength))
            XCTAssertGreaterThan(samples.map(abs).max() ?? 0, 0.05, clip)
        }
    }

    @MainActor func testADirectionPlaysAndFinishes() async throws {
        let player = ClipPlayer(), finished = expectation(description: "finished")
        player.onFinish = { finished.fulfill() }
        XCTAssertFalse(player.play("Turn left", world: "old_west", distance: 200, imperial: false, volume: 1), "a world without recordings")
        XCTAssertTrue(player.play("Turn left", world: "los_santos", distance: 200, imperial: false, volume: 1))
        XCTAssertTrue(player.isPlaying)
        await fulfillment(of: [finished], timeout: 20)
        XCTAssertFalse(player.isPlaying)
    }
}
