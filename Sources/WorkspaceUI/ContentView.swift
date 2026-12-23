import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @Environment(\.horizontalSizeClass) private var sizeClass

    @State private var showFolderPicker = false
    @State private var showFilePicker = false
    @State private var showNewFileAlert = false
    @State private var newFileName = ""
    @State private var pushEditorOnCompact = false

    var body: some View {
        Group {
            if sizeClass == .compact {
                // iPhone: dùng NavigationStack để chạm file là chuyển thẳng vào Editor
                NavigationStack {
                    explorerList
                        .navigationDestination(isPresented: $pushEditorOnCompact) {
                            editorPane
                                .navigationTitle(activeTabName)
                                .navigationBarTitleDisplayMode(.inline)
                        }
                }
            } else {
                // iPad / màn rộng: Split View 2 cột giống VS Code
                NavigationSplitView {
                    explorerList
                } detail: {
                    editorPane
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
        .fileImporter(
            isPresented: $showFilePicker,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                store.openSingleFile(url)
                if sizeClass == .compact, store.activeTabID != nil {
                    pushEditorOnCompact = true
                }
            }
        }
        .alert("Tạo file mới", isPresented: $showNewFileAlert) {
            TextField("ví dụ: main.swift", text: $newFileName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Tạo") {
                store.createNewFile(named: newFileName)
                newFileName = ""
                if sizeClass == .compact, store.activeTabID != nil {
                    pushEditorOnCompact = true
                }
            }
            Button("Huỷ", role: .cancel) {
                newFileName = ""
            }
        }
        .alert(
            "Thông báo",
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { store.lastError = nil } }
            )
        ) {
            Button("OK") { store.lastError = nil }
        } message: {
            Text(store.lastError ?? "")
        }
    }

    private var activeTabName: String {
        guard let id = store.activeTabID,
              let tab = store.tabs.first(where: { $0.id == id }) else {
            return "Editor"
        }
        return tab.isDirty ? "• \(tab.name)" : tab.name
    }

    private var explorerList: some View {
        List {
            FileTreeView(
                nodes: store.tree,
                hasRootFolder: store.rootURL != nil,
                errorMessage: store.lastError
            ) { url in
                store.openFile(url)
                if sizeClass == .compact {
                    pushEditorOnCompact = true
                }
            }
        }
        .refreshable {
            store.reloadTree()
        }
        .navigationTitle(store.rootURL?.lastPathComponent ?? "Explorer")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showFilePicker = true
                    } label: {
                        Label("Mở file", systemImage: "doc")
                    }
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label("Mở thư mục", systemImage: "folder")
                    }
                    if store.rootURL != nil {
                        Button {
                            showNewFileAlert = true
                        } label: {
                            Label("Tạo file mới", systemImage: "doc.badge.plus")
                        }
                    }
                } label: {
                    Image(systemName: "plus.circle")
                }
            }
        }
    }

    private var editorPane: some View {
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
                .id(tab.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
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

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("CodePocket")
                .font(.title3.weight(.semibold))
            Text("Chọn file ở Explorer hoặc nhấn + để mở file/thư mục.")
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
