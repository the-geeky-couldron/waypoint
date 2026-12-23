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
    private var waiting: AVSpeechUtterance?
    private let lock = NSLock()
    private var generation = 0
    @MainActor init(context: @escaping @MainActor () -> SpeechContext) {
        self.context = context
        clips = ClipPlayer()
        super.init()
        synthesizer.delegate = self
        clips.onFinish = { [weak self] in self?.clipsFinished() }
    }
    var isSpeaking: Bool { Thread.isMainThread ? synthesizer.isSpeaking : DispatchQueue.main.sync { synthesizer.isSpeaking } }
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
                return
            }
            let spoken = AVSpeechUtterance(string: themed && decorated
                ? self.narrator.decorate(instruction, distance: now.distance, world: world.id, voice: world.voice, at: ElapsedClock.now)
                : instruction)
            spoken.voice = (themed ? AVSpeechSynthesisVoice(language: world.voice.locale) : nil) ?? fallback ?? AVSpeechSynthesisVoice(language: "en-US")
            spoken.rate = AVSpeechUtteranceDefaultSpeechRate * Float(themed ? world.voice.rate : 1)
            spoken.pitchMultiplier = Float(themed ? world.voice.pitch : 1)
            spoken.volume = volume
            if self.clips.isPlaying { self.waiting = spoken } else { self.synthesizer.speak(spoken) }
        }
    }
    @MainActor private func clipsFinished() {
        if let next = waiting { waiting = nil; synthesizer.speak(next) } else { releaseAudio(synthesizer) }
    }
    @discardableResult func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        lock.withLock { generation += 1 }
        let stop = { @MainActor in
            self.narrator.reset()
            self.waiting = nil
            self.clips.stop()
            return self.synthesizer.stopSpeaking(at: boundary)
        }
        return Thread.isMainThread ? MainActor.assumeIsolated(stop) : DispatchQueue.main.sync { MainActor.assumeIsolated(stop) }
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
            guard !synthesizer.isSpeaking, !self.clips.isPlaying else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
}
