import SwiftUI

struct SourceControlView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    var isEmbedded: Bool = false

    @State private var info = GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil)
    @State private var statuses: [FileStatus] = []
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
                        }
                        if let remote = info.remoteURL {
                            CompatLabeledRow(settings.s(.gitRemote)) {
                                Text(remote)
                                    .font(.compatMono(.caption))
                                    .lineLimit(1)
                            }
                        }
                    } else {
                        Text(settings.s(.gitNotARepo))
                            .foregroundStyle(.secondary)
                    }
                }

                if info.isRepository {
                    Section(settings.s(.gitCommitSection)) {
                        TextField(settings.s(.gitCommitMessagePlaceholder), text: $commitMessage)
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
                                } catch {
                                    errorMessage = error.localizedDescription
                                }
                            }
                        }
                        .disabled(commitMessage.trimmingCharacters(in: .whitespaces).isEmpty)
                    }

                    Section(settings.s(.gitChangesSection)) {
                        if statuses.isEmpty {
                            Text(settings.s(.gitNoChanges))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(statuses) { item in
                                NavigationLink {
                                    DiffView(repoURL: rootURL, filePath: item.path)
                                } label: {
                                    HStack {
                                        Text(item.path)
                                            .font(.compatMono(.footnote))
                                        Spacer()
                                        Text(item.kind.rawValue)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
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

            Section {
                Text(settings.s(.gitLibgit2Note))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .task(id: store.rootURL) {
            token = auth.token(for: host) ?? ""
            guard let rootURL = store.rootURL else {
                info = GitRepoInfo(isRepository: false, branch: "-", remoteURL: nil)
                statuses = []
                return
            }
            let git = GitRepository(localURL: rootURL)
            info = await git.readRepoInfo()
            statuses = (try? await git.fetchStatus()) ?? []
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
