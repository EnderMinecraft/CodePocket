import SwiftUI

struct FindReplaceBar: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject var controller: EditorController
    let onTextChanged: (String) -> Void
    let onClose: () -> Void

    @State private var query = ""
    @State private var replacement = ""
    @State private var showReplace = false
    @State private var caseSensitive = false
    @State private var useRegex = false

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Button {
                    withAnimation(.easeInOut(duration: 0.15)) {
                        showReplace.toggle()
                    }
                } label: {
                    Image(systemName: showReplace ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.bold))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel(showReplace ? "Hide Replace" : "Show Replace")

                TextField(settings.s(.findPlaceholder), text: $query)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.compatMono(.footnote))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(Color.white.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .onChange(of: query) { _ in runSearch() }
                    .onSubmit { controller.nextMatch() }

                toggleChip("Aa", isOn: $caseSensitive, label: "Case Sensitive")
                toggleChip(".*", isOn: $useRegex, label: "Regular Expression")

                Text(controller.matchCount == 0 ? settings.s(.noMatches) : "\(controller.currentMatchIndex)/\(controller.matchCount)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 32)

                Button { controller.previousMatch() } label: {
                    Image(systemName: "chevron.up")
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Previous Match")

                Button { controller.nextMatch() } label: {
                    Image(systemName: "chevron.down")
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Next Match")

                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
                .accessibilityLabel("Close Find")
            }

            if let regexError = controller.regexError {
                Text(regexError)
                    .font(.caption2)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 40)
            }

            if showReplace {
                HStack(spacing: 6) {
                    Spacer().frame(width: 34)
                    TextField(settings.s(.replacePlaceholder), text: $replacement)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.compatMono(.footnote))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.white.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6))

                    Button(settings.s(.replace)) {
                        controller.replaceCurrent(with: replacement, onTextChanged: onTextChanged)
                        runSearch()
                    }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.bordered)

                    Button(settings.s(.replaceAll)) {
                        controller.replaceAll(
                            query: query,
                            with: replacement,
                            caseSensitive: caseSensitive,
                            useRegex: useRegex,
                            onTextChanged: onTextChanged
                        )
                    }
                    .font(.caption.weight(.medium))
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) { Divider() }
    }

    private func toggleChip(_ label: String, isOn: Binding<Bool>, label accessLabel: String) -> some View {
        Button {
            isOn.wrappedValue.toggle()
            runSearch()
        } label: {
            Text(label)
                .font(.compatMono(.caption2, weight: .semibold))
                .frame(minWidth: 32, minHeight: 32)
                .background(isOn.wrappedValue ? Color.accentColor.opacity(0.35) : Color.white.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
        .accessibilityLabel(accessLabel)
    }

    private func runSearch() {
        controller.updateSearch(query: query, caseSensitive: caseSensitive, useRegex: useRegex)
    }
}
