import Foundation
import NaturalLanguage

public enum OptimizationError: LocalizedError, Equatable {
    case invalidPrompt, invalidResponse, contextOverflow
    public var errorDescription: String? {
        switch self {
        case .invalidPrompt: "The bundled optimization prompt is missing or invalid."
        case .invalidResponse: "The language model returned an incomplete or incorrectly formatted result."
        case .contextOverflow: "The prompt and response exceed the on-device model’s capacity."
        }
    }
}

public struct OptimizationPrompt: Sendable {
    public let template: String
    public init(template: String) throws {
        guard template.components(separatedBy: "[PASTE THE TEXT HERE]").count == 2 else { throw OptimizationError.invalidPrompt }
        self.template = template
    }
    public func forText(_ text: String) -> String {
        template.replacingOccurrences(of: "[PASTE THE TEXT HERE]", with: text)
    }

}

public struct OptimizationResult: Sendable, Equatable {
    public let text: String
    public let report: String?
    public init(text: String, report: String? = nil) { self.text = text; self.report = report }

    public static func parse(_ response: String, allowPlainText: Bool = false) throws -> Self {
        let value = response.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { throw OptimizationError.invalidResponse }
        let fence = try! NSRegularExpression(pattern: #"(?m)^```[^\n`]*\n([\s\S]*?)\n```[ \t]*(?:\n|$)"#)
        let matches = fence.matches(in: value, range: NSRange(value.startIndex..., in: value))
        if matches.count == 1, let match = matches.first,
           let body = Range(match.range(at: 1), in: value), let whole = Range(match.range, in: value) {
            let before = String(value[..<whole.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let after = String(value[whole.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            let text = String(value[body]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty, !text.contains("```"), !hasPartLabel(text),
                  before.isEmpty || before.uppercased().hasPrefix("PART A"),
                  after.isEmpty || after.uppercased().hasPrefix("PART B") else { throw OptimizationError.invalidResponse }
            if after.isEmpty {
                guard allowPlainText, before.isEmpty else { throw OptimizationError.invalidResponse }
                return Self(text: text)
            }
            // The label itself is not a report: require content on a subsequent line.
            guard let newline = after.firstIndex(of: "\n"),
                  !after[after.index(after: newline)...].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !after.contains("```") else { throw OptimizationError.invalidResponse }
            return Self(text: text, report: after)
        }
        guard allowPlainText, !value.contains("```"), !value.contains("~~~"), !hasPartLabel(value) else {
            throw OptimizationError.invalidResponse
        }
        return Self(text: value)
    }
    private static func hasPartLabel(_ text: String) -> Bool {
        text.range(of: #"(?im)^\s*(?:#{1,6}\s*|\*\*)?PART [AB](?:[ \t]*(?:[—–:]|\*\*)|[ \t]*$)"#, options: .regularExpression) != nil
    }
}

public enum OptimizationChunker {
    /// Sentence boundaries take priority over the preferred size. An indivisible
    /// sentence that cannot fit the model is handled by the local rules instead.
    public static func splitPreservingSentences(_ text: String, maxCharacters: Int) -> [String] {
        guard !text.isEmpty else { return [] }
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text
        var units: [String] = []
        var position = text.startIndex
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            var end = range.upperBound
            while end < text.endIndex, text[end].isWhitespace { end = text.index(after: end) }
            if end > position {
                units.append(String(text[position..<end]))
                position = end
            }
            return true
        }
        if position < text.endIndex { units.append(String(text[position...])) }
        var chunks: [String] = []
        for unit in units {
            if let last = chunks.last, last.count + unit.count <= max(1, maxCharacters) {
                chunks[chunks.count - 1] += unit
            } else { chunks.append(unit) }
        }
        return chunks
    }
}

public enum OptimizationRunner {
    public typealias Generate = @Sendable (String, String) async throws -> OptimizationResult
    public static func run(text: String, maxCharacters: Int = 600,
                           progress: @Sendable (Int, Int) async -> Void = { _, _ in },
                           generate: Generate) async throws -> OptimizationResult {
        var queue = OptimizationChunker.splitPreservingSentences(text, maxCharacters: maxCharacters)
        var output: [String] = [], reports: [String] = []
        var processedSource = ""
        var index = 0
        while index < queue.count {
            try Task.checkCancellation()
            let chunk = queue[index]
            await progress(index, queue.count)
            let context = headingContext(processedSource)
            do {
                let result = try await generate(chunk, context)
                try Task.checkCancellation()
                guard !result.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw OptimizationError.invalidResponse }
                let boundary = String(chunk.reversed().prefix(while: { $0.isWhitespace }).reversed())
                output.append(result.text.trimmingCharacters(in: .whitespacesAndNewlines) + boundary)
                if let report = result.report { reports.append("Section \(index + 1)\n\(report)") }
                processedSource += chunk
                index += 1
            } catch OptimizationError.contextOverflow {
                guard chunk.count > 1 else { throw OptimizationError.contextOverflow }
                let smaller = OptimizationChunker.splitPreservingSentences(chunk, maxCharacters: max(1, chunk.count / 2))
                guard smaller.count > 1 else { throw OptimizationError.contextOverflow }
                queue.replaceSubrange(index...index, with: smaller)
            }
        }
        try Task.checkCancellation()
        await progress(queue.count, queue.count)
        return OptimizationResult(text: output.joined(), report: reports.isEmpty ? nil : reports.joined(separator: "\n\n"))
    }
    private static func headingContext(_ previous: String) -> String {
        let headings = previous.split(separator: "\n").filter { $0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
        return "Earlier Markdown headings processed: \(headings.count). Last heading: \(headings.last.map { String($0.prefix(120)) } ?? "none"). Only the first heading of the entire document is its title; later numbered headings are sections. This context is not manuscript text and must not be repeated."
    }
}
