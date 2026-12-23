import AVFoundation
import WaypointKit

/// Speaks through a world's effect: the phrase is rendered to samples, shaped and then played.
@MainActor final class EffectVoice: NSObject, AVAudioPlayerDelegate {
    /// Collects the pieces of one phrase, which arrive on a queue of the system's choosing.
    private final class Recording: @unchecked Sendable {
        private let lock = NSLock()
        private var samples = [Float](), rate = 0, finished = false
        /// Returns the whole phrase once, when the empty buffer that ends it arrives.
        func add(_ buffer: AVAudioBuffer) -> (samples: [Float], rate: Int)? {
            lock.withLock {
                guard !finished, let pcm = buffer as? AVAudioPCMBuffer else { return nil }
                let places = stride(from: 0, to: Int(pcm.frameLength) * pcm.stride, by: pcm.stride)
                guard pcm.frameLength > 0 else { finished = true; return (samples, rate) }
                rate = Int(pcm.format.sampleRate)
                if let data = pcm.floatChannelData { samples += places.map { data[0][$0] } }
                else if let data = pcm.int16ChannelData { samples += places.map { Float(data[0][$0]) / 32768 } }
                else if let data = pcm.int32ChannelData { samples += places.map { Float(data[0][$0]) / 2_147_483_648 } }
                return nil
            }
        }
    }
    /// A direction that takes longer than this to prepare is spoken plainly instead.
    private static let patience = Duration.seconds(4)
    private var renderer: AVSpeechSynthesizer?
    private var warmer: AVSpeechSynthesizer?
    private var player: AVAudioPlayer?
    private var timeout: Task<Void, Never>?
    private var ticket = 0
    var onFinish: () -> Void = {}
    var isBusy: Bool { renderer != nil || player != nil }

    /// The system's speech service can take seconds to start, so it is woken before the first direction. Nothing is heard.
    func prepare(_ utterance: AVSpeechUtterance, ready: @escaping @MainActor () -> Void = {}) {
        let recording = Recording(), warmer = AVSpeechSynthesizer()
        self.warmer = warmer
        warmer.write(utterance) { [weak self] buffer in
            guard recording.add(buffer) != nil else { return }
            Task { @MainActor [weak self] in
                self?.warmer = nil
                ready()
            }
        }
    }
    /// Replaces whatever is being said. `otherwise` runs when the phrase cannot be rendered or played.
    func speak(_ utterance: AVSpeechUtterance, effect: VoiceEffect, volume: Int, otherwise: @escaping @MainActor () -> Void) {
        stop()
        let current = ticket, recording = Recording(), gain = VoiceEffect.gain(volume: volume), renderer = AVSpeechSynthesizer()
        self.renderer = renderer
        renderer.write(utterance) { [weak self] buffer in
            guard let phrase = recording.add(buffer) else { return }
            Task.detached(priority: .userInitiated) { [weak self] in
                let sound = effect.apply(to: phrase.samples, sampleRate: phrase.rate, gain: gain).map { VoiceEffect.wav($0, sampleRate: phrase.rate) }
                await self?.play(sound, ticket: current, otherwise: otherwise)
            }
        }
        timeout = Task { [weak self] in
            try? await Task.sleep(for: Self.patience)
            if !Task.isCancelled { self?.play(nil, ticket: current, otherwise: otherwise) }
        }
    }
    func stop() {
        ticket += 1
        timeout?.cancel()
        timeout = nil
        renderer?.stopSpeaking(at: .immediate)
        renderer = nil
        player?.delegate = nil
        player?.stop()
        player = nil
    }

    private func play(_ sound: Data?, ticket: Int, otherwise: @MainActor () -> Void) {
        guard ticket == self.ticket, renderer != nil else { return }
        stop()
        guard let sound, let player = try? AVAudioPlayer(data: sound) else { return otherwise() }
        player.delegate = self
        guard player.play() else { return otherwise() }
        self.player = player
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { ended(player) }
    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { ended(player) }
    private nonisolated func ended(_ player: AVAudioPlayer) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.player.map(ObjectIdentifier.init) == ended else { return }
            self.player = nil
            self.onFinish()
        }
    }
}
