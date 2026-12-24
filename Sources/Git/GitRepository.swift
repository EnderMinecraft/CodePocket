import Foundation
import SwiftGitX
import libgit2

/// Box truyền PAT token vào C callback của libgit2 (chỉ sống trong scope call).
private final class GitCredentialContext {
    let token: String
    var attempted = false
    init(token: String) {
        self.token = token
    }
}

private let gitPATCredentialCallback: git_credential_acquire_cb = { out, url, usernameFromURL, allowedTypes, payload in
    guard let out, let payload else {
        return GIT_PASSTHROUGH.rawValue
    }
    let ctx = Unmanaged<GitCredentialContext>.fromOpaque(payload).takeUnretainedValue()
    // Tránh lặp vô hạn nếu server từ chối token (401/403).
    if ctx.attempted {
        return GIT_EAUTH.rawValue
    }
    guard (allowedTypes & GIT_CREDENTIAL_USERPASS_PLAINTEXT.rawValue) != 0 else {
        return GIT_PASSTHROUGH.rawValue
    }
    ctx.attempted = true
    let user = usernameFromURL.map { String(cString: $0) } ?? "x-access-token"
    return git_credential_userpass_plaintext_new(out, user, ctx.token)
}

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

    private static func lastLibgit2Error(operation: String, status: Int32) -> NSError {
        let msg: String
        if let err = git_error_last(), let cMsg = err.pointee.message {
            msg = String(cString: cMsg)
        } else {
            msg = "libgit2 error"
        }
        return NSError(
            domain: "NotVSCode.Git",
            code: Int(status),
            userInfo: [NSLocalizedDescriptionKey: "[\(operation)] \(msg) (code: \(status))"]
        )
    }

    private static func lookupToken(for remoteURLString: String?) -> String? {
        guard let remoteURLString,
              let url = URL(string: remoteURLString),
              let host = url.host, !host.isEmpty else {
            return nil
        }
        let token = GitAuthProvider().token(for: host)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return (token?.isEmpty == false) ? token : nil
    }

    /// Clone một remote repository, tự gửi PAT từ Keychain nếu có (GIT-04).
    static func cloneRepository(from remoteURL: URL, to destinationURL: URL, token: String? = nil) async throws {
        let resolvedToken = token ?? lookupToken(for: remoteURL.absoluteString)
        if let resolvedToken {
            try await Task.detached(priority: .userInitiated) {
                git_libgit2_init()
                defer { git_libgit2_shutdown() }

                var cloneOptions = git_clone_options()
                git_clone_options_init(&cloneOptions, UInt32(GIT_CLONE_OPTIONS_VERSION))
                cloneOptions.checkout_opts.checkout_strategy = GIT_CHECKOUT_SAFE.rawValue

                let credCtx = GitCredentialContext(token: resolvedToken)
                cloneOptions.fetch_opts.callbacks.credentials = gitPATCredentialCallback
                cloneOptions.fetch_opts.callbacks.payload = Unmanaged.passUnretained(credCtx).toOpaque()

                var repoPtr: OpaquePointer?
                let status = withExtendedLifetime(credCtx) {
                    git_clone(&repoPtr, remoteURL.absoluteString, destinationURL.path, &cloneOptions)
                }
                if let repoPtr {
                    git_repository_free(repoPtr)
                }
                if status < 0 {
                    throw Self.lastLibgit2Error(operation: "clone", status: status)
                }
            }.value
        } else {
            _ = try await Repository.clone(from: remoteURL, to: destinationURL)
        }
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

    /// Đọc lịch sử commit gần đây từ .git/logs/HEAD.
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

    /// Trạng thái đầy đủ (staged, modified, untracked, deleted) qua `repo.status()` (GIT-03).
    func fetchStatus() async throws -> [FileStatus] {
        let repo = try Repository(at: localURL)
        let entries = try repo.status()
        var results: [FileStatus] = []

        for entry in entries {
            // Staged (HEAD -> index)
            if let delta = entry.index {
                let path = delta.newFile.path.isEmpty ? delta.oldFile.path : delta.newFile.path
                if !path.isEmpty {
                    let kind: FileChangeKind
                    if entry.status.contains(.indexNew) {
                        kind = .added
                    } else if entry.status.contains(.indexDeleted) {
                        kind = .deleted
                    } else {
                        kind = .modified
                    }
                    results.append(FileStatus(path: path, kind: kind, isStaged: true))
                }
            }
            // Unstaged (index -> working tree)
            if let delta = entry.workingTree {
                let path = delta.newFile.path.isEmpty ? delta.oldFile.path : delta.newFile.path
                if !path.isEmpty {
                    let kind: FileChangeKind
                    if entry.status.contains(.workingTreeNew) {
                        kind = .untracked
                    } else if entry.status.contains(.workingTreeDeleted) {
                        kind = .deleted
                    } else {
                        kind = .modified
                    }
                    results.append(FileStatus(path: path, kind: kind, isStaged: false))
                }
            }
        }

        return results.sorted {
            if $0.isStaged != $1.isStaged { return $0.isStaged }
            return $0.path.localizedStandardCompare($1.path) == .orderedAscending
        }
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

    /// Stage một file; hỗ trợ cả file bị xóa bằng `git_index_remove_bypath` (GIT-03).
    func stage(path: String, isDeleted: Bool = false) async throws {
        if isDeleted {
            try removeFromIndex(paths: [path])
        } else {
            let repo = try Repository(at: localURL)
            try repo.add(path: path)
        }
    }

    /// Stage toàn bộ thay đổi (sửa, mới, xóa) mà không gọi `add(".")` (GIT-01).
    func stageAll() async throws {
        let unstaged = try await fetchStatus().filter { !$0.isStaged }
        guard !unstaged.isEmpty else { return }

        let toAdd = unstaged.filter { $0.kind != .deleted }.map(\.path)
        let toRemove = unstaged.filter { $0.kind == .deleted }.map(\.path)

        if !toAdd.isEmpty {
            let repo = try Repository(at: localURL)
            try repo.add(paths: toAdd)
        }
        if !toRemove.isEmpty {
            try removeFromIndex(paths: toRemove)
        }
    }

    private func removeFromIndex(paths: [String]) throws {
        git_libgit2_init()
        defer { git_libgit2_shutdown() }

        var repoPtr: OpaquePointer?
        var status = git_repository_open(&repoPtr, localURL.path)
        guard status == 0, let repoPtr else {
            throw Self.lastLibgit2Error(operation: "open", status: status)
        }
        defer { git_repository_free(repoPtr) }

        var indexPtr: OpaquePointer?
        status = git_repository_index(&indexPtr, repoPtr)
        guard status == 0, let indexPtr else {
            throw Self.lastLibgit2Error(operation: "index", status: status)
        }
        defer { git_index_free(indexPtr) }

        for path in paths {
            status = git_index_remove_bypath(indexPtr, path)
            if status < 0 {
                throw Self.lastLibgit2Error(operation: "remove", status: status)
            }
        }
        status = git_index_write(indexPtr)
        if status < 0 {
            throw Self.lastLibgit2Error(operation: "indexWrite", status: status)
        }
    }

    /// Commit kèm ghi `user.name` và `user.email` vào repo config trước khi commit (GIT-02).
    func commit(message: String, authorName: String, authorEmail: String) async throws {
        let repo = try Repository(at: localURL)
        let cleanName = authorName.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanEmail = authorEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty {
            try repo.config.set("user.name", to: cleanName)
        }
        if !cleanEmail.isEmpty {
            try repo.config.set("user.email", to: cleanEmail)
        }
        try repo.commit(message: message)
    }

    func switchBranch(to branchName: String) async throws {
        let repo = try Repository(at: localURL)
        let branch = try repo.branch.get(named: branchName)
        try repo.switch(to: branch)
    }

    /// Push nhánh hiện tại lên remote `origin`, tự truyền PAT từ Keychain nếu có (GIT-04).
    func push(token: String? = nil) async throws {
        let info = readRepoInfo()
        let resolvedToken = token ?? Self.lookupToken(for: info.remoteURL)
        if let resolvedToken {
            let repoPath = localURL.path
            let branch = info.branch
            try await Task.detached(priority: .userInitiated) {
                git_libgit2_init()
                defer { git_libgit2_shutdown() }

                var repoPtr: OpaquePointer?
                var status = git_repository_open(&repoPtr, repoPath)
                guard status == 0, let repoPtr else {
                    throw Self.lastLibgit2Error(operation: "push", status: status)
                }
                defer { git_repository_free(repoPtr) }

                var remotePtr: OpaquePointer?
                status = git_remote_lookup(&remotePtr, repoPtr, "origin")
                guard status == 0, let remotePtr else {
                    throw Self.lastLibgit2Error(operation: "push", status: status)
                }
                defer { git_remote_free(remotePtr) }

                var pushOptions = git_push_options()
                git_push_options_init(&pushOptions, UInt32(GIT_PUSH_OPTIONS_VERSION))

                let credCtx = GitCredentialContext(token: resolvedToken)
                pushOptions.callbacks.credentials = gitPATCredentialCallback
                pushOptions.callbacks.payload = Unmanaged.passUnretained(credCtx).toOpaque()

                let refspec = "refs/heads/\(branch):refs/heads/\(branch)"
                status = refspec.withCString { cRefspec in
                    var mutablePtr: UnsafeMutablePointer<CChar>? = UnsafeMutablePointer(mutating: cRefspec)
                    return withUnsafeMutablePointer(to: &mutablePtr) { arrayPtr in
                        var strArray = git_strarray(strings: arrayPtr, count: 1)
                        return withExtendedLifetime(credCtx) {
                            git_remote_push(remotePtr, &strArray, &pushOptions)
                        }
                    }
                }
                if status < 0 {
                    throw Self.lastLibgit2Error(operation: "push", status: status)
                }
            }.value
        } else {
            let repo = try Repository(at: localURL)
            try await repo.push()
        }
    }

    /// Fetch từ remote `origin`, tự truyền PAT từ Keychain nếu có (GIT-04).
    func fetchRemote(token: String? = nil) async throws {
        let info = readRepoInfo()
        let resolvedToken = token ?? Self.lookupToken(for: info.remoteURL)
        if let resolvedToken {
            let repoPath = localURL.path
            try await Task.detached(priority: .userInitiated) {
                git_libgit2_init()
                defer { git_libgit2_shutdown() }

                var repoPtr: OpaquePointer?
                var status = git_repository_open(&repoPtr, repoPath)
                guard status == 0, let repoPtr else {
                    throw Self.lastLibgit2Error(operation: "fetch", status: status)
                }
                defer { git_repository_free(repoPtr) }

                var remotePtr: OpaquePointer?
                status = git_remote_lookup(&remotePtr, repoPtr, "origin")
                guard status == 0, let remotePtr else {
                    throw Self.lastLibgit2Error(operation: "fetch", status: status)
                }
                defer { git_remote_free(remotePtr) }

                var fetchOptions = git_fetch_options()
                git_fetch_options_init(&fetchOptions, UInt32(GIT_FETCH_OPTIONS_VERSION))

                let credCtx = GitCredentialContext(token: resolvedToken)
                fetchOptions.callbacks.credentials = gitPATCredentialCallback
                fetchOptions.callbacks.payload = Unmanaged.passUnretained(credCtx).toOpaque()

                status = withExtendedLifetime(credCtx) {
                    git_remote_fetch(remotePtr, nil, &fetchOptions, nil)
                }
                if status < 0 {
                    throw Self.lastLibgit2Error(operation: "fetch", status: status)
                }
            }.value
        } else {
            let repo = try Repository(at: localURL)
            try await repo.fetch()
        }
    }
}
