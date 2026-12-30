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
    @State private var folderID: UUID?
    @State private var didSave = false
    @State private var title = ""
    @State private var confirming = false

    private func save(copy: Bool = false) {
        if !copy, model.saved != nil {
            if model.saveText() { model.finishReplacement() }
            else { model.pendingReplacement = nil }
        } else {
            title = model.documentName == "My TTS Reader" ? "" : model.documentName + (copy ? " copy" : "")
            folderID = copy ? model.saved?.folderID : nil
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
        .sheet(isPresented: $naming, onDismiss: {
            if didSave { model.finishReplacement() }
            else { model.pendingReplacement = nil }
            didSave = false
        }) {
            SaveTextView(model: model, title: title, folderID: folderID, didSave: $didSave)
        }
        .alert("Library", isPresented: Binding(get: { model.libraryError != nil }, set: { if !$0 { model.libraryError = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(model.libraryError ?? "") }
    }
}

private struct SaveTextView: View {
    let model: ReaderModel
    @State var title: String
    @State var folderID: UUID?
    @Binding var didSave: Bool
    @Environment(\.dismiss) private var dismiss
    @State private var folders = [SavedFolder]()
    @State private var creating = false
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title).accessibilityIdentifier("saveTitle")
                Section("Location") {
                    Picker("Folder", selection: $folderID) {
                        Text("Unfiled").tag(UUID?.none)
                        ForEach(folders) { folder in Text(folder.name).tag(Optional(folder.id)) }
                    }
                    Button("New Folder", systemImage: "folder.badge.plus") {
                        name = ""
                        creating = true
                    }
                }
                if let error { Text(error).foregroundStyle(.red) }
            }
            .navigationTitle("Save Text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        didSave = model.saveText(as: title, folderID: folderID)
                        dismiss()
                    }
                    .accessibilityIdentifier("confirmSave")
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                do { folders = try model.library.folders() }
                catch { self.error = error.localizedDescription }
            }
            .alert("New Folder", isPresented: $creating) {
                TextField("Folder Name", text: $name)
                Button("Create") {
                    do {
                        let folder = try model.library.createFolder(name)
                        folders = try model.library.folders()
                        folderID = folder.id
                        error = nil
                    } catch { self.error = error.localizedDescription }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Cancel", role: .cancel) {}
            }
        }
    }
}

private struct LibraryView: View {
    private enum Destination: Hashable { case all, folder(SavedFolder.ID) }
    private enum Edit {
        case create, createAndMove(UUID), folder(UUID), text(UUID)

        var heading: String {
            switch self {
            case .create, .createAndMove: "New Folder"
            case .folder: "Rename Folder"
            case .text: "Rename Text"
            }
        }

        var placeholder: String {
            if case .text = self { return "Title" }
            return "Folder Name"
        }

        var creating: Bool {
            switch self {
            case .create, .createAndMove: true
            default: false
            }
        }
    }

    @Bindable var model: ReaderModel
    @Binding var selection: UUID?
    @Environment(\.dismiss) private var dismiss
    @State private var entries = [SavedTextStore.Summary]()
    @State private var folders = [SavedFolder]()
    @State private var loading = true
    @State private var error: String?
    @State private var hasUnreadableTexts = false
    @State private var editing: Edit?
    @State private var title = ""
    @State private var deleting: UUID?
    @State private var deletingFolder: SavedFolder?

    var body: some View {
        NavigationStack {
            libraryList(nil)
                .navigationDestination(for: Destination.self) { destination in
                    libraryList(destination)
                }
        }
        .task {
            let store = model.library
            defer { loading = false }
            do {
                let result = try await Task.detached { try store.list() }.value
                folders = try store.folders()
                entries = result.items
                hasUnreadableTexts = result.unreadable > 0
            } catch { self.error = error.localizedDescription }
        }
    }

    private func libraryList(_ destination: Destination?) -> some View {
        let visible: [SavedTextStore.Summary]
        let heading: String
        switch destination {
        case .all:
            heading = "All Texts"
            visible = entries
        case let .folder(id):
            heading = folders.first { $0.id == id }?.name ?? "Folder"
            visible = entries.filter { $0.folderID == id }
        case nil:
            heading = "Library"
            visible = entries.filter { $0.folderID == nil }
        }

        return List {
            if hasUnreadableTexts { Text("Some saved texts could not be read.").foregroundStyle(.red) }
            if let error { Text(error).foregroundStyle(.red) }
            if destination == nil && !folders.isEmpty {
                NavigationLink(value: Destination.all) {
                    Label("All Texts", systemImage: "books.vertical")
                }
                Section("Folders") {
                    ForEach(folders) { folder in
                        HStack {
                            NavigationLink(value: Destination.folder(folder.id)) {
                                Label(folder.name, systemImage: "folder")
                                Spacer()
                                Text(entries.filter { $0.folderID == folder.id }.count, format: .number)
                                    .foregroundStyle(.secondary)
                            }
                            Menu {
                                Button("Rename", systemImage: "pencil") {
                                    edit(.folder(folder.id), name: folder.name)
                                }
                                Button("Delete", systemImage: "trash", role: .destructive) { deletingFolder = folder }
                            } label: {
                                Label("Folder actions for \(folder.name)", systemImage: "ellipsis.circle").labelStyle(.iconOnly)
                            }
                        }
                    }
                }
            }
            if !visible.isEmpty {
                Section {
                    ForEach(visible) { entry in textRow(entry) }
                } header: {
                    if destination == nil && !folders.isEmpty { Text("Unfiled") }
                }
            }
        }
        .overlay {
            if loading { ProgressView() }
            else if visible.isEmpty && !hasUnreadableTexts && error == nil && (destination != nil || folders.isEmpty) {
                ContentUnavailableView("No Saved Texts", systemImage: "books.vertical",
                                       description: Text("Choose Save in the reader menu to add a text."))
            }
        }
        .navigationTitle(heading)
        .toolbar {
            if destination == nil {
                ToolbarItem(placement: .topBarLeading) {
                    Button("New Folder", systemImage: "folder.badge.plus") { edit(.create) }.disabled(loading)
                }
            }
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
        .alert(editing?.heading ?? "", isPresented: presented($editing), presenting: editing) { action in
            TextField(action.placeholder, text: $title)
            Button(action.creating ? "Create" : "Rename") { commit(action) }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) {}
        }
        .alert("Delete saved text?", isPresented: presented($deleting), presenting: deleting) { id in
            Button("Delete", role: .destructive) { delete(id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("This permanently removes the library copy.") }
        .alert("Delete folder?", isPresented: presented($deletingFolder), presenting: deletingFolder) { folder in
            Button("Delete", role: .destructive) { deleteFolder(folder.id) }
            Button("Cancel", role: .cancel) {}
        } message: { folder in Text("Texts in “\(folder.name)” will remain in the Library as unfiled.") }
    }

    private func presented<T>(_ value: Binding<T?>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue != nil }, set: { if !$0 { value.wrappedValue = nil } })
    }

    private func textRow(_ entry: SavedTextStore.Summary) -> some View {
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
                Menu("Move to Folder", systemImage: "folder") {
                    Button("Unfiled") { move(entry.id, to: nil) }.disabled(entry.folderID == nil)
                    ForEach(folders) { folder in
                        Button(folder.name) { move(entry.id, to: folder.id) }.disabled(entry.folderID == folder.id)
                    }
                    Button("New Folder", systemImage: "folder.badge.plus") { edit(.createAndMove(entry.id)) }
                }
                Button("Rename", systemImage: "pencil") { edit(.text(entry.id), name: entry.title) }
                Button("Delete", systemImage: "trash", role: .destructive) { deleting = entry.id }
            } label: { Label("Actions for \(entry.title)", systemImage: "ellipsis.circle").labelStyle(.iconOnly) }
        }
    }

    private func edit(_ action: Edit, name: String = "") {
        title = name
        editing = action
    }

    private func commit(_ action: Edit) {
        error = nil
        do {
            switch action {
            case .create, .createAndMove:
                let folder = try model.library.createFolder(title)
                folders = try model.library.folders()
                if case let .createAndMove(id) = action { move(id, to: folder.id) }
            case let .folder(id):
                try model.library.renameFolder(id, to: title)
                folders = try model.library.folders()
            case let .text(id):
                var item = try model.library.load(id)
                item.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
                item.modified = Date()
                try model.library.save(item)
                if model.saved?.id == id {
                    model.saved = item
                    model.documentName = item.title
                }
                entries = try model.library.list().items
            }
        } catch { self.error = error.localizedDescription }
    }

    private func move(_ id: UUID, to folderID: UUID?) {
        error = nil
        do {
            try model.library.move(id, to: folderID)
            if model.saved?.id == id { model.saved?.folderID = folderID }
            entries = try model.library.list().items
        } catch { self.error = error.localizedDescription }
    }

    private func deleteFolder(_ id: UUID) {
        error = nil
        do {
            try model.library.deleteFolder(id)
            if model.saved?.folderID == id { model.saved?.folderID = nil }
            folders.removeAll { $0.id == id }
            entries = try model.library.list().items
        } catch { self.error = error.localizedDescription }
    }

    private func delete(_ id: UUID) {
        error = nil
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
