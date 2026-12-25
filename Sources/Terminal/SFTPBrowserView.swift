import SwiftUI

struct SFTPBrowserView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let sshService: SSHService
    let hostLabel: String

    @State private var currentPath = "."
    @State private var entries: [SFTPFileEntry] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    @State private var editingFile: SFTPFileEntry?
    @State private var editingText = ""
    @State private var originalContent = ""
    @State private var showDiscardConfirm = false
    @State private var isSaving = false
    @State private var savedNotice = false

    private var isEditorDirty: Bool { editingFile != nil && editingText != originalContent }

    var body: some View {
        Group {
            if let file = editingFile {
                remoteEditor(for: file)
            } else {
                directoryList
            }
        }
        .compatNavigationContainer()
        .interactiveDismissDisabled(isEditorDirty)
        .confirmationDialog(settings.s(.discardChanges), isPresented: $showDiscardConfirm, titleVisibility: .visible) {
            Button(settings.s(.discardChanges), role: .destructive) {
                editingFile = nil
                originalContent = ""
                editingText = ""
                savedNotice = false
            }
            Button(settings.s(.cancel), role: .cancel) {}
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

    private var directoryList: some View {
        List {
            Section(currentPath) {
                if currentPath != "/" {
                    Button {
                        let parent = (currentPath as NSString).deletingLastPathComponent
                        Task { await loadDirectory(at: parent.isEmpty ? "/" : parent) }
                    } label: {
                        Label("..", systemImage: "arrow.up.folder")
                            .foregroundStyle(.secondary)
                    }
                }

                if isLoading {
                    HStack {
                        Spacer()
                        ProgressView()
                        Spacer()
                    }
                } else if entries.isEmpty {
                    Text(settings.s(.emptyFolder))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(entries) { entry in
                        Button {
                            if entry.isDirectory {
                                Task { await loadDirectory(at: entry.path) }
                            } else {
                                Task { await openRemoteFile(entry) }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: entry.isDirectory ? "folder.fill" : "doc.text")
                                    .foregroundStyle(entry.isDirectory ? .yellow : .primary)
                                Text(entry.name)
                                    .lineLimit(1)
                                Spacer()
                                if !entry.isDirectory {
                                    Text(ByteCountFormatter.string(fromByteCount: entry.size, countStyle: .file))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .navigationTitle("SFTP • \(hostLabel)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .compatLeading) {
                Button {
                    Task { await loadDirectory(at: currentPath) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(settings.s(.done)) { dismiss() }
            }
        }
        .task {
            await loadDirectory(at: currentPath)
        }
    }

    private func remoteEditor(for file: SFTPFileEntry) -> some View {
        VStack(spacing: 0) {
            if savedNotice {
                Text(settings.s(.sftpSaved))
                    .font(.caption)
                    .foregroundStyle(.green)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .background(Color.green.opacity(0.12))
            }
            TextEditor(text: $editingText)
                .font(.compatMono(.footnote))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(6)
        }
        .navigationTitle(file.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .compatLeading) {
                Button(settings.s(.sftpBack)) {
                    if isEditorDirty {
                        showDiscardConfirm = true
                    } else {
                        editingFile = nil
                        savedNotice = false
                    }
                }
            }
            ToolbarItem(placement: .compatTrailing) {
                Button(settings.s(.save)) {
                    Task { await saveRemoteFile(file) }
                }
                .disabled(isSaving)
            }
        }
    }

    @MainActor
    private func loadDirectory(at path: String) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let list = try await sshService.listRemoteDirectory(at: path)
            entries = list
            currentPath = path
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func openRemoteFile(_ entry: SFTPFileEntry) async {
        isLoading = true
        defer { isLoading = false }
        do {
            let content = try await sshService.readRemoteFile(at: entry.path)
            editingText = content
            originalContent = content
            savedNotice = false
            editingFile = entry
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    @MainActor
    private func saveRemoteFile(_ entry: SFTPFileEntry) async {
        isSaving = true
        savedNotice = false
        defer { isSaving = false }
        do {
            try await sshService.writeRemoteFile(at: entry.path, content: editingText)
            originalContent = editingText
            savedNotice = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
