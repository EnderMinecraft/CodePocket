import SwiftUI
import UIKit

struct FileTreeView: View {
    @EnvironmentObject private var settings: AppSettings
    @EnvironmentObject private var store: WorkspaceStore
    let nodes: [FileNode]
    let hasRootFolder: Bool
    let errorMessage: String?
    var gitStatuses: [String: FileChangeKind] = [:]
    var relativePathProvider: ((URL) -> String)? = nil
    var onNavigateUp: (() -> Void)? = nil
    let onSelectFile: (URL) -> Void
    let onRename: (FileNode) -> Void
    let onDelete: (FileNode) -> Void

    @State private var inlineRenameID: URL?
    @State private var inlineRenameText: String = ""
    @FocusState private var renameFieldFocused: Bool

    var body: some View {
        if let errorMessage {
            VStack(alignment: .leading, spacing: 6) {
                Label(settings.s(.folderReadErrorTitle), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } else if !hasRootFolder {
            Text(settings.s(.emptyNoFolder))
                .foregroundStyle(.secondary)
        } else {
            if let onNavigateUp {
                Button {
                    onNavigateUp()
                } label: {
                    HStack(spacing: 6) {
                        Label("..", systemImage: "arrow.turn.left.up")
                            .font(.compatMono(.body))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(settings.s(.parentFolderHint))
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Parent Folder")
            }
            if nodes.isEmpty {
                Text(settings.s(.emptyFolder))
                    .foregroundStyle(.secondary)
            } else {
                OutlineGroup(nodes, children: \.children) { node in
                    row(for: node)
                        .contextMenu {
                            if node.isDirectory {
                                Button {
                                    store.openFolder(node.url)
                                } label: {
                                    Label(settings.s(.openAsWorkspace), systemImage: "folder.badge.gearshape")
                                }
                                Divider()
                            }
                            Button {
                                beginInlineRename(for: node)
                            } label: {
                                Label(settings.s(.rename), systemImage: "pencil")
                            }
                            Button {
                                store.copyNode(node)
                            } label: {
                                Label(settings.s(.copyItem), systemImage: "doc.on.doc")
                            }
                            if store.clipboardURL != nil {
                                Button {
                                    store.pasteInto(node)
                                } label: {
                                    Label(settings.s(.pasteItem), systemImage: "doc.on.clipboard")
                                }
                            }
                            Button {
                                store.duplicateNode(node)
                            } label: {
                                Label(settings.s(.duplicateItem), systemImage: "plus.square.on.square")
                            }
                            Button {
                                let rel = relativePathProvider?(node.url) ?? node.name
                                UIPasteboard.general.string = rel
                            } label: {
                                Label(settings.s(.copyPath), systemImage: "link")
                            }
                            Divider()
                            Button(role: .destructive) {
                                onDelete(node)
                            } label: {
                                Label(settings.s(.delete), systemImage: "trash")
                            }
                        }
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                onDelete(node)
                            } label: {
                                Label(settings.s(.delete), systemImage: "trash")
                            }
                            Button {
                                beginInlineRename(for: node)
                            } label: {
                                Label(settings.s(.rename), systemImage: "pencil")
                            }
                            .tint(.blue)
                        }
                }
            }
        }
    }

    private func beginInlineRename(for node: FileNode) {
        inlineRenameText = node.name
        inlineRenameID = node.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            renameFieldFocused = true
        }
    }

    private func commitInlineRename(for node: FileNode) {
        let trimmed = inlineRenameText.trimmingCharacters(in: .whitespacesAndNewlines)
        inlineRenameID = nil
        renameFieldFocused = false
        if !trimmed.isEmpty && trimmed != node.name {
            store.renameNode(node, to: trimmed)
        }
    }

    private func cancelInlineRename() {
        inlineRenameID = nil
        renameFieldFocused = false
    }

    @ViewBuilder
    private func row(for node: FileNode) -> some View {
        if inlineRenameID == node.id {
            HStack(spacing: 6) {
                Image(systemName: node.isDirectory ? "folder.fill" : "doc.text")
                    .foregroundStyle(node.isDirectory ? .yellow : .primary)
                TextField(settings.s(.renamePlaceholder), text: $inlineRenameText)
                    .focused($renameFieldFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.18))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onSubmit {
                        commitInlineRename(for: node)
                    }
                Button {
                    commitInlineRename(for: node)
                } label: {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Confirm Rename")
                Button {
                    cancelInlineRename()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Cancel Rename")
            }
        } else if node.isDirectory {
            Label(node.name, systemImage: "folder.fill")
                .foregroundStyle(.yellow)
        } else {
            let relPath = relativePathProvider?(node.url) ?? node.name
            let status = gitStatuses[relPath]
            Button {
                onSelectFile(node.url)
            } label: {
                HStack(spacing: 6) {
                    Label(node.name, systemImage: "doc.text")
                        .foregroundStyle(status == .deleted ? .red : .primary)
                        .lineLimit(1)
                    Spacer()
                    if let status {
                        Text(status.badge)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(badgeColor(for: status))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(badgeColor(for: status).opacity(0.16))
                            .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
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
