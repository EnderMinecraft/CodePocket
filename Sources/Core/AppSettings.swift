import Foundation
import SwiftUI

enum AppLanguage: String, CaseIterable, Identifiable {
    case vi
    case en

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .vi: return "Tiếng Việt"
        case .en: return "English"
        }
    }
}

final class AppSettings: ObservableObject {
    @AppStorage("appLanguage") var languageRaw: String = AppLanguage.vi.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorFontSize") var fontSize: Double = 14 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorShowLineNumbers") var showLineNumbers: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorShowInvisibles") var showInvisibles: Bool = false {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorTabWidth") var tabWidth: Int = 4 {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorUseSpaces") var useSpacesForTabs: Bool = true {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorShowQuickBar") var showQuickActionBar: Bool = true {
        willSet { objectWillChange.send() }
    }

    var language: AppLanguage {
        get { AppLanguage(rawValue: languageRaw) ?? .vi }
        set { languageRaw = newValue.rawValue }
    }

    var indentString: String {
        useSpacesForTabs ? String(repeating: " ", count: tabWidth) : "\t"
    }

    func t(_ vi: String, _ en: String) -> String {
        language == .vi ? vi : en
    }
}
