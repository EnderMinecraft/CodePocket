import SwiftUI

struct FileTreeView: View {
    let nodes: [FileNode]
    let onSelectFile: (URL) -> Void

    var body: some View {
        if nodes.isEmpty {
            Text("Chưa mở thư mục nào")
                .foregroundStyle(.secondary)
        } else {
            OutlineGroup(nodes, children: \.children) { node in
                if node.isDirectory {
                    Label(node.name, systemImage: "folder.fill")
                } else {
                    Button {
                        onSelectFile(node.url)
                    } label: {
                        Label(node.name, systemImage: "doc.text")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
