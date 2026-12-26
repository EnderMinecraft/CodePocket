import SwiftUI
import UIKit
import Runestone

final class EditorController: ObservableObject {
    weak var textView: TextView?

    @Published var matchCount: Int = 0
    @Published var currentMatchIndex: Int = 0
    @Published var cursorLine: Int = 1
    @Published var cursorColumn: Int = 1
    @Published var regexError: String? = nil
    private var matches: [NSRange] = []
    private var lastQuery: String = ""
    private var lastCaseSensitive: Bool = false
    private var lastUseRegex: Bool = false
    private var lastTextViewID: ObjectIdentifier?
    private var cachedViews: [URL: TextView] = [:]

    /// Preserves per-tab `TextView` instances (with UndoManager history, cursor, and scroll position) (ED-05).
    func cachedTextView(for key: URL) -> TextView? {
        cachedViews[key]
    }

    func cacheTextView(_ view: TextView, for key: URL) {
        cachedViews[key] = view
    }

    func evictCachedViews(keeping validKeys: Set<URL>) {
        cachedViews = cachedViews.filter { validKeys.contains($0.key) }
    }

    func insert(_ text: String) {
        textView?.insertText(text)
    }

    /// Swift Playgrounds-style auto-pair: inserts `open + close` and puts cursor inside.
    func insertPair(_ open: String, _ close: String) {
        guard let textView else { return }
        textView.insertText(open + close)
        moveCursor(by: -close.count)
    }

    /// Inserts a single-line comment prefix `// `.
    func toggleLineCommentPrefix() {
        guard let textView else { return }
        textView.insertText("// ")
    }

    func moveCursor(by offset: Int) {
        guard let textView else { return }
        let length = (textView.text as NSString).length
        let current = textView.selectedRange
        let base = offset < 0 ? current.location : NSMaxRange(current)
        let target = min(max(base + offset, 0), length)
        let newRange = NSRange(location: target, length: 0)
        textView.selectedRange = newRange
        textView.scrollRangeToVisible(newRange)
        updateCursorPosition(from: textView)
    }

    /// Zero-allocation UTF-16 line/column calculation (PERF-01).
    func updateCursorPosition(from textView: TextView) {
        let utf16 = textView.text.utf16
        let loc = min(max(textView.selectedRange.location, 0), utf16.count)
        var line = 1
        var col = 1
        var idx = utf16.startIndex
        for _ in 0..<loc {
            if utf16[idx] == 0x0A {
                line += 1
                col = 1
            } else {
                col += 1
            }
            idx = utf16.index(after: idx)
        }
        if cursorLine != line || cursorColumn != col {
            cursorLine = line
            cursorColumn = col
        }
    }

    /// Scrolls the active editor to a 1-based line number (UX-01).
    func jumpToLine(_ targetLine: Int) {
        guard let textView, targetLine >= 1 else { return }
        let utf16 = textView.text.utf16
        var currentLine = 1
        var offset = 0
        for unit in utf16 {
            if currentLine >= targetLine { break }
            if unit == 0x0A {
                currentLine += 1
            }
            offset += 1
        }
        let range = NSRange(location: min(offset, utf16.count), length: 0)
        textView.selectedRange = range
        textView.scrollRangeToVisible(range)
        updateCursorPosition(from: textView)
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

    func clearSearchMatches() {
        matches = []
        matchCount = 0
        currentMatchIndex = 0
        regexError = nil
    }

    func updateSearch(query: String, caseSensitive: Bool, useRegex: Bool) {
        lastQuery = query
        lastCaseSensitive = caseSensitive
        lastUseRegex = useRegex
        lastTextViewID = textView.map { ObjectIdentifier($0) }
        regexError = nil
        guard let textView, !query.isEmpty else {
            clearSearchMatches()
            return
        }
        let source = textView.text as NSString
        var found: [NSRange] = []

        if useRegex {
            let options: NSRegularExpression.Options = caseSensitive ? [] : [.caseInsensitive]
            do {
                let regex = try NSRegularExpression(pattern: query, options: options)
                found = regex.matches(in: textView.text, range: NSRange(location: 0, length: source.length)).map(\.range)
            } catch {
                matches = []
                matchCount = 0
                currentMatchIndex = 0
                regexError = error.localizedDescription
                return
            }
        } else {
            var searchRange = NSRange(location: 0, length: source.length)
            let options: NSString.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
            while searchRange.location < source.length {
                let r = source.range(of: query, options: options, range: searchRange)
                if r.location == NSNotFound { break }
                found.append(r)
                let nextLoc = r.location + max(r.length, 1)
                searchRange = NSRange(location: nextLoc, length: max(source.length - nextLoc, 0))
            }
        }

        matches = found
        matchCount = found.count
        currentMatchIndex = found.isEmpty ? 0 : 1
        if let first = found.first {
            select(range: first)
        }
    }

    func nextMatch() {
        guard !matches.isEmpty else { return }
        currentMatchIndex = (currentMatchIndex % matches.count) + 1
        select(range: matches[currentMatchIndex - 1])
    }

    func previousMatch() {
        guard !matches.isEmpty else { return }
        currentMatchIndex = currentMatchIndex <= 1 ? matches.count : currentMatchIndex - 1
        select(range: matches[currentMatchIndex - 1])
    }

    func replaceCurrent(with replacement: String, onTextChanged: (String) -> Void) {
        guard let textView, !lastQuery.isEmpty else { return }
        // Recompute if tab/textView switched or match cache is empty.
        if lastTextViewID != ObjectIdentifier(textView) || matches.isEmpty {
            updateSearch(query: lastQuery, caseSensitive: lastCaseSensitive, useRegex: lastUseRegex)
        }
        guard !matches.isEmpty, currentMatchIndex >= 1, currentMatchIndex <= matches.count else { return }
        let range = matches[currentMatchIndex - 1]
        let source = textView.text as NSString
        guard NSMaxRange(range) <= source.length else {
            updateSearch(query: lastQuery, caseSensitive: lastCaseSensitive, useRegex: lastUseRegex)
            return
        }
        // Verify slice still matches lastQuery and apply identical regex template logic (ED-06).
        let slice = source.substring(with: range)
        let resolvedReplacement: String
        let stillMatches: Bool
        if lastUseRegex {
            let options: NSRegularExpression.Options = lastCaseSensitive ? [] : [.caseInsensitive]
            if let regex = try? NSRegularExpression(pattern: lastQuery, options: options),
               let m = regex.firstMatch(in: slice, range: NSRange(location: 0, length: (slice as NSString).length)),
               m.range == NSRange(location: 0, length: (slice as NSString).length) {
                stillMatches = true
                resolvedReplacement = regex.replacementString(for: m, in: slice, offset: 0, template: replacement)
            } else {
                stillMatches = false
                resolvedReplacement = replacement
            }
        } else {
            let cmp: String.CompareOptions = lastCaseSensitive ? [] : [.caseInsensitive]
            stillMatches = slice.compare(lastQuery, options: cmp) == .orderedSame
            resolvedReplacement = replacement
        }
        guard stillMatches else {
            updateSearch(query: lastQuery, caseSensitive: lastCaseSensitive, useRegex: lastUseRegex)
            return
        }
        if let start = textView.position(from: textView.beginningOfDocument, offset: range.location),
           let end = textView.position(from: start, offset: range.length),
           let textRange = textView.textRange(from: start, to: end) {
            textView.replace(textRange, withText: resolvedReplacement)
        } else {
            let mutable = NSMutableString(string: textView.text)
            mutable.replaceCharacters(in: range, with: resolvedReplacement)
            textView.text = mutable as String
        }
        onTextChanged(textView.text)
        updateSearch(query: lastQuery, caseSensitive: lastCaseSensitive, useRegex: lastUseRegex)
    }

    func replaceAll(query: String, with replacement: String, caseSensitive: Bool, useRegex: Bool, onTextChanged: (String) -> Void) {
        guard let textView, !query.isEmpty else { return }
        let source = textView.text
        let updated: String
        regexError = nil
        if useRegex {
            let options: NSRegularExpression.Options = caseSensitive ? [] : [.caseInsensitive]
            do {
                let regex = try NSRegularExpression(pattern: query, options: options)
                updated = regex.stringByReplacingMatches(
                    in: source,
                    range: NSRange(location: 0, length: (source as NSString).length),
                    withTemplate: replacement
                )
            } catch {
                regexError = error.localizedDescription
                return
            }
        } else {
            let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]
            updated = source.replacingOccurrences(of: query, with: replacement, options: options)
        }
        let fullLen = (source as NSString).length
        if let start = textView.position(from: textView.beginningOfDocument, offset: 0),
           let end = textView.position(from: start, offset: fullLen),
           let fullRange = textView.textRange(from: start, to: end) {
            textView.replace(fullRange, withText: updated)
        } else {
            textView.text = updated
        }
        onTextChanged(updated)
        updateSearch(query: query, caseSensitive: caseSensitive, useRegex: useRegex)
    }

    private func select(range: NSRange) {
        guard let textView else { return }
        textView.selectedRange = range
        textView.scrollRangeToVisible(range)
        updateCursorPosition(from: textView)
    }
}

struct RunestoneEditorView: UIViewRepresentable {
    @Binding var text: String
    let fileExtension: String
    let settings: AppSettings
    let controller: EditorController
    let onSave: () -> Void
    var cacheKey: URL? = nil
    var onFocus: (() -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TextView {
        if let key = cacheKey, let cached = controller.cachedTextView(for: key) {
            cached.removeFromSuperview()
            cached.editorDelegate = context.coordinator
            applySettings(to: cached, coordinator: context.coordinator)
            if cached.text != text {
                cached.setState(makeState(text: text))
            }
            if controller.textView !== cached {
                controller.clearSearchMatches()
            }
            controller.textView = cached
            controller.updateCursorPosition(from: cached)
            return cached
        }

        let textView = TextView()
        textView.lineHeightMultiplier = 1.25
        textView.autocapitalizationType = .none
        textView.autocorrectionType = .no
        textView.smartQuotesType = .no
        textView.smartDashesType = .no
        textView.inputAccessoryView = nil
        textView.editorDelegate = context.coordinator

        applySettings(to: textView, coordinator: context.coordinator)
        textView.setState(makeState(text: text))
        if let key = cacheKey {
            controller.cacheTextView(textView, for: key)
        }
        controller.textView = textView
        controller.updateCursorPosition(from: textView)
        return textView
    }

    func updateUIView(_ uiView: TextView, context: Context) {
        context.coordinator.parent = self
        if controller.textView !== uiView {
            controller.clearSearchMatches()
        }
        controller.textView = uiView
        applySettings(to: uiView, coordinator: context.coordinator)
        // Avoid resetting active pane state/cursor while typing (ED-04).
        if !uiView.isFirstResponder && uiView.text != text {
            uiView.setState(makeState(text: text))
        }
    }

    private func applySettings(to textView: TextView, coordinator: Coordinator? = nil) {
        let themeKey = "\(settings.editorTheme.rawValue)-\(settings.fontSize)"
        if coordinator?.appliedThemeKey != themeKey {
            let theme = CodePocketTheme(themeID: settings.editorTheme, fontSize: CGFloat(settings.fontSize))
            textView.backgroundColor = theme.palette.background
            textView.theme = theme
            coordinator?.appliedThemeKey = themeKey
        }
        textView.showLineNumbers = settings.showLineNumbers
        textView.showSpaces = settings.showInvisibles
        textView.showLineBreaks = settings.showInvisibles
        textView.showTabs = settings.showInvisibles
        textView.indentStrategy = settings.useSpacesForTabs
            ? .space(length: settings.tabWidth)
            : .tab(length: settings.tabWidth)
    }

    private func makeState(text: String) -> TextViewState {
        if let lang = LanguageMapper.language(for: fileExtension) {
            return TextViewState(text: text, language: lang)
        }
        return TextViewState(text: text)
    }

    final class Coordinator: NSObject, TextViewDelegate {
        var parent: RunestoneEditorView
        var appliedThemeKey: String = ""

        init(_ parent: RunestoneEditorView) {
            self.parent = parent
        }

        func textViewDidChange(_ textView: TextView) {
            parent.onFocus?()
            parent.text = textView.text
            parent.controller.updateCursorPosition(from: textView)
            parent.controller.clearSearchMatches()
        }

        func textViewDidChangeSelection(_ textView: TextView) {
            parent.onFocus?()
            parent.controller.updateCursorPosition(from: textView)
        }
    }
}

struct QuickActionBar: View {
    @ObservedObject var controller: EditorController
    let indentString: String
    let onFind: () -> Void
    let onSave: () -> Void

    private let pairs: [(String, String, String)] = [
        ("{}", "{", "}"),
        ("[]", "[", "]"),
        ("()", "(", ")"),
        ("\"\"", "\"", "\""),
        ("''", "'", "'"),
    ]
    private let symbols: [String] = [
        ";", ":", "=", "<", ">", "/", "_", "-", ".", ","
    ]

    var body: some View {
        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    iconButton("arrow.left", label: "Cursor Left") { controller.moveCursor(by: -1) }
                    iconButton("arrow.right", label: "Cursor Right") { controller.moveCursor(by: 1) }
                    keyButton(label: "⇥", accessibilityLabel: "Tab") {
                        controller.insert(indentString)
                    }
                    keyButton(label: "//", accessibilityLabel: "Comment") {
                        controller.toggleLineCommentPrefix()
                    }
                    Divider().frame(height: 22)
                    ForEach(pairs, id: \.0) { display, open, close in
                        keyButton(label: display, accessibilityLabel: display) {
                            controller.insertPair(open, close)
                        }
                    }
                    ForEach(symbols, id: \.self) { sym in
                        keyButton(label: sym, accessibilityLabel: sym) {
                            controller.insert(sym)
                        }
                    }
                    Divider().frame(height: 22)
                    iconButton("arrow.uturn.backward", label: "Undo") { controller.undo() }
                    iconButton("arrow.uturn.forward", label: "Redo") { controller.redo() }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
            }

            HStack(spacing: 4) {
                iconButton("magnifyingglass", label: "Find") { onFind() }
                iconButton("square.and.arrow.down", label: "Save") { onSave() }
                iconButton("keyboard.chevron.compact.down", label: "Hide Keyboard") { controller.dismissKeyboard() }
            }
            .padding(.trailing, 8)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Divider()
        }
    }

    private func keyButton(label: String, accessibilityLabel: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 15, weight: .medium, design: .monospaced))
                .foregroundStyle(.primary)
                .frame(minWidth: 38, minHeight: 38)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessibilityLabel)
    }

    private func iconButton(_ systemName: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.primary)
                .frame(width: 38, height: 38)
                .background(Color.white.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(label)
    }
}
