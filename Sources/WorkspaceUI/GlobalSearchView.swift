import SwiftUI

struct WorkspaceSearchHit: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let relativePath: String
    let lineNumber: Int
    let snippet: String
}

struct GlobalSearchView: View {
    @EnvironmentObject private var store: WorkspaceStore
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var isEmbedded: Bool = false
    let onOpenFile: (URL) -> Void
    var onOpenFileAtLine: ((URL, Int) -> Void)? = nil

    @State private var query = ""
    @State private var caseSensitive = false
    @State private var results: [WorkspaceSearchHit] = []
    @State private var hasSearched = false
    @State private var isSearching = false
    @State private var didHitCap = false
    @State private var searchTask: Task<Void, Never>? = nil

    var body: some View {
        if isEmbedded {
            content
        } else {
            content
                .navigationTitle(settings.s(.globalSearchTitle))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.s(.done)) { dismiss() }
                    }
                }
                .compatNavigationContainer()
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                TextField(settings.s(.globalSearchPlaceholder), text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.compatMono(.footnote))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onSubmit { runSearch() }

                Button {
                    caseSensitive.toggle()
                    if !query.isEmpty { runSearch() }
                } label: {
                    Text("Aa")
                        .font(.compatMono(.caption2, weight: .semibold))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 6)
                        .background(caseSensitive ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .buttonStyle(.plain)

                Button { runSearch() } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
            }
            .padding(10)

            Divider()

            if !hasSearched {
                Spacer()
                Text(settings.s(.globalSearchEmpty))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                Spacer()
            } else if results.isEmpty {
                Spacer()
                Text(settings.s(.globalSearchNoResults))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Spacer()
            } else {
                List {
                    ForEach(results) { hit in
                        Button {
                            if let onOpenFileAtLine {
                                onOpenFileAtLine(hit.url, hit.lineNumber)
                            } else {
                                onOpenFile(hit.url)
                            }
                            if !isEmbedded { dismiss() }
                        } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(hit.relativePath)
                                    .font(.compatMono(.caption, weight: .semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                Text(":\(hit.lineNumber)")
                                    .font(.compatMono(.caption2))
                                    .foregroundStyle(.secondary)
                            }
                            Text(hit.snippet)
                                .font(.compatMono(.caption2))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                    }
                    }
                    if didHitCap {
                        Text(settings.s(.globalSearchCapReached))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .listRowSeparator(.hidden)
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func runSearch() {
        searchTask?.cancel()
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else {
            results = []
            hasSearched = false
            didHitCap = false
            isSearching = false
            return
        }
        hasSearched = true
        isSearching = true
        didHitCap = false
        let filePairs = store.allFiles()
            .filter { WorkspaceStore.isLikelyTextFile($0.url) }
            .map { ($0.url, store.relativePath(for: $0.url)) }
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]

        searchTask = Task.detached(priority: .userInitiated) {
            var hits: [WorkspaceSearchHit] = []
            var hitCap = false
            for (url, rel) in filePairs {
                if Task.isCancelled { return }
                if hits.count >= 200 {
                    hitCap = true
                    break
                }
                guard let data = try? Data(contentsOf: url),
                      !data.prefix(2048).contains(0),
                      let text = String(data: data, encoding: .utf8) else { continue }
                let lines = text.components(separatedBy: .newlines)
                for (idx, line) in lines.enumerated() {
                    if Task.isCancelled { return }
                    if line.range(of: needle, options: options) != nil {
                        hits.append(WorkspaceSearchHit(
                            url: url,
                            relativePath: rel,
                            lineNumber: idx + 1,
                            snippet: line.trimmingCharacters(in: .whitespaces)
                        ))
                        if hits.count >= 200 {
                            hitCap = true
                            break
                        }
                    }
                }
            }
            let finalHits = hits
            let finalCap = hitCap
            await MainActor.run {
                if !Task.isCancelled {
                    results = finalHits
                    didHitCap = finalCap
                    isSearching = false
                }
            }
        }
    }
}
