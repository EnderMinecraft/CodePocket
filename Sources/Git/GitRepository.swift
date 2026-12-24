import Foundation
import SwiftGitX

/// Gom toàn bộ thao tác Git vào actor để đảm bảo thread-safety cho libgit2.
actor GitRepository {
    let localURL: URL

    init(localURL: URL) {
        self.localURL = Self.findRepositoryRoot(startingAt: localURL) ?? localURL
    }

    /// Tìm thư mục gốc Git repo gần nhất (đi ngược lên cha nếu đang ở subfolder).
    static func findRepositoryRoot(startingAt url: URL) -> URL? {
        var current = url.standardizedFileURL
        let fm = FileManager.default
        while true {
            let dotGit = current.appendingPathComponent(".git")
            if fm.fileExists(atPath: dotGit.path) {
                return current
            }
            if current.pathComponents.count <= 1 {
                break
            }
            let parent = current.deletingLastPathComponent()
            if parent.path == current.path {
                break
            }
            current = parent
        }
        return nil
    }


    /// Định dạng lỗi SwiftGitXError kèm thông điệp libgit2 thật thay vì "error 1".
    static func formatError(_ error: Error) -> String {
        if let gitError = error as? SwiftGitXError {
            let op = gitError.operation?.rawValue ?? "git"
            return "[\(op)] \(gitError.message) (code: \(gitError.code.rawValue), \(gitError.category))"
        }
        return error.localizedDescription
    }

    /// Clone một remote repository bằng SwiftGitX 0.4.0.
    static func cloneRepository(from remoteURL: URL, to destinationURL: URL) async throws {
        _ = try await Repository.clone(from: remoteURL, to: destinationURL)
    }

    /// Đọc thật .git/HEAD, .git/config và danh sách branch cục bộ bằng pure Swift.
    func readRepoInfo() -> GitRepoInfo {
        let dotGitURL = localURL.appendingPathComponent(".git")
        guard FileManager.default.fileExists(atPath: dotGitURL.path) else {
            return GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil, branches: [])
        }
        var isDir: ObjCBool = false
        let gitDir: URL
        if FileManager.default.fileExists(atPath: dotGitURL.path, isDirectory: &isDir), !isDir.boolValue,
           let raw = try? String(contentsOf: dotGitURL, encoding: .utf8),
           raw.hasPrefix("gitdir:") {
            let target = raw.dropFirst("gitdir:".count).trimmingCharacters(in: .whitespacesAndNewlines)
            if target.hasPrefix("/") {
                gitDir = URL(fileURLWithPath: target, isDirectory: true)
            } else {
                gitDir = localURL.appendingPathComponent(target, isDirectory: true).standardizedFileURL
            }
        } else {
            gitDir = dotGitURL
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

        let headsDir = gitDir.appendingPathComponent("refs/heads", isDirectory: true)
        let branches = listBranches(under: headsDir, prefix: "").sorted()
        return GitRepoInfo(isRepository: true, branch: branch, remoteURL: remoteURL, branches: branches)
    }

    private func listBranches(under dir: URL, prefix: String) -> [String] {
        guard let entries = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        var result: [String] = []
        for entry in entries {
            let isDir = (try? entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            let name = prefix.isEmpty ? entry.lastPathComponent : "\(prefix)/\(entry.lastPathComponent)"
            if isDir {
                result.append(contentsOf: listBranches(under: entry, prefix: name))
            } else {
                result.append(name)
            }
        }
        return result
    }

    /// Đọc lịch sử commit gần đây từ .git/logs/HEAD (nhanh, an toàn, không block UI).
    func readRecentCommits(limit: Int = 20) -> [CommitNode] {
        let logURL = localURL.appendingPathComponent(".git/logs/HEAD")
        guard let raw = try? String(contentsOf: logURL, encoding: .utf8) else { return [] }
        let lines = raw.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        var nodes: [CommitNode] = []
        for line in lines.reversed().prefix(limit) {
            let parts = line.components(separatedBy: "\t")
            guard parts.count >= 2 else { continue }
            let message = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let tokens = parts[0].split(separator: " ")
            guard tokens.count >= 4 else { continue }
            let fullHash = String(tokens[1])
            let shortHash = String(fullHash.prefix(7))
            let author = String(tokens[2])
            let timestamp = Double(tokens[tokens.count - 2]) ?? Date().timeIntervalSince1970
            nodes.append(
                CommitNode(
                    id: fullHash + message,
                    shortHash: shortHash,
                    message: message,
                    author: author,
                    date: Date(timeIntervalSince1970: timestamp)
                )
            )
        }
        return nodes
    }

    /// Trạng thái file thật qua `repo.diff(to: .workingTree)` của SwiftGitX 0.4.0.
    func fetchStatus() async throws -> [FileStatus] {
        let repo = try Repository(at: localURL)
        let diff = try repo.diff(to: .workingTree)
        var byPath: [String: FileStatus] = [:]

        for delta in diff.changes {
            let path = delta.newFile.path.isEmpty ? delta.oldFile.path : delta.newFile.path
            guard !path.isEmpty else { continue }
            let kind: FileChangeKind
            switch delta.type {
            case .added:
                kind = .added
            case .deleted:
                kind = .deleted
            case .untracked:
                kind = .untracked
            default:
                kind = .modified
            }
            byPath[path] = FileStatus(path: path, kind: kind, isStaged: false)
        }

        return byPath.values.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    /// Diff thật so với HEAD qua `SwiftGitX` `repo.diff(to: .workingTree)` & `repo.patch(from:)`.
    func fetchDiff(for path: String) async throws -> String {
        let repo = try Repository(at: localURL)
        let diff = try repo.diff(to: .workingTree)

        if let patch = diff.patches.first(where: { $0.delta.newFile.path == path || $0.delta.oldFile.path == path }) {
            return formatPatch(patch)
        }
        if let delta = diff.changes.first(where: { $0.newFile.path == path || $0.oldFile.path == path }),
           let patch = try repo.patch(from: delta) {
            return formatPatch(patch)
        }
        return ""
    }

    private func formatPatch(_ patch: Patch) -> String {
        var lines: [String] = []
        let oldPath = patch.delta.oldFile.path
        let newPath = patch.delta.newFile.path
        lines.append("--- a/\(oldPath.isEmpty ? newPath : oldPath)")
        lines.append("+++ b/\(newPath.isEmpty ? oldPath : newPath)")

        for hunk in patch.hunks {
            lines.append(hunk.header.trimmingCharacters(in: .newlines))
            for line in hunk.lines {
                let text = line.content.hasSuffix("\n") ? String(line.content.dropLast()) : line.content
                lines.append("\(line.type.rawValue)\(text)")
            }
        }
        return lines.joined(separator: "\n")
    }

    func stage(path: String) async throws {
        let repo = try Repository(at: localURL)
        try repo.add(path: path)
    }

    func stageAll() async throws {
        let repo = try Repository(at: localURL)
        try repo.add(path: ".")
    }

    func commit(message: String, authorName: String, authorEmail: String) async throws {
        let repo = try Repository(at: localURL)
        try repo.commit(message: message)
    }

    func switchBranch(to branchName: String) async throws {
        let repo = try Repository(at: localURL)
        let branch = try repo.branch.get(named: branchName)
        try repo.switch(to: branch)
    }

    func push() async throws {
        let repo = try Repository(at: localURL)
        try await repo.push()
    }

    /// Fetch từ remote (`SwiftGitX 0.4.0` chưa bọc sẵn `pull` merge cao cấp).
    func fetchRemote() async throws {
        let repo = try Repository(at: localURL)
        try await repo.fetch()
    }
}
