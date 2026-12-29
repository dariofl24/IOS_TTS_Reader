import Foundation
import Testing
@testable import ReaderCore

@Test func optimizationPromptUsesExactText() throws {
    let prompt = try OptimizationPrompt(template: "Rules\n[PASTE THE TEXT HERE]")
    #expect(prompt.forText("Á **2**\n") == "Rules\nÁ **2**\n")
    #expect(throws: OptimizationError.self) { try OptimizationPrompt(template: "missing placeholder") }
}

@Test func optimizationResponseSeparatesSpeechAndReport() throws {
    let response = "PART A — the converted text\n```text\nHello two.\n```\nPART B — report\nNo flags."
    let result = try OptimizationResult.parse(response)
    #expect(result.text == "Hello two.")
    #expect(result.report?.contains("No flags.") == true)
    #expect(try OptimizationResult.parse("Hola dos.", allowPlainText: true).text == "Hola dos.")
    #expect(try OptimizationResult.parse("```\nHello.\n```", allowPlainText: true).text == "Hello.")
    for bad in ["", "PART A\nHello.", "```\nHello.", "```\n\n```", "```\nHello.\n```\nPART B", "```\nHello.\n```\n```\nOther\n```"] {
        #expect(throws: OptimizationError.self) { try OptimizationResult.parse(bad) }
    }
}

@Test func chunksReconstructSourceWithoutBreakingUnicode() {
    let input = "# Title\n\nHola 👩🏽‍💻. " + String(repeating: "Á word. ", count: 30) + "\n\n## II — Next\nEnd."
    let chunks = OptimizationChunker.splitPreservingSentences(input, maxCharacters: 50)
    #expect(chunks.joined() == input)
    #expect(chunks.allSatisfy { !$0.isEmpty && $0.count <= 50 })
    #expect(chunks.contains { $0.contains("👩🏽‍💻") })
}

@Test func runnerRetriesContextOverflowAndKeepsOrder() async throws {
    let result = try await OptimizationRunner.run(text: "One. Two. Three. Four.", maxCharacters: 100) { chunk, _ in
        if chunk.count > 12 { throw OptimizationError.contextOverflow }
        return OptimizationResult(text: chunk, report: "checked")
    }
    #expect(result.text.replacingOccurrences(of: "\n\n", with: "") == "One. Two. Three. Four.")
    #expect(result.report?.contains("checked") == true)
}

@Test func runnerDoesNotReturnPartialResultsAfterFailureOrCancellation() async {
    await #expect(throws: OptimizationError.self) {
        try await OptimizationRunner.run(text: "One. Two.", maxCharacters: 5) { chunk, _ in
            if chunk.contains("Two") { throw OptimizationError.invalidResponse }
            return OptimizationResult(text: chunk)
        }
    }
    let task = Task {
        try await OptimizationRunner.run(text: "Hello.") { _, _ in
            try await Task.sleep(for: .seconds(60))
            return OptimizationResult(text: "Late.")
        }
    }
    task.cancel()
    do { _ = try await task.value; Issue.record("Canceled operation returned a result") }
    catch { #expect(error is CancellationError) }
}

@Test func handoffRoundTripsExactSourceAndOriginal() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = OptimizationHandoffStore(directory: directory)
    let snapshot = OptimizationHandoff(source: "# Á\n\n**2**\n", original: "Original.", documentName: "Story")
    let attachment = try store.save(snapshot)
    #expect(try String(contentsOf: attachment, encoding: .utf8) == snapshot.source)
    #expect(try store.load() == snapshot)
    let reopened = OptimizationHandoffStore(directory: directory)
    #expect(try reopened.load() == snapshot)
    try reopened.clear()
    #expect(try reopened.load() == nil)
    #expect(FileManager.default.fileExists(atPath: attachment.path))
}

@Test func pastedMalformedReportCannotBecomeSpeech() {
    for response in ["Hello two.\nPART B — report\nFlags here.", "PART A — converted text\nHello.\nPART B — report\nFlags.", "~~~text\nHello.\n~~~\nPART B\nFlags."] {
        #expect(throws: OptimizationError.self) { try OptimizationResult.parse(response, allowPlainText: true) }
    }
}

@Test func oversizedSentenceIsNotFragmentedByTheRunner() async throws {
    let sentence = String(repeating: "word ", count: 40) + "ends here."
    let result = try await OptimizationRunner.run(text: sentence, maxCharacters: 50) { chunk, _ in
        #expect(chunk == sentence)
        return OptimizationResult(text: chunk)
    }
    #expect(result.text == sentence)
}

@Test func sentenceChunksRetainSeparatorsAndUnicode() {
    let input = "# Título\n\nHola 👩🏽‍💻. Second sentence.\n\n## Parte dos\nMore words."
    let chunks = OptimizationChunker.splitPreservingSentences(input, maxCharacters: 25)
    #expect(chunks.joined() == input)
    #expect(chunks.allSatisfy { !$0.isEmpty })
}

@Test func indivisibleContextOverflowFailsWithoutReturningPartialText() async {
    await #expect(throws: OptimizationError.contextOverflow) {
        try await OptimizationRunner.run(text: "One indivisible sentence.") { _, _ in
            throw OptimizationError.contextOverflow
        }
    }
}

@Test func reportInsidePartACodeBlockIsRejected() {
    let response = "PART A\n```\nHello two.\nPART B — report\nFlags.\n```\nPART B\nFlags."
    #expect(throws: OptimizationError.self) { try OptimizationResult.parse(response) }
}

@Test func convertedPartHeadingIsManuscriptRatherThanReportLabel() throws {
    let text = "Part B. The investigation.\n\nHello."
    #expect(try OptimizationResult.parse(text, allowPlainText: true).text == text)
    #expect(try OptimizationResult.parse("PART A\n```\n\(text)\n```\nPART B\nNo flags.").text == text)
}
