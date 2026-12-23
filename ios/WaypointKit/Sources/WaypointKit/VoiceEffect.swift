import Foundation

/// Game-style processing for synthesized speech, following Android's VoiceFx: radio and comms sound, grit, retro tone,
/// robotic ring modulation, and room or hall reverb. It only shapes audio and imitates no person or character. A fixed
/// noise seed gives the same output for the same input.
public struct VoiceEffect: Codable, Hashable, Sendable {
    /// Zero turns a filter or effect off.
    public var highPassHz: Float = 0, lowPassHz: Float = 0, drive: Float = 0
    public var bitDepth = 0
    /// How many times each sample is held, which lowers the sample rate.
    public var holdSamples = 1
    public var ringHz: Float = 0, ringMix: Float = 0, tremoloHz: Float = 0, tremoloDepth: Float = 0
    public var echoMs = 0
    public var echoMix: Float = 0, reverbMix: Float = 0, crackle: Float = 0
    /// Silence added so reverb and echo can ring out.
    public var tailSeconds: Float = 0
    public init() {}

    /// The loudest gain for processed speech. Above 1, peaks are rounded off instead of clipped.
    public static let maxGain: Float = 1.35
    private static let peak: Float = 0.89
    public static func gain(volume: Int) -> Float { Float(min(max(volume, 0), 100)) / 100 * maxGain }

    static func limit(_ sample: Float, gain: Float) -> Float {
        guard gain > 1 else { return sample * gain }
        let knee = peak / gain, level = abs(sample * gain)
        guard level > knee else { return sample * gain }
        let room = 0.98 - knee, limited = knee + room * tanh((level - knee) / room)
        return sample < 0 ? -limited : limited
    }

    /// Shapes mono samples between -1 and 1. Returns nil for audio that is not speech from a phone's voice.
    public func apply(to input: [Float], sampleRate: Int, gain: Float) -> [Float]? {
        guard (8_000...96_000).contains(sampleRate), !input.isEmpty, input.count <= sampleRate * 60, (0...Self.maxGain).contains(gain), (0...1).contains(tailSeconds),
              input.allSatisfy(\.isFinite) else { return nil }
        let rate = Double(sampleRate)
        var x = input + [Float](repeating: 0, count: Int(tailSeconds * Float(sampleRate)))
        if highPassHz > 0 { Self.filter(&x, hz: highPassHz, rate: rate, high: true) }
        if lowPassHz > 0 { Self.filter(&x, hz: min(lowPassHz, Float(sampleRate) / 2 - 100), rate: rate, high: false) }
        if drive > 0 {
            let push = 1 + drive * 3, full = tanh(push)
            for i in x.indices { x[i] = tanh(x[i] * push) / full }
        }
        if holdSamples > 1 { for i in x.indices where i % holdSamples != 0 { x[i] = x[i - i % holdSamples] } }
        if (2...15).contains(bitDepth) {
            let levels = Float(1 << (bitDepth - 1))
            for i in x.indices { x[i] = (x[i] * levels + 0.5).rounded(.down) / levels }
        }
        if ringHz > 0, ringMix > 0 {
            for i in x.indices { x[i] = x[i] * (1 - ringMix) + x[i] * Self.wave(ringHz, i, rate) * ringMix }
        }
        if tremoloHz > 0, tremoloDepth > 0 {
            for i in x.indices { x[i] *= 1 - tremoloDepth * (0.5 + 0.5 * Self.wave(tremoloHz, i, rate)) }
        }
        if echoMs > 0, echoMix > 0 {
            let delay = max(echoMs * sampleRate / 1000, 1), dry = x
            for i in stride(from: delay, to: x.count, by: 1) {
                x[i] += dry[i - delay] * echoMix
                if i >= 2 * delay { x[i] += dry[i - 2 * delay] * echoMix * 0.5 }
            }
        }
        if reverbMix > 0 { x = Self.reverb(x, sampleRate, reverbMix) }
        if crackle > 0 {
            var seed: Int32 = 0x2545F491
            func random() -> Float {
                seed ^= seed << 13
                seed ^= Int32(bitPattern: UInt32(bitPattern: seed) >> 17)
                seed ^= seed << 5
                return Float(seed & 0xFFFF) / 65535
            }
            for i in x.indices {
                x[i] += (random() - 0.5) * crackle * 0.12
                if random() < 0.0009 * crackle * 20 { x[i] += (random() - 0.5) * crackle * 3 }
            }
        }
        let loudest = x.reduce(Float(0)) { max($0, abs($1)) }, level = loudest > 0.0001 ? Self.peak / loudest : 1
        return x.map { min(max(Self.limit($0 * level, gain: gain), -1), 1) }
    }

    private static func wave(_ hz: Float, _ index: Int, _ rate: Double) -> Float { Float(sin(2 * Double.pi * Double(hz) * Double(index) / rate)) }

    /// Second-order filter from the RBJ cookbook.
    private static func filter(_ x: inout [Float], hz: Float, rate: Double, high: Bool) {
        let w = 2 * Double.pi * Double(hz) / rate, alpha = Float(sin(w) / (2 * 0.7071)), c = Float(cos(w)), a0 = 1 + alpha
        let edge = high ? 1 + c : 1 - c, b0 = edge / 2 / a0, b1 = (high ? -edge : edge) / a0, a1 = -2 * c / a0, a2 = (1 - alpha) / a0
        var x1: Float = 0, x2: Float = 0, y1: Float = 0, y2: Float = 0
        for i in x.indices {
            let forward = b0 * x[i] + b1 * x1 + b0 * x2, out = forward - a1 * y1 - a2 * y2
            x2 = x1; x1 = x[i]; y2 = y1; y1 = out; x[i] = out
        }
    }
    /// Four parallel combs into two all-passes in a row.
    private static func reverb(_ x: [Float], _ rate: Int, _ mix: Float) -> [Float] {
        var out = [Float](repeating: 0, count: x.count)
        for ms in [29, 37, 41, 43] {
            let delay = max(ms * rate / 1000, 1)
            var comb = x
            for i in x.indices {
                if i >= delay { comb[i] += comb[i - delay] * 0.72 }
                out[i] += comb[i] * 0.25
            }
        }
        for ms in [5, 1] {
            let delay = max(ms * rate / 1000 + 7, 1)
            var pass = out
            for i in out.indices { pass[i] = -0.5 * out[i] + (i >= delay ? out[i - delay] + 0.5 * pass[i - delay] : 0) }
            out = pass
        }
        return x.indices.map { x[$0] * (1 - mix * 0.5) + out[$0] * mix * 0.35 }
    }
}

public extension VoiceEffect {
    /// A 16-bit mono WAV file, which the system's audio player can open from memory.
    static func wav(_ samples: [Float], sampleRate: Int) -> Data {
        var data = Data(capacity: 44 + samples.count * 2)
        func add<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        data.append(contentsOf: Array("RIFF".utf8)); add(UInt32(36 + samples.count * 2)); data.append(contentsOf: Array("WAVEfmt ".utf8))
        add(UInt32(16)); add(UInt16(1)); add(UInt16(1)); add(UInt32(sampleRate)); add(UInt32(sampleRate * 2)); add(UInt16(2)); add(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); add(UInt32(samples.count * 2))
        for sample in samples { add(Int16(min(max(sample, -1), 1) * 32767)) }
        return data
    }
}
