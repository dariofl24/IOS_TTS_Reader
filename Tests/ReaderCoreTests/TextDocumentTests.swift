import Foundation
import Testing
@testable import ReaderCore

private func withDocument(_ name: String, data: Data, check: (URL) throws -> Void) throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let url = directory.appendingPathComponent(name)
    try data.write(to: url)
    try check(url)
}

@Test func importsMarkdownWithoutDestroyingEditorSource() throws {
    try withDocument("Story.MD", data: Data("# Story\n\n¡Hola, mundo! 👋".utf8)) { url in
        let document = try TextDocument.read(url)
        #expect(document.text == "# Story\n\n¡Hola, mundo! 👋")
        #expect(document.title == "Story")
    }
}

@Test func importsUTF16Text() throws {
    try withDocument("Spanish.txt", data: "Mañana será otro día.".data(using: .utf16)!) { url in
        let document = try TextDocument.read(url)
        #expect(document.text == "Mañana será otro día.")
    }
}

@Test func rejectsUnsupportedFileTypes() throws {
    try withDocument("Story.pdf", data: Data("not text".utf8)) { url in
        #expect(throws: DocumentImportError.unsupportedType) { try TextDocument.read(url) }
    }
}

@Test func rejectsUnreadableTextEncoding() throws {
    try withDocument("Broken.txt", data: Data([0xFF])) { url in
        #expect(throws: DocumentImportError.undecodableText) { try TextDocument.read(url) }
    }
}
