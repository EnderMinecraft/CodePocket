import SwiftUI

struct FileTreeView: View {
    let nodes: [FileNode]
    let hasRootFolder: Bool
    let errorMessage: String?
    let onSelectFile: (URL) -> Void

    var body: some View {
        if let errorMessage {
            VStack(alignment: .leading, spacing: 6) {
                Label("Lỗi đọc thư mục", systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        } else if !hasRootFolder {
            Text("Chưa mở thư mục nào. Nhấn biểu tượng thư mục góc trên để chọn.")
                .foregroundStyle(.secondary)
        } else if nodes.isEmpty {
            Text("Thư mục này đang trống. Nhấn + để tạo file mới.")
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
