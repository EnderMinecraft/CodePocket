import SwiftUI
import UniformTypeIdentifiers

enum SidebarTab: String, CaseIterable, Identifiable {
    case explorer
    case search
    case sourceControl
    case settings

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .explorer: return "doc.on.doc"
        case .search: return "text.magnifyingglass"
        case .sourceControl: return "arrow.triangle.branch"
        case .settings: return "gearshape"
        }
    }
}

/// Shell giao diện kiểu VS Code cho iPadOS (chạy đồng nhất từ iPadOS 15+).
struct iPadWorkspaceView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject var editorController: EditorController
    @ObservedObject var terminalController: TerminalSessionController

    @Binding var showFindReplace: Bool
    @Binding var showCommandPalette: Bool
    let onOpenFilePicker: () -> Void
    let onOpenFolderPicker: () -> Void
    let onNewFile: () -> Void
    let onNewFolder: () -> Void
    let onRenameNode: (FileNode) -> Void
    let onDeleteNode: (FileNode) -> Void
    let onRequestCloseTab: (EditorTab) -> Void

    @State private var selectedTab: SidebarTab = .explorer
    @State private var showSidebar = true
    @State private var sidebarWidth: CGFloat = 270
    @State private var dragStartWidth: CGFloat?
    @State private var gitBranch: String = "-"

    private enum EditorPane {
        case primary
        case secondary
    }

    // Split Editor state
    @State private var isSplitEnabled = false
    @State private var secondaryTabID: URL?
    @State private var focusedPane: EditorPane = .primary
    @StateObject private var secondaryController = EditorController()

    // Bottom Terminal Panel state (Stage 3)
    @State private var showTerminal = false
    @State private var terminalHeight: CGFloat = 240
    @State private var terminalDragStartHeight: CGFloat?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                activityBar
                Divider()

                if showSidebar {
                    sidebarContent
                        .frame(width: sidebarWidth)
                        .background(Color.black.opacity(0.22))

                    resizeHandle
                }

                VStack(spacing: 0) {
                    editorArea
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if showTerminal {
                        terminalResizeHandle
                        TerminalPanelView(controller: terminalController) {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                showTerminal = false
                            }
                        }
                        .frame(height: terminalHeight)
                    }
                }
            }

            Divider()
            statusBar
        }
        .background(Color(uiColor: .systemBackground))
        .background(shortcutHost)
        .onDrop(of: [UTType.fileURL], isTargeted: nil, perform: handleDrop)
        .onChange(of: store.tabs.map(\.id)) { ids in
            let valid = Set(ids)
            editorController.evictCachedViews(keeping: valid)
            secondaryController.evictCachedViews(keeping: valid)
        }
        .task(id: store.rootURL) {
            guard let rootURL = store.rootURL else {
                gitBranch = "-"
                return
            }
            let info = await GitRepository(localURL: rootURL).readRepoInfo()
            gitBranch = info.isRepository ? info.branch : "-"
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        var accepted = false
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                accepted = true
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    guard let url else { return }
                    Task { @MainActor in
                        let isDir = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
                        if isDir {
                            store.openFolder(url)
                        } else {
                            store.openSingleFile(url)
                        }
                    }
                }
            }
        }
        return accepted
    }

    // MARK: - Activity Bar

    private var activityBar: some View {
        VStack(spacing: 8) {
            ForEach(SidebarTab.allCases) { tab in
                Button {
                    if selectedTab == tab {
                        withAnimation(.easeInOut(duration: 0.16)) {
                            showSidebar.toggle()
                        }
                    } else {
                        selectedTab = tab
                        if !showSidebar {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                showSidebar = true
                            }
                        }
                    }
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(selectedTab == tab && showSidebar ? Color.primary : Color.secondary)
                        .frame(width: 44, height: 44)
                        .overlay(alignment: .leading) {
                            if selectedTab == tab && showSidebar {
                                Rectangle()
                                    .fill(Color.accentColor)
                                    .frame(width: 2.5)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
            }

            Spacer()

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    showTerminal.toggle()
                }
            } label: {
                Image(systemName: "terminal")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(showTerminal ? Color.accentColor : Color.secondary)
                    .frame(width: 44, height: 40)
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)

            Button { showCommandPalette = true } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 40)
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    showSidebar.toggle()
                }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 40)
            }
            .buttonStyle(.plain)
            .hoverEffect(.highlight)
        }
        .padding(.vertical, 8)
        .frame(width: 46)
        .background(Color.black.opacity(0.35))
    }

    // MARK: - Sidebar

    @ViewBuilder
    private var sidebarContent: some View {
        switch selectedTab {
        case .explorer:
            VStack(spacing: 0) {
                HStack {
                    Text(store.rootURL?.lastPathComponent ?? settings.s(.explorerTitle))
                        .font(.caption.weight(.semibold))
                        .textCase(.uppercase)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Menu {
                        Button(action: onOpenFilePicker) {
                            Label(settings.s(.openFile), systemImage: "doc")
                        }
                        Button(action: onOpenFolderPicker) {
                            Label(settings.s(.openFolder), systemImage: "folder")
                        }
                        if store.rootURL != nil {
                            Divider()
                            Button(action: onNewFile) {
                                Label(settings.s(.newFile), systemImage: "doc.badge.plus")
                            }
                            Button(action: onNewFolder) {
                                Label(settings.s(.newFolder), systemImage: "folder.badge.plus")
                            }
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.subheadline.weight(.medium))
                    }
                    .hoverEffect(.highlight)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)

                Divider()

                List {
                    if store.rootURL == nil && !store.recentWorkspaces.isEmpty {
                        Section(settings.s(.recentWorkspaces)) {
                            ForEach(store.recentWorkspaces) { item in
                                Button {
                                    store.openRecent(item)
                                } label: {
                                    Label(item.name, systemImage: "folder.badge.clock")
                                        .lineLimit(1)
                                }
                                .buttonStyle(.plain)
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
                        onSelectFile: { url in store.openFile(url) },
                        onRename: onRenameNode,
                        onDelete: onDeleteNode
                    )
            .onChange(of: settings.showHiddenFiles) { _ in store.reloadTree() }
                }
                .listStyle(.sidebar)
                .refreshable {
                    store.reloadTree()
                    store.refreshGitStatus()
                }
            }

        case .search:
            GlobalSearchView(
                isEmbedded: true,
                onOpenFile: { url in store.openFile(url) },
                onOpenFileAtLine: { url, line in
                    store.openFile(url)
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                        editorController.jumpToLine(line)
                    }
                }
            )
            .environmentObject(store)
            .environmentObject(settings)

        case .sourceControl:
            SourceControlView(isEmbedded: true)
                .environmentObject(store)
                .environmentObject(settings)

        case .settings:
            SettingsView(isEmbedded: true)
                .environmentObject(settings)
        }
    }


    @ViewBuilder
    private func xcodeJumpBar(for tab: EditorTab) -> some View {
        let rel = store.relativePath(for: tab.url)
        let parts = rel.split(separator: "/").map(String.init)
        let parentDir = tab.url.deletingLastPathComponent()
        let siblings: [URL] = ((try? FileManager.default.contentsOfDirectory(
            at: parentDir,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )) ?? []).filter {
            let isDir = (try? $0.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            return !isDir
        }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }

        HStack(spacing: 4) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    Image(systemName: "folder")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                    ForEach(Array(parts.enumerated()), id: \.offset) { idx, segment in
                        if idx > 0 {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.tertiary)
                        }
                        if idx == parts.count - 1 {
                            Menu {
                                ForEach(siblings, id: \.self) { sib in
                                    Button {
                                        store.openFile(sib)
                                    } label: {
                                        if sib.standardizedFileURL == tab.url.standardizedFileURL {
                                            Label(sib.lastPathComponent, systemImage: "checkmark")
                                        } else {
                                            Text(sib.lastPathComponent)
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 3) {
                                    Text(segment)
                                        .font(.compatMono(.caption2, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    if tab.isDirty {
                                        Circle()
                                            .fill(Color.orange)
                                            .frame(width: 5, height: 5)
                                    }
                                    Image(systemName: "chevron.up.chevron.down")
                                        .font(.system(size: 8))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .contentShape(Rectangle())
                            }
                            .hoverEffect(.highlight)
                        } else {
                            Text(segment)
                                .font(.compatMono(.caption2))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            Spacer(minLength: 4)
            Text("Ln \(editorController.cursorLine), Col \(editorController.cursorColumn)")
                .font(.compatMono(.caption2))
                .foregroundStyle(.tertiary)
                .padding(.trailing, 10)
        }
        .frame(height: 28)
        .background(Color.black.opacity(0.22))
        .overlay(alignment: .bottom) { Divider() }
    }

    private var resizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(Color.secondary.opacity(0.28))
                .frame(width: 1.5)
        }
        .frame(width: 14)
        .contentShape(Rectangle())
        .hoverEffect(.highlight)
        .accessibilityLabel("Resize Sidebar")
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if dragStartWidth == nil {
                            dragStartWidth = sidebarWidth
                        }
                        let proposed = (dragStartWidth ?? sidebarWidth) + value.translation.width
                        sidebarWidth = min(max(proposed, 200), 420)
                    }
                    .onEnded { _ in
                        dragStartWidth = nil
                    }
            )
    }

    private var terminalResizeHandle: some View {
        ZStack {
            Rectangle()
                .fill(Color.secondary.opacity(0.30))
                .frame(height: 1.5)
        }
        .frame(height: 14)
        .contentShape(Rectangle())
        .hoverEffect(.highlight)
        .accessibilityLabel("Resize Terminal")
            .gesture(
                DragGesture(minimumDistance: 1)
                    .onChanged { value in
                        if terminalDragStartHeight == nil {
                            terminalDragStartHeight = terminalHeight
                        }
                        let proposed = (terminalDragStartHeight ?? terminalHeight) - value.translation.height
                        terminalHeight = min(max(proposed, 140), 460)
                    }
                    .onEnded { _ in
                        terminalDragStartHeight = nil
                    }
            )
    }

    // MARK: - Editor Area

    private var editorArea: some View {
        VStack(spacing: 0) {
            if !store.tabs.isEmpty {
                tabBar
                if let activeTab {
                    if activeTab.isEditableText {
                        xcodeJumpBar(for: activeTab)
                    } else {
                        breadcrumbs(for: activeTab)
                    }
                }
            }

            HStack(spacing: 0) {
                primaryEditorPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if isSplitEnabled {
                    Divider()
                    secondaryEditorPane
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
    }

    private var primaryEditorPane: some View {
        ZStack(alignment: .topTrailing) {
            if let activeTab {
                if activeTab.isEditableText {
                    RunestoneEditorView(
                        text: Binding(
                            get: { activeTab.text },
                            set: { store.updateText($0, for: activeTab.id) }
                        ),
                        fileExtension: activeTab.url.pathExtension,
                        settings: settings,
                        controller: editorController,
                        onSave: { store.saveActiveTab() },
                        cacheKey: activeTab.id,
                        onFocus: { focusedPane = .primary }
                    )
                    .id(activeTab.id)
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
                    NonTextTabView(tab: activeTab) {
                        store.openFile(activeTab.url, forceLargeText: true)
                    }
                }
            } else {
                emptyState
            }

            if showFindReplace, let activeTab {
                FindReplaceBar(
                    controller: editorController,
                    onTextChanged: { updated in
                        store.updateText(updated, for: activeTab.id)
                    },
                    onClose: { showFindReplace = false }
                )
                .frame(maxWidth: 420)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .shadow(radius: 10)
                .padding(10)
            }
        }
    }

    private var secondaryEditorPane: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Menu {
                    ForEach(store.tabs) { tab in
                        Button {
                            secondaryTabID = tab.id
                            focusedPane = .secondary
                        } label: {
                            if tab.id == secondaryTab?.id {
                                Label(tab.name, systemImage: "checkmark")
                            } else {
                                Text(tab.name)
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(secondaryTab?.name ?? settings.s(.editorTitle))
                            .font(.compatMono(.caption))
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 9))
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if let sec = secondaryTab, sec.isEditableText {
                    Button(settings.s(.save)) {
                        store.saveTab(sec.id)
                    }
                    .font(.caption.weight(.semibold))
                }

                Button {
                    isSplitEnabled = false
                    focusedPane = .primary
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(settings.s(.closeSplit))
                .help(settings.s(.closeSplit))
                .hoverEffect(.highlight)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.30))
            .overlay(alignment: .bottom) { Divider() }

            if let sec = secondaryTab {
                if sec.isEditableText {
                    RunestoneEditorView(
                        text: Binding(
                            get: { sec.text },
                            set: { store.updateText($0, for: sec.id) }
                        ),
                        fileExtension: sec.url.pathExtension,
                        settings: settings,
                        controller: secondaryController,
                        onSave: { store.saveTab(sec.id) },
                        cacheKey: sec.id,
                        onFocus: { focusedPane = .secondary }
                    )
                    .id(sec.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    NonTextTabView(tab: sec) {
                        store.openFile(sec.url, forceLargeText: true)
                    }
                }
            } else {
                emptyState
            }
        }
    }

    private var activeTab: EditorTab? {
        guard let id = store.activeTabID else { return nil }
        return store.tabs.first(where: { $0.id == id })
    }

    private var secondaryTab: EditorTab? {
        if let id = secondaryTabID,
           let match = store.tabs.first(where: { $0.id == id }) {
            return match
        }
        return store.tabs.first(where: { $0.id != store.activeTabID }) ?? activeTab
    }

    private var tabBar: some View {
        HStack(spacing: 0) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(store.tabs.enumerated()), id: \.element.id) { index, tab in
                        HStack(spacing: 6) {
                            Text(tab.isDirty ? "• \(tab.name)" : tab.name)
                                .font(.compatMono(.caption))
                                .lineLimit(1)
                            Button {
                                onRequestCloseTab(tab)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 10, weight: .bold))
                                    .frame(width: 28, height: 28)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .hoverEffect(.highlight)
                            .accessibilityLabel("Close Tab")
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(tab.id == store.activeTabID ? Color.accentColor.opacity(0.25) : Color.secondary.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                        .hoverEffect(.highlight)
                        .onTapGesture {
                            store.activeTabID = tab.id
                            focusedPane = .primary
                        }
                        .contextMenu {
                            if index > 0 {
                                Button {
                                    store.moveTab(id: tab.id, offset: -1)
                                } label: {
                                    Label(settings.s(.moveLeft), systemImage: "arrow.left")
                                }
                            }
                            if index < store.tabs.count - 1 {
                                Button {
                                    store.moveTab(id: tab.id, offset: 1)
                                } label: {
                                    Label(settings.s(.moveRight), systemImage: "arrow.right")
                                }
                            }
                            Divider()
                            Button {
                                store.closeOtherTabs(keeping: tab.id)
                            } label: {
                                Label(settings.s(.closeOthers), systemImage: "xmark.square")
                            }
                            Button(role: .destructive) {
                                store.closeAllTabs()
                            } label: {
                                Label(settings.s(.closeAll), systemImage: "trash")
                            }
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
            }

            HStack(spacing: 8) {
                Button {
                    isSplitEnabled.toggle()
                    if isSplitEnabled && secondaryTabID == nil {
                        secondaryTabID = store.tabs.first(where: { $0.id != store.activeTabID })?.id ?? store.activeTabID
                    }
                } label: {
                    Image(systemName: "square.split.2x1")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSplitEnabled ? Color.accentColor : Color.primary)
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(settings.s(.splitEditor))
                .help(settings.s(.splitEditor))
                .hoverEffect(.highlight)

                Button { showCommandPalette = true } label: {
                    Image(systemName: "command")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)

                Button { showFindReplace.toggle() } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .disabled(!(activeTab?.isEditableText ?? false))

                Button(settings.s(.save)) {
                    store.saveActiveTab()
                }
                .font(.caption.weight(.semibold))
                .disabled(!(activeTab?.isEditableText ?? false))
            }
            .padding(.horizontal, 12)
        }
        .background(Color.black.opacity(0.35))
        .overlay(alignment: .bottom) { Divider() }
    }

    private func breadcrumbs(for tab: EditorTab) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.tertiary)
            Text(store.relativePath(for: tab.url).replacingOccurrences(of: "/", with: " › "))
                .font(.compatMono(.caption2))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .background(Color.black.opacity(0.20))
        .overlay(alignment: .bottom) { Divider() }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 46))
                .foregroundStyle(.secondary)
            Text("NotVSCode")
                .font(.title2.weight(.semibold))
            Text("⌘P Command Palette  •  ⌘B Sidebar  •  ⌘S \(settings.s(.save))")
                .font(.compatMono(.caption))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Status Bar

    private var statusBar: some View {
        HStack(spacing: 14) {
            Button {
                selectedTab = .sourceControl
                showSidebar = true
            } label: {
                Label(gitBranch, systemImage: "arrow.triangle.branch")
                    .font(.compatMono(.caption2))
            }
            .buttonStyle(.plain)

            Button {
                withAnimation(.easeInOut(duration: 0.16)) {
                    showTerminal.toggle()
                }
            } label: {
                Label(settings.s(.terminalTitle), systemImage: "terminal")
                    .font(.compatMono(.caption2))
                    .foregroundStyle(showTerminal ? Color.accentColor : Color.secondary)
            }
            .buttonStyle(.plain)

            Spacer()

            if let tab = activeTab {
                if tab.isEditableText {
                    let activeCtrl = (isSplitEnabled && focusedPane == .secondary) ? secondaryController : editorController
                    Text("Ln \(activeCtrl.cursorLine), Col \(activeCtrl.cursorColumn)")
                        .font(.compatMono(.caption2))
                }
                Text(tab.url.pathExtension.isEmpty ? "Plain Text" : tab.url.pathExtension.uppercased())
                    .font(.compatMono(.caption2))
            }
            Text("UTF-8")
                .font(.compatMono(.caption2))
            Text(settings.useSpacesForTabs ? "Spaces: \(settings.tabWidth)" : "Tab: \(settings.tabWidth)")
                .font(.compatMono(.caption2))

            Button {
                selectedTab = .settings
                showSidebar = true
            } label: {
                Text(settings.editorTheme.displayName)
                    .font(.compatMono(.caption2))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 24)
        .background(Color.black.opacity(0.45))
    }

    // MARK: - Hardware Keyboard Shortcuts

    private func saveFocusedPane() {
        if isSplitEnabled && focusedPane == .secondary,
           let sec = secondaryTab, sec.isEditableText {
            store.saveTab(sec.id)
        } else {
            store.saveActiveTab()
        }
    }

    private var shortcutHost: some View {
        ZStack {
            Button("") { saveFocusedPane() }
                .keyboardShortcut("s", modifiers: .command)
            Button("") { showCommandPalette = true }
                .keyboardShortcut("p", modifiers: .command)
            Button("") { if activeTab != nil { showFindReplace.toggle() } }
                .keyboardShortcut("f", modifiers: .command)
            Button("") {
                if let tab = activeTab { onRequestCloseTab(tab) }
            }
            .keyboardShortcut("w", modifiers: .command)
            Button("") {
                withAnimation(.easeInOut(duration: 0.16)) { showSidebar.toggle() }
            }
            .keyboardShortcut("b", modifiers: .command)
            Button("") {
                withAnimation(.easeInOut(duration: 0.16)) { showTerminal.toggle() }
            }
            .keyboardShortcut("`", modifiers: .control)
            Button("") {
                if store.rootURL != nil { onNewFile() }
            }
            .keyboardShortcut("n", modifiers: .command)
            Button("") {
                selectedTab = .settings
                showSidebar = true
            }
            .keyboardShortcut(",", modifiers: .command)
            Button("") {
                selectedTab = .sourceControl
                showSidebar = true
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])
        }
        .opacity(0)
        .allowsHitTesting(false)
    }
}
