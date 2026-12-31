import SwiftUI
import UIKit

struct StoryEditor: UIViewRepresentable {
    @Bindable var model: ReaderModel
    let pasteTarget: PasteTarget

    @MainActor final class PasteTarget {
        weak var textView: UITextView?

        func insert(_ text: String) {
            guard !text.isEmpty, let textView, textView.isEditable else { return }
            textView.insertText(text)
            textView.scrollRangeToVisible(textView.selectedRange)
        }
    }

    func makeUIView(context: Context) -> UITextView {
        // TextKit 2 can scroll to the wrong offset after repeated highlight updates in long documents.
        let view = UITextView(usingTextLayoutManager: false)
        view.delegate = context.coordinator
        view.backgroundColor = .clear
        view.font = UIFont.preferredFont(forTextStyle: .body)
        view.adjustsFontForContentSizeCategory = true
        view.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 24, right: 16)
        view.alwaysBounceVertical = true
        view.keyboardDismissMode = .interactive
        view.accessibilityLabel = "Story text"
        view.accessibilityIdentifier = "storyEditor"
        let toolbar = UIToolbar()
        toolbar.sizeToFit()
        let done = UIBarButtonItem(title: "Done", style: .done, target: context.coordinator,
                                   action: #selector(Coordinator.dismissKeyboard))
        done.accessibilityIdentifier = "dismissKeyboard"
        toolbar.items = [UIBarButtonItem(systemItem: .flexibleSpace), done]
        view.inputAccessoryView = toolbar
        context.coordinator.textView = view
        pasteTarget.textView = view
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.isUpdating = true
        defer { context.coordinator.isUpdating = false }
        if view.isEditable != !model.isOptimizing {
            // Changing editability may resign first responder and ask SwiftUI
            // for its responder graph. Do it after this graph update returns,
            // using the latest state so obsolete tasks cannot re-enable editing.
            let model = model
            Task { @MainActor [weak view, weak model] in
                guard let view, let model else { return }
                let editable = !model.isOptimizing
                guard view.isEditable != editable else { return }
                if !editable && view.isFirstResponder { view.resignFirstResponder() }
                view.isEditable = editable
            }
        }
        if view.text != model.text {
            view.text = model.text
            let cursor = min(model.cursorUTF16, view.text.utf16.count)
            view.selectedRange = NSRange(location: cursor, length: 0)
        }
        let fullRange = NSRange(location: 0, length: view.text.utf16.count)
        view.textStorage.beginEditing()
        view.textStorage.removeAttribute(.backgroundColor, range: fullRange)
        view.textStorage.addAttributes([.foregroundColor: UIColor.label,
                                       .font: UIFont.preferredFont(forTextStyle: .body)], range: fullRange)
        if let range = model.playback.highlight, NSMaxRange(range) <= fullRange.length {
            view.textStorage.addAttribute(.backgroundColor, value: UIColor.systemGreen.withAlphaComponent(0.22), range: range)
        }
        view.textStorage.endEditing()
        if let range = model.playback.highlight, range != context.coordinator.lastHighlight, NSMaxRange(range) <= fullRange.length {
            view.scrollRangeToVisible(range)
        }
        context.coordinator.lastHighlight = model.playback.highlight
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: StoryEditor
        var lastHighlight: NSRange?
        var isUpdating = false
        weak var textView: UITextView?
        @objc func dismissKeyboard() { textView?.resignFirstResponder() }
        init(_ parent: StoryEditor) { self.parent = parent }
        func textViewDidChange(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.model.replaceText(textView.text)
            parent.model.cursorUTF16 = textView.selectedRange.location
        }
        func textViewDidChangeSelection(_ textView: UITextView) {
            guard !isUpdating else { return }
            parent.model.cursorUTF16 = textView.selectedRange.location
        }
    }
}
