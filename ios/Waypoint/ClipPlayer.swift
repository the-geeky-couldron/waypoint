import AVFoundation
import WaypointKit

/// Plays a world's recorded directions back to back.
@MainActor final class ClipPlayer: NSObject, AVAudioPlayerDelegate {
    private var libraries: [String: ClipLibrary] = [:]
    private var players: [AVAudioPlayer] = []
    private var arrivalStarted: TimeInterval?
    var onFinish: () -> Void = {}
    var isPlaying: Bool { !players.isEmpty }

    /// Returns false when the world has no recording for this direction and the normal voice should say it.
    func play(_ text: String, world: String, distance: Double, imperial: Bool, volume: Float) -> Bool {
        var library = libraries[world] ?? ClipLibrary(names: Self.names(world))
        defer { libraries[world] = library }
        switch library.choose(text, triggerMetres: distance, imperial: imperial, at: ElapsedClock.now) {
        case .speak: return false
        case .alreadySaid: return true
        case .play(let clips):
            let ready = clips.compactMap { Self.url($0, world: world) }.compactMap { try? AVAudioPlayer(contentsOf: $0) }
            guard ready.count == clips.count else { return false }
            silence()
            // Starting each clip at a set moment leaves no gap between them.
            var start = ready[0].deviceCurrentTime + 0.05
            for player in ready {
                player.volume = volume
                player.delegate = self
                guard player.prepareToPlay(), player.play(atTime: start) else { ready.forEach { $0.stop() }; return false }
                start += player.duration
            }
            players = ready
            if clips[0].hasPrefix("evt_arrive") { arrivalStarted = ElapsedClock.now }
            return true
        }
    }

    /// Guidance ends as the arrival line starts, so that line is allowed to finish.
    func stop() {
        if let arrivalStarted, ElapsedClock.now - arrivalStarted < 8 { return }
        silence()
    }

    private func silence() {
        players.forEach { $0.delegate = nil; $0.stop() }
        players = []
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { ended(player) }
    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) { ended(player) }
    private nonisolated func ended(_ player: AVAudioPlayer) {
        let ended = ObjectIdentifier(player)
        Task { @MainActor [weak self] in
            guard let self, self.players.last.map(ObjectIdentifier.init) == ended else { return }
            self.players = []
            self.onFinish()
        }
    }

    nonisolated static func url(_ clip: String, world: String) -> URL? { Bundle.main.url(forResource: clip, withExtension: "caf", subdirectory: "voice/\(world)") }
    nonisolated static func names(_ world: String) -> [String] {
        guard let url = Bundle.main.url(forResource: "manifest", withExtension: "json", subdirectory: "voice/\(world)"), let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([String].self, from: data)) ?? []
    }
}
