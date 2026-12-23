import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section(settings.t("Chung", "General")) {
                    Picker(settings.t("Ngôn ngữ", "Language"), selection: $settings.languageRaw) {
                        ForEach(AppLanguage.allCases) { lang in
                            Text(lang.displayName).tag(lang.rawValue)
                        }
                    }
                }

                Section(settings.t("Trình soạn thảo", "Editor")) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(settings.t("Cỡ chữ", "Font Size"))
                            Spacer()
                            Text("\(Int(settings.fontSize)) pt")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $settings.fontSize, in: 11...24, step: 1)
                    }

                    Toggle(settings.t("Hiện số dòng", "Line Numbers"), isOn: $settings.showLineNumbers)
                    Toggle(settings.t("Hiện ký tự ẩn", "Invisible Characters"), isOn: $settings.showInvisibles)
                    Toggle(settings.t("Thanh phím tắt nhanh", "Keyboard Quick-Action Bar"), isOn: $settings.showQuickActionBar)

                    Picker(settings.t("Độ rộng Tab", "Tab Width"), selection: $settings.tabWidth) {
                        Text("2").tag(2)
                        Text("4").tag(4)
                    }
                    Toggle(settings.t("Dùng khoảng trắng thay Tab", "Spaces for Tab"), isOn: $settings.useSpacesForTabs)
                }

                Section(settings.t("Mô-đun mở rộng (sắp tới)", "Extensions (Coming Soon)")) {
                    comingSoonRow(
                        icon: "arrow.triangle.branch",
                        title: settings.t("Git / Source Control", "Git / Source Control")
                    )
                    comingSoonRow(
                        icon: "terminal",
                        title: settings.t("Terminal & Remote SSH", "Terminal & Remote SSH")
                    )
                    comingSoonRow(
                        icon: "paintpalette",
                        title: settings.t("Tuỳ chỉnh Theme JSON", "Custom JSON Themes")
                    )
                }

                Section(settings.t("Thông tin", "About")) {
                    HStack {
                        Text("CodePocket")
                        Spacer()
                        Text("0.1.0")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("Bundle ID")
                        Spacer()
                        Text("com.3nderdev.codepocket")
                            .font(.caption.monospaced())
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle(settings.t("Cài đặt", "Settings"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(settings.t("Xong", "Done")) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func comingSoonRow(icon: String, title: String) -> some View {
        HStack {
            Label(title, systemImage: icon)
                .foregroundStyle(.secondary)
            Spacer()
            Text(settings.t("Sắp có", "Soon"))
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }
}
