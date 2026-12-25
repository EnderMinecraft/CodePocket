import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss
    var isEmbedded: Bool = false

    var body: some View {
        if isEmbedded {
            formContent
                .navigationTitle(settings.s(.settingsTitle))
                .navigationBarTitleDisplayMode(.inline)
                .compatNavigationContainer()
        } else {
            formContent
                .navigationTitle(settings.s(.settingsTitle))
                .navigationBarTitleDisplayMode(.inline)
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
                Picker(settings.s(.language), selection: $settings.languageRaw) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName(in: settings.language)).tag(lang.rawValue)
                    }
                }
                .pickerStyle(.menu)
                Toggle(settings.s(.forcePadLayout), isOn: $settings.forcePadLayout)
                Toggle(settings.s(.showHiddenFiles), isOn: $settings.showHiddenFiles)
            }

            Section(settings.s(.sectionEditor)) {
                Picker(settings.s(.theme), selection: $settings.themeRaw) {
                    ForEach(EditorThemeID.allCases) { theme in
                        Text(theme.displayName).tag(theme.rawValue)
                    }
                }
                .pickerStyle(.menu)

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

                Picker(settings.s(.tabWidth), selection: $settings.tabWidth) {
                    Text("2").tag(2)
                    Text("4").tag(4)
                }
                .pickerStyle(.menu)
                Toggle(settings.s(.spacesForTab), isOn: $settings.useSpacesForTabs)
            }

            Section(settings.s(.sectionExtensions)) {
                comingSoonRow(icon: "terminal", title: settings.s(.extTerminal))
                comingSoonRow(icon: "paintpalette", title: settings.s(.extThemes))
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

    private func comingSoonRow(icon: String, title: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(.secondary)
            Spacer()
            Text(settings.s(.soonBadge))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
