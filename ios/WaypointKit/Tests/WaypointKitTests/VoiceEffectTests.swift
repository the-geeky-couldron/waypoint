@testable import WaypointKit
import XCTest

final class VoiceEffectTests: XCTestCase {
    private let rate = 22050
    private func tone(_ hz: Double, _ seconds: Double = 0.5, _ level: Double = 0.5) -> [Float] {
        (0..<Int(Double(rate) * seconds)).map { Float(sin(2 * .pi * hz * Double($0) / Double(rate)) * level) }
    }
    private func loudness<S: Collection>(_ samples: S) -> Double where S.Element == Float {
        (samples.reduce(0) { $0 + Double($1) * Double($1) } / Double(max(samples.count, 1))).squareRoot()
    }
    private func worlds() throws -> [String: VoiceEffect] {
        struct Entry: Decodable { let id: String, voice: WorldVoice }
        let root = (0..<5).reduce(URL(fileURLWithPath: #filePath)) { url, _ in url.deletingLastPathComponent() }
        let file = root.appendingPathComponent("ios/Generated/worlds.json")
        guard FileManager.default.fileExists(atPath: file.path) else { throw XCTSkip("Run scripts/prepare_ios.py first") }
        let entries = try JSONDecoder().decode([Entry].self, from: Data(contentsOf: file))
        return try Dictionary(uniqueKeysWithValues: entries.map { ($0.id, try XCTUnwrap($0.voice.effect, $0.id)) })
    }

    /// Length and samples 200, 597, 994… of Android's VoiceFx for the same input, one world per distinct effect.
    private let android: [(world: String, count: Int, samples: [Int])] = [
        ("los_santos", 7307, [-29711, 13677, 29574, -24702, -10221, -2138, 24281, 7857, -31392, 15058, -183, -106]),
        ("old_west", 10615, [-20953, 19560, 17460, -30997, 17325, -312, 7851, 1763, -30006, 30254, 96, -70]),
        ("night_city", 12820, [-24145, 12928, 26429, -27128, -4400, 3468, 17245, 4247, -30867, 17914, -143, -194]),
        ("pixel", 6205, [-29773, 17973, 20540, -6846, -8558, -7702, 30369, -5135, -31420, 14549, 0, 0]),
        ("green_terminal", 8410, [-13863, 13825, 14783, -17992, 0, -1035, 12178, -2781, -27560, 20153, 0, 0]),
        ("heat", 6205, [-25760, 19317, 28024, -30421, -875, 7112, 17115, 2375, -31153, 26181, 14, -47]),
        ("rivia", 23845, [-29850, -4689, 29077, -6080, -10067, -15478, 20396, 20000, -30380, 1826, -3019, -3861]),
        ("assassin", 19435, [-29729, 8450, 29187, -18890, -9570, -5687, 23117, 10215, -31289, 10065, -776, -516]),
        ("far_cry", 7307, [-20411, 14597, 17081, -31251, 27250, -6190, 38, 10342, -30079, 30843, -64, -73]),
        ("bridges", 17230, [-29828, 1490, 29582, -11876, -11484, -10197, 21915, 16155, -30874, 2469, -991, -367]),
        ("sea_chart", 15025, [-28971, 13177, 27801, -23230, -7000, -2476, 22159, 5620, -31163, 15071, -226, -428])
    ]
    func testEveryEffectMatchesAndroid() throws {
        let effects = try worlds()
        XCTAssertEqual(Set(effects.values).count, android.count, "each distinct effect is compared")
        let input = (0..<4000).map { (index: Int) -> Float in
            let turn = 2 * Double.pi * Double(index) / 22050
            let sample = (sin(180 * turn) + 0.5 * sin(1200 * turn)) * 9000
            return Float(Int(sample)) / 32768
        }
        for expected in android {
            let output = try XCTUnwrap(try XCTUnwrap(effects[expected.world], expected.world).apply(to: input, sampleRate: rate, gain: VoiceEffect.maxGain))
            XCTAssertEqual(output.count, expected.count, expected.world)
            for (step, sample) in expected.samples.enumerated() {
                XCTAssertEqual(Double(output[200 + step * 397]) * 32767, Double(sample), accuracy: 40, "\(expected.world) at \(200 + step * 397)")
            }
        }
    }
    func testEveryWorldStaysAudibleAndInRange() throws {
        let speech = zip(tone(180, 1, 0.28), tone(1200, 1, 0.14)).map(+)
        for (world, effect) in try worlds() {
            let output = try XCTUnwrap(effect.apply(to: speech, sampleRate: rate, gain: VoiceEffect.maxGain), world)
            XCTAssertGreaterThanOrEqual(output.count, speech.count, world)
            XCTAssertGreaterThan(loudness(output), 0.02, world)
            XCTAssertTrue(output.allSatisfy { abs($0) <= 1 }, world)
        }
    }
    func testVolumeChangesLoudnessWithoutClipping() throws {
        let input = tone(440), plain = VoiceEffect()
        let normal = try XCTUnwrap(plain.apply(to: input, sampleRate: rate, gain: 1)), quiet = try XCTUnwrap(plain.apply(to: input, sampleRate: rate, gain: 0.5))
        let boosted = try XCTUnwrap(plain.apply(to: input, sampleRate: rate, gain: VoiceEffect.maxGain))
        XCTAssertLessThan(loudness(quiet), loudness(normal))
        XCTAssertGreaterThan(loudness(boosted), loudness(normal) * 1.1)
        XCTAssertTrue(boosted.allSatisfy { abs($0) < 0.995 })
        XCTAssertEqual(try XCTUnwrap(plain.apply(to: input, sampleRate: rate, gain: 0)).max(), 0)
        XCTAssertEqual(VoiceEffect.gain(volume: 50), 0.675, accuracy: 0.0001)
        XCTAssertEqual(VoiceEffect.gain(volume: 200), 1.35)
        XCTAssertEqual(VoiceEffect.gain(volume: -1), 0)
        let levels = (0...100).map { VoiceEffect.limit(Float($0) / 100 * 0.89, gain: VoiceEffect.maxGain) }
        XCTAssertTrue(zip(levels, levels.dropFirst()).allSatisfy { $0 < $1 }, "louder input always stays louder")
    }
    func testUnusableAudioIsRefused() {
        let effect = VoiceEffect(), speech = tone(300)
        XCTAssertNil(effect.apply(to: [], sampleRate: rate, gain: 1))
        XCTAssertNil(effect.apply(to: speech, sampleRate: 0, gain: 1))
        XCTAssertNil(effect.apply(to: [0, .nan], sampleRate: rate, gain: 1))
        XCTAssertNil(effect.apply(to: speech, sampleRate: rate, gain: 9))
        XCTAssertNil(effect.apply(to: [Float](repeating: 0, count: rate * 61), sampleRate: rate, gain: 1))
    }
    func testSoundFilesDescribeTheirSamples() {
        let file = [UInt8](VoiceEffect.wav([0, 1, -1, 5], sampleRate: 22050))
        XCTAssertEqual(file.count, 52)
        XCTAssertEqual(String(decoding: file[0..<4] + file[8..<16] + file[36..<40], as: UTF8.self), "RIFFWAVEfmt data")
        XCTAssertEqual(Array(file[24..<28]), [0x22, 0x56, 0, 0])
        XCTAssertEqual(Array(file[40...]), [8, 0, 0, 0, 0, 0, 0xFF, 0x7F, 0x01, 0x80, 0xFF, 0x7F])
    }
}
