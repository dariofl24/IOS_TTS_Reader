import Foundation
import Observation

@MainActor public protocol SpeechOutput: AnyObject {
    func configure(language: String, voice: String) async throws
    func play(_ text: String, gapSeconds: Double, onAudible: @escaping @MainActor () -> Void) async throws
    func pause()
    func resume() throws
    func stop()
}

@MainActor @Observable public final class PlaybackController {
    public enum Phase: String { case idle, preparing, playing, paused, finished, failed }
    public var phase: Phase = .idle
    public var progress: Double = 0
    public var highlight: NSRange?
    public var isPreview = false
    public var status = "Ready"
    @ObservationIgnored public var output: (any SpeechOutput)?
    @ObservationIgnored public var onChange: (@MainActor () -> Void)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var pendingStart: CheckedContinuation<Void, Never>?
    private var pausedDuringPreparation = false
    private var session = UUID()
    public var isActive: Bool { [.preparing, .playing, .paused].contains(phase) }
    public var canPause: Bool { phase == .preparing || phase == .playing }
    public var canResume: Bool { phase == .paused }
    public init() {}

    public func togglePlayPause() {
        if canPause { pause() }
        else if canResume { resume() }
    }

    public func start(_ passages: [Passage], language: String, voice: String, preview: Bool = false) {
        let previous = task
        stop()
        guard !passages.isEmpty, let output else {
            status = passages.isEmpty ? "Add some text first" : "Speech model is not ready"
            onChange?()
            return
        }
        let identity = session
        phase = .preparing
        isPreview = preview
        status = "Preparing voice…"
        onChange?()
        task = Task { [weak self] in
            // A new voice or utterance must not overlap the cancelled producer.
            await previous?.value
            guard let self, self.session == identity, !Task.isCancelled else { return }
            do {
                output.stop()
                try await output.configure(language: language, voice: voice)
                try Task.checkCancellation()
                guard self.session == identity else { return }
                // A headset press can arrive before the voice is ready.
                while self.phase == .paused {
                    await withCheckedContinuation { self.pendingStart = $0 }
                    try Task.checkCancellation()
                    guard self.session == identity else { return }
                }
                // Stop after an interruption does not reactivate AVAudioSession.
                // Every fresh session, including previews, must start its output.
                try output.resume()
                self.phase = .playing
                for (index, passage) in passages.enumerated() {
                    try Task.checkCancellation()
                    guard self.session == identity else { return }
                    if self.phase != .paused { self.status = preview ? "Loading preview…" : "Loading passage \(index + 1) of \(passages.count)…" }
                    self.onChange?()
                    try await output.play(passage.text, gapSeconds: passage.gapSeconds) { [weak self] in
                        guard let self, self.session == identity else { return }
                        self.highlight = preview ? nil : passage.sourceRange
                        self.status = self.phase == .paused ? "Paused" : (preview ? "Previewing \(voice)" : "Reading passage \(index + 1) of \(passages.count)")
                        self.onChange?()
                    }
                    try Task.checkCancellation()
                    guard self.session == identity else { return }
                    self.progress = Double(index + 1) / Double(passages.count)
                    self.onChange?()
                }
                self.phase = .finished
                self.status = preview ? "Preview finished" : "Finished"
                self.highlight = nil
                self.onChange?()
            } catch {
                guard self.session == identity, !Task.isCancelled else { return }
                output.stop()
                self.phase = .failed
                self.status = "Playback failed: \(error.localizedDescription)"
                self.highlight = nil
                self.onChange?()
            }
        }
    }

    public func pause() {
        guard canPause else { return }
        if phase == .playing { output?.pause() }
        pausedDuringPreparation = phase == .preparing
        phase = .paused
        status = "Paused"
        onChange?()
    }

    public func resume() {
        guard canResume else { return }
        if pausedDuringPreparation {
            phase = .preparing
            status = "Preparing voice…"
            releasePendingStart()
            onChange?()
            return
        }
        do {
            try output?.resume()
            phase = .playing
            status = isPreview ? "Playing preview" : "Reading"
        } catch {
            stop()
            phase = .failed
            status = "Unable to resume: \(error.localizedDescription)"
        }
        onChange?()
    }

    private func releasePendingStart() {
        pendingStart?.resume()
        pendingStart = nil
    }

    public func stop() {
        session = UUID()
        task?.cancel()
        releasePendingStart()
        output?.stop()
        phase = .idle
        progress = 0
        highlight = nil
        isPreview = false
        status = "Stopped"
        onChange?()
    }
}
