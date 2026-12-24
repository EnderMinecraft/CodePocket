import Foundation
import SwiftUI

final class AppSettings: ObservableObject {
    @AppStorage("appLanguage") var languageRaw: String = AppLanguage.system.rawValue {
        willSet { objectWillChange.send() }
    }
    @AppStorage("editorTheme") var themeRaw: String = EditorThemeID.darkPlus.rawValue {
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
    @AppStorage("forcePadLayout") var forcePadLayout: Bool = false {
        willSet { objectWillChange.send() }
    }
    @AppStorage("showHiddenFiles") var showHiddenFiles: Bool = false {
        willSet { objectWillChange.send() }
    }

    var language: AppLanguage {
        get { AppLanguage(rawValue: languageRaw) ?? .system }
        set { languageRaw = newValue.rawValue }
    }

    var editorTheme: EditorThemeID {
        get { EditorThemeID(rawValue: themeRaw) ?? .darkPlus }
        set { themeRaw = newValue.rawValue }
    }

    var indentString: String {
        useSpacesForTabs ? String(repeating: " ", count: tabWidth) : "\t"
    }

    func s(_ key: L10nKey) -> String {
        L10n.string(key, lang: language)
    }

    func f(_ key: L10nKey, _ args: CVarArg...) -> String {
        String(format: s(key), arguments: args)
    }
}
