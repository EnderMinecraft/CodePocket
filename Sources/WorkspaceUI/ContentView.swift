import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.horizontalSizeClass) private var sizeClass

    @StateObject private var editorController = EditorController()
    @StateObject private var terminalController = TerminalSessionController()
    @State private var activePicker: ActivePicker?
    @State private var showNewFileAlert = false
    @State private var showNewFolderAlert = false
    @State private var showSettings = false
    @State private var showCommandPalette = false
    @State private var showSourceControl = false
    @State private var showTerminalSheet = false
    @State private var showFindReplace = false
    @State private var showGlobalSearch = false
    @State private var pushEditorOnCompact = false

    @State private var newItemName = ""
    @State private var nodeToRename: FileNode?
    @State private var renameText = ""
    @State private var nodeToDelete: FileNode?
    @State private var tabPendingClose: EditorTab?

    var body: some View {
        Group {
            if sizeClass == .compact && !settings.forcePadLayout {
                compactRoot
            } else {
                regularRoot
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .environmentObject(settings)
        }
        .sheet(isPresented: $showGlobalSearch) {
            GlobalSearchView(
                onOpenFile: { url in
                    store.openFile(url)
                    if sizeClass == .compact && !settings.forcePadLayout {
                        pushEditorOnCompact = true
                    }
                },
                onOpenFileAtLine: { url, line in
                    store.openFile(url)
                    if sizeClass == .compact && !settings.forcePadLayout {
                        pushEditorOnCompact = true
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                        editorController.jumpToLine(line)
                    }
                }
            )
            .environmentObject(store)
            .environmentObject(settings)
        }
        .sheet(isPresented: $showSourceControl) {
            SourceControlView()
                .environmentObject(store)
                .environmentObject(settings)
        }
        .sheet(isPresented: $showTerminalSheet) {
            TerminalPanelView(controller: terminalController) {
                showTerminalSheet = false
            }
            .environmentObject(store)
            .environmentObject(settings)
        }
        .sheet(isPresented: $showCommandPalette) {
            CommandPaletteView(commands: paletteCommands) { url in
                store.openFile(url)
                if sizeClass == .compact && !settings.forcePadLayout {
                    pushEditorOnCompact = true
                }
            }
            .environmentObject(store)
            .environmentObject(settings)
        }
        .sheet(item: $activePicker) { picker in
            DocumentPickerView(
                contentTypes: picker == .folder ? [.folder] : [.item]
            ) { url in
                switch picker {
                case .folder:
                    store.openFolder(url)
                case .file:
                    store.openSingleFile(url)
                    if sizeClass == .compact && !settings.forcePadLayout, store.activeTabID != nil {
                        pushEditorOnCompact = true
                    }
                }
            }
            .ignoresSafeArea()
        }
        .onChange(of: settings.showHiddenFiles) { _ in
            store.reloadTree()
        }
        .sheet(isPresented: $showNewFileAlert) {
            NamePromptSheet(
                title: settings.s(.newFile),
                placeholder: settings.s(.newFilePlaceholder),
                actionTitle: settings.s(.create),
                cancelTitle: settings.s(.cancel),
                initialText: ""
            ) { name in
                store.createNewFile(named: name)
                if sizeClass == .compact && !settings.forcePadLayout, store.activeTabID != nil {
                    pushEditorOnCompact = true
                }
            }
        }
        .sheet(isPresented: $showNewFolderAlert) {
            NamePromptSheet(
                title: settings.s(.newFolder),
                placeholder: settings.s(.newFolderPlaceholder),
                actionTitle: settings.s(.create),
                cancelTitle: settings.s(.cancel),
                initialText: ""
            ) { name in
                store.createNewFolder(named: name)
            }
        }
        .sheet(item: $nodeToRename) { node in
            NamePromptSheet(
                title: settings.s(.rename),
                placeholder: settings.s(.renamePlaceholder),
                actionTitle: settings.s(.save),
                cancelTitle: settings.s(.cancel),
                initialText: node.name
            ) { newName in
                store.renameNode(node, to: newName)
            }
        }
        .alert(
            settings.s(.deleteConfirmTitle),
            isPresented: Binding(
                get: { nodeToDelete != nil },
                set: { if !$0 { nodeToDelete = nil } }
            )
        ) {
            Button(settings.s(.delete), role: .destructive) {
                if let node = nodeToDelete {
                    store.deleteNode(node)
                }
                nodeToDelete = nil
            }
            Button(settings.s(.cancel), role: .cancel) { nodeToDelete = nil }
        } message: {
            Text(settings.f(.deleteConfirmMessage, nodeToDelete?.name ?? ""))
        }
        .alert(
            settings.s(.unsavedTitle),
            isPresented: Binding(
                get: { tabPendingClose != nil },
                set: { if !$0 { tabPendingClose = nil } }
            )
        ) {
            Button(settings.s(.saveAndClose)) {
                if let tab = tabPendingClose {
                    store.saveAndCloseTab(tab.id)
                }
                tabPendingClose = nil
            }
            Button(settings.s(.discardChanges), role: .destructive) {
                if let tab = tabPendingClose {
                    store.closeTab(tab.id)
                }
                tabPendingClose = nil
            }
            Button(settings.s(.cancel), role: .cancel) {
                tabPendingClose = nil
            }
        } message: {
            Text(settings.f(.unsavedMessage, tabPendingClose?.name ?? ""))
        }
        .alert(
            settings.s(.notice),
            isPresented: Binding(
                get: { store.lastError != nil },
                set: { if !$0 { store.lastError = nil } }
            )
        ) {
            Button(settings.s(.ok)) { store.lastError = nil }
        } message: {
            Text(store.lastError?.localized(in: settings.language) ?? "")
        }
    }

    private func requestCloseTab(_ tab: EditorTab) {
        if tab.isDirty {
            tabPendingClose = tab
        } else {
            store.closeTab(tab.id)
        }
    }

    @ViewBuilder
    private var compactRoot: some View {
        if #available(iOS 16.0, *) {
            NavigationStack {
                explorerList
                    .navigationDestination(isPresented: $pushEditorOnCompact) {
                        editorPane
                            .navigationTitle(activeTabName)
                            .navigationBarTitleDisplayMode(.inline)
                    }
            }
        } else {
            NavigationView {
                ZStack {
                    NavigationLink(
                        isActive: $pushEditorOnCompact,
                        destination: {
                            editorPane
                                .navigationTitle(activeTabName)
                                .navigationBarTitleDisplayMode(.inline)
                        },
                        label: { EmptyView() }
                    )
                    .hidden()
                    explorerList
                }
            }
            .navigationViewStyle(.stack)
        }
    }


    private func presentPicker(_ kind: ActivePicker) {
        // Delay slightly so iPadOS 15 Menu popover finishes dismissing before presenting sheet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
            activePicker = kind
        }
    }

    private var regularRoot: some View {
        iPadWorkspaceView(
            editorController: editorController,
            terminalController: terminalController,
            showFindReplace: $showFindReplace,
            showCommandPalette: $showCommandPalette,
            onOpenFilePicker: { presentPicker(.file) },
            onOpenFolderPicker: { presentPicker(.folder) },
            onNewFile: { showNewFileAlert = true },
            onNewFolder: { showNewFolderAlert = true },
            onRenameNode: { node in
                renameText = node.name
                nodeToRename = node
            },
            onDeleteNode: { node in
                nodeToDelete = node
            },
            onRequestCloseTab: requestCloseTab
        )
    }

    private var paletteCommands: [PaletteCommand] {
        var list: [PaletteCommand] = [
            PaletteCommand(title: settings.s(.openFile), icon: "doc") { presentPicker(.file) },
            PaletteCommand(title: settings.s(.openFolder), icon: "folder") { presentPicker(.folder) },
            PaletteCommand(title: settings.s(.terminalTitle), icon: "terminal") { showTerminalSheet = true },
            PaletteCommand(title: settings.s(.globalSearchTitle), icon: "text.magnifyingglass") { showGlobalSearch = true },
            PaletteCommand(title: settings.s(.sourceControlTitle), icon: "arrow.triangle.branch") { showSourceControl = true },
            PaletteCommand(title: settings.s(.settingsTitle), icon: "gearshape") { showSettings = true }
        ]
        if store.rootURL != nil {
            list.append(PaletteCommand(title: settings.s(.newFile), icon: "doc.badge.plus") { showNewFileAlert = true })
            list.append(PaletteCommand(title: settings.s(.newFolder), icon: "folder.badge.plus") { showNewFolderAlert = true })
        }
        if store.activeTabID != nil {
            list.append(PaletteCommand(title: settings.s(.find), icon: "magnifyingglass") {
                if sizeClass == .compact && !settings.forcePadLayout { pushEditorOnCompact = true }
                showFindReplace = true
            })
            list.append(PaletteCommand(title: settings.s(.save), icon: "square.and.arrow.down") { store.saveActiveTab() })
        }
        for theme in EditorThemeID.allCases {
            list.append(PaletteCommand(title: "\(settings.s(.theme)): \(theme.displayName)", icon: "paintpalette") {
                settings.themeRaw = theme.rawValue
            })
        }
        return list
    }

    private var activeTabName: String {
        guard let id = store.activeTabID,
              let tab = store.tabs.first(where: { $0.id == id }) else {
            return settings.s(.editorTitle)
        }
        return tab.isDirty ? "• \(tab.name)" : tab.name
    }

    private var explorerList: some View {
        List {
            if store.rootURL == nil && !store.recentWorkspaces.isEmpty {
                Section(settings.s(.recentWorkspaces)) {
                    ForEach(store.recentWorkspaces) { item in
                        Button {
                            store.openRecent(item)
                        } label: {
                            Label(item.name, systemImage: "folder.badge.clock")
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                store.removeRecent(item)
                            } label: {
                                Label(settings.s(.delete), systemImage: "trash")
                            }
                        }
                    }
                    Button(settings.s(.clearRecents), role: .destructive) {
                        store.clearRecents()
                    }
                    .font(.caption)
                }
            }

            FileTreeView(
                nodes: store.tree,
                hasRootFolder: store.rootURL != nil,
                errorMessage: store.treeError?.localized(in: settings.language),
                gitStatuses: store.gitStatuses,
                relativePathProvider: { store.relativePath(for: $0) },
                onNavigateUp: store.canNavigateUp ? { store.navigateUp() } : nil,
                onSelectFile: { url in
                    store.openFile(url)
                    if sizeClass == .compact && !settings.forcePadLayout {
                        pushEditorOnCompact = true
                    }
                },
                onRename: { node in
                    renameText = node.name
                    nodeToRename = node
                },
                onDelete: { node in
                    nodeToDelete = node
                }
            )
        }
        .refreshable {
            store.reloadTree()
            store.refreshGitStatus()
        }
        .navigationTitle(store.rootURL?.lastPathComponent ?? settings.s(.explorerTitle))
        .toolbar {
            ToolbarItemGroup(placement: .compatLeading) {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                }
                Button { showSourceControl = true } label: {
                    Image(systemName: "arrow.triangle.branch")
                }
                Button { showTerminalSheet = true } label: {
                    Image(systemName: "terminal")
                }
            }
            ToolbarItemGroup(placement: .compatTrailing) {
                Button { showCommandPalette = true } label: {
                    Image(systemName: "magnifyingglass")
                }
                Menu {
                    Button { presentPicker(.file) } label: {
                        Label(settings.s(.openFile), systemImage: "doc")
                    }
                    Button { presentPicker(.folder) } label: {
                        Label(settings.s(.openFolder), systemImage: "folder")
                    }
                    if store.rootURL != nil {
                        Divider()
                        Button { showNewFileAlert = true } label: {
                            Label(settings.s(.newFile), systemImage: "doc.badge.plus")
                        }
                        Button { showNewFolderAlert = true } label: {
                            Label(settings.s(.newFolder), systemImage: "folder.badge.plus")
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
            if showFindReplace,
               let activeID = store.activeTabID {
                FindReplaceBar(
                    controller: editorController,
                    onTextChanged: { updated in
                        store.updateText(updated, for: activeID)
                    },
                    onClose: {
                        showFindReplace = false
                    }
                )
            }
            if let activeID = store.activeTabID,
               let tab = store.tabs.first(where: { $0.id == activeID }) {
                if tab.isEditableText {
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
                                onFind: { showFindReplace.toggle() },
                                onSave: { store.saveActiveTab() }
                            )
                        }
                    }
                } else {
                    NonTextTabView(tab: tab) {
                        store.openFile(tab.url, forceLargeText: true)
                    }
                }
            } else {
                emptyState
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .compatTrailing) {
                Button { showCommandPalette = true } label: {
                    Image(systemName: "command")
                }
                Button { showFindReplace.toggle() } label: {
                    Image(systemName: "magnifyingglass")
                }
                .disabled(store.activeTabID == nil)
                Button(settings.s(.save)) {
                    store.saveActiveTab()
                }
                .disabled(!(store.tabs.first(where: { $0.id == store.activeTabID })?.isEditableText ?? false))
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text("NotVSCode")
                .font(.title3.weight(.semibold))
            Text(settings.s(.emptyStateHint))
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
                            .font(.compatMono(.caption))
                            .lineLimit(1)
                        Button {
                            requestCloseTab(tab)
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


private enum ActivePicker: String, Identifiable {
    case folder
    case file
    var id: String { rawValue }
}

private struct DocumentPickerView: UIViewControllerRepresentable {
    let contentTypes: [UTType]
    let onPick: (URL) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let controller = UIDocumentPickerViewController(
            forOpeningContentTypes: contentTypes,
            asCopy: false
        )
        controller.allowsMultipleSelection = false
        controller.shouldShowFileExtensions = true
        controller.delegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let url = urls.first else { return }
            onPick(url)
        }
    }
}


private struct NamePromptSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let placeholder: String
    let actionTitle: String
    let cancelTitle: String
    let onConfirm: (String) -> Void

    @State private var text: String
    @FocusState private var isFocused: Bool

    init(
        title: String,
        placeholder: String,
        actionTitle: String,
        cancelTitle: String,
        initialText: String,
        onConfirm: @escaping (String) -> Void
    ) {
        self.title = title
        self.placeholder = placeholder
        self.actionTitle = actionTitle
        self.cancelTitle = cancelTitle
        self.onConfirm = onConfirm
        _text = State(initialValue: initialText)
    }

    var body: some View {
        Form {
            Section {
                TextField(placeholder, text: $text)
                    .focused($isFocused)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { submit() }
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(cancelTitle) { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(actionTitle) { submit() }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .compatNavigationContainer()
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
    }

    private func submit() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        onConfirm(trimmed)
        dismiss()
    }
}
