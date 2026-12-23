import SwiftUI

struct FileTreeView: View {
    @EnvironmentObject private var settings: AppSettings
    let nodes: [FileNode]
    let hasRootFolder: Bool
    let errorMessage: String?
    let onSelectFile: (URL) -> Void

    var body: some View {
        if let errorMessage {
            VStack(alignment: .leading, spacing: 6) {
                Label(settings.t("Lỗi đọc thư mục", "Folder Read Error"), systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } else if !hasRootFolder {
            Text(settings.t("Chưa mở thư mục nào. Nhấn + góc trên để mở file hoặc thư mục.", "No folder open. Tap + to open a file or folder."))
                .foregroundStyle(.secondary)
        } else if nodes.isEmpty {
            Text(settings.t("Thư mục này đang trống. Nhấn + để tạo file mới.", "This folder is empty. Tap + to create a new file."))
                .foregroundStyle(.secondary)
        } else {
            OutlineGroup(nodes, children: \.children) { node in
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
    }
}
