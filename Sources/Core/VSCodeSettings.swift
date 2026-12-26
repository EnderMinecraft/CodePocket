import Foundation
import SwiftUI

// MARK: - Categories

enum VSCodeSettingCategory: String, CaseIterable, Identifiable {
    case editor
    case files
    case workbench
    case explorer
    case search
    case terminal
    case git
    case breadcrumbs

    var id: String { rawValue }

    var title: String {
        switch self {
        case .editor: return "Editor"
        case .files: return "Files"
        case .workbench: return "Workbench & UI"
        case .explorer: return "Explorer"
        case .search: return "Search"
        case .terminal: return "Terminal"
        case .git: return "Git / SCM"
        case .breadcrumbs: return "Breadcrumbs & Diff"
        }
    }

    var systemImage: String {
        switch self {
        case .editor: return "curlybraces"
        case .files: return "doc"
        case .workbench: return "sidebar.left"
        case .explorer: return "folder"
        case .search: return "magnifyingglass"
        case .terminal: return "terminal"
        case .git: return "arrow.triangle.branch"
        case .breadcrumbs: return "chevron.right.2"
        }
    }
}

// MARK: - Setting Kind & Descriptor

enum VSCodeSettingKind {
    case bool
    case int(min: Int, max: Int, step: Int)
    case double(min: Double, max: Double, step: Double)
    case string
    case choice([String])
    case globMap
}

struct VSCodeSettingItem: Identifiable {
    let key: String
    let category: VSCodeSettingCategory
    let label: String
    let description: String
    let kind: VSCodeSettingKind

    var id: String { key }
}

// MARK: - Coverage Breakdown (clean_settings.json: 2,856 total keys)

struct VSCodeCoverageRow: Identifiable {
    let prefix: String
    let count: Int
    let status: String
    let note: String
    var isSupported: Bool { status.hasPrefix("Partial") }
    var id: String { prefix }
}

enum VSCodeSettingsCoverage {
    static let totalKeys = 2856
    static let wiredKeys = 59

    static let rows: [VSCodeCoverageRow] = [
        VSCodeCoverageRow(prefix: "editor", count: 291, status: "Partial (13 wired)", note: "Core font, tab, wrap, cursor, and whitespace wired; desktop LSP/hover/inline skipped."),
        VSCodeCoverageRow(prefix: "workbench", count: 160, status: "Partial (6 wired)", note: "Color theme, sidebar side, tabs, tab sizing, status bar, and tree indent."),
        VSCodeCoverageRow(prefix: "terminal", count: 135, status: "Partial (7 wired)", note: "SwiftTerm font size, cursor style/blink, scrollback, copy on selection, bell, line height."),
        VSCodeCoverageRow(prefix: "git + scm", count: 135, status: "Partial (9 wired)", note: "SwiftGitX toggles, auto fetch/refresh, confirm sync/force push, branch name, timeline author, SCM view."),
        VSCodeCoverageRow(prefix: "files + explorer", count: 54, status: "Partial (13 wired)", note: "Auto-save, encoding, EOL, trim whitespace, final newline, trash, exclude globs, sort, Open Editors."),
        VSCodeCoverageRow(prefix: "search", count: 38, status: "Partial (4 wired)", note: "Smart case, search on type, max results, follow symlinks."),
        VSCodeCoverageRow(prefix: "breadcrumbs + diffEditor", count: 51, status: "Partial (5 wired)", note: "Jump Bar breadcrumbs and diff editor display options."),
        VSCodeCoverageRow(prefix: "window + zenMode", count: 37, status: "Partial (2 wired)", note: "autoDetectColorScheme and zenMode.centerLayout grouped under Workbench & UI."),
        VSCodeCoverageRow(prefix: "github + chat", count: 379, status: "Desktop-only", note: "GitHub Copilot, PRs, Actions, and VS Code AI Chat extensions."),
        VSCodeCoverageRow(prefix: "C_Cpp + cmake + swift", count: 329, status: "Desktop-only", note: "Desktop compilers, clangd, CMake Tools, and SourceKit-LSP."),
        VSCodeCoverageRow(prefix: "js/ts + typescript + javascript", count: 226, status: "Desktop-only", note: "Node.js / tsserver language server."),
        VSCodeCoverageRow(prefix: "python + notebook", count: 201, status: "Desktop-only", note: "Local Python virtual environments and Jupyter notebook renderer."),
        VSCodeCoverageRow(prefix: "debug + lldb-dap + debugpy", count: 74, status: "Desktop-only", note: "iOS sandbox prohibits ptrace / LLDB debugger attachment."),
        VSCodeCoverageRow(prefix: "accessibility + remote", count: 131, status: "Skipped", note: "Follows native iOS VoiceOver / Dynamic Type and Citadel SSH manager."),
        VSCodeCoverageRow(prefix: "Other desktop extensions", count: 615, status: "Desktop-only", note: "CSS/SCSS/LESS, HTML, PHP, Django, Claude Code, makefile, livePreview, etc.")
    ]
}

// MARK: - Store (59 wired settings with exact clean_settings.json defaults)

final class VSCodeSettingsStore: ObservableObject {
    static let shared = VSCodeSettingsStore()

    private let storageKey = "vscodeSettingsStoreV1"
    private let defaults = UserDefaults.standard

    @Published private(set) var values: [String: Any]

    /// Exact default values pulled from clean_settings.json.
    static let defaultValues: [String: Any] = [
        // Editor (13)
        "editor.fontSize": 14,
        "editor.tabSize": 4,
        "editor.insertSpaces": true,
        "editor.lineNumbers": "on",
        "editor.wordWrap": "off",
        "editor.renderWhitespace": "selection",
        "editor.autoClosingBrackets": "languageDefined",
        "editor.autoClosingQuotes": "languageDefined",
        "editor.minimap.enabled": true,
        "editor.cursorStyle": "line",
        "editor.cursorBlinking": "blink",
        "editor.stickyScroll.enabled": true,
        "editor.fontLigatures": false,

        // Files (8)
        "files.autoSave": "off",
        "files.autoSaveDelay": 1000,
        "files.encoding": "utf8",
        "files.eol": "auto",
        "files.trimTrailingWhitespace": false,
        "files.insertFinalNewline": false,
        "files.enableTrash": true,
        "files.exclude": [
            "**/.git": true,
            "**/.svn": true,
            "**/.hg": true,
            "**/.DS_Store": true,
            "**/Thumbs.db": true
        ] as [String: Bool],

        // Workbench & UI (8 — includes window.autoDetectColorScheme & zenMode.centerLayout)
        "workbench.colorTheme": "Dark 2026",
        "workbench.sideBar.location": "left",
        "workbench.statusBar.visible": true,
        "workbench.editor.showTabs": "multiple",
        "workbench.editor.tabSizing": "fit",
        "workbench.tree.indent": 8,
        "window.autoDetectColorScheme": false,
        "zenMode.centerLayout": true,

        // Explorer (5)
        "explorer.confirmDelete": true,
        "explorer.compactFolders": true,
        "explorer.sortOrder": "default",
        "explorer.openEditors.visible": 9,
        "explorer.autoReveal": true,

        // Search (4)
        "search.smartCase": false,
        "search.searchOnType": true,
        "search.maxResults": 20000,
        "search.followSymlinks": true,

        // Terminal (7)
        "terminal.integrated.fontSize": 14,
        "terminal.integrated.cursorStyle": "block",
        "terminal.integrated.cursorBlinking": false,
        "terminal.integrated.scrollback": 1000,
        "terminal.integrated.copyOnSelection": false,
        "terminal.integrated.enableBell": false,
        "terminal.integrated.lineHeight": 1.0,

        // Git / SCM (9)
        "git.enabled": true,
        "git.autofetch": false,
        "git.autorefresh": true,
        "git.confirmSync": true,
        "git.confirmForcePush": true,
        "git.defaultBranchName": "main",
        "git.commitShortHashLength": 7,
        "git.timeline.showAuthor": true,
        "scm.defaultViewMode": "list",

        // Breadcrumbs & Diff (5)
        "breadcrumbs.enabled": true,
        "breadcrumbs.filePath": "on",
        "diffEditor.renderSideBySide": true,
        "diffEditor.ignoreTrimWhitespace": true,
        "diffEditor.wordWrap": "inherit"
    ]

    /// Categorized schema of all 59 supported settings.
    static let schema: [VSCodeSettingItem] = [
        // Editor (13)
        VSCodeSettingItem(key: "editor.fontSize", category: .editor, label: "Font Size", description: "Controls the font size in pixels.", kind: .int(min: 9, max: 32, step: 1)),
        VSCodeSettingItem(key: "editor.tabSize", category: .editor, label: "Tab Size", description: "The number of spaces a tab is equal to.", kind: .choice(["2", "4", "8"])),
        VSCodeSettingItem(key: "editor.insertSpaces", category: .editor, label: "Insert Spaces", description: "Insert spaces when pressing Tab.", kind: .bool),
        VSCodeSettingItem(key: "editor.lineNumbers", category: .editor, label: "Line Numbers", description: "Controls the display of line numbers.", kind: .choice(["on", "off", "relative", "interval"])),
        VSCodeSettingItem(key: "editor.wordWrap", category: .editor, label: "Word Wrap", description: "Controls how lines should wrap in the editor.", kind: .choice(["off", "on", "wordWrapColumn", "bounded"])),
        VSCodeSettingItem(key: "editor.renderWhitespace", category: .editor, label: "Render Whitespace", description: "Controls how whitespace characters are rendered.", kind: .choice(["none", "boundary", "selection", "trailing", "all"])),
        VSCodeSettingItem(key: "editor.autoClosingBrackets", category: .editor, label: "Auto Closing Brackets", description: "Auto-close brackets after typing an opening bracket.", kind: .choice(["always", "languageDefined", "beforeWhitespace", "never"])),
        VSCodeSettingItem(key: "editor.autoClosingQuotes", category: .editor, label: "Auto Closing Quotes", description: "Auto-close quotes after typing an opening quote.", kind: .choice(["always", "languageDefined", "beforeWhitespace", "never"])),
        VSCodeSettingItem(key: "editor.minimap.enabled", category: .editor, label: "Minimap Enabled", description: "Controls whether the minimap is shown (planned for iPad).", kind: .bool),
        VSCodeSettingItem(key: "editor.cursorStyle", category: .editor, label: "Cursor Style", description: "Controls the cursor style.", kind: .choice(["line", "block", "underline", "line-thin", "block-outline", "underline-thin"])),
        VSCodeSettingItem(key: "editor.cursorBlinking", category: .editor, label: "Cursor Blinking", description: "Controls the cursor animation style.", kind: .choice(["blink", "smooth", "phase", "expand", "solid"])),
        VSCodeSettingItem(key: "editor.stickyScroll.enabled", category: .editor, label: "Sticky Scroll", description: "Shows nested current scopes at the top of the editor.", kind: .bool),
        VSCodeSettingItem(key: "editor.fontLigatures", category: .editor, label: "Font Ligatures", description: "Enables or disables font ligatures.", kind: .bool),

        // Files (8)
        VSCodeSettingItem(key: "files.autoSave", category: .files, label: "Auto Save", description: "Controls auto save of dirty editors.", kind: .choice(["off", "afterDelay", "onFocusChange", "onWindowChange"])),
        VSCodeSettingItem(key: "files.autoSaveDelay", category: .files, label: "Auto Save Delay (ms)", description: "Delay in ms before a dirty file is saved automatically.", kind: .int(min: 200, max: 10000, step: 100)),
        VSCodeSettingItem(key: "files.encoding", category: .files, label: "Encoding", description: "Default character set encoding when reading and writing files.", kind: .choice(["utf8", "utf8bom", "utf16le", "utf16be", "windows1252", "iso88591"])),
        VSCodeSettingItem(key: "files.eol", category: .files, label: "End of Line (EOL)", description: "Default end of line character.", kind: .choice(["auto", "\\n", "\\r\\n"])),
        VSCodeSettingItem(key: "files.trimTrailingWhitespace", category: .files, label: "Trim Trailing Whitespace", description: "Trim trailing whitespace when saving a file.", kind: .bool),
        VSCodeSettingItem(key: "files.insertFinalNewline", category: .files, label: "Insert Final Newline", description: "Insert a final newline at the end of the file on save.", kind: .bool),
        VSCodeSettingItem(key: "files.enableTrash", category: .files, label: "Enable Trash", description: "Move deleted files to Trash instead of deleting permanently.", kind: .bool),
        VSCodeSettingItem(key: "files.exclude", category: .files, label: "Files Exclude", description: "Glob patterns for excluding files and folders.", kind: .globMap),

        // Workbench & UI (8)
        VSCodeSettingItem(key: "workbench.colorTheme", category: .workbench, label: "Color Theme", description: "Specifies the color theme used in the workbench.", kind: .choice(["Dark 2026", "Dark+", "One Dark", "GitHub Dark", "Dracula"])),
        VSCodeSettingItem(key: "workbench.sideBar.location", category: .workbench, label: "Side Bar Location", description: "Controls the location of the primary navigator sidebar.", kind: .choice(["left", "right"])),
        VSCodeSettingItem(key: "workbench.statusBar.visible", category: .workbench, label: "Status Bar Visible", description: "Controls the visibility of the bottom status bar.", kind: .bool),
        VSCodeSettingItem(key: "workbench.editor.showTabs", category: .workbench, label: "Show Editor Tabs", description: "Controls whether opened editors show as tabs.", kind: .choice(["multiple", "single", "none"])),
        VSCodeSettingItem(key: "workbench.editor.tabSizing", category: .workbench, label: "Tab Sizing", description: "Controls the sizing of editor tabs.", kind: .choice(["fit", "shrink", "fixed"])),
        VSCodeSettingItem(key: "workbench.tree.indent", category: .workbench, label: "Tree Indent (px)", description: "Controls tree indentation in pixels.", kind: .int(min: 4, max: 24, step: 2)),
        VSCodeSettingItem(key: "window.autoDetectColorScheme", category: .workbench, label: "Auto Detect Color Scheme", description: "Switch theme automatically based on OS appearance.", kind: .bool),
        VSCodeSettingItem(key: "zenMode.centerLayout", category: .workbench, label: "Zen Mode Center Layout", description: "Centers the editor layout when Zen Mode is enabled.", kind: .bool),

        // Explorer (5)
        VSCodeSettingItem(key: "explorer.confirmDelete", category: .explorer, label: "Confirm Delete", description: "Ask for confirmation before deleting a file via Trash.", kind: .bool),
        VSCodeSettingItem(key: "explorer.compactFolders", category: .explorer, label: "Compact Folders", description: "Render single-child folders in a compact form.", kind: .bool),
        VSCodeSettingItem(key: "explorer.sortOrder", category: .explorer, label: "Sort Order", description: "Controls sorting order of files and folders.", kind: .choice(["default", "mixed", "filesFirst", "type", "modified"])),
        VSCodeSettingItem(key: "explorer.openEditors.visible", category: .explorer, label: "Open Editors Visible", description: "Max editors shown in the Open Editors section.", kind: .int(min: 0, max: 20, step: 1)),
        VSCodeSettingItem(key: "explorer.autoReveal", category: .explorer, label: "Auto Reveal", description: "Automatically reveal files in the sidebar when opened.", kind: .bool),

        // Search (4)
        VSCodeSettingItem(key: "search.smartCase", category: .search, label: "Smart Case", description: "Search case-sensitively if query includes uppercase letters.", kind: .bool),
        VSCodeSettingItem(key: "search.searchOnType", category: .search, label: "Search On Type", description: "Search workspace files as you type.", kind: .bool),
        VSCodeSettingItem(key: "search.maxResults", category: .search, label: "Max Results", description: "Maximum number of search results returned.", kind: .int(min: 50, max: 50000, step: 250)),
        VSCodeSettingItem(key: "search.followSymlinks", category: .search, label: "Follow Symlinks", description: "Follow symlinks while searching.", kind: .bool),

        // Terminal (7)
        VSCodeSettingItem(key: "terminal.integrated.fontSize", category: .terminal, label: "Font Size", description: "Font size in pixels for the integrated terminal.", kind: .int(min: 9, max: 24, step: 1)),
        VSCodeSettingItem(key: "terminal.integrated.cursorStyle", category: .terminal, label: "Cursor Style", description: "Controls the style of the terminal cursor.", kind: .choice(["block", "line", "underline"])),
        VSCodeSettingItem(key: "terminal.integrated.cursorBlinking", category: .terminal, label: "Cursor Blinking", description: "Controls whether the terminal cursor blinks.", kind: .bool),
        VSCodeSettingItem(key: "terminal.integrated.scrollback", category: .terminal, label: "Scrollback Lines", description: "Maximum lines retained in the terminal buffer.", kind: .int(min: 100, max: 20000, step: 100)),
        VSCodeSettingItem(key: "terminal.integrated.copyOnSelection", category: .terminal, label: "Copy On Selection", description: "Copy selected terminal text to clipboard.", kind: .bool),
        VSCodeSettingItem(key: "terminal.integrated.enableBell", category: .terminal, label: "Enable Bell", description: "Enable terminal bell sound or haptic feedback.", kind: .bool),
        VSCodeSettingItem(key: "terminal.integrated.lineHeight", category: .terminal, label: "Line Height", description: "Controls the line height multiplier of the terminal.", kind: .double(min: 1.0, max: 2.0, step: 0.1)),

        // Git / SCM (9)
        VSCodeSettingItem(key: "git.enabled", category: .git, label: "Git Enabled", description: "Whether Git integration is enabled.", kind: .bool),
        VSCodeSettingItem(key: "git.autofetch", category: .git, label: "Auto Fetch", description: "Automatically fetch changes from remotes.", kind: .bool),
        VSCodeSettingItem(key: "git.autorefresh", category: .git, label: "Auto Refresh", description: "Automatically refresh repository status.", kind: .bool),
        VSCodeSettingItem(key: "git.confirmSync", category: .git, label: "Confirm Sync", description: "Confirm before synchronizing Git repositories.", kind: .bool),
        VSCodeSettingItem(key: "git.confirmForcePush", category: .git, label: "Confirm Force Push", description: "Ask for confirmation before force pushing.", kind: .bool),
        VSCodeSettingItem(key: "git.defaultBranchName", category: .git, label: "Default Branch Name", description: "Default branch name when initializing a repository.", kind: .string),
        VSCodeSettingItem(key: "git.commitShortHashLength", category: .git, label: "Commit Short Hash Length", description: "Characters shown for abbreviated commit hashes.", kind: .int(min: 4, max: 40, step: 1)),
        VSCodeSettingItem(key: "git.timeline.showAuthor", category: .git, label: "Timeline Show Author", description: "Show commit author in the Git Timeline view.", kind: .bool),
        VSCodeSettingItem(key: "scm.defaultViewMode", category: .git, label: "SCM Default View Mode", description: "Default view mode for changed files in Source Control.", kind: .choice(["list", "tree"])),

        // Breadcrumbs & Diff (5)
        VSCodeSettingItem(key: "breadcrumbs.enabled", category: .breadcrumbs, label: "Breadcrumbs Enabled", description: "Show file path breadcrumbs in the Jump Bar.", kind: .bool),
        VSCodeSettingItem(key: "breadcrumbs.filePath", category: .breadcrumbs, label: "Breadcrumbs File Path", description: "Controls how file paths render in breadcrumbs.", kind: .choice(["on", "off", "last"])),
        VSCodeSettingItem(key: "diffEditor.renderSideBySide", category: .breadcrumbs, label: "Diff Side By Side", description: "Show diffs side by side instead of inline.", kind: .bool),
        VSCodeSettingItem(key: "diffEditor.ignoreTrimWhitespace", category: .breadcrumbs, label: "Diff Ignore Trim Whitespace", description: "Ignore leading/trailing whitespace changes in diffs.", kind: .bool),
        VSCodeSettingItem(key: "diffEditor.wordWrap", category: .breadcrumbs, label: "Diff Word Wrap", description: "Controls word wrapping inside the diff view.", kind: .choice(["inherit", "on", "off"]))
    ]

    init() {
        var merged = Self.defaultValues
        if let data = defaults.data(forKey: storageKey),
           let stored = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            for (k, v) in stored where merged[k] != nil {
                merged[k] = v
            }
        }
        self.values = merged
    }

    // MARK: - Typed Getters

    func bool(_ key: String) -> Bool {
        if let b = values[key] as? Bool { return b }
        return (Self.defaultValues[key] as? Bool) ?? false
    }

    func int(_ key: String) -> Int {
        if let i = values[key] as? Int { return i }
        if let n = values[key] as? NSNumber { return n.intValue }
        if let s = values[key] as? String, let i = Int(s) { return i }
        return (Self.defaultValues[key] as? Int) ?? 0
    }

    func double(_ key: String) -> Double {
        if let d = values[key] as? Double { return d }
        if let n = values[key] as? NSNumber { return n.doubleValue }
        return (Self.defaultValues[key] as? Double) ?? 1.0
    }

    func string(_ key: String) -> String {
        if let s = values[key] as? String { return s }
        if let n = values[key] as? NSNumber { return n.stringValue }
        return String(describing: Self.defaultValues[key] ?? "")
    }

    func globMap(_ key: String) -> [String: Bool] {
        if let map = values[key] as? [String: Bool] { return map }
        if let raw = values[key] as? [String: Any] {
            var out: [String: Bool] = [:]
            for (k, v) in raw {
                out[k] = (v as? Bool) ?? false
            }
            return out
        }
        return (Self.defaultValues[key] as? [String: Bool]) ?? [:]
    }

    // MARK: - Mutations & Persistence

    func setValue(_ value: Any, forKey key: String, appSettings: AppSettings? = nil) {
        values[key] = value
        persist()
        if let app = appSettings {
            apply(key: key, value: value, to: app)
        }
    }

    func isModified(_ key: String) -> Bool {
        guard let def = Self.defaultValues[key], let cur = values[key] else { return false }
        return !Self.jsonEqual(cur, def)
    }

    func modifiedCount(in category: VSCodeSettingCategory? = nil) -> Int {
        Self.schema.filter { item in
            (category == nil || item.category == category) && isModified(item.key)
        }.count
    }

    func items(in category: VSCodeSettingCategory) -> [VSCodeSettingItem] {
        Self.schema.filter { $0.category == category }
    }

    func modifiedDictionary() -> [String: Any] {
        var diff: [String: Any] = [:]
        for item in Self.schema where isModified(item.key) {
            if let v = values[item.key] {
                diff[item.key] = v
            }
        }
        return diff
    }

    func modifiedJSONString() -> String {
        let diff = modifiedDictionary()
        guard let data = try? JSONSerialization.data(withJSONObject: diff, options: [.prettyPrinted, .sortedKeys]),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    func resetToDefaults(appSettings: AppSettings? = nil) {
        values = Self.defaultValues
        persist()
        if let app = appSettings {
            app.fontSize = 14
            app.tabWidth = 4
            app.useSpacesForTabs = true
            app.showLineNumbers = true
            app.showInvisibles = false
        }
    }

    /// Pulls overlapping values from AppSettings into the VS Code store.
    func syncFromAppSettings(_ app: AppSettings) {
        values["editor.fontSize"] = Int(app.fontSize.rounded())
        values["editor.tabSize"] = app.tabWidth
        values["editor.insertSpaces"] = app.useSpacesForTabs
        values["editor.lineNumbers"] = app.showLineNumbers ? "on" : "off"
        values["editor.renderWhitespace"] = app.showInvisibles ? "all" : "selection"
        persist()
    }

    private func apply(key: String, value: Any, to app: AppSettings) {
        switch key {
        case "editor.fontSize":
            if let i = value as? Int { app.fontSize = Double(min(max(i, 11), 24)) }
        case "editor.tabSize":
            if let i = value as? Int { app.tabWidth = i }
            else if let s = value as? String, let i = Int(s) { app.tabWidth = i }
        case "editor.insertSpaces":
            if let b = value as? Bool { app.useSpacesForTabs = b }
        case "editor.lineNumbers":
            if let s = value as? String { app.showLineNumbers = (s != "off") }
        case "editor.renderWhitespace":
            if let s = value as? String { app.showInvisibles = (s == "all" || s == "boundary" || s == "trailing") }
        case "workbench.colorTheme":
            if let s = value as? String {
                switch s {
                case "Dark+", "Dark 2026": app.editorTheme = .darkPlus
                case "One Dark": app.editorTheme = .oneDark
                case "GitHub Dark": app.editorTheme = .githubDark
                case "Dracula": app.editorTheme = .dracula
                default: break
                }
            }
        default:
            break
        }
    }

    private func persist() {
        let diff = modifiedDictionary()
        guard let data = try? JSONSerialization.data(withJSONObject: diff, options: [.sortedKeys]) else { return }
        defaults.set(data, forKey: storageKey)
    }

    private static func jsonEqual(_ a: Any, _ b: Any) -> Bool {
        switch (a, b) {
        case let (x as Bool, y as Bool): return x == y
        case let (x as Int, y as Int): return x == y
        case let (x as Double, y as Double): return abs(x - y) < 0.0001
        case let (x as NSNumber, y as NSNumber): return x == y
        case let (x as String, y as String): return x == y
        case let (x as [String: Bool], y as [String: Bool]): return x == y
        default:
            return String(describing: a) == String(describing: b)
        }
    }
}
