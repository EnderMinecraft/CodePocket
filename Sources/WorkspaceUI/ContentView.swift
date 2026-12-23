import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.horizontalSizeClass) private var sizeClass

    @StateObject private var editorController = EditorController()
    @State private var showFolderPicker = false
    @State private var showFilePicker = false
    @State private var showNewFileAlert = false
    @State private var showSettings = false
    @State private var newFileName = ""
    @State private var pushEditorOnCompact = false

    var body: some View {
        Group {
            if sizeClass == .compact {
                NavigationStack {
                    explorerList
                        .navigationDestination(isPresented: $pushEditorOnCompact) {
                            editorPane
                                .navigationTitle(activeTabName)
                                .navigationBarTitleDisplayMode(.inline)
                        }
                }
            } else {
                NavigationSplitView {
                    explorerList
                } detail: {
                    editorPane
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(settings)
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
        .alert(settings.t("Tạo file mới", "New File"), isPresented: $showNewFileAlert) {
            TextField(settings.t("ví dụ: main.swift", "e.g. main.swift"), text: $newFileName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button(settings.t("Tạo", "Create")) {
                store.createNewFile(named: newFileName)
                newFileName = ""
                if sizeClass == .compact, store.activeTabID != nil {
                    pushEditorOnCompact = true
                }
            }
            Button(settings.t("Huỷ", "Cancel"), role: .cancel) {
                newFileName = ""
            }
        }
        .alert(
            settings.t("Thông báo", "Notice"),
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
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showFilePicker = true
                    } label: {
                        Label(settings.t("Mở file", "Open File"), systemImage: "doc")
                    }
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label(settings.t("Mở thư mục", "Open Folder"), systemImage: "folder")
                    }
                    if store.rootURL != nil {
                        Button {
                            showNewFileAlert = true
                        } label: {
                            Label(settings.t("Tạo file mới", "New File"), systemImage: "doc.badge.plus")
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
                    settings: settings,
                    controller: editorController,
                    onSave: { store.saveActiveTab() }
                )
                .id(tab.id)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if settings.showQuickActionBar {
                        QuickActionBar(
                            controller: editorController,
                            indentString: settings.indentString,
                            onSave: { store.saveActiveTab() }
                        )
                    }
                }
            } else {
                emptyState
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                }
                Button(settings.t("Lưu", "Save")) {
                    store.saveActiveTab()
                }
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
            Text(settings.t("Chọn file ở Explorer hoặc nhấn + để mở file/thư mục.", "Pick a file in Explorer or tap + to open a file/folder."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)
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
