import Runestone
import TreeSitterSwiftRunestone
import TreeSitterPythonRunestone
import TreeSitterCRunestone
import TreeSitterHTMLRunestone
import TreeSitterJSONRunestone

enum LanguageMapper {
    static func language(for fileExtension: String) -> TreeSitterLanguage? {
        switch fileExtension.lowercased() {
        case "swift": return .swift
        case "py": return .python
        case "c", "h": return .c
        case "html", "htm": return .html
        case "json": return .json
        default: return nil
        }
    }
}
