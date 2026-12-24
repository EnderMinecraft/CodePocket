import SwiftUI

struct FileTreeView: View {
    @EnvironmentObject private var settings: AppSettings
    let nodes: [FileNode]
    let hasRootFolder: Bool
    let errorMessage: String?
    var gitStatuses: [String: FileChangeKind] = [:]
    var relativePathProvider: ((URL) -> String)? = nil
    var onNavigateUp: (() -> Void)? = nil
    let onSelectFile: (URL) -> Void
    let onRename: (FileNode) -> Void
    let onDelete: (FileNode) -> Void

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
            }
            if nodes.isEmpty {
                Text(settings.s(.emptyFolder))
                    .foregroundStyle(.secondary)
            } else {
            OutlineGroup(nodes, children: \.children) { node in
                row(for: node)
                    .contextMenu {
                        Button {
                            onRename(node)
                        } label: {
                            Label(settings.s(.rename), systemImage: "pencil")
                        }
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
                            onRename(node)
                        } label: {
                            Label(settings.s(.rename), systemImage: "pencil")
                        }
                        .tint(.blue)
                    }
            }
            }
        }
    }

    @ViewBuilder
    private func row(for node: FileNode) -> some View {
        if node.isDirectory {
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
