import UIKit
import Runestone

enum EditorThemeID: String, CaseIterable, Identifiable {
    case darkPlus
    case oneDark
    case githubDark
    case dracula

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .darkPlus: return "Dark+"
        case .oneDark: return "One Dark"
        case .githubDark: return "GitHub Dark"
        case .dracula: return "Dracula"
        }
    }

    var palette: ThemePalette {
        switch self {
        case .darkPlus:
            return ThemePalette(
                background: UIColor(hex: 0x1E1E1E),
                text: UIColor(hex: 0xD4D4D4),
                gutter: UIColor(hex: 0x1E1E1E),
                lineNumber: UIColor(hex: 0x858585),
                selectedLine: UIColor(hex: 0x2A2D2E),
                keyword: UIColor(hex: 0x569CD6),
                string: UIColor(hex: 0xCE9178),
                comment: UIColor(hex: 0x6A9955),
                number: UIColor(hex: 0xB5CEA8),
                type: UIColor(hex: 0x4EC9B0),
                function: UIColor(hex: 0xDCDCAA),
                property: UIColor(hex: 0x9CDCFE)
            )
        case .oneDark:
            return ThemePalette(
                background: UIColor(hex: 0x282C34),
                text: UIColor(hex: 0xABB2BF),
                gutter: UIColor(hex: 0x282C34),
                lineNumber: UIColor(hex: 0x5C6370),
                selectedLine: UIColor(hex: 0x2C313C),
                keyword: UIColor(hex: 0xC678DD),
                string: UIColor(hex: 0x98C379),
                comment: UIColor(hex: 0x5C6370),
                number: UIColor(hex: 0xD19A66),
                type: UIColor(hex: 0xE5C07B),
                function: UIColor(hex: 0x61AFEF),
                property: UIColor(hex: 0xE06C75)
            )
        case .githubDark:
            return ThemePalette(
                background: UIColor(hex: 0x0D1117),
                text: UIColor(hex: 0xE6EDF3),
                gutter: UIColor(hex: 0x0D1117),
                lineNumber: UIColor(hex: 0x6E7681),
                selectedLine: UIColor(hex: 0x161B22),
                keyword: UIColor(hex: 0xFF7B72),
                string: UIColor(hex: 0xA5D6FF),
                comment: UIColor(hex: 0x8B949E),
                number: UIColor(hex: 0x79C0FF),
                type: UIColor(hex: 0xFFA657),
                function: UIColor(hex: 0xD2A8FF),
                property: UIColor(hex: 0x79C0FF)
            )
        case .dracula:
            return ThemePalette(
                background: UIColor(hex: 0x282A36),
                text: UIColor(hex: 0xF8F8F2),
                gutter: UIColor(hex: 0x282A36),
                lineNumber: UIColor(hex: 0x6272A4),
                selectedLine: UIColor(hex: 0x44475A),
                keyword: UIColor(hex: 0xFF79C6),
                string: UIColor(hex: 0xF1FA8C),
                comment: UIColor(hex: 0x6272A4),
                number: UIColor(hex: 0xBD93F9),
                type: UIColor(hex: 0x8BE9FD),
                function: UIColor(hex: 0x50FA7B),
                property: UIColor(hex: 0xFFB86C)
            )
        }
    }
}

struct ThemePalette {
    let background: UIColor
    let text: UIColor
    let gutter: UIColor
    let lineNumber: UIColor
    let selectedLine: UIColor
    let keyword: UIColor
    let string: UIColor
    let comment: UIColor
    let number: UIColor
    let type: UIColor
    let function: UIColor
    let property: UIColor
}

final class CodePocketTheme: Runestone.Theme {
    private let base = DefaultTheme()
    let palette: ThemePalette
    private let fontSize: CGFloat

    init(themeID: EditorThemeID, fontSize: CGFloat) {
        self.palette = themeID.palette
        self.fontSize = fontSize
    }

    var font: UIFont { .monospacedSystemFont(ofSize: fontSize, weight: .regular) }
    var textColor: UIColor { palette.text }
    var gutterBackgroundColor: UIColor { palette.gutter }
    var gutterHairlineColor: UIColor { palette.selectedLine }
    var lineNumberColor: UIColor { palette.lineNumber }
    var lineNumberFont: UIFont { .monospacedSystemFont(ofSize: max(fontSize - 2, 10), weight: .regular) }
    var selectedLineBackgroundColor: UIColor { palette.selectedLine }
    var selectedLinesLineNumberColor: UIColor { palette.text }
    var selectedLinesGutterBackgroundColor: UIColor { palette.selectedLine }
    var invisibleCharactersColor: UIColor { palette.lineNumber.withAlphaComponent(0.6) }
    var pageGuideHairlineColor: UIColor { palette.selectedLine }
    var pageGuideBackgroundColor: UIColor { .clear }
    var markedTextBackgroundColor: UIColor { palette.selectedLine }

    func textColor(for highlightName: String) -> UIColor? {
        if highlightName.contains("keyword") { return palette.keyword }
        if highlightName.contains("string") { return palette.string }
        if highlightName.contains("comment") { return palette.comment }
        if highlightName.contains("number") || highlightName.contains("float") { return palette.number }
        if highlightName.contains("type") || highlightName.contains("constructor") { return palette.type }
        if highlightName.contains("function") || highlightName.contains("method") { return palette.function }
        if highlightName.contains("property") || highlightName.contains("field") { return palette.property }
        return base.textColor(for: highlightName)
    }

    func fontTraits(for highlightName: String) -> FontTraits {
        if highlightName.contains("keyword") { return .bold }
        if highlightName.contains("comment") { return .italic }
        return base.fontTraits(for: highlightName)
    }
}

extension UIColor {
    convenience init(hex: Int, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255.0,
            green: CGFloat((hex >> 8) & 0xFF) / 255.0,
            blue: CGFloat(hex & 0xFF) / 255.0,
            alpha: alpha
        )
    }
}
