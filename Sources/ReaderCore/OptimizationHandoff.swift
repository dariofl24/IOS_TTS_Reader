import Foundation

// Legacy data format retained only to recover saved text from older app versions.
public struct OptimizationHandoff: Codable, Sendable, Equatable {
    public let source: String
    public let original: String
    public let documentName: String
    public init(source: String, original: String, documentName: String) {
        self.source = source; self.original = original; self.documentName = documentName
    }
}

public struct OptimizationHandoffStore: Sendable {
    public let directory: URL
    public init(directory: URL) { self.directory = directory }
    private var snapshotURL: URL { directory.appendingPathComponent("pending.json") }
    public func save(_ snapshot: OptimizationHandoff) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let attachment = directory.appendingPathComponent("TTS-\(UUID().uuidString).txt")
        try Data(snapshot.source.utf8).write(to: attachment, options: .atomic)
        try JSONEncoder().encode(snapshot).write(to: snapshotURL, options: .atomic)
        return attachment
    }
    public func load() throws -> OptimizationHandoff? {
        guard FileManager.default.fileExists(atPath: snapshotURL.path) else { return nil }
        return try JSONDecoder().decode(OptimizationHandoff.self, from: Data(contentsOf: snapshotURL))
    }
    public func clear() throws {
        if FileManager.default.fileExists(atPath: snapshotURL.path) { try FileManager.default.removeItem(at: snapshotURL) }
    }
    /// Call only at launch, before any attachment has been shared this session.
    public func cleanOldAttachments() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        for file in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            where file.pathExtension == "txt" {
            try FileManager.default.removeItem(at: file)
        }
    }
}
