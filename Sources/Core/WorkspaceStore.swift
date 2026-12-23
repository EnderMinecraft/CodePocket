import Foundation
import SwiftUI

struct FileNode: Identifiable, Hashable {
    let id: URL
    let name: String
    let isDirectory: Bool
    var children: [FileNode]?

    var url: URL { id }
}

struct EditorTab: Identifiable, Equatable {
    let id: URL
    var url: URL { id }
    var name: String { url.lastPathComponent }
    var text: String
    var isDirty: Bool = false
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

    private var activeScopedURL: URL?
    private var activeScopedFiles: Set<URL> = []

    init() {
        if let restored = BookmarkManager.restore() {
            activeScopedURL = restored
            rootURL = restored
            reloadTree()
        }
    }

    func openFolder(_ url: URL) {
        if let old = activeScopedURL, old != url {
            old.stopAccessingSecurityScopedResource()
        }
        if url.startAccessingSecurityScopedResource() {
            activeScopedURL = url
        }
        BookmarkManager.save(url)
        rootURL = url
        lastError = nil
        reloadTree()
    }

    func reloadTree() {
        guard let rootURL else {
            tree = []
            return
        }
        do {
            tree = try loadChildren(of: rootURL)
            lastError = nil
        } catch {
            tree = []
            lastError = .readFolder(error.localizedDescription)
        }
    }

    private func loadChildren(of folder: URL) throws -> [FileNode] {
        let fm = FileManager.default
        let items = try fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        return items.map { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let subChildren = isDir ? (try? loadChildren(of: url)) : nil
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
        guard let rootPath = rootURL?.path else { return url.lastPathComponent }
        if url.path.hasPrefix(rootPath) {
            let trimmed = String(url.path.dropFirst(rootPath.count))
            return trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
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
            // Cập nhật tab đang mở nếu trùng file
            if let idx = tabs.firstIndex(where: { $0.id == node.url }) {
                let text = tabs[idx].text
                let isDirty = tabs[idx].isDirty
                tabs[idx] = EditorTab(id: newURL, text: text, isDirty: isDirty)
                if activeTabID == node.url {
                    activeTabID = newURL
                }
            }
            reloadTree()
        } catch {
            lastError = .rename(error.localizedDescription)
        }
    }

    func deleteNode(_ node: FileNode) {
        do {
            try FileManager.default.removeItem(at: node.url)
            closeTab(node.url)
            reloadTree()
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

    func openFile(_ url: URL) {
        if let existing = tabs.first(where: { $0.id == url }) {
            activeTabID = existing.id
            return
        }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let tab = EditorTab(id: url, text: text)
            tabs.append(tab)
            activeTabID = tab.id
            lastError = nil
        } catch {
            if let data = try? Data(contentsOf: url),
               let fallback = String(data: data, encoding: .isoLatin1) {
                let tab = EditorTab(id: url, text: fallback)
                tabs.append(tab)
                activeTabID = tab.id
                lastError = nil
            } else {
                lastError = .openFile(name: url.lastPathComponent, detail: error.localizedDescription)
            }
        }
    }

    func updateText(_ newText: String, for tabID: URL) {
        guard let idx = tabs.firstIndex(where: { $0.id == tabID }) else { return }
        tabs[idx].text = newText
        tabs[idx].isDirty = true
    }

    func saveActiveTab() {
        guard let id = activeTabID,
              let idx = tabs.firstIndex(where: { $0.id == id }) else { return }
        do {
            try tabs[idx].text.write(to: tabs[idx].url, atomically: true, encoding: .utf8)
            tabs[idx].isDirty = false
            lastError = nil
        } catch {
            lastError = .saveFailed(error.localizedDescription)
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
}
