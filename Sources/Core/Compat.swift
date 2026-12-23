import SwiftUI

extension ToolbarItemPlacement {
    static var compatLeading: ToolbarItemPlacement {
        if #available(iOS 17.0, *) {
            return .topBarLeading
        }
        return .navigationBarLeading
    }

    static var compatTrailing: ToolbarItemPlacement {
        if #available(iOS 17.0, *) {
            return .topBarTrailing
        }
        return .navigationBarTrailing
    }
}

extension View {
    @ViewBuilder
    func compatNavigationContainer() -> some View {
        if #available(iOS 16.0, *) {
            NavigationStack { self }
        } else {
            NavigationView { self }
                .navigationViewStyle(.stack)
        }
    }
}

struct CompatLabeledRow<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            LabeledContent(title) {
                content()
            }
        } else {
            HStack {
                Text(title)
                Spacer()
                content()
                    .foregroundStyle(.secondary)
            }
        }
    }
}

extension Font {
    static func compatMono(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        if #available(iOS 16.0, *) {
            return .system(style, design: .monospaced).weight(weight)
        }
        return .system(style, design: .monospaced)
    }
}
