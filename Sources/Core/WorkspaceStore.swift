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

@MainActor
final class WorkspaceStore: ObservableObject {
    @Published var rootURL: URL?
    @Published var tree: [FileNode] = []
    @Published var tabs: [EditorTab] = []
    @Published var activeTabID: URL?
    @Published var lastError: String?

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
        let granted = url.startAccessingSecurityScopedResource()
        if granted {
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
            lastError = "Không đọc được thư mục: \(error.localizedDescription)"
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

    func createNewFile(named rawName: String) {
        guard let rootURL else { return }
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let target = rootURL.appendingPathComponent(name)
        do {
            if !FileManager.default.fileExists(atPath: target.path) {
                try "".write(to: target, atomically: true, encoding: .utf8)
            }
            reloadTree()
            openFile(target)
        } catch {
            lastError = "Không tạo được file: \(error.localizedDescription)"
        }
    }


    func openSingleFile(_ url: URL) {
        let granted = url.startAccessingSecurityScopedResource()
        if granted {
            // Lưu tạm để còn quyền ghi khi bấm Lưu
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
            // Fallback Latin-1 / thông báo rõ nếu là file nhị phân
            if let data = try? Data(contentsOf: url),
               let fallback = String(data: data, encoding: .isoLatin1) {
                let tab = EditorTab(id: url, text: fallback)
                tabs.append(tab)
                activeTabID = tab.id
                lastError = nil
            } else {
                lastError = "Không mở được file \(url.lastPathComponent): \(error.localizedDescription)"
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
            lastError = "Lưu thất bại: \(error.localizedDescription)"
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
