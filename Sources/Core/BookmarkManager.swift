import Foundation

struct RecentWorkspace: Identifiable, Codable, Equatable {
    let id: String
    let name: String
    let bookmarkData: Data
    let lastOpened: Date
}

enum BookmarkManager {
    private static let lastWorkspaceKey = "lastWorkspaceBookmark"
    private static let recentWorkspacesKey = "recentWorkspaceBookmarks"
    private static let maxRecents = 5

    static func save(_ url: URL) {
        guard let data = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        UserDefaults.standard.set(data, forKey: lastWorkspaceKey)
        saveRecent(url: url, bookmarkData: data)
    }

    static func restore() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: lastWorkspaceKey) else {
            return nil
        }
        return resolve(data, refreshKey: true)
    }

    static func loadRecents() -> [RecentWorkspace] {
        guard let data = UserDefaults.standard.data(forKey: recentWorkspacesKey),
              let decoded = try? JSONDecoder().decode([RecentWorkspace].self, from: data) else {
            return []
        }
        return decoded
    }

    static func resolveRecent(_ item: RecentWorkspace) -> URL? {
        resolve(item.bookmarkData, refreshKey: true)
    }

    static func removeRecent(id: String) {
        var items = loadRecents()
        items.removeAll { $0.id == id }
        persistRecents(items)
    }

    static func clearRecents() {
        UserDefaults.standard.removeObject(forKey: recentWorkspacesKey)
    }

    private static func saveRecent(url: URL, bookmarkData: Data) {
        var items = loadRecents()
        let key = url.standardizedFileURL.path
        items.removeAll { $0.id == key }
        items.insert(
            RecentWorkspace(
                id: key,
                name: url.lastPathComponent,
                bookmarkData: bookmarkData,
                lastOpened: Date()
            ),
            at: 0
        )
        if items.count > maxRecents {
            items = Array(items.prefix(maxRecents))
        }
        persistRecents(items)
    }

    private static func persistRecents(_ items: [RecentWorkspace]) {
        if let encoded = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(encoded, forKey: recentWorkspacesKey)
        }
    }

    private static func resolve(_ data: Data, refreshKey: Bool) -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }

        _ = url.startAccessingSecurityScopedResource()
        if isStale && refreshKey {
            save(url)
        }
        return url
    }
}
