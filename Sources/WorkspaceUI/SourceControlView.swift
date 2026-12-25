import SwiftUI

struct SourceControlView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    var isEmbedded: Bool = false

    @State private var info = GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil, branches: [])
    @State private var statuses: [FileStatus] = []
    @State private var commits: [CommitNode] = []
    @State private var commitMessage = ""
    @AppStorage("gitAuthorName") private var authorName = ""
    @AppStorage("gitAuthorEmail") private var authorEmail = ""
    @State private var host = "github.com"
    @State private var token = ""
    @State private var tokenSavedNotice = false
    @State private var statusNotice: String?
    @State private var errorMessage: String?
    @State private var isWorking = false

    // Clone fields
    @State private var cloneURLString = ""
    @State private var cloneFolderName = ""

    private let auth = GitAuthProvider()

    var body: some View {
        if isEmbedded {
            formContent
                .navigationTitle(settings.s(.sourceControlTitle))
                .navigationBarTitleDisplayMode(.inline)
                .compatNavigationContainer()
        } else {
            formContent
                .navigationTitle(settings.s(.sourceControlTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.s(.done)) { dismiss() }
                    }
                }
                .compatNavigationContainer()
        }
    }

    private var formContent: some View {
        Form {
            if let rawRoot = store.rootURL {
                let rootURL = GitRepository.findRepositoryRoot(startingAt: rawRoot) ?? rawRoot
                Section(rootURL.lastPathComponent) {
                    if info.isRepository {
                        CompatLabeledRow(settings.s(.gitBranch)) {
                            Text(info.branch)
                                .font(.compatMono(.caption))
                        }
                        if let remote = info.remoteURL {
                            CompatLabeledRow(settings.s(.gitRemote)) {
                                Text(remote)
                                    .font(.compatMono(.caption))
                                    .lineLimit(1)
                            }
                        }
                        if info.branches.count > 1 {
                            Menu {
                                ForEach(info.branches, id: \.self) { branch in
                                    Button {
                                        Task {
                                            do {
                                                try await GitRepository(localURL: rootURL).switchBranch(to: branch)
                                                store.reloadTree()
                                                store.reloadCleanTabs()
                                                await reloadGit(rootURL: rootURL)
                                            } catch {
                                                errorMessage = GitRepository.formatError(error)
                                            }
                                        }
                                    } label: {
                                        if branch == info.branch {
                                            Label(branch, systemImage: "checkmark")
                                        } else {
                                            Text(branch)
                                        }
                                    }
                                }
                            } label: {
                                Label(settings.s(.gitBranchesSection), systemImage: "arrow.triangle.branch")
                            }
                        }
                        HStack(spacing: 8) {
                            Button {
                                Task { await runRemoteAction(isPush: false, rootURL: rootURL) }
                            } label: {
                                Label(settings.s(.gitFetch), systemImage: "arrow.down.circle")
                            }
                            .buttonStyle(.bordered)
                            .disabled(isWorking)

                            Button {
                                Task { await runRemoteAction(isPush: true, rootURL: rootURL) }
                            } label: {
                                Label(settings.s(.gitPush), systemImage: "arrow.up.circle")
                            }
                            .buttonStyle(.bordered)
                            .disabled(isWorking)

                            Spacer()

                            Button {
                                Task { await reloadGit(rootURL: rootURL) }
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(settings.s(.gitRefresh))
                        }
                        if let statusNotice {
                            Text(statusNotice)
                                .font(.caption)
                                .foregroundStyle(.green)
                        }
                    } else {
                        Text(settings.s(.gitNotARepo))
                            .foregroundStyle(.secondary)
                    }
                }

                if info.isRepository {
                    Section(settings.s(.gitCommitSection)) {
                        TextField(settings.s(.gitCommitMessagePlaceholder), text: $commitMessage)
                        HStack {
                            Button(settings.s(.gitStageAll)) {
                                Task {
                                    do {
                                        try await GitRepository(localURL: rootURL).stageAll()
                                        await reloadGit(rootURL: rootURL)
                                    } catch {
                                        errorMessage = GitRepository.formatError(error)
                                    }
                                }
                            }
                            .buttonStyle(.bordered)

                            Spacer()

                            Button(settings.s(.gitCommit)) {
                                Task {
                                    let git = GitRepository(localURL: rootURL)
                                    do {
                                        try await git.commit(
                                            message: commitMessage,
                                            authorName: "Developer",
                                            authorEmail: "dev@example.com"
                                        )
                                        commitMessage = ""
                                        await reloadGit(rootURL: rootURL)
                                    } catch {
                                        errorMessage = GitRepository.formatError(error)
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(commitMessage.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    let stagedItems = statuses.filter { $0.isStaged }
                    let unstagedItems = statuses.filter { !$0.isStaged }
                    if !stagedItems.isEmpty {
                        Section(settings.s(.gitStagedSection)) {
                            ForEach(stagedItems) { item in
                                NavigationLink {
                                    DiffView(repoURL: rootURL, filePath: item.path)
                                        .environmentObject(settings)
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(item.kind.badge)
                                            .font(.compatMono(.caption2).bold())
                                            .foregroundStyle(badgeColor(for: item.kind))
                                            .frame(width: 18)
                                        Text(item.path)
                                            .font(.compatMono(.footnote))
                                            .lineLimit(1)
                                    }
                                }
                            }
                        }
                    }

                    Section(settings.s(.gitChangesSection)) {
                        if unstagedItems.isEmpty {
                            Text(settings.s(.gitNoChanges))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(unstagedItems) { item in
                                HStack(spacing: 8) {
                                    NavigationLink {
                                        DiffView(repoURL: rootURL, filePath: item.path)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Text(item.kind.badge)
                                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                                .foregroundStyle(badgeColor(for: item.kind))
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(badgeColor(for: item.kind).opacity(0.16))
                                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                            Text(item.path)
                                                .font(.compatMono(.footnote))
                                                .lineLimit(1)
                                        }
                                    }
                                    if !item.isStaged {
                                        Button {
                                            Task {
                                                do {
                                                    try await GitRepository(localURL: rootURL).stage(path: item.path, isDeleted: item.kind == .deleted)
                                                    await reloadGit(rootURL: rootURL)
                                                } catch {
                                                    errorMessage = GitRepository.formatError(error)
                                                }
                                            }
                                        } label: {
                                            Image(systemName: "plus.circle")
                                                .foregroundStyle(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                        .accessibilityLabel(settings.s(.gitStage))
                                    }
                                }
                            }
                        }
                    }

                    Section(settings.s(.gitHistorySection)) {
                        if commits.isEmpty {
                            Text(settings.s(.gitNoCommits))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(commits) { node in
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(node.message)
                                        .font(.footnote.weight(.medium))
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        Text(node.shortHash)
                                            .font(.compatMono(.caption2))
                                            .foregroundStyle(.secondary)
                                        Text(node.author)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                        Spacer()
                                        Text(node.date, style: .relative)
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                        }
                    }
                }
            } else {
                Section {
                    Text(settings.s(.emptyNoFolder))
                        .foregroundStyle(.secondary)
                }
            }

            Section(settings.s(.gitCloneSection)) {
                TextField(settings.s(.gitCloneURLPlaceholder), text: $cloneURLString)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField(settings.s(.gitCloneFolderPlaceholder), text: $cloneFolderName)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await performClone() }
                } label: {
                    if isWorking {
                        ProgressView()
                    } else {
                        Label(settings.s(.gitClone), systemImage: "square.and.arrow.down.on.square")
                    }
                }
                .disabled(isWorking || cloneURLString.trimmingCharacters(in: .whitespaces).isEmpty)
                Text("→ \(store.rootURL?.lastPathComponent ?? "Documents")/")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }

            Section(settings.s(.gitIdentitySection)) {
                TextField(settings.s(.gitAuthorNamePlaceholder), text: $authorName)
                    .autocorrectionDisabled()
                TextField(settings.s(.gitAuthorEmailPlaceholder), text: $authorEmail)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.emailAddress)
                if authorName.trimmingCharacters(in: .whitespaces).isEmpty || authorEmail.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(settings.s(.gitIdentityHint))
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }

            Section(settings.s(.gitTokenSection)) {
                TextField(settings.s(.gitHostPlaceholder), text: $host)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField(settings.s(.gitTokenPlaceholder), text: $token)
                Button(settings.s(.gitSaveToken)) {
                    do {
                        try auth.saveToken(token, for: host)
                        tokenSavedNotice = true
                    } catch {
                        errorMessage = GitRepository.formatError(error)
                    }
                }
                .disabled(token.isEmpty || host.isEmpty)
                if tokenSavedNotice {
                    Text(settings.s(.gitTokenSaved))
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }
        }
        .task(id: store.rootURL) {
            token = auth.token(for: host) ?? ""
            guard let rootURL = store.rootURL else {
                info = GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil, branches: [])
                statuses = []
                commits = []
                return
            }
            await reloadGit(rootURL: rootURL)
        }
        .alert(
            settings.s(.notice),
            isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )
        ) {
            Button(settings.s(.ok)) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @MainActor
    private func runRemoteAction(isPush: Bool, rootURL: URL) async {
        isWorking = true
        statusNotice = nil
        defer { isWorking = false }
        let git = GitRepository(localURL: rootURL)
        do {
            if isPush {
                try await git.push()
                statusNotice = settings.s(.gitPushDone)
            } else {
                try await git.fetchRemote()
                statusNotice = settings.s(.gitFetchDone)
            }
            await reloadGit(rootURL: rootURL)
        } catch {
            errorMessage = GitRepository.formatError(error)
        }
    }

    @MainActor
    private func performClone() async {
        let trimmed = cloneURLString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let remoteURL = URL(string: trimmed) else {
            errorMessage = settings.s(.gitInvalidURL)
            return
        }
        let defaultName = remoteURL.deletingPathExtension().lastPathComponent
        let folderName = cloneFolderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (defaultName.isEmpty ? "repo" : defaultName)
            : cloneFolderName.trimmingCharacters(in: .whitespacesAndNewlines)

        let parentURL: URL
        if let activeRoot = store.rootURL {
            parentURL = activeRoot
        } else if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            parentURL = docsURL
        } else {
            return
        }
        let targetURL = parentURL.appendingPathComponent(folderName, isDirectory: true)
        isWorking = true
        defer { isWorking = false }
        do {
            try await GitRepository.cloneRepository(from: remoteURL, to: targetURL)
            cloneURLString = ""
            cloneFolderName = ""
            store.openFolder(targetURL)
            await reloadGit(rootURL: targetURL)
        } catch {
            errorMessage = GitRepository.formatError(error)
        }
    }

    @MainActor
    private func reloadGit(rootURL: URL) async {
        let git = GitRepository(localURL: rootURL)
        info = await git.readRepoInfo()
        if info.isRepository {
            statuses = (try? await git.fetchStatus()) ?? []
            commits = await git.readRecentCommits()
        } else {
            statuses = []
            commits = []
        }
        store.refreshGitStatus()
    }

    private func badgeColor(for kind: FileChangeKind) -> Color {
        switch kind {
        case .modified: return .orange
        case .added: return .green
        case .deleted: return .red
        case .untracked: return .mint
        }
    }
}

struct DiffView: View {
    @EnvironmentObject private var settings: AppSettings
    let repoURL: URL
    let filePath: String
    @State private var diffText = ""

    var body: some View {
        ScrollView([.vertical, .horizontal]) {
            if diffText.isEmpty {
                Text(settings.s(.gitNoDiff))
                    .font(.compatMono(.footnote))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            } else {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(diffText.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                        Text(line.isEmpty ? " " : line)
                            .font(.compatMono(.caption))
                            .foregroundStyle(color(for: line))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 1)
                            .background(background(for: line))
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .navigationTitle(filePath)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let git = GitRepository(localURL: repoURL)
            diffText = (try? await git.fetchDiff(for: filePath)) ?? ""
        }
    }

    private func color(for line: String) -> Color {
        if line.hasPrefix("@@") { return .cyan }
        if line.hasPrefix("+++") || line.hasPrefix("---") { return .secondary }
        if line.hasPrefix("+") { return .green }
        if line.hasPrefix("-") { return .red }
        return .primary
    }

    private func background(for line: String) -> Color {
        if line.hasPrefix("+++") || line.hasPrefix("---") { return .clear }
        if line.hasPrefix("+") { return Color.green.opacity(0.14) }
        if line.hasPrefix("-") { return Color.red.opacity(0.14) }
        if line.hasPrefix("@@") { return Color.cyan.opacity(0.10) }
        return .clear
    }
}
