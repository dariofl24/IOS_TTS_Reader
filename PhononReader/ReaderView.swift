import ReaderCore
import SwiftUI
import UniformTypeIdentifiers

struct ReaderView: View {
    @Bindable var model: ReaderModel
    @Environment(\.dynamicTypeSize) private var dynamicType
    @State private var importing = false
    @State private var settings = false
    @State private var pasteTarget = StoryEditor.PasteTarget()

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: 12) {
                        if model.loadState != .ready { modelBanner }
                        voiceSummary
                        editor
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                    .frame(minHeight: geometry.size.height, alignment: .top)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .background(ReaderTheme.background)
            .navigationTitle("My TTS Reader")
            .navigationBarTitleDisplayMode(.inline)
            .safeAreaInset(edge: .bottom, spacing: 0) { playerBar }
            .sheet(isPresented: $settings) { voiceSettings }
            .fileImporter(isPresented: $importing,
                          allowedContentTypes: [.plainText, .text, UTType(filenameExtension: "md") ?? .plainText,
                                                UTType(filenameExtension: "markdown") ?? .plainText]) { result in
                switch result {
                case .success(let url): Task { await model.importFile(url) }
                case .failure(let error): model.fileError = error.localizedDescription
                }
            }
            .dropDestination(for: URL.self) { urls, _ in
                guard !model.isOptimizing, let url = urls.first else { return false }
                Task { await model.importFile(url) }
                return true
            }
            .modifier(ReaderMenu(model: model, importing: $importing, settings: $settings))
            .modifier(OptimizationFeedback(model: model))
            .alert("Unable to open file", isPresented: Binding(get: { model.fileError != nil }, set: { if !$0 { model.fileError = nil } })) {
                Button("OK", role: .cancel) { model.fileError = nil }
            } message: { Text(model.fileError ?? "") }
        }
    }

    private var voiceSummary: some View {
        Button {
            dismissKeyboard()
            settings = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "waveform")
                Text(voiceDescription).foregroundStyle(.primary)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down").font(.caption).foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(minHeight: 44)
            .background(ReaderTheme.card, in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Voice settings, \(voiceDescription)")
        .accessibilityIdentifier("voiceSummary")
        .disabled(model.isOptimizing)
    }

    private var voiceDescription: String {
        let language = model.language == "es" ? "Español" : "English"
        return model.selectedVoice.isEmpty ? language : "\(language) · \(model.selectedVoice)"
    }

    private var modelBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if model.loadState == .loading { ProgressView().controlSize(.small) }
                else { Image(systemName: model.loadState == .ready ? "checkmark.shield" : "exclamationmark.triangle") }
                Text(model.loadMessage).font(.footnote).accessibilityIdentifier("modelStatus")
                Spacer(minLength: 0)
                if model.loadState == .failed {
                    Button("Retry") { Task { await model.prepare() } }.accessibilityIdentifier("retryModels")
                }
            }
            if let error = model.loadError {
                Text(error).font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("modelError")
            }
        }
        .foregroundStyle(model.loadState == .failed ? Color.secondary : Color.accentColor)
        .padding(.horizontal, 20).padding(.vertical, 10)
        .background(ReaderTheme.card)
        .accessibilityElement(children: .contain)
    }

    private var editor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(model.documentName == "My TTS Reader" ? "Your text" : model.documentName).lineLimit(1).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if let notice = model.saveNotice { Text(notice).font(.caption).foregroundStyle(.secondary) }
                Text(model.passageCount == 0 ? "" : "\(model.passageCount) \(model.passageCount == 1 ? "passage" : "passages")")
                    .font(.caption).foregroundStyle(.secondary).accessibilityIdentifier("passageStats")
                PasteButton(payloadType: String.self) { strings in
                    guard !model.isOptimizing else { return }
                    pasteTarget.insert(strings.joined(separator: "\n"))
                }
                .labelStyle(.iconOnly)
                .controlSize(.small)
                .accessibilityLabel("Paste")
                .disabled(model.isOptimizing)
                .accessibilityIdentifier("pasteText")
            }
            if model.isOptimizing { OptimizationProgress(model: model) }
            ZStack(alignment: .topLeading) {
                StoryEditor(model: model, pasteTarget: pasteTarget).disabled(model.isOptimizing)
                if model.text.isEmpty {
                    Text("Paste your story here, or open a text or Markdown file.")
                        .foregroundStyle(.tertiary).padding(.horizontal, 21).padding(.top, 20)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background(ReaderTheme.card, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(ReaderTheme.border))
            .frame(minHeight: 180, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var voiceSettings: some View {
        NavigationStack {
            Form {
                Picker("Language", selection: Binding(get: { model.language }, set: model.selectLanguage)) {
                    Text("English").tag("en")
                    Text("Español").tag("es")
                }.pickerStyle(.menu).accessibilityIdentifier("languagePicker")
                HStack {
                    Text("Voice gender").accessibilityHidden(true)
                    Spacer()
                    Text(model.gender == .male ? "Male" : "Female")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Toggle("Voice gender", isOn: Binding(
                        get: { model.gender == .male },
                        set: { model.selectGender($0 ? .male : .female) }
                    ))
                    .labelsHidden()
                    .toggleStyle(.switch)
                    .disabled(!model.availableGenders.isSuperset(of: [.female, .male]))
                    .accessibilityValue(model.gender == .male ? "Male" : "Female")
                    .accessibilityIdentifier("genderSwitch")
                }
                Picker("Voice", selection: Binding(get: { model.selectedVoice }, set: model.selectVoice)) {
                    if model.voices.isEmpty { Text("Unavailable").tag("") }
                    ForEach(model.voiceGroups, id: \.0) { group in
                        Section(group.0) {
                            ForEach(group.1) { voice in Text(voice.name).tag(voice.name) }
                        }
                    }
                }.pickerStyle(.menu).disabled(!model.canSpeak).accessibilityIdentifier("voicePicker")
                PreviewVoiceButton(model: model)
            }
            .navigationTitle("Voice Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { settings = false } }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var playerBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            ProgressView(value: model.playback.progress).accessibilityLabel("Reading progress")
            if dynamicType.isAccessibilitySize {
                VStack(spacing: 8) {
                    playButton.frame(maxWidth: .infinity)
                    HStack { stopButton; Spacer(); fromStartButton }
                }.controlSize(.large)
            } else {
                HStack(spacing: 12) { playButton; stopButton; Spacer(minLength: 0); fromStartButton }
                    .controlSize(.large)
            }
            Text(model.playback.status)
                .font(.caption).foregroundStyle(.secondary).lineLimit(2).accessibilityIdentifier("playbackStatus")
                .accessibilityAddTraits(.updatesFrequently)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .background(ReaderTheme.card)
        .overlay(alignment: .top) { Rectangle().fill(ReaderTheme.border).frame(height: 1) }
    }

    private var playButton: some View {
        Button {
            dismissKeyboard()
            if model.playback.isPreview { model.read(fromStart: false) }
            else { model.togglePlayback() }
        } label: {
            Label(playLabel, systemImage: model.playback.phase == .playing && !model.playback.isPreview ? "pause.fill" : "play.fill")
                .frame(minWidth: 76)
        }
        .buttonStyle(.borderedProminent).accessibilityIdentifier("playPause")
        .disabled(!model.canSpeak || model.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || model.playback.phase == .preparing)
    }

    private var stopButton: some View {
        Button { model.playback.stop() } label: { Label("Stop", systemImage: "stop.fill") }
            .buttonStyle(.bordered).disabled(!model.playback.isActive).accessibilityIdentifier("stopPlayback")
    }

    private var fromStartButton: some View {
        Button { dismissKeyboard(); model.read(fromStart: true) } label: { Label("From start", systemImage: "backward.end") }
            .labelStyle(.iconOnly).accessibilityLabel("Read from start")
            .disabled(!model.canSpeak || model.text.isEmpty).accessibilityIdentifier("fromStart")
    }

    private var playLabel: String {
        if model.playback.isPreview { return "Play" }
        switch model.playback.phase {
        case .playing: return "Pause"
        case .paused: return "Resume"
        default: return "Play"
        }
    }

    private func dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

enum ReaderTheme {
    static let background = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.086, green: 0.094, blue: 0.082, alpha: 1) : UIColor(red: 0.98, green: 0.973, blue: 0.961, alpha: 1) })
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let border = Color.primary.opacity(0.12)
}

struct VoiceComparisonView: View {
    @Bindable var model: ReaderModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Test paragraph") {
                    TextEditor(text: Binding(get: { model.sample }, set: { model.sample = String($0.prefix(500)) }))
                        .frame(minHeight: 120).accessibilityLabel("Voice comparison sample")
                        .accessibilityIdentifier("previewSample")
                    HStack {
                        Text("\(model.sample.count)/500")
                        Spacer()
                        if model.playback.isPreview && model.playback.isActive {
                            Button("Stop preview") { model.playback.stop() }
                        }
                    }.font(.caption).foregroundStyle(.secondary)
                    if model.sample.isEmpty { Text(model.defaultSample).font(.footnote).foregroundStyle(.secondary) }
                }
                if model.voices.isEmpty {
                    Section { Text("Voices will appear when the speech model is ready.").foregroundStyle(.secondary) }
                }
                ForEach(model.voiceGroups, id: \.0) { group in
                    Section(group.0) {
                        ForEach(group.1) { voice in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(voice.name)
                                    if voice.name == model.selectedVoice { Text("Selected").font(.caption).foregroundStyle(.secondary) }
                                }
                                Spacer()
                                Button { model.preview(voice: voice.name) } label: { Image(systemName: "play.circle.fill").font(.title2) }
                                    .buttonStyle(.borderless).accessibilityLabel("Preview \(voice.name)")
                                Button("Use") { model.selectVoice(voice.name) }
                                    .buttonStyle(.borderless).accessibilityLabel("Use \(voice.name)")
                            }
                        }
                    }
                }
                if model.playback.isPreview { Section { Text(model.playback.status).font(.footnote) } }
            }
            .navigationTitle("Compare voices")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }.accessibilityIdentifier("closeComparison")
            } }
            .onDisappear { if model.playback.isPreview { model.playback.stop() } }
        }
    }
}
