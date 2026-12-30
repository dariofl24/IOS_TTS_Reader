import Foundation

public struct SavedText: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var title: String
    public let created: Date
    public var modified: Date
    public var text: String
    public var original: String?
    public var report: String?
    public var prepared: Bool
    public var language: String

    public init(title: String, text: String, language: String) {
        id = UUID()
        created = Date()
        modified = created
        self.title = title
        self.text = text
        self.language = language
        prepared = false
    }
}

public struct SavedTextStore: Sendable {
    private let directory: URL
    public init(directory: URL) { self.directory = directory }

    private func url(_ id: UUID) -> URL {
        directory.appendingPathComponent(id.uuidString + ".json")
    }

    public func load(_ id: UUID) throws -> SavedText {
        let item = try JSONDecoder().decode(SavedText.self, from: Data(contentsOf: url(id)))
        guard item.id == id else { throw CocoaError(.fileReadCorruptFile) }
        return item
    }

    public func save(_ item: SavedText) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(item).write(to: url(item.id), options: .atomic)
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: url(id))
    }

    public struct Summary: Identifiable, Sendable {
        public let id: UUID
        public let title: String
        public let preview: String
        public let modified: Date
    }

    public func list() throws -> (items: [Summary], unreadable: Int) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return ([], 0) }
        var items = [Summary]()
        var unreadable = 0
        for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [])
            where file.pathExtension == "json" {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let item = try? load(id) else { unreadable += 1; continue }
            items.append(Summary(id: id, title: item.title, preview: String(item.text.prefix(120)), modified: item.modified))
        }
        return (items.sorted { $0.modified > $1.modified }, unreadable)
    }
}
