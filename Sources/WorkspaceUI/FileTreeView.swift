import SwiftUI

struct FileTreeView: View {
    @EnvironmentObject private var settings: AppSettings
    let nodes: [FileNode]
    let hasRootFolder: Bool
    let errorMessage: String?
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
        } else if nodes.isEmpty {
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

    @ViewBuilder
    private func row(for node: FileNode) -> some View {
        if node.isDirectory {
            Label(node.name, systemImage: "folder.fill")
                .foregroundStyle(.yellow)
        } else {
            Button {
                onSelectFile(node.url)
            } label: {
                HStack {
                    Label(node.name, systemImage: "doc.text")
                        .foregroundStyle(.primary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
