import Runestone
import TreeSitterSwiftRunestone
import TreeSitterPythonRunestone
import TreeSitterCRunestone
import TreeSitterHTMLRunestone
import TreeSitterJSONRunestone
import TreeSitterJavaScriptRunestone
import TreeSitterTypeScriptRunestone
import TreeSitterCSSRunestone
import TreeSitterMarkdownRunestone
import TreeSitterYAMLRunestone
import TreeSitterBashRunestone

enum LanguageMapper {
    static func language(for fileExtension: String) -> TreeSitterLanguage? {
        switch fileExtension.lowercased() {
        case "swift": return .swift
        case "py": return .python
        case "c", "h": return .c
        case "html", "htm": return .html
        case "json": return .json
        case "js", "mjs", "cjs": return .javaScript
        case "jsx": return .jsx
        case "ts", "mts", "cts": return .typeScript
        case "css": return .css
        case "md", "markdown": return .markdown
        case "yml", "yaml": return .yaml
        case "sh", "bash", "zsh": return .bash
        default: return nil
        }
    }
}
