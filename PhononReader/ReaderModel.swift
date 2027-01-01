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
    let library: SavedTextStore
    var saved: SavedText?
    var libraryError: String?
    var saveNotice: String?
    enum Replacement { case document(String, String), saved(UUID) }
    var pendingReplacement: Replacement?
    var text = ""
    var isOptimizing = false { didSet { updateRemoteCommands() } }
    var optimizationProgress = ""
    var optimizationError: String?
    var optimizationReport: String?
    var originalText: String?
    var isPreparedText = false
    @ObservationIgnored private var optimizationTask: Task<Void, Never>?
    @ObservationIgnored private var optimizationID = UUID()
    @ObservationIgnored private let optimizer: any TextOptimizing
    @ObservationIgnored private let legacyDraftStore: OptimizationHandoffStore
    var cursorUTF16 = 0
    var language = "en"
    private(set) var gender: VoiceGender = .female
    var selectedVoice = "" { didSet { updateRemoteCommands() } }
    var sample = ""
    var documentName = "My TTS Reader"
    var loadState = LoadState.idle { didSet { updateRemoteCommands() } }
    var loadMessage = "Preparing speech…"
    var loadError: String?
    var fileError: String?
    var passageCount = 0 { didSet { updateRemoteCommands() } }
    var catalog = VoiceCatalog(names: [])
    let playback = PlaybackController()
    @ObservationIgnored private var output: PhononOutput?
    @ObservationIgnored private var remoteTargets: [(MPRemoteCommand, Any)] = []
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    var voices: [VoiceInfo] {
        catalog.voices(for: language).filter { $0.gender == gender || $0.gender == .unspecified }
    }
    var availableGenders: Set<VoiceGender> { Set(catalog.voices(for: language).map(\.gender)) }
    var canSpeak: Bool { loadState == .ready && !selectedVoice.isEmpty && !isOptimizing }
    var defaultSample: String { Self.samples[language] ?? Self.samples["en"]! }
    var voiceGroups: [(String, [VoiceInfo])] {
        var groups: [(String, [VoiceInfo])] = []
        for voice in voices {
            if let index = groups.firstIndex(where: { $0.0 == voice.group }) { groups[index].1.append(voice) }
            else { groups.append((voice.group, [voice])) }
        }
        return groups
    }

    init(optimizer: (any TextOptimizing)? = nil, legacyDraftDirectory: URL? = nil) {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-testOptimizer") || arguments.contains("-testLocalOptimizer") || arguments.contains("-testOptimizerInvalidResponse") {
            let invalidResponse = arguments.contains("-testOptimizerInvalidResponse")
            self.optimizer = optimizer ?? PreviewTextOptimizer(unavailable: !arguments.contains("-testOptimizer") && !invalidResponse, invalidResponse: invalidResponse)
        } else { self.optimizer = optimizer ?? AppleTextOptimizer() }
        #else
        self.optimizer = optimizer ?? AppleTextOptimizer()
        #endif
        var storageRoot = URL.applicationSupportDirectory
        #if DEBUG
        if let index = arguments.firstIndex(of: "-testLibrary"), arguments.indices.contains(index + 1),
           let id = UUID(uuidString: arguments[index + 1]) {
            storageRoot = URL.temporaryDirectory.appendingPathComponent(id.uuidString)
        }
        #endif
        library = SavedTextStore(directory: storageRoot.appendingPathComponent("SavedTexts"))
        let directory = legacyDraftDirectory ?? storageRoot.appendingPathComponent("OptimizationHandoff")
        legacyDraftStore = OptimizationHandoffStore(directory: directory)
        do {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-resetReaderDraft") { try legacyDraftStore.clear() }
            #endif
            try legacyDraftStore.cleanOldAttachments()
            if let pending = try legacyDraftStore.load() {
                // Recover text from the removed external workflow without
                // restoring its sharing/pasting controls.
                text = pending.source
                originalText = pending.original == pending.source ? nil : pending.original
                documentName = pending.documentName
                passageCount = TextPipeline.passages(text, prepared: isPreparedText).count
            }
        } catch { optimizationError = "Unable to restore saved text: \(error.localizedDescription)" }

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
            selectPreferredVoice()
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

    var hasChanges: Bool {
        guard let saved else { return !text.isEmpty }
        return saved.text != text || saved.original != originalText || saved.prepared != isPreparedText
            || saved.language != language || saved.report != optimizationReport
    }

    var canSave: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    func replaceText(_ value: String) {
        guard !isOptimizing else { return }
        playback.stop()
        saveNotice = nil
        text = value
        isPreparedText = false
        optimizationReport = nil
        passageCount = TextPipeline.passages(value).count
    }

    @discardableResult
    func saveText(as title: String? = nil, folderID: UUID? = nil) -> Bool {
        guard canSave else { return false }
        var item: SavedText
        if let title {
            let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return false }
            item = SavedText(title: name, text: text, language: language)
            item.folderID = folderID
        } else if let saved { item = saved }
        else { return false }
        item.text = text
        item.original = originalText
        item.report = optimizationReport
        item.prepared = isPreparedText
        item.language = language
        item.modified = Date()
        do {
            try library.save(item)
            saved = item
            documentName = item.title
            saveNotice = "Saved"
            do { try legacyDraftStore.clear() }
            catch { libraryError = "Saved, but unable to clear the previous draft: \(error.localizedDescription)" }
            return true
        } catch {
            libraryError = "Unable to save text: \(error.localizedDescription)"
            return false
        }
    }

    func requestReplacement(_ replacement: Replacement) {
        guard !isOptimizing else { return }
        pendingReplacement = replacement
        if !hasChanges { finishReplacement() }
    }

    func finishReplacement() {
        guard let replacement = pendingReplacement, !isOptimizing else { return }
        pendingReplacement = nil
        do {
            let item: SavedText?
            let value: String
            let title: String
            switch replacement {
            case let .document(content, name):
                item = nil
                value = content
                title = name
            case let .saved(id):
                let entry = try library.load(id)
                item = entry
                value = entry.text
                title = entry.title
            }
            try legacyDraftStore.clear()
            playback.stop()
            saved = item
            saveNotice = nil
            documentName = title
            cursorUTF16 = 0
            text = value
            originalText = item?.original
            optimizationReport = item?.report
            isPreparedText = item?.prepared ?? false
            if let item { selectLanguage(item.language) }
            passageCount = TextPipeline.passages(text, prepared: isPreparedText).count
        } catch { libraryError = "Unable to replace text: \(error.localizedDescription)" }
    }

    func selectLanguage(_ value: String) {
        guard value != language else { return }
        playback.stop()
        saveNotice = nil
        language = value
        selectPreferredVoice()
    }

    private func selectPreferredVoice() {
        let otherGender: VoiceGender = gender == .female ? .male : .female
        if !availableGenders.contains(gender), availableGenders.contains(otherGender) {
            gender = otherGender
        }
        selectedVoice = preferredVoice
    }

    private var preferredVoice: String {
        catalog.preferredVoice(for: language, gender: gender) ?? voices.first?.name ?? ""
    }

    func selectGender(_ value: VoiceGender) {
        guard value != gender, availableGenders.contains(value) else { return }
        gender = value
        if !voices.contains(where: { $0.name == selectedVoice }) {
            selectVoice(preferredVoice)
        }
    }

    func selectVoice(_ name: String) {
        guard name != selectedVoice else { return }
        playback.stop()
        selectedVoice = name
    }

    func togglePlayback() {
        guard !isOptimizing else { return }
        if playback.isActive { playback.togglePlayPause() }
        else { read(fromStart: false) }
    }

    func read(fromStart: Bool) {
        guard canSpeak else { return }
        let passages = TextPipeline.passages(text, cursorUTF16: fromStart ? 0 : cursorUTF16, prepared: isPreparedText)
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
            requestReplacement(.document(document.text, document.title))
        } catch { fileError = error.localizedDescription }
    }

    private func loadOptimizationPrompt() throws -> OptimizationPrompt {
        guard let url = Bundle.main.url(forResource: "tts_enhance", withExtension: "md") else {
            throw OptimizationError.invalidPrompt
        }
        return try OptimizationPrompt(template: String(contentsOf: url, encoding: .utf8))
    }

    func optimizeText() {
        guard !isOptimizing, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        playback.stop()
        isOptimizing = true
        optimizationProgress = "Checking Apple Intelligence…"
        optimizationError = nil
        let source = text
        let sourceLanguage = language
        let id = UUID()
        optimizationID = id
        optimizationTask = Task { [weak self] in
            guard let self else { return }
            defer {
                if self.optimizationID == id { self.isOptimizing = false; self.optimizationTask = nil }
            }
            do {
                if await self.optimizer.unavailableReason() != nil {
                    try Task.checkCancellation()
                    guard self.optimizationID == id else { return }
                    self.optimizationProgress = "Optimizing text locally…"
                    let result = try await LocalScriptTextOptimizer().optimize(text: source, language: sourceLanguage)
                    try Task.checkCancellation()
                    guard self.optimizationID == id else { return }
                    try self.applyOptimization(result, original: self.originalText ?? source)
                    return
                }
                let result: OptimizationResult
                do {
                    let prompt = try self.loadOptimizationPrompt()
                    result = try await self.optimizer.optimize(text: source, prompt: prompt) { [weak self] done, total in
                        await self?.setOptimizationProgress(done, total: total, id: id)
                    }
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    try Task.checkCancellation()
                    guard self.optimizationID == id else { return }
                    self.optimizationProgress = "Using local text preparation…"
                    // Restart from the entire original source, never a partial
                    // model response or a partially optimized set of sections.
                    let local = try await LocalScriptTextOptimizer().optimize(text: source, language: sourceLanguage)
                    result = OptimizationResult(text: local.text, report: "Apple Intelligence could not complete optimization. Local text preparation was used instead.\n\n" + (local.report ?? ""))
                }
                try Task.checkCancellation()
                guard self.optimizationID == id else { return }
                try self.applyOptimization(result, original: self.originalText ?? source)
            } catch is CancellationError {
                // The source is left untouched.
            } catch {
                guard self.optimizationID == id else { return }
                self.optimizationError = error.localizedDescription
            }
        }
    }

    private func setOptimizationProgress(_ done: Int, total: Int, id: UUID) {
        guard optimizationID == id else { return }
        optimizationProgress = "Optimizing section \(min(done + 1, total)) of \(total)…"
    }

    func cancelOptimization() {
        optimizationID = UUID()
        optimizationTask?.cancel()
        optimizationTask = nil
        isOptimizing = false
    }

    private func applyOptimization(_ result: OptimizationResult, original: String) throws {
        // Clear the legacy saved draft only after a replacement is ready.
        try legacyDraftStore.clear()
        playback.stop()
        // The editor is locked during optimization. Only update a saved
        // snapshot of this input, including one saved while work was running.
        let updateSaved = saved != nil && !hasChanges
        saveNotice = nil
        originalText = original
        text = result.text
        isPreparedText = true
        optimizationReport = result.report
        cursorUTF16 = 0
        passageCount = TextPipeline.passages(text, prepared: isPreparedText).count
        if updateSaved { saveText() }
    }

    func restoreOriginal() {
        guard !isOptimizing, let originalText else { return }
        do { try legacyDraftStore.clear() }
        catch { optimizationError = error.localizedDescription; return }
        playback.stop()
        saveNotice = nil
        text = originalText
        isPreparedText = false
        self.originalText = nil
        optimizationReport = nil
        cursorUTF16 = 0
        passageCount = TextPipeline.passages(text, prepared: isPreparedText).count
    }

    private func configureRemoteControls() {
        let center = MPRemoteCommandCenter.shared()
        remoteTargets.append((center.playCommand, center.playCommand.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, !self.isOptimizing else { return }
                if self.playback.phase == .paused { self.playback.resume() }
                else if !self.playback.isActive { self.read(fromStart: false) }
            }
            return .success
        }))
        remoteTargets.append((center.pauseCommand, center.pauseCommand.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in self?.playback.pause() }
            return .success
        }))
        remoteTargets.append((center.togglePlayPauseCommand, center.togglePlayPauseCommand.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in self?.togglePlayback() }
            return .success
        }))
        remoteTargets.append((center.stopCommand, center.stopCommand.addTarget { @Sendable [weak self] _ in
            Task { @MainActor [weak self] in self?.playback.stop() }
            return .success
        }))
        center.changePlaybackPositionCommand.isEnabled = false
        center.nextTrackCommand.isEnabled = false
        center.previousTrackCommand.isEnabled = false
        updateNowPlaying()
    }

    private func updateRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        let canStart = !playback.isActive && canSpeak && passageCount > 0
        center.playCommand.isEnabled = playback.canResume || canStart
        center.pauseCommand.isEnabled = playback.canPause
        center.togglePlayPauseCommand.isEnabled = playback.isActive || canStart
        center.stopCommand.isEnabled = playback.isActive
    }

    private func updateNowPlaying() {
        updateRemoteCommands()
        guard playback.isActive else {
            MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
            return
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: playback.isPreview ? "Voice preview" : documentName,
            MPMediaItemPropertyArtist: "My TTS Reader",
            MPNowPlayingInfoPropertyPlaybackRate: playback.canPause ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue
        ]
    }

    private static let samples = [
        "en": "The night train left the station a few minutes late. Through the window, the lights of the city slowly faded into the dark, and for the first time in weeks she felt calm. \"Wherever this goes,\" she said quietly, \"it has to be better than where we have been.\"",
        "es": "El tren de la noche salió de la estación con unos minutos de retraso. A través de la ventana, las luces de la ciudad se fueron apagando poco a poco, y por primera vez en semanas ella sintió calma. \"Adonde sea que vaya\", dijo en voz baja, \"tiene que ser mejor que de donde venimos.\""
    ]
}
