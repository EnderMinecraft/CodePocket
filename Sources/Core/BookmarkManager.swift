import Foundation

enum BookmarkManager {
    private static let lastWorkspaceKey = "lastWorkspaceBookmark"

    static func save(_ url: URL) {
        guard let data = try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        UserDefaults.standard.set(data, forKey: lastWorkspaceKey)
    }

    static func restore() -> URL? {
        guard let data = UserDefaults.standard.data(forKey: lastWorkspaceKey) else {
            return nil
        }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return nil }

        _ = url.startAccessingSecurityScopedResource()
        if isStale {
            save(url)
        }
        return url
    }
}
