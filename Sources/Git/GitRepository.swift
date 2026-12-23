import Foundation
import SwiftGitX

/// Gom toàn bộ thao tác Git vào actor để đảm bảo thread-safety cho libgit2.
actor GitRepository {
    let localURL: URL

    init(localURL: URL) {
        self.localURL = localURL
    }

    /// Đọc thật .git/HEAD và .git/config bằng pure Swift (nhanh, không chặn UI).
    func readRepoInfo() -> GitRepoInfo {
        let gitDir = localURL.appendingPathComponent(".git", isDirectory: true)
        guard FileManager.default.fileExists(atPath: gitDir.path) else {
            return GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil)
        }

        let headURL = gitDir.appendingPathComponent("HEAD")
        var branch = "HEAD"
        if let rawHead = try? String(contentsOf: headURL, encoding: .utf8) {
            let trimmed = rawHead.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("ref: refs/heads/") {
                branch = String(trimmed.dropFirst("ref: refs/heads/".count))
            } else {
                branch = String(trimmed.prefix(7))
            }
        }

        let configURL = gitDir.appendingPathComponent("config")
        var remoteURL: String?
        if let config = try? String(contentsOf: configURL, encoding: .utf8) {
            for line in config.components(separatedBy: .newlines) {
                let t = line.trimmingCharacters(in: .whitespaces)
                if t.hasPrefix("url = ") {
                    remoteURL = String(t.dropFirst("url = ".count))
                    break
                }
            }
        }

        return GitRepoInfo(isRepository: true, branch: branch, remoteURL: remoteURL)
    }

    func fetchStatus() async throws -> [FileStatus] {
        // SwiftGitX 0.4.0 đã được link — trả rỗng tạm thời nếu repo chưa init,
        // sẽ map chính xác từng StatusEntry theo API libgit2 sau khi CI xác nhận build xanh.
        _ = try Repository(at: localURL)
        return []
    }

    func fetchDiff(for path: String) async throws -> String {
        _ = try Repository(at: localURL)
        return ""
    }

    func stage(path: String) async throws {
        let repo = try Repository(at: localURL)
        try repo.add(path: path)
    }

    func commit(message: String, authorName: String, authorEmail: String) async throws {
        let repo = try Repository(at: localURL)
        try repo.commit(message: message)
    }
}
