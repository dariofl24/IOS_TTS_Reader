import SwiftUI
import ReaderCore

struct PreviewVoiceButton: View {
    let model: ReaderModel

    var body: some View {
        let active = model.playback.isPreview && model.playback.isActive
        Button(active ? "Stop Preview" : "Preview Voice", systemImage: active ? "stop.fill" : "play.circle") {
            if active { model.playback.stop() }
            else { model.preview() }
        }.disabled(!model.canSpeak).accessibilityIdentifier("previewVoice")
    }
}

struct ReaderMenu: ViewModifier {
    @Bindable var model: ReaderModel
    @Binding var importing: Bool
    @Binding var settings: Bool
    @State private var comparing = false
    @State private var showingReport = false
    @State private var browsing = false
    @State private var selection: UUID?
    @State private var naming = false
    @State private var title = ""
    @State private var confirming = false

    private func save(copy: Bool = false) {
        if !copy, model.saved != nil {
            if model.saveText() { model.finishReplacement() }
            else { model.pendingReplacement = nil }
        } else {
            title = model.documentName == "My TTS Reader" ? "" : model.documentName + (copy ? " copy" : "")
            naming = true
        }
    }

    func body(content: Content) -> some View {
        content.toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Section("Documents") {
                        Button("Library", systemImage: "books.vertical") { browsing = true }
                            .disabled(model.isOptimizing)
                        Button("Open File", systemImage: "folder") { importing = true }
                            .accessibilityIdentifier("openFile").disabled(model.isOptimizing)
                        Button("Save", systemImage: "square.and.arrow.down") { save() }
                            .disabled(!model.canSave)
                        Button("Save As…", systemImage: "doc.on.doc") { save(copy: true) }
                            .disabled(!model.canSave)
                    }
                    Section("Voices") {
                        Button("Voice Settings", systemImage: "waveform") { settings = true }
                        PreviewVoiceButton(model: model)
                        Button("Compare Voices", systemImage: "person.2") { comparing = true }
                            .accessibilityIdentifier("compareVoices")
                    }.disabled(model.isOptimizing)
                    Section("Text Optimization") {
                        OptimizationMenu(model: model, showingReport: $showingReport)
                    }
                    Section {
                        Button("Clear Text", systemImage: "trash", role: .destructive) {
                            model.requestReplacement(.document("", "My TTS Reader"))
                        }
                        .accessibilityIdentifier("clearText")
                        .disabled(model.text.isEmpty || model.isOptimizing)
                    }
                } label: { Label("Menu", systemImage: "line.3.horizontal") }
                .accessibilityIdentifier("readerMenu")
            }
        }
        .sheet(isPresented: $comparing) { VoiceComparisonView(model: model) }
        .sheet(isPresented: $showingReport) {
            NavigationStack {
                ScrollView { Text(model.optimizationReport ?? "").textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }
                    .navigationTitle("Optimization Report")
                    .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showingReport = false } } }
            }
        }
        .sheet(isPresented: $browsing, onDismiss: {
            if let selection { model.requestReplacement(.saved(selection)) }
            selection = nil
        }) {
            LibraryView(model: model, selection: $selection)
        }
        .onChange(of: model.pendingReplacement != nil) { _, pending in confirming = pending }
        .alert("Save changes?", isPresented: $confirming) {
            if model.canSave { Button("Save") { save() } }
            Button("Discard", role: .destructive) { model.finishReplacement() }
            Button("Cancel", role: .cancel) { model.pendingReplacement = nil }
        } message: { Text("Unsaved changes will be lost if you discard them.") }
        .alert("Save Text", isPresented: $naming) {
            TextField("Title", text: $title)
            Button("Save") {
                if model.saveText(as: title) { model.finishReplacement() }
                else { model.pendingReplacement = nil }
            }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { model.pendingReplacement = nil }
        }
        .alert("Library", isPresented: Binding(get: { model.libraryError != nil }, set: { if !$0 { model.libraryError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.libraryError ?? "") }
    }
}

private struct LibraryView: View {
    @Bindable var model: ReaderModel
    @Binding var selection: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var entries = [SavedTextStore.Summary]()
    @State private var loading = true
    @State private var error: String?
    @State private var renaming: UUID?
    @State private var title = ""
    @State private var deleting: UUID?

    var body: some View {
        NavigationStack {
            List {
                if let error { Text(error).foregroundStyle(.red) }
                ForEach(entries) { entry in
                    HStack {
                        Button {
                            selection = entry.id
                            dismiss()
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.headline)
                                Text(entry.preview).lineLimit(2).foregroundStyle(.secondary)
                                Text(entry.modified, format: .dateTime.month().day().year().hour().minute())
                                    .font(.caption).foregroundStyle(.secondary)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityLabel(entry.title)
                        Menu {
                            Button("Rename", systemImage: "pencil") {
                                title = entry.title
                                renaming = entry.id
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry.id }
                        } label: { Label("Actions for \(entry.title)", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
                    }
                }
            }
            .overlay {
                if loading { ProgressView() }
                else if entries.isEmpty && error == nil {
                    ContentUnavailableView("No Saved Texts", systemImage: "books.vertical",
                                           description: Text("Choose Save in the reader menu to add a text."))
                }
            }
            .navigationTitle("Library")
            .toolbar { Button("Done") { dismiss() } }
            .task {
                let store = model.library
                defer { loading = false }
                do {
                    let result = try await Task.detached { try store.list() }.value
                    entries = result.items
                    if result.unreadable > 0 { error = "Some saved texts could not be read." }
                } catch { self.error = error.localizedDescription }
            }
            .alert("Rename Text", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } }), presenting: renaming) { id in
                TextField("Title", text: $title)
                Button("Rename") { rename(id) }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
            .alert("Delete saved text?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { id in
                Button("Delete", role: .destructive) { delete(id) }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("This permanently removes the library copy.") }
        }
    }

    private func rename(_ id: UUID) {
        do {
            var item = try model.library.load(id)
            item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
            item.modified = Date()
            try model.library.save(item)
            if model.saved?.id == id {
                model.saved = item
                model.documentName = item.title
            }
            entries = try model.library.list().items
        } catch { self.error = error.localizedDescription }
    }

    private func delete(_ id: UUID) {
        do {
            try model.library.delete(id)
            entries.removeAll { $0.id == id }
            if model.saved?.id == id {
                model.saved = nil
                model.saveNotice = nil
                model.documentName = "My TTS Reader"
            }
        } catch { self.error = error.localizedDescription }
    }
}
