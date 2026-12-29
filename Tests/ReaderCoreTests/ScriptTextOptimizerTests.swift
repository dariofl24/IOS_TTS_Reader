import Foundation
import Testing
@testable import ReaderCore

@Test func scriptOptimizerMatchesReferenceFixtures() throws {
    for language in ["en", "es"] {
        let fixtures = Bundle.module.resourceURL!.appendingPathComponent("Fixtures/ScriptOptimizer")
        let source = try String(contentsOf: fixtures.appendingPathComponent("sample_\(language).md"), encoding: .utf8)
        let expected = try String(contentsOf: fixtures.appendingPathComponent("sample_\(language).expected.txt"), encoding: .utf8)
        let result = try ScriptTextOptimizer.optimize(source, language: language)
        #expect(result.text == expected)
        #expect(result.warnings.isEmpty)
    }
}

@Test func scriptOptimizerConvertsEnglishAndSpanishRules() throws {
    let english = try ScriptTextOptimizer.optimize("At 3:45 p.m. on March 5, 1994.", language: "en", pronunciations: [])
    #expect(english.text == "At three forty-five P M on March fifth, nineteen ninety-four.\n")
    let spanish = try ScriptTextOptimizer.optimize("Un 14% y 1.200 casos.", language: "es", pronunciations: [])
    #expect(spanish.text == "Un catorce por ciento y mil doscientos casos.\n")
    #expect(try ScriptTextOptimizer.optimize("Quedamos a las 5:30 p. m.", language: "es", pronunciations: []).text == "Quedamos a las cinco y treinta de la tarde.\n")
}

@Test func scriptOptimizerTreatsSourceAsDataAndReportsUnconvertedSymbols() throws {
    let source = "See 3rd item, approx. 5 min.\nconst bad = `\\\\ ${notCode}`;"
    let result = try ScriptTextOptimizer.optimize(source, language: "en", pronunciations: [])
    #expect(!result.warnings.isEmpty)
    #expect(result.text.contains("Const bad"))
    #expect(try ScriptTextOptimizer.optimize(" \n\t", language: "en").text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    #expect(throws: ScriptOptimizationError.self) { try ScriptTextOptimizer.optimize("Hello.", language: "fr") }
}

@Test func scriptOptimizerPronunciationsUseWholeWordsAndLongestFirst() throws {
    let entries = [PronunciationEntry(from: "Köln", to: "Kurln"), PronunciationEntry(from: "Köln Hbf", to: "Kurln Hauptbahnhof")]
    let result = try ScriptTextOptimizer.optimize("Köln Hbf and Kölner and Köln.", language: "en", pronunciations: entries)
    #expect(result.text == "Kurln Hauptbahnhof and Kölner and Kurln.\n")
}

@Test func preparedPlaybackPreservesScriptTextAndSourceMapping() throws {
    let source = "# Title\n\nHello *world*.\n\n---\n\nNext."
    let result = try ScriptTextOptimizer.optimize(source, language: "en", pronunciations: [])
    #expect(result.text.contains("\n\n\n"))
    let passages = TextPipeline.passages(result.text, prepared: true)
    #expect(passages.map(\.text) == ["Title.", "Hello world.", "Next."])
    for passage in passages {
        #expect((result.text as NSString).substring(with: passage.sourceRange).trimmingCharacters(in: .whitespacesAndNewlines) == passage.text)
    }
    #expect(TextPipeline.passages("Keep *this* unchanged.", prepared: true).first?.text == "Keep *this* unchanged.")
}
