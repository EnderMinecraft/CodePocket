import SwiftUI
import UIKit
import Runestone

struct RunestoneEditorView: UIViewRepresentable {
    @Binding var text: String
    let fileExtension: String
    let onSave: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TextView {
        let textView = TextView()
        textView.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1)
        textView.showLineNumbers = true
        textView.showSpaces = false
        textView.showLineBreaks = false
        textView.lineHeightMultiplier = 1.25
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.editorDelegate = context.coordinator

        let state = TextViewState(
            text: text,
            language: LanguageMapper.language(for: fileExtension)
        )
        textView.setState(state)
        textView.inputAccessoryView = makeAccessoryBar(for: textView, coordinator: context.coordinator)
        return textView
    }

    func updateUIView(_ uiView: TextView, context: Context) {
        if uiView.text != text {
            let state = TextViewState(
                text: text,
                language: LanguageMapper.language(for: fileExtension)
            )
            uiView.setState(state)
        }
    }

    private func makeAccessoryBar(for textView: TextView, coordinator: Coordinator) -> UIToolbar {
        let toolbar = UIToolbar(frame: CGRect(x: 0, y: 0, width: 320, height: 42))
        toolbar.barStyle = .black
        let keys = ["Tab", "{", "}", "[", "]", "(", ")", ";", ":", "\"", "="]
        var items: [UIBarButtonItem] = keys.map { key in
            let title = key == "Tab" ? "⇥" : key
            let btn = UIBarButtonItem(
                title: title,
                style: .plain,
                target: coordinator,
                action: #selector(Coordinator.insertKey(_:))
            )
            btn.accessibilityLabel = key
            return btn
        }
        items.append(.flexibleSpace())
        items.append(UIBarButtonItem(barButtonSystemItem: .save, target: coordinator, action: #selector(Coordinator.triggerSave)))
        items.append(UIBarButtonItem(barButtonSystemItem: .done, target: coordinator, action: #selector(Coordinator.dismissKeyboard)))
        toolbar.items = items
        coordinator.textView = textView
        return toolbar
    }

    final class Coordinator: NSObject, TextViewDelegate {
        var parent: RunestoneEditorView
        weak var textView: TextView?

        init(_ parent: RunestoneEditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: TextView) {
            parent.text = textView.text
        }

        @objc func insertKey(_ sender: UIBarButtonItem) {
            guard let key = sender.accessibilityLabel else { return }
            let insert = (key == "Tab") ? "    " : key
            textView?.insertText(insert)
        }

        @objc func triggerSave() {
            parent.onSave()
        }

        @objc func dismissKeyboard() {
            textView?.resignFirstResponder()
        }
    }
}
