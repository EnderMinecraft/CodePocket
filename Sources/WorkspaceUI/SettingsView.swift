import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var vsSettings = VSCodeSettingsStore.shared
    @Environment(\.dismiss) private var dismiss
    var isEmbedded: Bool = false

    @State private var showThemeImporter = false
    @State private var themeImportMessage: String?
    @State private var themeImportIsError = false
    @State private var showResetConfirm = false

    var body: some View {
        let base = formContent
            .navigationTitle(settings.s(.settingsTitle))
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                vsSettings.syncFromAppSettings(settings)
            }
            .fileImporter(
                isPresented: $showThemeImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    do {
                        let imported = try settings.importVSCodeTheme(from: url)
                        themeImportIsError = false
                        themeImportMessage = "Imported \(imported.name)"
                    } catch {
                        themeImportIsError = true
                        themeImportMessage = error.localizedDescription
                    }
                case .failure(let error):
                    themeImportIsError = true
                    themeImportMessage = error.localizedDescription
                }
            }
            .confirmationDialog(
                "Reset VS Code Settings?",
                isPresented: $showResetConfirm,
                titleVisibility: .visible
            ) {
                Button("Reset 59 Settings to Defaults", role: .destructive) {
                    vsSettings.resetToDefaults(appSettings: settings)
                }
                Button("Cancel", role: .cancel) {}
            }

        if isEmbedded {
            base.compatNavigationContainer()
        } else {
            base
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(settings.s(.done)) { dismiss() }
                    }
                }
                .compatNavigationContainer()
        }
    }

    private var formContent: some View {
        Form {
            Section(settings.s(.sectionGeneral)) {
                inspectorMenuRow(
                    title: settings.s(.language),
                    value: settings.language.displayName(in: settings.language)
                ) {
                    ForEach(AppLanguage.allCases) { lang in
                        Button {
                            settings.languageRaw = lang.rawValue
                        } label: {
                            if settings.languageRaw == lang.rawValue {
                                Label(lang.displayName(in: settings.language), systemImage: "checkmark")
                            } else {
                                Text(lang.displayName(in: settings.language))
                            }
                        }
                    }
                }

                Toggle(settings.s(.forcePadLayout), isOn: $settings.forcePadLayout)
                Toggle(settings.s(.showHiddenFiles), isOn: $settings.showHiddenFiles)
            }

            Section(settings.s(.sectionEditor)) {
                inspectorMenuRow(
                    title: settings.s(.theme),
                    value: settings.activeThemeDisplayName
                ) {
                    ForEach(EditorThemeID.allCases) { theme in
                        Button {
                            settings.editorTheme = theme
                        } label: {
                            if settings.activeCustomThemeID.isEmpty && settings.themeRaw == theme.rawValue {
                                Label(theme.displayName, systemImage: "checkmark")
                            } else {
                                Text(theme.displayName)
                            }
                        }
                    }
                    if !settings.customThemes.isEmpty {
                        Divider()
                        ForEach(settings.customThemes) { custom in
                            Button {
                                settings.activeCustomThemeID = custom.id
                            } label: {
                                if settings.activeCustomThemeID == custom.id {
                                    Label(custom.name, systemImage: "checkmark")
                                } else {
                                    Text(custom.name)
                                }
                            }
                        }
                    }
                }

                Button {
                    showThemeImporter = true
                } label: {
                    Label(settings.s(.extThemes), systemImage: "square.and.arrow.down")
                }

                if let msg = themeImportMessage {
                    Text(msg)
                        .font(.caption)
                        .foregroundStyle(themeImportIsError ? .red : .green)
                }

                if !settings.customThemes.isEmpty {
                    ForEach(settings.customThemes) { custom in
                        HStack {
                            Circle()
                                .fill(Color(uiColor: custom.palette.keyword))
                                .frame(width: 10, height: 10)
                            Circle()
                                .fill(Color(uiColor: custom.palette.string))
                                .frame(width: 10, height: 10)
                            Circle()
                                .fill(Color(uiColor: custom.palette.function))
                                .frame(width: 10, height: 10)
                            Text(custom.name)
                                .font(.subheadline)
                            Spacer()
                            Button(role: .destructive) {
                                settings.deleteCustomTheme(id: custom.id)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(settings.s(.fontSize))
                        Spacer()
                        Text("\(Int(settings.fontSize)) pt")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(value: $settings.fontSize, in: 11...24, step: 1)
                }

                Toggle(settings.s(.lineNumbers), isOn: $settings.showLineNumbers)
                Toggle(settings.s(.invisibleCharacters), isOn: $settings.showInvisibles)
                Toggle(settings.s(.quickActionBar), isOn: $settings.showQuickActionBar)

                inspectorMenuRow(
                    title: settings.s(.tabWidth),
                    value: "\(settings.tabWidth)"
                ) {
                    ForEach([2, 4], id: \.self) { width in
                        Button {
                            settings.tabWidth = width
                        } label: {
                            if settings.tabWidth == width {
                                Label("\(width)", systemImage: "checkmark")
                            } else {
                                Text("\(width)")
                            }
                        }
                    }
                }

                Toggle(settings.s(.spacesForTab), isOn: $settings.useSpacesForTabs)
            }

            // MARK: - Categorized VS Code Settings (59 wired from clean_settings.json)
            Section {
                ForEach(VSCodeSettingCategory.allCases) { category in
                    NavigationLink {
                        VSCodeCategorySettingsView(category: category)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: category.systemImage)
                                .frame(width: 20)
                                .foregroundColor(.accentColor)
                            Text(category.title)
                            Spacer()
                            let modCount = vsSettings.modifiedCount(in: category)
                            if modCount > 0 {
                                Text("\(modCount)")
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Color.accentColor.opacity(0.18))
                                    .foregroundColor(.accentColor)
                                    .clipShape(Capsule())
                            }
                            Text("\(vsSettings.items(in: category).count)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }

                NavigationLink {
                    VSCodeSettingsJSONDiffView()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "curlybraces.square")
                            .frame(width: 20)
                            .foregroundColor(.secondary)
                        Text("settings.json (Diff)")
                        Spacer()
                        Text("\(vsSettings.modifiedCount()) modified")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                NavigationLink {
                    VSCodeSettingsCoverageView()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "info.circle")
                            .frame(width: 20)
                            .foregroundColor(.secondary)
                        Text("Coverage (2,856 keys)")
                        Spacer()
                        Text("59 wired")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if vsSettings.modifiedCount() > 0 {
                    Button(role: .destructive) {
                        showResetConfirm = true
                    } label: {
                        Label("Reset VS Code Settings to Defaults", systemImage: "arrow.counterclockwise")
                    }
                }
            } header: {
                Text("VS Code Settings")
            } footer: {
                Text("59 mobile-applicable keys grouped from clean_settings.json (2,856 total). Desktop-only extensions are skipped.")
            }

            Section(settings.s(.sectionAbout)) {
                HStack {
                    Text("NotVSCode")
                    Spacer()
                    Text("0.2.0")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text(settings.s(.version))
                    Spacer()
                    Text("2")
                        .foregroundStyle(.secondary)
                }
                HStack {
                    Text("Bundle ID")
                    Spacer()
                    Text("com.3nderdev.codepocket")
                        .font(.compatMono(.caption))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Category Detail View

struct VSCodeCategorySettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @ObservedObject private var vsSettings = VSCodeSettingsStore.shared
    let category: VSCodeSettingCategory

    @State private var filterText = ""

    private var filteredItems: [VSCodeSettingItem] {
        let base = vsSettings.items(in: category)
        let q = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return base }
        return base.filter {
            $0.key.lowercased().contains(q) ||
            $0.label.lowercased().contains(q) ||
            $0.description.lowercased().contains(q)
        }
    }

    var body: some View {
        Form {
            Section {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundColor(.secondary)
                        .font(.caption)
                    TextField("Filter \(category.title.lowercased()) keys…", text: $filterText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !filterText.isEmpty {
                        Button {
                            filterText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }

            Section {
                ForEach(filteredItems) { item in
                    settingRow(for: item)
                }
            } footer: {
                Text("\(filteredItems.count) setting\(filteredItems.count == 1 ? "" : "s") in \(category.title).")
            }
        }
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func settingRow(for item: VSCodeSettingItem) -> some View {
        let modified = vsSettings.isModified(item.key)

        VStack(alignment: .leading, spacing: 6) {
            switch item.kind {
            case .bool:
                Toggle(isOn: Binding(
                    get: { vsSettings.bool(item.key) },
                    set: { vsSettings.setValue($0, forKey: item.key, appSettings: settings) }
                )) {
                    titleStack(item: item, modified: modified)
                }

            case .choice(let options):
                inspectorMenuRow(
                    title: item.label,
                    value: displayChoice(vsSettings.string(item.key))
                ) {
                    ForEach(options, id: \.self) { opt in
                        Button {
                            if item.key == "editor.tabSize", let n = Int(opt) {
                                vsSettings.setValue(n, forKey: item.key, appSettings: settings)
                            } else {
                                vsSettings.setValue(opt, forKey: item.key, appSettings: settings)
                            }
                        } label: {
                            if vsSettings.string(item.key) == opt {
                                Label(displayChoice(opt), systemImage: "checkmark")
                            } else {
                                Text(displayChoice(opt))
                            }
                        }
                    }
                }
                subtitleText(item: item, modified: modified)

            case .int(let minVal, let maxVal, let step):
                Stepper(
                    value: Binding(
                        get: { vsSettings.int(item.key) },
                        set: { vsSettings.setValue($0, forKey: item.key, appSettings: settings) }
                    ),
                    in: minVal...maxVal,
                    step: step
                ) {
                    HStack {
                        titleStack(item: item, modified: modified)
                        Spacer(minLength: 8)
                        Text("\(vsSettings.int(item.key))")
                            .font(.compatMono(.subheadline))
                            .foregroundColor(.secondary)
                    }
                }

            case .double(let minVal, let maxVal, let step):
                Stepper(
                    value: Binding(
                        get: { vsSettings.double(item.key) },
                        set: { vsSettings.setValue(($0 * 10).rounded() / 10, forKey: item.key, appSettings: settings) }
                    ),
                    in: minVal...maxVal,
                    step: step
                ) {
                    HStack {
                        titleStack(item: item, modified: modified)
                        Spacer(minLength: 8)
                        Text(String(format: "%.1f", vsSettings.double(item.key)))
                            .font(.compatMono(.subheadline))
                            .foregroundColor(.secondary)
                    }
                }

            case .string:
                titleStack(item: item, modified: modified)
                TextField(item.label, text: Binding(
                    get: { vsSettings.string(item.key) },
                    set: { vsSettings.setValue($0, forKey: item.key, appSettings: settings) }
                ))
                .font(.compatMono(.subheadline))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(uiColor: .tertiarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

            case .globMap:
                HStack {
                    titleStack(item: item, modified: modified)
                    Spacer()
                    let globs = vsSettings.globMap(item.key)
                    Text("\(globs.count) globs")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                let sortedKeys = vsSettings.globMap(item.key).keys.sorted()
                ForEach(sortedKeys, id: \.self) { pattern in
                    Toggle(isOn: Binding(
                        get: { vsSettings.globMap(item.key)[pattern] ?? false },
                        set: { newVal in
                            var updated = vsSettings.globMap(item.key)
                            updated[pattern] = newVal
                            vsSettings.setValue(updated, forKey: item.key)
                        }
                    )) {
                        Text(pattern)
                            .font(.compatMono(.caption))
                    }
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func titleStack(item: VSCodeSettingItem, modified: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if modified {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                }
                Text(item.label)
                    .font(.subheadline)
            }
            Text(item.key)
                .font(.compatMono(.caption2))
                .foregroundColor(.secondary)
            Text(item.description)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private func subtitleText(item: VSCodeSettingItem, modified: Bool) -> some View {
        HStack(spacing: 6) {
            if modified {
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: 5, height: 5)
            }
            Text("\(item.key) — \(item.description)")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private func displayChoice(_ raw: String) -> String {
        switch raw {
        case "\\n": return "LF (\\n)"
        case "\\r\\n": return "CRLF (\\r\\n)"
        default: return raw
        }
    }
}

// MARK: - Modified settings.json Diff View

struct VSCodeSettingsJSONDiffView: View {
    @ObservedObject private var vsSettings = VSCodeSettingsStore.shared
    @State private var copied = false

    var body: some View {
        let json = vsSettings.modifiedJSONString()
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Only keys modified from clean_settings.json defaults are included below.")
                    .font(.caption)
                    .foregroundColor(.secondary)

                Text(json)
                    .font(.compatMono(.caption))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Color(uiColor: .secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            .padding()
        }
        .navigationTitle("settings.json")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(copied ? "Copied" : "Copy") {
                    UIPasteboard.general.string = json
                    copied = true
                }
            }
        }
    }
}

// MARK: - Coverage Breakdown View

struct VSCodeSettingsCoverageView: View {
    var body: some View {
        List {
            Section {
                Text("59 mobile-applicable keys are wired across 8 categories. Desktop-only extensions (Copilot, AI Chat, C/C++, Python, CMake, LLDB, Node/tsserver) are intentionally skipped on iOS 15+.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section("clean_settings.json Breakdown (\(VSCodeSettingsCoverage.totalKeys) keys)") {
                ForEach(VSCodeSettingsCoverage.rows) { row in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(row.prefix)
                                .font(.compatMono(.caption))
                                .fontWeight(.semibold)
                            Spacer()
                            Text(row.status)
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(row.isSupported ? Color.accentColor.opacity(0.18) : Color(uiColor: .tertiarySystemFill))
                                .foregroundColor(row.isSupported ? .accentColor : .secondary)
                                .clipShape(Capsule())
                            Text("\(row.count)")
                                .font(.compatMono(.caption))
                                .foregroundColor(.secondary)
                                .frame(minWidth: 34, alignment: .trailing)
                        }
                        Text(row.note)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle("Coverage")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Shared Xcode-Style Pop-Up Button Helper

/// Xcode-style inspector pop-up button row with visible label, rounded pill, and up/down chevron.
fileprivate func inspectorMenuRow<Content: View>(
    title: String,
    value: String,
    @ViewBuilder menuItems: () -> Content
) -> some View {
    HStack(spacing: 8) {
        Text(title)
            .foregroundStyle(.primary)
            .lineLimit(1)
        Spacer(minLength: 8)
        Menu {
            menuItems()
        } label: {
            HStack(spacing: 5) {
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(uiColor: .tertiarySystemFill))
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.75)
            )
            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .hoverEffect(.highlight)
        .accessibilityLabel(title)
        .accessibilityValue(value)
    }
}
