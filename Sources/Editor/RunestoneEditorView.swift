import SwiftUI
import UIKit
import Runestone

final class EditorController: ObservableObject {
    weak var textView: TextView?

    func insert(_ text: String) {
        textView?.insertText(text)
    }

    func undo() {
        textView?.undoManager?.undo()
    }

    func redo() {
        textView?.undoManager?.redo()
    }

    func dismissKeyboard() {
        textView?.resignFirstResponder()
    }
}

struct RunestoneEditorView: UIViewRepresentable {
    @Binding var text: String
    let fileExtension: String
    let settings: AppSettings
    let controller: EditorController
    let onSave: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TextView {
        let textView = TextView()
        textView.backgroundColor = UIColor(red: 0.11, green: 0.12, blue: 0.14, alpha: 1)
        textView.lineHeightMultiplier = 1.25
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.inputAccessoryView = nil
        textView.editorDelegate = context.coordinator

        applySettings(to: textView)
        textView.setState(makeState(text: text))
        controller.textView = textView
        return textView
    }

    func updateUIView(_ uiView: TextView, context: Context) {
        controller.textView = uiView
        applySettings(to: uiView)
        if uiView.text != text {
            uiView.setState(makeState(text: text))
        }
    }

    private func applySettings(to textView: TextView) {
        textView.showLineNumbers = settings.showLineNumbers
        textView.showSpaces = settings.showInvisibles
        textView.showLineBreaks = settings.showInvisibles
        textView.showTabs = settings.showInvisibles
        textView.indentStrategy = settings.useSpacesForTabs
            ? .space(length: settings.tabWidth)
            : .tab(length: settings.tabWidth)
        let theme = DefaultTheme()
        textView.theme = SizedTheme(base: theme, fontSize: CGFloat(settings.fontSize))
    }

    private func makeState(text: String) -> TextViewState {
        if let lang = LanguageMapper.language(for: fileExtension) {
            return TextViewState(text: text, language: lang)
        }
        return TextViewState(text: text)
    }

    final class Coordinator: NSObject, TextViewDelegate {
        var parent: RunestoneEditorView

        init(_ parent: RunestoneEditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: TextView) {
            parent.text = textView.text
        }
    }
}

private final class SizedTheme: Runestone.Theme {
    private let base: DefaultTheme
    private let fontSize: CGFloat

    init(base: DefaultTheme, fontSize: CGFloat) {
        self.base = base
        self.fontSize = fontSize
    }

    var font: UIFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }
    var textColor: UIColor { base.textColor }
    var gutterBackgroundColor: UIColor { base.gutterBackgroundColor }
    var gutterHairlineColor: UIColor { base.gutterHairlineColor }
    var lineNumberColor: UIColor { base.lineNumberColor }
    var lineNumberFont: UIFont { .monospacedSystemFont(ofSize: max(fontSize - 2, 10), weight: .regular) }
    var selectedLineBackgroundColor: UIColor { base.selectedLineBackgroundColor }
    var selectedLinesLineNumberColor: UIColor { base.selectedLinesLineNumberColor }
    var selectedLinesGutterBackgroundColor: UIColor { base.selectedLinesGutterBackgroundColor }
    var invisibleCharactersColor: UIColor { base.invisibleCharactersColor }
    var pageGuideHairlineColor: UIColor { base.pageGuideHairlineColor }
    var pageGuideBackgroundColor: UIColor { base.pageGuideBackgroundColor }
    var markedTextBackgroundColor: UIColor { base.markedTextBackgroundColor }

    func textColor(for highlightName: String) -> UIColor? {
        base.textColor(for: highlightName)
    }

    func fontTraits(for highlightName: String) -> FontTraits {
        base.fontTraits(for: highlightName)
    }
}

struct QuickActionBar: View {
    @ObservedObject var controller: EditorController
    let indentString: String
    let onSave: () -> Void

    private let symbols: [String] = [
        "{", "}", "[", "]", "(", ")", ";", ":", """, "'", "=", "<", ">", "/", "_", "-"
    ]

    var body: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    keyButton(label: "⇥") {
                        controller.insert(indentString)
                    }
                    ForEach(symbols, id: \.self) { sym in
                        keyButton(label: sym) {
                            controller.insert(sym)
                        }
                    }
                    Divider().frame(height: 20)
                    iconButton("arrow.uturn.backward") {
                        controller.undo()
                    }
                    iconButton("arrow.uturn.forward") {
                        controller.redo()
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }

            HStack(spacing: 4) {
                iconButton("square.and.arrow.down") {
                    onSave()
                }
                iconButton("keyboard.chevron.compact.down") {
                    controller.dismissKeyboard()
                }
            }
            .padding(.trailing, 8)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func keyButton(label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: 32, minHeight: 32)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }

    private func iconButton(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 32, height: 32)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
        .buttonStyle(.plain)
    }
}
