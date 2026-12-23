import AVFoundation
import FerrostarCore
import WaypointKit

final class WorldSpeechSynthesizer: NSObject, SpeechSynthesizer, AVSpeechSynthesizerDelegate {
    private let synthesizer = AVSpeechSynthesizer()
    private var narrator = WorldVoiceNarrator()
    private let context: @MainActor () -> (World, Double, Bool, Bool)
    private let lock = NSLock()
    private var generation = 0
    init(context: @escaping @MainActor () -> (World, Double, Bool, Bool)) {
        self.context = context
        super.init()
        synthesizer.delegate = self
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
            let (world, distance, themed, imperial) = self.context()
            let instruction = GuidanceSpeech.usingUnits(phrase, imperial: imperial)
            let spoken = AVSpeechUtterance(string: themed && decorated
                ? self.narrator.decorate(instruction, distance: distance, world: world.id, voice: world.voice, at: ElapsedClock.now)
                : instruction)
            spoken.voice = (themed ? AVSpeechSynthesisVoice(language: world.voice.locale) : nil) ?? fallback ?? AVSpeechSynthesisVoice(language: "en-US")
            spoken.rate = AVSpeechUtteranceDefaultSpeechRate * Float(themed ? world.voice.rate : 1)
            spoken.pitchMultiplier = Float(themed ? world.voice.pitch : 1)
            Self.activateAudio()
            self.synthesizer.speak(spoken)
        }
    }
    @discardableResult func stopSpeaking(at boundary: AVSpeechBoundary) -> Bool {
        lock.withLock { generation += 1 }
        if Thread.isMainThread { narrator.reset(); return synthesizer.stopSpeaking(at: boundary) }
        return DispatchQueue.main.sync { narrator.reset(); return synthesizer.stopSpeaking(at: boundary) }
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
            guard !synthesizer.isSpeaking else { return }
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
    }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { releaseAudio(synthesizer) }
}
