import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @State private var showFolderPicker = false

    var body: some View {
        NavigationSplitView {
            List {
                FileTreeView(nodes: store.tree) { url in
                    store.openFile(url)
                }
            }
            .navigationTitle(store.rootURL?.lastPathComponent ?? "Explorer")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Image(systemName: "folder.badge.plus")
                    }
                }
            }
        } detail: {
            VStack(spacing: 0) {
                if !store.tabs.isEmpty {
                    tabBar
                }
                if let activeID = store.activeTabID,
                   let tab = store.tabs.first(where: { $0.id == activeID }) {
                    RunestoneEditorView(
                        text: Binding(
                            get: { tab.text },
                            set: { store.updateText($0, for: tab.id) }
                        ),
                        fileExtension: tab.url.pathExtension,
                        onSave: { store.saveActiveTab() }
                    )
                    .ignoresSafeArea(.container, edges: .bottom)
                } else {
                    emptyState
                }
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Lưu") { store.saveActiveTab() }
                        .disabled(store.activeTabID == nil)
                }
            }
        }
        .fileImporter(
            isPresented: $showFolderPicker,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                store.openFolder(url)
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("CodePocket")
                .font(.title3.weight(.semibold))
            Text("Chọn file ở Explorer hoặc mở thư mục mới.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(store.tabs) { tab in
                    HStack(spacing: 6) {
                        Text(tab.isDirty ? "• \(tab.name)" : tab.name)
                            .font(.caption.monospaced())
                            .lineLimit(1)
                        Button {
                            store.closeTab(tab.id)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .bold))
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(tab.id == store.activeTabID ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.15))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onTapGesture {
                        store.activeTabID = tab.id
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(Color.black.opacity(0.35))
    }
}
