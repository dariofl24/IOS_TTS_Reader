import Foundation

public struct Passage: Sendable, Equatable {
    public let text: String
    public let sourceRange: NSRange
    public let paragraphEnd: Bool
    public var gapSeconds: Double { paragraphEnd ? 0.25 : 0.05 }
}

/// The origin of every cleaned UTF-16 unit is retained through Markdown removal.
/// UIKit selections and highlight ranges consequently use the same coordinate system.
public enum TextPipeline {
    private struct MappedText {
        var units: [UInt16]
        var origins: [Int]
        var text: String { String(decoding: units, as: UTF16.self) }

        init(_ raw: String) {
            units = Array(raw.utf16)
            origins = Array(units.indices)
        }

        mutating func replace(_ pattern: String, with template: String) {
            replace(pattern) { _, _ in template }
        }

        mutating func replace(_ pattern: String, template: (NSTextCheckingResult, NSString) -> String) {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else { return }
            let string = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: units.count)).reversed() {
                let replacement = Array(template(match, string).utf16)
                var newUnits: [UInt16] = [], newOrigins: [Int] = []
                var index = 0
                while index < replacement.count {
                    if replacement[index] == 36, index + 1 < replacement.count,
                       (49...57).contains(replacement[index + 1]) {
                        let group = Int(replacement[index + 1] - 48)
                        if group < match.numberOfRanges {
                            let range = match.range(at: group)
                            if range.location != NSNotFound {
                                newUnits += units[range.location..<NSMaxRange(range)]
                                newOrigins += origins[range.location..<NSMaxRange(range)]
                            }
                        }
                        index += 2
                    } else {
                        newUnits.append(replacement[index])
                        newOrigins.append(newOrigins.last ?? origins[match.range.location])
                        index += 1
                    }
                }
                units.replaceSubrange(match.range.location..<NSMaxRange(match.range), with: newUnits)
                origins.replaceSubrange(match.range.location..<NSMaxRange(match.range), with: newOrigins)
            }
        }
    }

    private static func normalized(_ raw: String) -> MappedText {
        var value = MappedText(raw)
        value.replace("\\r\\n?", with: "\n")
        value.replace(#"^\s*(?:---+|\*\*\*+|___+)\s*$"#, with: "")
        value.replace(#"^[ \t]{0,3}#{1,6}[ \t]*(.+?)[ \t]*#*[ \t]*$"#) { match, string in
            let heading = string.substring(with: match.range(at: 1))
            return heading.last.map { ".!?:".contains($0) } == true ? "$1" : "$1."
        }
        value.replace(#"!\[([^\]]*)\]\([^)]*\)"#, with: "$1")
        value.replace(#"\[([^\]]+)\]\([^)]*\)"#, with: "$1")
        value.replace(#"^[ \t]*>[ \t]?"#, with: "")
        value.replace(#"^[ \t]*[-*+][ \t]+"#, with: "")
        value.replace(#"^[ \t]*\d+\.[ \t]+"#, with: "")
        value.replace(#"[*_`~]+"#, with: "")
        value.replace(#"\s*[–—―]\s*"#, with: ", ")
        value.replace("…", with: "...")
        value.replace("[“”«»]", with: "\"")
        value.replace("[‘’]", with: "'")
        value.replace("#", with: "")
        value.replace(#",\s*,"#, with: ",")
        value.replace(#",\s*([.!?])"#, with: "$1")
        value.replace(#"[ \t]+"#, with: " ")
        value.replace(#" *\n *"#, with: "\n")
        value.replace(#"\n{3,}"#, with: "\n\n")
        value.replace(#"\A\s+|\s+\z"#, with: "")
        return value
    }

    public static func clean(_ raw: String) -> String { normalized(raw).text }

    public static func passages(_ raw: String, cursorUTF16: Int = 0, maxLength: Int = 350, prepared: Bool = false) -> [Passage] {
        let mapped = prepared ? MappedText(raw) : normalized(raw)
        let cleaned = mapped.text as NSString
        guard cleaned.length > 0 else { return [] }
        let limit = max(2, maxLength)
        var start = 0
        if cursorUTF16 > 0, cursorUTF16 < raw.utf16.count,
           let position = mapped.origins.firstIndex(where: { $0 >= cursorUTF16 }) {
            start = position
            // Snap back to the beginning of the selected word.
            while start > 0, !isWhitespace(cleaned.character(at: start - 1)) { start -= 1 }
            while start < cleaned.length, isWhitespace(cleaned.character(at: start)) { start += 1 }
            if start >= cleaned.length { start = 0 }
        }
        var result: [Passage] = []
        let full = NSRange(location: start, length: cleaned.length - start)
        let paragraphs = try! NSRegularExpression(pattern: #"[^\n]+(?:\n(?!\n)[^\n]+)*"#)
        let sentences = try! NSRegularExpression(pattern: #"[^.!?]+(?:[.!?]+["')\]]*|$)\s*"#)
        for paragraph in paragraphs.matches(in: mapped.text, range: full) {
            var pieces: [NSRange] = []
            for sentence in sentences.matches(in: mapped.text, range: paragraph.range) {
                var range = trimmed(sentence.range, in: cleaned)
                while range.length > limit {
                    var end = range.location + limit
                    let composed = cleaned.rangeOfComposedCharacterSequence(at: end)
                    if composed.location < end { end = composed.location }
                    // A grapheme may itself exceed the passage budget (e.g. many
                    // combining marks). Keep it intact and always consume it.
                    if end == range.location { end = NSMaxRange(composed) }
                    var boundary = end
                    while boundary > range.location, !isWhitespace(cleaned.character(at: boundary - 1)) { boundary -= 1 }
                    if boundary > range.location { end = boundary }
                    pieces.append(trimmed(NSRange(location: range.location, length: end - range.location), in: cleaned))
                    range = trimmed(NSRange(location: end, length: NSMaxRange(range) - end), in: cleaned)
                }
                if range.length > 0 { pieces.append(range) }
            }
            // Pure punctuation can be absent from the sentence regex; never invent speech for Markdown-only input.
            var combined: [NSRange] = []
            for range in pieces {
                if let previous = combined.last, NSMaxRange(range) - previous.location <= limit {
                    combined[combined.count - 1].length = NSMaxRange(range) - previous.location
                } else { combined.append(range) }
            }
            for (index, range) in combined.enumerated() where range.length > 0 {
                let first = mapped.origins[range.location]
                let last = mapped.origins[NSMaxRange(range) - 1]
                let rawString = raw as NSString
                let final = rawString.rangeOfComposedCharacterSequence(at: min(last, rawString.length - 1))
                let source = NSRange(location: first, length: max(1, NSMaxRange(final) - first))
                result.append(Passage(text: cleaned.substring(with: range).replacingOccurrences(of: "\n", with: " "),
                                      sourceRange: source, paragraphEnd: index == combined.count - 1))
            }
        }
        return result
    }

    private static func trimmed(_ range: NSRange, in string: NSString) -> NSRange {
        var start = range.location, end = NSMaxRange(range)
        while start < end, isWhitespace(string.character(at: start)) { start += 1 }
        while end > start, isWhitespace(string.character(at: end - 1)) { end -= 1 }
        return NSRange(location: start, length: end - start)
    }

    private static func isWhitespace(_ unit: UInt16) -> Bool {
        UnicodeScalar(unit).map { CharacterSet.whitespacesAndNewlines.contains($0) } ?? false
    }
}
