import AVFoundation
import Foundation
import MediaPlayer
import Observation
import PhononTTS
import ReaderCore

struct ReaderError: LocalizedError {
    let message: String
    var errorDescription: String? { message }
}

@MainActor @Observable final class ReaderModel {
    enum LoadState: Equatable { case idle, loading, ready, failed }
    var text = ""
    var cursorUTF16 = 0
    var language = "en"
    var selectedVoice = ""
    var sample = ""
    var documentName = "Phonon Reader"
    var loadState = LoadState.idle
    var loadMessage = "Preparing speech…"
    var loadError: String?
    var fileError: String?
    var passageCount = 0
    var catalog = VoiceCatalog(names: [])
    let playback = PlaybackController()
    @ObservationIgnored private var output: PhononOutput?
    @ObservationIgnored private var remoteTargets: [(MPRemoteCommand, Any)] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    var voices: [VoiceInfo] { catalog.voices(for: language) }
    var canSpeak: Bool { loadState == .ready && !selectedVoice.isEmpty }
    var defaultSample: String { Self.samples[language] ?? Self.samples["en"]! }
    var voiceGroups: [(String, [VoiceInfo])] {
        var groups: [(String, [VoiceInfo])] = []
        for voice in voices {
            if let index = groups.firstIndex(where: { $0.0 == voice.group }) { groups[index].1.append(voice) }
            else { groups.append((voice.group, [voice])) }
        }
        return groups
    }

    init() {
        playback.onChange = { [weak self] in self?.updateNowPlaying() }
        configureRemoteControls()
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            if type == AVAudioSession.InterruptionType.began.rawValue {
                Task { @MainActor [weak self] in self?.playback.pause() }
            }
        })
        observers.append(center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
                Task { @MainActor [weak self] in self?.playback.pause() }
            }
        })
    }

    func prepare() async {
        guard loadState != .loading, output == nil else { return }
        loadState = .loading
        loadError = nil
        do {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-forceMissingModels") {
                throw ReaderError(message: "The bundled speech model is unavailable.")
            }
            #endif
            guard let bundled = Bundle.main.url(forResource: "Models", withExtension: nil),
                  FileManager.default.fileExists(atPath: bundled.appending(path: "bundle.json").path) else {
                throw ReaderError(message: "The multilingual speech model has not been bundled. Complete model export, then rebuild the app.")
            }
            loadMessage = "Installing speech model…"
            let models = try await Task.detached(priority: .userInitiated) { try PhononModels.install(bundled: bundled) }.value
            loadMessage = Phonon.needsCompiling(models) ? "Preparing speech for this device. First launch takes longer…" : "Loading voices…"
            #if targetEnvironment(simulator)
            let tts = try await Phonon.load(models: models, language: .english, computeUnit: .cpu)
            #else
            let tts = try await Phonon.load(models: models, language: .english)
            #endif
            guard Set(tts.languages).isSuperset(of: ["en", "es"]) else {
                throw ReaderError(message: "This speech model must support both English and Spanish.")
            }
            let metadataURL = Bundle.main.url(forResource: "VoiceCatalog", withExtension: "json")
            let metadata = try metadataURL.map { try JSONDecoder().decode([VoiceMetadata].self, from: Data(contentsOf: $0)) } ?? []
            catalog = VoiceCatalog(names: tts.voices, metadata: metadata)
            selectedVoice = catalog.preferredVoice(for: language) ?? ""
            guard !selectedVoice.isEmpty else { throw ReaderError(message: "The speech model contains no usable voices.") }
            let speech = try PhononOutput(tts: tts)
            output = speech
            playback.output = speech
            loadState = .ready
            loadMessage = "On-device speech ready"
        } catch {
            loadError = error.localizedDescription
            loadState = .failed
            loadMessage = "Speech unavailable"
        }
    }

    func replaceText(_ value: String, name: String? = nil) {
        playback.stop()
        text = value
        if let name { documentName = name; cursorUTF16 = 0 }
        passageCount = TextPipeline.passages(value).count
    }

    func selectLanguage(_ value: String) {
        guard value != language else { return }
        playback.stop()
        language = value
        selectedVoice = catalog.preferredVoice(for: value) ?? ""
    }

    func selectVoice(_ name: String) {
        guard name != selectedVoice else { return }
        playback.stop()
        selectedVoice = name
    }

    func togglePlayback() {
        if playback.phase == .paused { playback.resume() }
        else if playback.phase == .playing { playback.pause() }
        else { read(fromStart: false) }
    }

    func read(fromStart: Bool) {
        guard canSpeak else { return }
        let passages = TextPipeline.passages(text, cursorUTF16: fromStart ? 0 : cursorUTF16)
        playback.start(passages, language: language, voice: selectedVoice)
    }

    func preview(voice: String? = nil) {
        guard canSpeak else { return }
        let name = voice ?? selectedVoice
        let cleaned = TextPipeline.clean(sample)
        let passages = TextPipeline.passages(cleaned.isEmpty ? defaultSample : String(sample.prefix(500)))
        playback.start(passages, language: language, voice: name, preview: true)
    }

    func importFile(_ url: URL) async {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        do {
            let document = try await Task.detached(priority: .userInitiated) {
                try TextDocument.read(url)
            }.value
            replaceText(document.text, name: document.title)
        } catch { fileError = error.localizedDescription }
    }

    private func configureRemoteControls() {
        let center = MPRemoteCommandCenter.shared()
        remoteTargets.append((center.playCommand, center.playCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.playback.phase == .paused { self.playback.resume() }
                else if !self.playback.isActive { self.read(fromStart: false) }
            }
            return .success
        }))
        remoteTargets.append((center.pauseCommand, center.pauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.playback.pause() }
            return .success
        }))
        remoteTargets.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayback() }
            return .success
        }))
        remoteTargets.append((center.stopCommand, center.stopCommand.addTarget { [weak self] _ in
            Task { @MainActor [weak self] in self?.playback.stop() }
            return .success
        }))
        center.changePlaybackPositionCommand.isEnabled = false
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        updateNowPlaying()
    }

    private func updateNowPlaying() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = playback.phase == .paused
        center.pauseCommand.isEnabled = playback.phase == .playing
        center.togglePlayPauseCommand.isEnabled = [.playing, .paused].contains(playback.phase)
        center.stopCommand.isEnabled = playback.isActive
        guard playback.isActive else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: playback.isPreview ? "Voice preview" : documentName,
            MPMediaItemPropertyArtist: "Phonon Reader",
            MPNowPlayingInfoPropertyPlaybackRate: playback.phase == .playing ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
    }

    private static let samples = [
        "en": "The night train left the station a few minutes late. Through the window, the lights of the city slowly faded into the dark, and for the first time in weeks she felt calm. \"Wherever this goes,\" she said quietly, \"it has to be better than where we have been.\"",
        "es": "El tren de la noche salió de la estación con unos minutos de retraso. A través de la ventana, las luces de la ciudad se fueron apagando poco a poco, y por primera vez en semanas ella sintió calma. \"Adonde sea que vaya\", dijo en voz baja, \"tiene que ser mejor que de donde venimos.\""
    ]
}
