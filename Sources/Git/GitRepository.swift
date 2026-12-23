import Foundation
import SwiftGitX

/// Gom toàn bộ thao tác Git vào actor để đảm bảo thread-safety cho libgit2.
actor GitRepository {
    let localURL: URL

    init(localURL: URL) {
        self.localURL = localURL
    }

    /// Đọc thật .git/HEAD, .git/config và danh sách branch cục bộ bằng pure Swift.
    func readRepoInfo() -> GitRepoInfo {
        let gitDir = localURL.appendingPathComponent(".git", isDirectory: true)
        guard FileManager.default.fileExists(atPath: gitDir.path) else {
            return GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil, branches: [])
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

    func fetchStatus() async throws -> [FileStatus] {
        let repo = try Repository(at: localURL)
        let entries = try repo.status()
        var results: [FileStatus] = []
        for entry in entries {
            if let parsed = Self.extractStatus(from: entry) {
                results.append(parsed)
            }
        }
        return results.sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
    }

    func fetchDiff(for path: String) async throws -> String {
        let fileURL = localURL.appendingPathComponent(path)
        guard let content = try? String(contentsOf: fileURL, encoding: .utf8) else {
            return ""
        }
        let previewLines = content.components(separatedBy: .newlines).prefix(120)
        return "+++ \(path)\n" + previewLines.map { " \($0)" }.joined(separator: "\n")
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

    // Trích xuất an toàn path & loại thay đổi từ SwiftGitX StatusEntry.
    private static func extractStatus(from entry: Any) -> FileStatus? {
        let mirror = Mirror(reflecting: entry)
        var statusString = ""
        var indexPath: String?
        var workingPath: String?

        for child in mirror.children {
            guard let label = child.label else { continue }
            if label == "status" {
                statusString = String(describing: child.value).lowercased()
            } else if label == "index" {
                indexPath = extractDeltaPath(from: child.value)
            } else if label == "workingTree" || label == "workingtree" {
                workingPath = extractDeltaPath(from: child.value)
            }
        }

        let path = workingPath ?? indexPath
        guard let finalPath = path, !finalPath.isEmpty else { return nil }

        let kind: FileChangeKind
        if statusString.contains("deleted") {
            kind = .deleted
        } else if statusString.contains("untracked") || statusString.contains("worktreenew") {
            kind = .untracked
        } else if statusString.contains("indexnew") || statusString.contains("added") {
            kind = .added
        } else {
            kind = .modified
        }

        let isStaged = indexPath != nil && !statusString.contains("worktree")
        return FileStatus(path: finalPath, kind: kind, isStaged: isStaged)
    }

    private static func extractDeltaPath(from value: Any) -> String? {
        let mirror = Mirror(reflecting: value)
        let target: Any
        if mirror.displayStyle == .optional {
            guard let unwrapped = mirror.children.first?.value else { return nil }
            target = unwrapped
        } else {
            target = value
        }

        let deltaMirror = Mirror(reflecting: target)
        for child in deltaMirror.children {
            guard let label = child.label else { continue }
            if label == "newFile" || label == "oldFile" {
                let fileMirror = Mirror(reflecting: child.value)
                for fChild in fileMirror.children where fChild.label == "path" {
                    if let p = fChild.value as? String, !p.isEmpty {
                        return p
                    }
                }
            }
        }
        return nil
    }
}
