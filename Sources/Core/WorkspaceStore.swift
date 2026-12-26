import Foundation
import SwiftUI

struct FileNode: Identifiable, Hashable {
    let id: URL
    let name: String
    let isDirectory: Bool
    var children: [FileNode]?

    var url: URL { id }
}

enum EditorTabKind: Equatable {
    case text
    case image(Data)
    case binary(Int64)
    case tooLarge(Int64)
}

struct EditorTab: Identifiable, Equatable {
    let id: URL
    var url: URL { id }
    var name: String { url.lastPathComponent }
    var text: String
    var kind: EditorTabKind = .text
    var isDirty: Bool = false
    var encodingRawValue: UInt = String.Encoding.utf8.rawValue

    var isEditableText: Bool {
        if case .text = kind { return true }
        return false
    }
}

enum WorkspaceError: Equatable {
    case readFolder(String)
    case createFile(String)
    case createFolder(String)
    case rename(String)
    case delete(String)
    case openFile(name: String, detail: String)
    case saveFailed(String)

    func localized(in lang: AppLanguage) -> String {
        switch self {
        case .readFolder(let msg): return L10n.format(.errReadFolder, lang: lang, msg)
        case .createFile(let msg): return L10n.format(.errCreateFile, lang: lang, msg)
        case .createFolder(let msg): return L10n.format(.errCreateFolder, lang: lang, msg)
        case .rename(let msg): return L10n.format(.errRename, lang: lang, msg)
        case .delete(let msg): return L10n.format(.errDelete, lang: lang, msg)
        case .openFile(let name, let detail): return L10n.format(.errOpenFile, lang: lang, name, detail)
        case .saveFailed(let msg): return L10n.format(.errSaveFailed, lang: lang, msg)
        }
    }
}

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var rootURL: URL?
    @Published var tree: [FileNode] = []
    @Published var tabs: [EditorTab] = []
    @Published var activeTabID: URL?
    @Published var lastError: WorkspaceError?
    @Published var treeError: WorkspaceError?
    @Published var recentWorkspaces: [RecentWorkspace] = []
    @Published var gitStatuses: [String: FileChangeKind] = [:]
    @Published var clipboardURL: URL? = nil

    static let largeFileThresholdBytes: Int64 = 2 * 1024 * 1024

    private var activeScopedURL: URL?
    private var activeScopedFiles: Set<URL> = []
    private var treeLoadGeneration: Int = 0

    private static let imageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "ico", "tiff"
    ]
    private static let binaryExtensions: Set<String> = [
        "zip", "ipa", "pdf", "dylib", "framework", "o", "a", "bin", "mp4", "mov", "mp3", "wav", "car", "sqlite"
    ]

    init() {
        recentWorkspaces = BookmarkManager.loadRecents()
        if let restored = BookmarkManager.restore() {
            activeScopedURL = restored
            rootURL = restored
            reloadTree()
            refreshGitStatus()
        }
    }

    func openFolder(_ url: URL, recordAsRecent: Bool = true) {
        let target = url.standardizedFileURL
        if let old = activeScopedURL?.standardizedFileURL, old != target {
            // Giữ quyền security-scoped nếu chỉ di chuyển sang thư mục con bên trong cùng root.
            if !target.path.hasPrefix(old.path + "/") {
                // Close clean tabs belonging to the old workspace whose access is being released (FS-05).
                let oldNorm = old.resolvingSymlinksInPath().path
                let staleClean = tabs.filter {
                    !$0.isDirty && $0.url.standardizedFileURL.resolvingSymlinksInPath().path.hasPrefix(oldNorm + "/")
                }.map(\.id)
                for id in staleClean { closeTab(id) }
                activeScopedURL?.stopAccessingSecurityScopedResource()
                activeScopedURL = nil
            }
        }
        if activeScopedURL == nil && url.startAccessingSecurityScopedResource() {
            activeScopedURL = url
        }
        if recordAsRecent {
            BookmarkManager.save(url)
            recentWorkspaces = BookmarkManager.loadRecents()
        }
        rootURL = url
        lastError = nil
        treeError = nil
        reloadTree()
        refreshGitStatus()
    }

    func openRecent(_ item: RecentWorkspace) {
        guard let url = BookmarkManager.resolveRecent(item) else {
            BookmarkManager.removeRecent(id: item.id)
            recentWorkspaces = BookmarkManager.loadRecents()
            return
        }
        openFolder(url)
    }

    func removeRecent(_ item: RecentWorkspace) {
        BookmarkManager.removeRecent(id: item.id)
        recentWorkspaces = BookmarkManager.loadRecents()
    }

    func clearRecents() {
        BookmarkManager.clearRecents()
        recentWorkspaces = []
    }

    /// Thư mục gốc được phép duyệt (dừng tại Documents của app hoặc thư mục đã chọn qua Files picker).
    var exposedBoundaryURL: URL? {
        guard let rootURL else { return nil }
        let currentPath = rootURL.standardizedFileURL.path
        if let scoped = activeScopedURL?.standardizedFileURL {
            if currentPath == scoped.path || currentPath.hasPrefix(scoped.path + "/") {
                return scoped
            }
        }
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.standardizedFileURL {
            if currentPath == docs.path || currentPath.hasPrefix(docs.path + "/") {
                return docs
            }
        }
        return rootURL.standardizedFileURL
    }

    var canNavigateUp: Bool {
        guard let rootURL, let boundary = exposedBoundaryURL else { return false }
        let currentPath = rootURL.standardizedFileURL.path
        let boundaryPath = boundary.standardizedFileURL.path
        return currentPath.hasPrefix(boundaryPath + "/")
    }

    func navigateUp() {
        guard canNavigateUp, let rootURL else { return }
        let parent = rootURL.standardizedFileURL.deletingLastPathComponent()
        openFolder(parent, recordAsRecent: false)
    }

    func reloadCleanTabs() {
        for idx in tabs.indices where tabs[idx].isEditableText && !tabs[idx].isDirty {
            let url = tabs[idx].url
            let enc = String.Encoding(rawValue: tabs[idx].encodingRawValue)
            if let fresh = try? String(contentsOf: url, encoding: enc) {
                tabs[idx].text = fresh
            }
        }
    }

    /// Loads directory tree off the main thread with generation guarding (PERF-01, FS-03).
    func reloadTree() {
        guard let rootURL else {
            tree = []
            treeError = nil
            return
        }
        treeLoadGeneration += 1
        let gen = treeLoadGeneration
        let showHidden = UserDefaults.standard.bool(forKey: "showHiddenFiles")
        Task.detached(priority: .userInitiated) {
            do {
                let loaded = try Self.loadChildrenStatic(of: rootURL, showHidden: showHidden)
                await MainActor.run {
                    guard self.treeLoadGeneration == gen else { return }
                    self.tree = loaded
                    self.treeError = nil
                }
            } catch {
                await MainActor.run {
                    guard self.treeLoadGeneration == gen else { return }
                    self.tree = []
                    self.treeError = .readFolder(error.localizedDescription)
                }
            }
        }
    }

    var activeGitRepoURL: URL? {
        guard let rootURL else { return nil }
        return GitRepository.findRepositoryRoot(startingAt: rootURL)
    }

    func refreshGitStatus() {
        guard let repoURL = activeGitRepoURL else {
            gitStatuses = [:]
            return
        }
        Task {
            let repo = GitRepository(localURL: repoURL)
            let info = await repo.readRepoInfo()
            guard info.isRepository else {
                await MainActor.run { self.gitStatuses = [:] }
                return
            }
            let list = (try? await repo.fetchStatus()) ?? []
            var map: [String: FileChangeKind] = [:]
            for item in list {
                map[item.path] = item.kind
            }
            await MainActor.run {
                self.gitStatuses = map
            }
        }
    }

    nonisolated private static func loadChildrenStatic(of folder: URL, showHidden: Bool) throws -> [FileNode] {
        let fm = FileManager.default
        let options: FileManager.DirectoryEnumerationOptions = showHidden ? [] : [.skipsHiddenFiles]
        let items = try fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: options
        )

        return items.map { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let subChildren = isDir ? (try? loadChildrenStatic(of: url, showHidden: showHidden)) : nil
            return FileNode(
                id: url,
                name: url.lastPathComponent,
                isDirectory: isDir,
                children: subChildren
            )
        }
        .sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func allFiles() -> [FileNode] {
        var result: [FileNode] = []
        func collect(_ nodes: [FileNode]) {
            for node in nodes {
                if node.isDirectory {
                    if let children = node.children { collect(children) }
                } else {
                    result.append(node)
                }
            }
        }
        collect(tree)
        return result
    }

    func relativePath(for url: URL) -> String {
        guard let root = rootURL else { return url.lastPathComponent }
        let rootPath = root.standardizedFileURL.resolvingSymlinksInPath().path
        let filePath = url.standardizedFileURL.resolvingSymlinksInPath().path
        if filePath.hasPrefix(rootPath + "/") {
            return String(filePath.dropFirst(rootPath.count + 1))
        }
        return url.lastPathComponent
    }

    func createNewFile(named rawName: String, in directory: URL? = nil) {
        guard let baseDir = directory ?? rootURL else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let target = baseDir.appendingPathComponent(name)
        do {
            if !FileManager.default.fileExists(atPath: target.path) {
                try "".write(to: target, atomically: true, encoding: .utf8)
            }
            reloadTree()
            openFile(target)
            refreshGitStatus()
        } catch {
            lastError = .createFile(error.localizedDescription)
        }
    }

    func createNewFolder(named rawName: String, in directory: URL? = nil) {
        guard let baseDir = directory ?? rootURL else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let target = baseDir.appendingPathComponent(name, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            reloadTree()
        } catch {
            lastError = .createFolder(error.localizedDescription)
        }
    }

    func renameNode(_ node: FileNode, to rawNewName: String) {
        let newName = rawNewName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !newName.isEmpty, newName != node.name else { return }
        let newURL = node.url.deletingLastPathComponent().appendingPathComponent(newName)
        do {
            try FileManager.default.moveItem(at: node.url, to: newURL)
            let oldNorm = node.url.standardizedFileURL.resolvingSymlinksInPath().path
            for idx in tabs.indices {
                let tabNorm = tabs[idx].url.standardizedFileURL.resolvingSymlinksInPath().path
                if tabNorm == oldNorm {
                    let old = tabs[idx]
                    tabs[idx] = EditorTab(id: newURL, text: old.text, kind: old.kind, isDirty: old.isDirty, encodingRawValue: old.encodingRawValue)
                    if activeTabID == old.id { activeTabID = newURL }
                } else if tabNorm.hasPrefix(oldNorm + "/") {
                    let rel = String(tabNorm.dropFirst(oldNorm.count + 1))
                    let childNewURL = newURL.appendingPathComponent(rel)
                    let old = tabs[idx]
                    tabs[idx] = EditorTab(id: childNewURL, text: old.text, kind: old.kind, isDirty: old.isDirty, encodingRawValue: old.encodingRawValue)
                    if activeTabID == old.id { activeTabID = childNewURL }
                }
            }
            reloadTree()
            refreshGitStatus()
        } catch {
            lastError = .rename(error.localizedDescription)
        }
    }


    func copyNode(_ node: FileNode) {
        clipboardURL = node.url
    }

    func pasteInto(_ targetNode: FileNode) {
        guard let sourceURL = clipboardURL else { return }
        let destDir = targetNode.isDirectory ? targetNode.url : targetNode.url.deletingLastPathComponent()
        copyItem(from: sourceURL, into: destDir, preferredSuffix: " copy")
    }

    func duplicateNode(_ node: FileNode) {
        let destDir = node.url.deletingLastPathComponent()
        copyItem(from: node.url, into: destDir, preferredSuffix: " copy")
    }

    private func copyItem(from sourceURL: URL, into destDir: URL, preferredSuffix: String) {
        let fm = FileManager.default
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension
        var candidateName = ext.isEmpty ? "\(baseName)\(preferredSuffix)" : "\(baseName)\(preferredSuffix).\(ext)"
        var destURL = destDir.appendingPathComponent(candidateName)
        var counter = 2
        while fm.fileExists(atPath: destURL.path) {
            candidateName = ext.isEmpty ? "\(baseName)\(preferredSuffix) \(counter)" : "\(baseName)\(preferredSuffix) \(counter).\(ext)"
            destURL = destDir.appendingPathComponent(candidateName)
            counter += 1
        }
        do {
            try fm.copyItem(at: sourceURL, to: destURL)
            reloadTree()
            refreshGitStatus()
        } catch {
            lastError = .createFile(error.localizedDescription)
        }
    }

    /// Prefers moving to Trash when supported by the provider, falling back to removeItem (FS-04).
    func deleteNode(_ node: FileNode) {
        do {
            do {
                try FileManager.default.trashItem(at: node.url, resultingItemURL: nil)
            } catch {
                try FileManager.default.removeItem(at: node.url)
            }
            let delNorm = node.url.standardizedFileURL.resolvingSymlinksInPath().path
            let victims = tabs.filter {
                let p = $0.url.standardizedFileURL.resolvingSymlinksInPath().path
                return p == delNorm || p.hasPrefix(delNorm + "/")
            }.map(\.id)
            for id in victims { closeTab(id) }
            reloadTree()
            refreshGitStatus()
        } catch {
            lastError = .delete(error.localizedDescription)
        }
    }

    func openSingleFile(_ url: URL) {
        if url.startAccessingSecurityScopedResource() {
            activeScopedFiles.insert(url)
        }
        openFile(url)
    }

    func openFile(_ url: URL, forceLargeText: Bool = false) {
        if let idx = tabs.firstIndex(where: { $0.id == url }) {
            if forceLargeText, case .tooLarge = tabs[idx].kind {
                tabs.remove(at: idx)
            } else {
                activeTabID = tabs[idx].id
                return
            }
        }
        let ext = url.pathExtension.lowercased()
        do {
            let values = try url.resourceValues(forKeys: [.fileSizeKey])
            let fileSize = Int64(values.fileSize ?? 0)
            if !forceLargeText && fileSize > Self.largeFileThresholdBytes && Self.isLikelyTextFile(url) {
                let tab = EditorTab(id: url, text: "", kind: .tooLarge(fileSize))
                tabs.append(tab)
                activeTabID = tab.id
                lastError = nil
                return
            }

            let data = try Data(contentsOf: url)
            if Self.imageExtensions.contains(ext) {
                let tab = EditorTab(id: url, text: "", kind: .image(data))
                tabs.append(tab)
                activeTabID = tab.id
                lastError = nil
                return
            }
            let sample = data.prefix(4096)
            if Self.binaryExtensions.contains(ext) || sample.contains(0) {
                let tab = EditorTab(id: url, text: "", kind: .binary(Int64(data.count)))
                tabs.append(tab)
                activeTabID = tab.id
                lastError = nil
                return
            }
            let text: String
            let usedEncoding: String.Encoding
            if let utf8 = String(data: data, encoding: .utf8) {
                text = utf8
                usedEncoding = .utf8
            } else if let latin1 = String(data: data, encoding: .isoLatin1) {
                text = latin1
                usedEncoding = .isoLatin1
            } else {
                text = ""
                usedEncoding = .utf8
            }
            let tab = EditorTab(id: url, text: text, kind: .text, encodingRawValue: usedEncoding.rawValue)
            tabs.append(tab)
            activeTabID = tab.id
            lastError = nil
        } catch {
            lastError = .openFile(name: url.lastPathComponent, detail: error.localizedDescription)
        }
    }

    func updateText(_ newText: String, for tabID: URL) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }),
              tabs[idx].isEditableText else { return }
        tabs[idx].text = newText
        tabs[idx].isDirty = true
    }

    func saveTab(_ id: URL) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }),
              tabs[idx].isEditableText else { return }
        do {
            let enc = String.Encoding(rawValue: tabs[idx].encodingRawValue)
            try tabs[idx].text.write(to: tabs[idx].url, atomically: true, encoding: enc)
            tabs[idx].isDirty = false
            clearDraft(for: tabs[idx].url)
            lastError = nil
            refreshGitStatus()
        } catch {
            lastError = .saveFailed(error.localizedDescription)
        }
    }

    func saveActiveTab() {
        guard let id = activeTabID else { return }
        saveTab(id)
    }

    func saveAndCloseTab(_ id: URL) {
        saveTab(id)
        if let tab = tabs.first(where: { $0.id == id }), !tab.isDirty {
            closeTab(id)
        }
    }

    func closeTab(_ id: URL) {
        tabs.removeAll { $0.id == id }
        if activeScopedFiles.remove(id) != nil {
            id.stopAccessingSecurityScopedResource()
        }
        if activeTabID == id {
            activeTabID = tabs.last?.id
        }
    }

    func closeOtherTabs(keeping keepID: URL, includeDirty: Bool = false) {
        let toRemove = tabs.filter { $0.id != keepID && (includeDirty || !$0.isDirty) }.map(\.id)
        for id in toRemove {
            closeTab(id)
        }
        activeTabID = keepID
    }

    func closeAllTabs(includeDirty: Bool = false) {
        let toRemove = tabs.filter { includeDirty || !$0.isDirty }.map(\.id)
        for id in toRemove {
            closeTab(id)
        }
    }

    // MARK: - Unsaved Draft Autosave / Recovery (ED-02)

    private var draftsDirectoryURL: URL? {
        guard let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = appSupport.appendingPathComponent("Drafts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func draftFileURL(for fileURL: URL) -> URL? {
        guard let dir = draftsDirectoryURL else { return nil }
        let safeKey = Data(fileURL.standardizedFileURL.path.utf8).base64EncodedString()
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "+", with: "-")
        return dir.appendingPathComponent("\(safeKey).draft")
    }

    func saveDirtyDrafts() {
        for tab in tabs where tab.isDirty && tab.isEditableText {
            guard let draftURL = draftFileURL(for: tab.url) else { continue }
            try? tab.text.write(to: draftURL, atomically: true, encoding: .utf8)
        }
    }

    func clearDraft(for fileURL: URL) {
        guard let draftURL = draftFileURL(for: fileURL) else { return }
        try? FileManager.default.removeItem(at: draftURL)
    }

    func restoreDraftIfPresent(for fileURL: URL) -> String? {
        guard let draftURL = draftFileURL(for: fileURL),
              FileManager.default.fileExists(atPath: draftURL.path) else { return nil }
        return try? String(contentsOf: draftURL, encoding: .utf8)
    }

    func moveTab(id: URL, offset: Int) {
        guard let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        let dest = idx + offset
        guard dest >= 0 && dest < tabs.count else { return }
        tabs.swapAt(idx, dest)
    }

    static func isLikelyTextFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if imageExtensions.contains(ext) || binaryExtensions.contains(ext) {
            return false
        }
        return true
    }
}
