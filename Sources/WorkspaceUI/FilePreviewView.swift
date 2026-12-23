import SwiftUI
import UIKit

struct NonTextTabView: View {
    @EnvironmentObject private var settings: AppSettings
    let tab: EditorTab

    var body: some View {
        VStack(spacing: 14) {
            switch tab.kind {
            case .image(let data):
                if let uiImage = UIImage(data: data) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .padding()
                    Text(settings.s(.imagePreviewReadOnly))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.bottom, 12)
                } else {
                    binaryPlaceholder(bytes: Int64(data.count))
                }
            case .binary(let bytes):
                binaryPlaceholder(bytes: bytes)
            case .text:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.opacity(0.25))
    }

    private func binaryPlaceholder(bytes: Int64) -> some View {
        let formatted = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        return VStack(spacing: 10) {
            Image(systemName: "doc.zipper")
                .font(.system(size: 44))
                .foregroundStyle(.secondary)
            Text(tab.name)
                .font(.headline)
            Text(settings.f(.binaryFileNotice, formatted))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
        }
    }
}
