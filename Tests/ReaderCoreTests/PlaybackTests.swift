import Foundation
import Testing
@testable import ReaderCore

@MainActor private final class ControlledOutput: SpeechOutput {
    var spoken: [String] = []
    var cancelled: [String] = []
    var paused = false
    var configured = false
    var stopped = 0
    var pending: CheckedContinuation<Void, Never>?
    func configure(language: String, voice: String) async throws { configured = true }
    func play(_ text: String, gapSeconds: Double, onAudible: @escaping @MainActor () -> Void) async throws {
        spoken.append(text)
        onAudible()
        await withCheckedContinuation { pending = $0 }
        if Task.isCancelled { cancelled.append(text); throw CancellationError() }
    }
    func finishAudio() { pending?.resume(); pending = nil }
    func pause() { paused = true }
    func resume() throws { paused = false }
    func stop() { stopped += 1; finishAudio() }
}

@MainActor private func settle(_ condition: @MainActor () -> Bool) async {
    for _ in 0..<1000 {
        if condition() { return }
        await Task.yield()
    }
}

@Test @MainActor func staysPlayingUntilAudioDrains() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("Hello."), language: "en", voice: "Zoey")
    await settle { output.spoken.count == 1 }
    #expect(controller.phase == .playing)
    #expect(controller.progress == 0)
    #expect(controller.highlight != nil)
    output.finishAudio()
    await settle { controller.phase == .finished }
    #expect(controller.phase == .finished)
    #expect(controller.progress == 1)
    #expect(controller.highlight == nil)
}

@Test @MainActor func pauseAndResumePreserveCurrentPassage() async throws {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("Hello."), language: "en", voice: "Zoey")
    await settle { controller.phase == .playing }
    controller.pause()
    #expect(output.paused)
    #expect(controller.phase == .paused)
    controller.resume()
    #expect(!output.paused)
    #expect(controller.phase == .playing)
    #expect(output.spoken == ["Hello."])
    controller.stop()
}

@Test @MainActor func rapidRestartWaitsForOldGenerationAndIgnoresStaleCompletion() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("Old."), language: "en", voice: "Zoey")
    await settle { output.spoken.count == 1 }
    controller.start(TextPipeline.passages("New."), language: "es", voice: "Noa", preview: true)
    await settle { output.spoken.count == 2 }
    #expect(output.cancelled == ["Old."])
    #expect(output.spoken == ["Old.", "New."])
    #expect(controller.isPreview)
    #expect(controller.highlight == nil)
    #expect(controller.phase == .playing)
    controller.stop()
    await settle { output.cancelled.count == 2 }
    #expect(controller.phase == .idle)
    #expect(controller.progress == 0)
}

@Test @MainActor func stopsBeforeStartingNextPassage() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("First.\n\nSecond."), language: "en", voice: "Zoey")
    await settle { output.spoken.count == 1 }
    controller.stop()
    await settle { !output.cancelled.isEmpty }
    #expect(output.spoken == ["First."])
    #expect(controller.phase == .idle)
}

@Test @MainActor func freshPlaybackReactivatesOutputAfterInterruptedSessionWasStopped() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("First."), language: "en", voice: "Zoey")
    await settle { output.spoken.count == 1 }
    controller.pause()
    controller.stop()
    #expect(output.paused)
    controller.start(TextPipeline.passages("New preview."), language: "es", voice: "Noa", preview: true)
    await settle { output.spoken.count == 2 }
    #expect(!output.paused)
    controller.stop()
}

@Test @MainActor func headsetToggleDuringPreparationHoldsThenResumesSamePassage() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("Hello."), language: "en", voice: "Zoey")
    #expect(controller.canPause)
    controller.togglePlayPause()
    await settle { output.configured }
    #expect(output.configured)
    #expect(controller.canResume)
    #expect(output.spoken.isEmpty)
    controller.togglePlayPause()
    await settle { output.spoken.count == 1 }
    #expect(controller.phase == .playing)
    let highlight = controller.highlight
    controller.togglePlayPause()
    #expect(output.paused)
    controller.togglePlayPause()
    #expect(!output.paused)
    #expect(controller.highlight == highlight)
    #expect(output.spoken == ["Hello."])
    controller.stop()
}

@Test @MainActor func stoppingPausedStartupAllowsNewPlayback() async {
    let output = ControlledOutput(), controller = PlaybackController()
    controller.output = output
    controller.start(TextPipeline.passages("Old."), language: "en", voice: "Zoey")
    controller.pause()
    await settle { output.configured }
    #expect(output.configured)
    controller.start(TextPipeline.passages("New."), language: "en", voice: "Zoey")
    await settle { !output.spoken.isEmpty }
    #expect(output.spoken == ["New."])
    controller.stop()
}
