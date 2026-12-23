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

    init() {
        if let restored = BookmarkManager.restore() {
            rootURL = restored
            reloadTree()
        }
    }

    func openFolder(_ url: URL) {
        _ = url.startAccessingSecurityScopedResource()
        BookmarkManager.save(url)
        rootURL = url
        reloadTree()
    }

    func reloadTree() {
        guard let rootURL else { return }
        tree = loadChildren(of: rootURL)
    }

    private func loadChildren(of folder: URL) -> [FileNode] {
        let fm = FileManager.default
        guard let items = try? fm.contentsOfDirectory(
            at: folder,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return items.compactMap { url in
            let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return FileNode(
                id: url,
                name: url.lastPathComponent,
                isDirectory: isDir,
                children: isDir ? loadChildren(of: url) : nil
            )
        }
        .sorted {
            if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
            return $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    func openFile(_ url: URL) {
        if let existing = tabs.first(where: { $0.id == url }) {
            activeTabID = existing.id
            return
        }
        let text = (try? String(contentsOf: url, encoding: .utf8)) ?? ""
        let tab = EditorTab(id: url, text: text)
        tabs.append(tab)
        activeTabID = tab.id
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
        } catch {
            print("Save failed:", error)
        }
    }

    func closeTab(_ id: URL) {
        tabs.removeAll { $0.id == id }
        if activeTabID == id {
            activeTabID = tabs.last?.id
        }
    }
}
