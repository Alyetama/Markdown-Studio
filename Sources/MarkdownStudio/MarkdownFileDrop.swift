import SwiftUI
import UniformTypeIdentifiers

private struct MarkdownFileDropModifier: ViewModifier {
    let open: (URL) -> Void
    @State private var isTargeted = false

    func body(content: Content) -> some View {
        content
            .onDrop(of: [UTType.fileURL.identifier], isTargeted: $isTargeted) { providers in
                guard let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) else {
                    return false
                }
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    let url: URL?
                    if let value = item as? URL {
                        url = value
                    } else if let data = item as? Data {
                        url = URL(dataRepresentation: data, relativeTo: nil)
                    } else {
                        url = nil
                    }

                    guard let url, ["md", "markdown", "mdown", "mkd", "mkdn", "txt", "text"].contains(url.pathExtension.lowercased()) else { return }
                    DispatchQueue.main.async { open(url) }
                }
                return true
            }
            .overlay {
                if isTargeted {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 16)
                            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [9, 6]))
                        VStack(spacing: 12) {
                            Image(systemName: "doc.badge.arrow.up")
                                .font(.system(size: 38, weight: .medium))
                            Text("Drop to Open Markdown")
                                .font(.title3.bold())
                            Text(".md, .markdown, and plain-text files")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(12)
                    .allowsHitTesting(false)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: 0.15), value: isTargeted)
    }
}

extension View {
    func markdownFileDropTarget(open: @escaping (URL) -> Void) -> some View {
        modifier(MarkdownFileDropModifier(open: open))
    }
}
