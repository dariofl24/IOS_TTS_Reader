import AVFoundation
import Foundation
import PhononTTS
import ReaderCore

@MainActor final class PhononOutput: SpeechOutput {
    let tts: Phonon
    let player: PhononPlayer

    init(tts: Phonon) throws {
        self.tts = tts
        player = try PhononPlayer()
    }

    func configure(language: String, voice: String) async throws {
        try Task.checkCancellation()
        try await tts.setLanguage(language == "es" ? .spanish : .english)
        try Task.checkCancellation()
        try await tts.setVoice(voice)
        try Task.checkCancellation()
    }

    func play(_ text: String, gapSeconds: Double, onAudible: @escaping @MainActor () -> Void) async throws {
        let initialFrames = player.playedFrames
        let monitor = Task { @MainActor in
            while !Task.isCancelled {
                if player.playedFrames > initialFrames {
                    onAudible()
                    return
                }
                try? await Task.sleep(for: .milliseconds(20))
            }
        }
        defer { monitor.cancel() }
        try await player.play(tts.stream(text))
        try await player.waitUntilDrained()
        try Task.checkCancellation()
        // Ensure very short utterances are reflected even if the monitor hasn't ticked.
        if player.playedFrames > initialFrames { onAudible() }
        if gapSeconds > 0 {
            player.enqueue(Array(repeating: 0, count: Int(gapSeconds * Phonon.sampleRate)))
            try await player.waitUntilDrained()
        }
        // A passage is drained before another producer starts. Queues are bounded by
        // a single <=350-character passage, including while the player is paused.
    }

    func pause() { player.pause() }
    func resume() throws {
        try AVAudioSession.sharedInstance().setActive(true)
        try player.resume()
    }
    func stop() { player.stop() }
}
