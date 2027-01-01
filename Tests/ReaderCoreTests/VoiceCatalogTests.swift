import Testing
import Foundation
@testable import ReaderCore

@Test func voiceCatalogFiltersKnownLanguagesWithoutInventingUnknownMetadata() {
    let catalog = VoiceCatalog(names: ["Zoey", "Noa", "Rebeca", "custom-voice"])
    #expect(catalog.voices(for: "en").map(\.name) == ["Zoey", "custom-voice"])
    #expect(catalog.voices(for: "es").map(\.name) == ["Noa", "Rebeca", "custom-voice"])
    #expect(catalog.voices(for: "es").last?.group == "Other bundled voices")
    #expect(catalog.preferredVoice(for: "en") == "Zoey")
    #expect(catalog.preferredVoice(for: "es") == "Noa")
}

@Test func defaultsOnlyChooseInstalledVoices() {
    let catalog = VoiceCatalog(names: ["Regina", "Easton"])
    #expect(catalog.preferredVoice(for: "en") == "Easton")
    #expect(catalog.preferredVoice(for: "es") == "Regina")
    #expect(VoiceCatalog(names: []).preferredVoice(for: "es") == nil)
}

@Test func genderFiltersWithinLanguageAndKeepsUnlabeledVoicesInAll() {
    let metadata = [VoiceMetadata(name: "New voice", language: "es", locale: "es-mx", gender: "male")]
    let catalog = VoiceCatalog(names: ["Zoey", "Easton", "Noa", "New voice", "custom"], metadata: metadata)
    #expect(catalog.voices(for: "en", gender: .male).map(\.name) == ["Easton"])
    #expect(catalog.voices(for: "es", gender: .male).map(\.name) == ["New voice"])
    #expect(catalog.preferredVoice(for: "es", gender: .male) == "New voice")
    #expect(catalog.preferredVoice(for: "es", gender: .female) == "Noa")
    #expect(catalog.voices(for: "es").contains(where: { $0.name == "custom" }))
}

@Test func bundledMetadataKeepsNewVoicesInTheirActualLanguage() throws {
    let metadata = [VoiceMetadata(name: "New voice", language: "en", locale: "en-us", gender: "female")]
    let catalog = VoiceCatalog(names: ["New voice"], metadata: metadata)
    #expect(catalog.voices(for: "es").isEmpty)
    #expect(catalog.voices(for: "en").first?.group == "Female · English (US)")
}

@Test func characterVoicesWithNoGenderDecodeAndKeepEnglishLanguage() throws {
    let data = Data(#"[{"name":"Captain Silas Blackwater","language":"en","locale":"characters","gender":null}]"#.utf8)
    let metadata = try JSONDecoder().decode([VoiceMetadata].self, from: data)
    let catalog = VoiceCatalog(names: ["Captain Silas Blackwater"], metadata: metadata)
    #expect(catalog.voices(for: "en").first?.group == "Character voices")
    #expect(catalog.voices(for: "es").isEmpty)
}
