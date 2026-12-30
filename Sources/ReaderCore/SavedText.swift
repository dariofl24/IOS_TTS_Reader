import Foundation

public struct SavedFolder: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var name: String
}

public enum FolderError: LocalizedError {
    case emptyName, duplicateName, missing

    public var errorDescription: String? {
        switch self {
        case .emptyName: "Enter a folder name."
        case .duplicateName: "A folder with this name already exists."
        case .missing: "This folder no longer exists."
        }
    }
}

public struct SavedText: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var folderID: UUID?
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

    private var catalog: URL { directory.appendingPathComponent("folders.json") }

    public func folders() throws -> [SavedFolder] {
        guard FileManager.default.fileExists(atPath: catalog.path) else { return [] }
        return try JSONDecoder().decode([SavedFolder].self, from: Data(contentsOf: catalog))
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func writeFolders(_ folders: [SavedFolder]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(folders).write(to: catalog, options: .atomic)
    }

    private func checkedName(_ input: String, in folders: [SavedFolder], except id: UUID? = nil) throws -> String {
        let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { throw FolderError.emptyName }
        guard !folders.contains(where: { $0.id != id && $0.name.caseInsensitiveCompare(name) == .orderedSame })
        else { throw FolderError.duplicateName }
        return name
    }

    @discardableResult
    public func createFolder(_ name: String) throws -> SavedFolder {
        let existing = try folders()
        let folder = SavedFolder(id: UUID(), name: try checkedName(name, in: existing))
        try writeFolders(existing + [folder])
        return folder
    }

    public func renameFolder(_ id: UUID, to name: String) throws {
        var existing = try folders()
        guard let index = existing.firstIndex(where: { $0.id == id }) else { throw FolderError.missing }
        existing[index].name = try checkedName(name, in: existing, except: id)
        try writeFolders(existing)
    }

    public func deleteFolder(_ id: UUID) throws {
        let existing = try folders()
        guard existing.contains(where: { $0.id == id }) else { throw FolderError.missing }
        // Resolve stale references on read so deletion needs only one atomic write.
        try writeFolders(existing.filter { $0.id != id })
    }

    public func move(_ id: UUID, to folderID: UUID?) throws {
        var item = try load(id)
        item.folderID = folderID
        try save(item)
    }

    public func load(_ id: UUID) throws -> SavedText {
        try load(id, folders: folders())
    }

    private func load(_ id: UUID, folders: [SavedFolder]) throws -> SavedText {
        var item = try JSONDecoder().decode(SavedText.self, from: Data(contentsOf: url(id)))
        guard item.id == id else { throw CocoaError(.fileReadCorruptFile) }
        if !folders.contains(where: { $0.id == item.folderID }) { item.folderID = nil }
        return item
    }

    public func save(_ item: SavedText) throws {
        if let id = item.folderID, try !folders().contains(where: { $0.id == id }) { throw FolderError.missing }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(item).write(to: url(item.id), options: .atomic)
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: url(id))
    }

    public struct Summary: Identifiable, Sendable {
        public let id: UUID
        public let folderID: UUID?
        public let title: String
        public let preview: String
        public let modified: Date
    }

    public func list() throws -> (items: [Summary], unreadable: Int) {
        let manager = FileManager.default
        guard manager.fileExists(atPath: directory.path) else { return ([], 0) }
        let folders = try folders()
        var items = [Summary]()
        var unreadable = 0
        for file in try manager.contentsOfDirectory(at: directory, includingPropertiesForKeys: [])
            where file.pathExtension == "json" && file.lastPathComponent != catalog.lastPathComponent {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let item = try? load(id, folders: folders) else { unreadable += 1; continue }
            items.append(Summary(id: id, folderID: item.folderID, title: item.title, preview: String(item.text.prefix(120)), modified: item.modified))
        }
        return (items.sorted { $0.modified > $1.modified }, unreadable)
    }
}
