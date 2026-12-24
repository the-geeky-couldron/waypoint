import AVFoundation
import FerrostarCore
import WaypointKit

/// What a direction needs to know at the moment it is spoken.
struct SpeechContext {
    let world: World
    let distance: Double
    let themed: Bool
    let imperial: Bool
    /// From 0 to 100.
    let volume: Int
}

final class WorldSpeechSynthesizer: NSObject, SpeechSynthesizer, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var narrator = WorldVoiceNarrator()
    private let context: @MainActor () -> SpeechContext
    private let clips: ClipPlayer
    private let effects: EffectVoice
    /// A prompt that starts when the current direction ends.
    @MainActor private var waiting: (() -> Void)?
    /// Set on arrival: guidance ends at the moment the last line starts, and that line is allowed to finish.
    @MainActor var finishing = false
    private let lock = NSLock()
    private var generation = 0
    @MainActor init(context: @escaping @MainActor () -> SpeechContext) {
        self.context = context
        clips = ClipPlayer()
        effects = EffectVoice()
        super.init()
        synthesizer.delegate = self
        clips.onFinish = { [weak self] in self?.finished() }
        effects.onFinish = { [weak self] in self?.finished() }
    }
    var isSpeaking: Bool { onMain { self.synthesizer.isSpeaking || self.clips.isPlaying || self.effects.isBusy } }
    private func onMain<T>(_ work: @MainActor () -> T) -> T {
        Thread.isMainThread ? MainActor.assumeIsolated(work) : DispatchQueue.main.sync { MainActor.assumeIsolated(work) }
    }
    /// Wakes the voice that this world's effect needs, while the route is still loading.
    @MainActor func prepare() {
        let now = context()
        guard now.themed, now.volume > 0, now.world.voice.effect != nil else { return }
        let word = AVSpeechUtterance(string: "Ready")
        word.voice = AVSpeechSynthesisVoice(language: now.world.voice.locale)
        effects.prepare(word)
    }
    func speak(_ utterance: AVSpeechUtterance) { say(utterance.speechString, decorated: true, fallback: utterance.voice) }
    /// A plain prompt from Waypoint, such as a speed warning, without a themed line added to it.
    func announce(_ text: String) { say(text, decorated: false, fallback: nil) }

    private func say(_ phrase: String, decorated: Bool, fallback: AVSpeechSynthesisVoice?) {
        let ticket = lock.withLock { generation }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let current = self.lock.withLock { self.generation }
            guard ticket == current else { return }
            let now = self.context()
            guard now.volume > 0 else { return }
            let (world, themed) = (now.world, now.themed), volume = Float(min(now.volume, 100)) / 100
            let instruction = GuidanceSpeech.usingUnits(phrase, imperial: now.imperial)
            Self.activateAudio()
            if themed && decorated && self.clips.play(instruction, world: world.id, distance: now.distance, imperial: now.imperial, volume: volume) {
                // A direction matters more than the warning it may interrupt.
                self.synthesizer.stopSpeaking(at: .immediate)
                self.effects.stop()
                return
            }
            let words = themed && decorated
                ? self.narrator.decorate(instruction, distance: now.distance, world: world.id, voice: world.voice, at: ElapsedClock.now)
                : instruction
            // Each attempt needs its own utterance, because one cannot be used twice.
            func utterance(_ volume: Float) -> AVSpeechUtterance {
                let spoken = AVSpeechUtterance(string: words)
                spoken.voice = (themed ? AVSpeechSynthesisVoice(language: world.voice.locale) : nil) ?? fallback ?? AVSpeechSynthesisVoice(language: "en-US")
                spoken.rate = AVSpeechUtteranceDefaultSpeechRate * Float(themed ? world.voice.rate : 1)
                spoken.pitchMultiplier = Float(themed ? world.voice.pitch : 1)
                spoken.volume = volume
                return spoken
            }
            let speak: () -> Void = { [weak self] in
                guard let self else { return }
                guard themed, let effect = world.voice.effect else { return self.synthesizer.speak(utterance(volume)) }
                self.effects.speak(utterance(1), effect: effect, volume: now.volume) { self.synthesizer.speak(utterance(volume)) }
            }
            if self.clips.isPlaying || !decorated && self.effects.isBusy { self.waiting = speak } else { speak() }
        }
    }
    @MainActor private func finished() {
        if let next = waiting { waiting = nil; next() } else { releaseAudio(synthesizer) }
    }
    @discardableResult func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        onMain {
            guard !self.finishing else { return false }
            self.lock.withLock { self.generation += 1 }
            self.narrator.reset()
            self.waiting = nil
            self.clips.stop()
            self.effects.stop()
            return self.synthesizer.stopSpeaking(at: boundary)
        }
    }

    /// Without a playback session, iOS silences directions when the ring switch is off or the screen is locked.
    /// Other audio is lowered while a direction plays and comes back afterwards.
    private static func activateAudio() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .voicePrompt, options: [.duckOthers, .interruptSpokenAudioAndMixWithOthers])
        try? session.setActive(true)
    }
    private func releaseAudio(_ synthesizer: AVSpeechSynthesizer) {
        DispatchQueue.main.async {
            guard !self.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
}
