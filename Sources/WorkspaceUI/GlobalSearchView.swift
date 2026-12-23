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

    @State private var query = ""
    @State private var caseSensitive = false
    @State private var results: [WorkspaceSearchHit] = []
    @State private var hasSearched = false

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
                List(results) { hit in
                    Button {
                        onOpenFile(hit.url)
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
                .listStyle(.plain)
            }
        }
    }

    private func runSearch() {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else {
            results = []
            hasSearched = false
            return
        }
        hasSearched = true
        let files = store.allFiles().filter { WorkspaceStore.isLikelyTextFile($0.url) }
        var hits: [WorkspaceSearchHit] = []
        let options: String.CompareOptions = caseSensitive ? [] : [.caseInsensitive]

        for node in files {
            if hits.count >= 200 { break }
            guard let data = try? Data(contentsOf: node.url),
                  !data.prefix(2048).contains(0),
                  let text = String(data: data, encoding: .utf8) else { continue }
            let rel = store.relativePath(for: node.url)
            let lines = text.components(separatedBy: .newlines)
            for (idx, line) in lines.enumerated() {
                if line.range(of: needle, options: options) != nil {
                    hits.append(WorkspaceSearchHit(
                        url: node.url,
                        relativePath: rel,
                        lineNumber: idx + 1,
                        snippet: line.trimmingCharacters(in: .whitespaces)
                    ))
                    if hits.count >= 200 { break }
                }
            }
        }
        results = hits
    }
}
