import Foundation

public enum DocumentImportError: LocalizedError, Equatable {
    case unsupportedType, undecodableText
    public var errorDescription: String? {
        switch self {
        case .unsupportedType: return "Choose a .txt, .md, or .markdown file."
        case .undecodableText: return "This file could not be read as UTF-8 or UTF-16 text."
        }
    }
}

public struct TextDocument: Sendable {
    public let text: String
    public let title: String

    /// Security-scoped access is owned by the caller for the entire read.
    public static func read(_ url: URL) throws -> TextDocument {
        guard ["txt", "md", "markdown"].contains(url.pathExtension.lowercased()) else {
            throw DocumentImportError.unsupportedType
        }
        let data = try Data(contentsOf: url)
        let text: String
        if let utf8 = String(data: data, encoding: .utf8) {
            text = utf8
        } else if data.count >= 2, data.count.isMultiple(of: 2),
                  [Data([0xFF, 0xFE]), Data([0xFE, 0xFF])].contains(Data(data.prefix(2))),
                  let utf16 = String(data: data, encoding: .utf16) {
            // Foundation can silently discard an odd trailing byte. Only accept
            // complete, BOM-marked UTF-16 instead of guessing binary input.
            text = utf16
        } else { throw DocumentImportError.undecodableText }
        return TextDocument(text: text, title: url.deletingPathExtension().lastPathComponent)
    }
}
