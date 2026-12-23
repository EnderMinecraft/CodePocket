import Foundation

/// Gom toàn bộ thao tác Git vào actor để an toàn thread khi gắn libgit2.xcframework.
actor GitRepository {
    let localURL: URL

    init(localURL: URL) {
        self.localURL = localURL
    }

    /// Đọc thật .git/HEAD và .git/config bằng pure Swift (không cần libgit2).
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
        // TODO: Thay bằng git_status_list_new khi đã link libgit2.xcframework
        return []
    }

    func fetchDiff(for path: String) async throws -> String {
        // TODO: Thay bằng git_diff_index_to_workdir khi đã link libgit2.xcframework
        return ""
    }

    func stage(path: String) async throws {
        throw GitError.engineNotLinked
    }

    func commit(message: String, authorName: String, authorEmail: String) async throws {
        throw GitError.engineNotLinked
    }
}
