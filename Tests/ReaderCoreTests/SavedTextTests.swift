import Foundation
import Testing
@testable import ReaderCore

@Test func libraryRoundTrip() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = SavedTextStore(directory: folder)
    #expect(try store.list().items.isEmpty)
    var source = SavedText(title: "A/B", text: String(repeating: "# ¡Hola! 📚\n", count: 5000), language: "es")
    try store.save(source)
    let copy = SavedText(title: "Copy", text: source.text, language: source.language)
    try store.save(copy)
    source.original = source.text
    source.text = "Hola."
    source.report = "Report"
    source.prepared = true
    source.title = "Renamed"
    source.modified = copy.modified.addingTimeInterval(1)
    try store.save(source)
    let reopened = SavedTextStore(directory: folder)
    #expect(try reopened.list().items.map(\.id) == [source.id, copy.id])
    #expect(try reopened.load(source.id) == source)
    try reopened.delete(source.id)
    try Data("bad".utf8).write(to: folder.appendingPathComponent(UUID().uuidString + ".json"))
    #expect(try reopened.list().unreadable == 1)
    #expect(try reopened.load(copy.id) == copy)
    #expect(throws: Error.self) { try SavedTextStore(directory: folder.appendingPathComponent(copy.id.uuidString + ".json")).save(copy) }
}

@Test func libraryFolders() throws {
    let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = SavedTextStore(directory: directory)
    var text = SavedText(title: "Book", text: "Prepared", language: "en")
    text.original = "Original"
    text.report = "Report"
    text.prepared = true
    try store.save(text)
    #expect(try store.load(text.id).folderID == nil)
    let books = try store.createFolder(" Books ")
    let articles = try store.createFolder("Articles")
    #expect(try store.folders().map(\.name) == ["Articles", "Books"])
    #expect(throws: FolderError.self) { try store.createFolder("  ") }
    #expect(throws: FolderError.self) { try store.createFolder("books") }
    #expect(throws: FolderError.self) { try store.renameFolder(books.id, to: "articles") }
    try store.move(text.id, to: books.id)
    try store.renameFolder(books.id, to: "Novels")
    let reopened = SavedTextStore(directory: directory)
    #expect(try reopened.folders().last?.name == "Novels")
    #expect(try reopened.list().items.first?.folderID == books.id)
    #expect(try reopened.list().unreadable == 0)
    try reopened.move(text.id, to: nil)
    #expect(try reopened.load(text.id) == text)
    try reopened.move(text.id, to: articles.id)
    try reopened.deleteFolder(articles.id)
    #expect(try store.load(text.id) == text)
    #expect(try store.list().items.first?.folderID == nil)
    #expect(throws: FolderError.self) { try store.move(text.id, to: articles.id) }
}
