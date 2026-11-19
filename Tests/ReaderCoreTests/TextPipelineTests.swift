import Foundation
import Testing
@testable import ReaderCore

@Test func markdownIsNormalizedForSpeech() {
    #expect(TextPipeline.clean("# Heading\n\n- **Hello** [world](https://example.com)!\r\n> “Don’t”—wait… #") == "Heading.\n\nHello world!\n\"Don't\", wait...")
}

@Test func markdownOnlyProducesNoPassages() {
    #expect(TextPipeline.passages("###\n***\n___\n```\n").isEmpty)
}

@Test func passagesRespectSentencesAndParagraphs() {
    let passages = TextPipeline.passages("Hello world. Next sentence!\n\nLast paragraph.", maxLength: 27)
    #expect(passages.map(\.text) == ["Hello world. Next sentence!", "Last paragraph."])
    #expect(passages.map(\.paragraphEnd) == [true, true])
    #expect(passages.map(\.gapSeconds) == [0.25, 0.25])
}

@Test func longWordsAndSentencesHaveBoundedPassages() {
    let passages = TextPipeline.passages(String(repeating: "a", count: 800) + " end.")
    #expect(passages.map(\.text.count).allSatisfy { $0 <= 350 })
    #expect(passages.map(\.text).joined().filter { !$0.isWhitespace }.count == 804)
    #expect(passages.first?.gapSeconds == 0.05)
}

@Test func cursorStartsAtWordBoundaryWithUnicodeAndMarkdown() {
    let raw = "# Title\n\n👋 Hello **mundo**. Next."
    let cursor = (raw as NSString).range(of: "ndo").location
    let passages = TextPipeline.passages(raw, cursorUTF16: cursor)
    #expect(passages.first?.text == "mundo. Next.")
    #expect(passages.first?.sourceRange.location == (raw as NSString).range(of: "mundo").location)
    if let range = passages.first?.sourceRange {
        #expect((raw as NSString).substring(with: range).contains("mundo"))
    }
}

@Test func cursorAtEndRestartsAndEmptyTextIsSafe() {
    #expect(TextPipeline.passages("Hello.", cursorUTF16: 6).first?.text == "Hello.")
    #expect(TextPipeline.passages(" \n ").isEmpty)
    #expect(TextPipeline.passages("á🙂 text", cursorUTF16: 999).first?.text == "á🙂 text")
}

@Test func headingHighlightCoversTheWholeOriginalHeading() {
    let passage = TextPipeline.passages("# Heading").first
    #expect(passage?.text == "Heading.")
    #expect(passage?.sourceRange == NSRange(location: 2, length: 7))
}

@Test func oversizedUnicodeGraphemeAlwaysMakesForwardProgress() {
    let grapheme = "a" + String(repeating: "\u{0301}", count: 400)
    let passages = TextPipeline.passages(grapheme + " next.")
    #expect(passages.map(\.text) == [grapheme, "next."])
    #expect(passages.first?.sourceRange == NSRange(location: 0, length: 401))
}
