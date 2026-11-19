import Foundation

public struct VoiceInfo: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let language: String?
    public let group: String
}

/// Catalog metadata only labels voices actually present in the model export.
public struct VoiceMetadata: Codable, Sendable {
    public let name: String
    public let language: String
    public let locale: String
    public let gender: String?
    public init(name: String, language: String, locale: String, gender: String?) {
        self.name = name; self.language = language; self.locale = locale; self.gender = gender
    }
}

public struct VoiceCatalog: Sendable {
    private let installed: [VoiceInfo]
    public init(names: [String], metadata: [VoiceMetadata] = []) {
        installed = Array(Set(names)).map { name in
            if let info = metadata.first(where: { $0.name == name }) {
                let locales = ["en-us": "English (US)", "en-gb": "English (UK)",
                               "es-es": "Español (España)", "es-mx": "Español (México)"]
                let label = locales[info.locale.lowercased()] ?? info.locale
                let group = info.gender.map { $0.capitalized + " · " + label }
                    ?? (info.locale == "characters" ? "Character voices" : "Other · " + label)
                return VoiceInfo(name: name, language: info.language, group: group)
            }
            let known = Self.groups.first { $0.2.contains(name) }
            return VoiceInfo(name: name, language: known?.0, group: known?.1 ?? "Other bundled voices")
        }.sorted {
            if ($0.language == nil) != ($1.language == nil) { return $0.language != nil }
            if $0.group != $1.group { return $0.group < $1.group }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
    public func voices(for language: String) -> [VoiceInfo] {
        installed.filter { $0.language == language || $0.language == nil }
    }
    public func preferredVoice(for language: String) -> String? {
        let choices = voices(for: language)
        let preferred = language == "es" ? "Noa" : "Zoey"
        return choices.first(where: { $0.name == preferred })?.name ?? choices.first?.name
    }
    private static let groups: [(String, String, [String])] = [
        ("en", "Female · English (US)", ["Zoey", "Juniper", "Everly", "Harper", "Hadley", "Delia"]),
        ("en", "Male · English (US)", ["Easton", "Micah", "Trevor", "Russell", "Preston", "Miles"]),
        ("en", "Female · English (UK)", ["Maeve", "Freya", "Pippa", "Elodie-Rose", "Imogen", "Lottie", "Bryony"]),
        ("en", "Male · English (UK)", ["Alfie", "Hugh", "Edwin", "Spencer", "Toby", "Teddy"]),
        ("es", "Female · Español (España)", ["Noa", "Lucía-Sol", "Candela", "Celia", "Alba", "Alicia", "Nerea"]),
        ("es", "Male · Español (España)", ["Marcos", "Borja", "Iker", "Nuno", "Izan", "Guillermo"]),
        ("es", "Female · Español (México)", ["Rebeca", "Regina", "Danae", "Azucena", "Jimena", "Ximena"]),
        ("es", "Male · Español (México)", ["Lalo", "Aldo", "Yael", "Ulises", "Leonel", "Nico"])
    ]
}
