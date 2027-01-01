import Foundation

public enum VoiceGender: String, Hashable, Sendable {
    case female, male, unspecified
}

public struct VoiceInfo: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let language: String?
    public let gender: VoiceGender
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
                let gender = info.gender.flatMap { VoiceGender(rawValue: $0.lowercased()) } ?? .unspecified
                return VoiceInfo(name: name, language: info.language, gender: gender, group: group)
            }
            let known = Self.groups.first { $0.names.contains(name) }
            return VoiceInfo(name: name, language: known?.language, gender: known?.gender ?? .unspecified,
                             group: known.map { $0.gender.rawValue.capitalized + " · " + $0.locale } ?? "Other bundled voices")
        }.sorted {
            if ($0.language == nil) != ($1.language == nil) { return $0.language != nil }
            if $0.group != $1.group { return $0.group < $1.group }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
    public func voices(for language: String, gender: VoiceGender? = nil) -> [VoiceInfo] {
        installed.filter { voice in
            (voice.language == language || voice.language == nil) && (gender == nil || voice.gender == gender)
        }
    }
    public func preferredVoice(for language: String, gender: VoiceGender? = nil) -> String? {
        let choices = voices(for: language, gender: gender)
        let preferred = language == "es" ? "Noa" : "Zoey"
        return choices.first(where: { $0.name == preferred })?.name ?? choices.first?.name
    }
    private static let groups: [(language: String, gender: VoiceGender, locale: String, names: [String])] = [
        ("en", .female, "English (US)", ["Zoey", "Juniper", "Everly", "Harper", "Hadley", "Delia"]),
        ("en", .male, "English (US)", ["Easton", "Micah", "Trevor", "Russell", "Preston", "Miles"]),
        ("en", .female, "English (UK)", ["Maeve", "Freya", "Pippa", "Elodie-Rose", "Imogen", "Lottie", "Bryony"]),
        ("en", .male, "English (UK)", ["Alfie", "Hugh", "Edwin", "Spencer", "Toby", "Teddy"]),
        ("es", .female, "Español (España)", ["Noa", "Lucía-Sol", "Candela", "Celia", "Alba", "Alicia", "Nerea"]),
        ("es", .male, "Español (España)", ["Marcos", "Borja", "Iker", "Nuno", "Izan", "Guillermo"]),
        ("es", .female, "Español (México)", ["Rebeca", "Regina", "Danae", "Azucena", "Jimena", "Ximena"]),
        ("es", .male, "Español (México)", ["Lalo", "Aldo", "Yael", "Ulises", "Leonel", "Nico"])
    ]
}
