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
    @State private var host = "github.com"
    @State private var token = ""
    @State private var tokenSavedNotice = false
    @State private var errorMessage: String?

    private let auth = GitAuthProvider()

    var body: some View {
        if isEmbedded {
            formContent
                .navigationTitle(settings.s(.sourceControlTitle))
                .navigationBarTitleDisplayMode(.inline)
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
            if let rootURL = store.rootURL {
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
                                                await reloadGit(rootURL: rootURL)
                                            } catch {
                                                errorMessage = error.localizedDescription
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
                        Button {
                            Task { await reloadGit(rootURL: rootURL) }
                        } label: {
                            Label(settings.s(.gitRefresh), systemImage: "arrow.clockwise")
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
                                        errorMessage = error.localizedDescription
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
                                        errorMessage = error.localizedDescription
                                    }
                                }
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(commitMessage.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }

                    Section(settings.s(.gitChangesSection)) {
                        if statuses.isEmpty {
                            Text(settings.s(.gitNoChanges))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(statuses) { item in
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
                                                    try await GitRepository(localURL: rootURL).stage(path: item.path)
                                                    await reloadGit(rootURL: rootURL)
                                                } catch {
                                                    errorMessage = error.localizedDescription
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
                        errorMessage = error.localizedDescription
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
            Text(diffText.isEmpty ? settings.s(.gitNoDiff) : diffText)
                .font(.compatMono(.footnote))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle(filePath)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let git = GitRepository(localURL: repoURL)
            diffText = (try? await git.fetchDiff(for: filePath)) ?? ""
        }
    }
}
