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
