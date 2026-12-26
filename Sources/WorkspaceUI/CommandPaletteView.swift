import SwiftUI

struct PaletteCommand: Identifiable {
    let id = UUID()
    let title: String
    let icon: String
    let action: () -> Void
}

struct CommandPaletteView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    let commands: [PaletteCommand]
    let onOpenFile: (URL) -> Void

    @State private var query = ""

    private var filteredCommands: [PaletteCommand] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return commands }
        return commands.filter { fuzzyMatch($0.title.lowercased(), query: q) }
    }

    private var filteredFiles: [FileNode] {
        let all = store.allFiles()
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Array(all.prefix(30)) }
        return all.filter {
            fuzzyMatch(store.relativePath(for: $0.url).lowercased(), query: q)
        }
    }

    var body: some View {
        List {
            if !filteredCommands.isEmpty {
                Section(settings.s(.commandsSection)) {
                    ForEach(filteredCommands) { cmd in
                        Button {
                            let action = cmd.action
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                action()
                            }
                        } label: {
                            Label(cmd.title, systemImage: cmd.icon)
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }

            if !filteredFiles.isEmpty {
                Section(settings.s(.filesSection)) {
                    ForEach(filteredFiles) { node in
                        Button {
                            let url = node.url
                            dismiss()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
                                onOpenFile(url)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(node.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(store.relativePath(for: node.url))
                                    .font(.compatMono(.caption))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .searchable(
            text: $query,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: settings.s(.commandPalettePlaceholder)
        )
        .navigationTitle(settings.s(.commandPaletteTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(settings.s(.cancel)) { dismiss() }
            }
        }
        .compatNavigationContainer()
    }

    private func fuzzyMatch(_ target: String, query: String) -> Bool {
        if target.contains(query) { return true }
        var idx = target.startIndex
        for ch in query {
            guard let found = target[idx...].firstIndex(of: ch) else { return false }
            idx = target.index(after: found)
        }
        return true
    }
}
