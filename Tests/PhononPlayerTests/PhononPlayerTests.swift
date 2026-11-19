import Foundation
import Testing
import PhononTTS

@Test func pauseHoldsAudioAndDrainWaitsForPlayback() async throws {
    let player = try PhononPlayer(configureSession: false)
    player.pause()
    player.enqueue(Array(repeating: 0, count: 4_800))
    try await Task.sleep(for: .milliseconds(100))
    #expect(player.isPaused)
    #expect(player.playedFrames == 0)
    #expect(player.scheduledFrames == 4_800)
    try player.resume()
    try await player.waitUntilDrained()
    #expect(player.playedFrames == 4_800)
}

@Test func stoppingInvalidatesOldCompletionAndPlayerCanBeReused() async throws {
    let player = try PhononPlayer(configureSession: false)
    player.pause()
    player.enqueue(Array(repeating: 0, count: 24_000))
    player.stop()
    #expect(player.scheduledFrames == 0)
    #expect(player.playedFrames == 0)
    #expect(!player.isPaused)
    player.enqueue(Array(repeating: 0, count: 2_400))
    try await player.waitUntilDrained()
    #expect(player.playedFrames == 2_400)
    #expect(player.scheduledFrames == 2_400)
}

@Test func cancellingDrainDoesNotHangWhilePaused() async throws {
    let player = try PhononPlayer(configureSession: false)
    player.pause()
    player.enqueue(Array(repeating: 0, count: 24_000))
    let task = Task { try await player.waitUntilDrained() }
    task.cancel()
    do {
        try await task.value
        Issue.record("Cancelled draining must throw")
    } catch is CancellationError {} catch { Issue.record("Unexpected error: \(error)") }
    player.stop()
}

@Test func stoppingDuringStreamNeverLeavesLateAudioScheduled() async throws {
    let player = try PhononPlayer(configureSession: false)
    for _ in 0..<2_000 {
        player.pause()
        let stream = AsyncThrowingStream<[Float], Error> { continuation in
            for _ in 0..<64 { continuation.yield(Array(repeating: Float(0), count: 128)) }
            continuation.finish()
        }
        let task = Task { try await player.play(stream) }
        try await Task.sleep(for: .microseconds(50))
        task.cancel()
        player.stop()
        _ = await task.result
        if player.scheduledFrames != 0 {
            #expect(player.scheduledFrames == 0, "Stop must clear chunks racing with cancellation")
            return
        }
    }
}
