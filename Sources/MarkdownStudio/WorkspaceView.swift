import SwiftUI
import AppKit

/// The whole window: the home screen until a file is open, then the tab strip and editor.
struct WorkspaceView: View {
    @EnvironmentObject private var workspace: WorkspaceModel
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        Group {
            if let document = workspace.selected {
                VStack(spacing: 0) {
                    if workspace.documents.count > 1 {
                        TabStrip(theme: theme)
                    }
                    EditorView(document: document)
                }
            } else {
                HomeView()
            }
        }
        .frame(minWidth: 900, minHeight: 600)
        .preferredColorScheme(theme.colorScheme)
        .navigationTitle(workspace.selected?.fileName ?? "Markdown Studio")
        .background(WindowConfigurator { window in
            // A transparent titlebar was only needed to tint AppKit's tab bar; with the strip
            // in the content it just lets the active tab bleed up behind the toolbar.
            window.backgroundColor = theme.editorBackground
        })
        .markdownFileDropTarget { url in
            workspace.open(url)
        }
    }
}

/// The app's own tab strip, in place of AppKit's tab bar.
struct TabStrip: View {
    @EnvironmentObject private var workspace: WorkspaceModel
    let theme: AppTheme

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 1) {
                ForEach(workspace.documents) { document in
                    TabItemView(document: document, theme: theme,
                                isSelected: document.id == workspace.selectedID,
                                select: { workspace.selectedID = document.id },
                                close: { workspace.requestClose(document) })
                }
                Spacer(minLength: 0)
            }
        }
        .background(Color(nsColor: theme.tabStripBackground))
        .overlay(alignment: .bottom) {
            Rectangle().fill(.separator.opacity(0.5)).frame(height: 1)
        }
    }
}

private struct TabItemView: View {
    @ObservedObject var document: OpenDocument
    let theme: AppTheme
    let isSelected: Bool
    let select: () -> Void
    let close: () -> Void
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 7) {
            Text(document.fileName)
                .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                .lineLimit(1)
                .foregroundStyle(isSelected
                                 ? Color(nsColor: theme.editorText)
                                 : Color(nsColor: theme.tabInactiveText))
            Spacer(minLength: 0)
            // An unsaved tab shows a dot, which becomes the close button on hover.
            if document.isDirty && !isHovering {
                Circle()
                    .fill(Color(nsColor: theme.syntax.listMarker))
                    .frame(width: 7, height: 7)
            } else {
                Button(action: close) {
                    Image(systemName: "xmark")
                        .font(.system(size: 8, weight: .bold))
                        .frame(width: 15, height: 15)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color(nsColor: isSelected ? theme.editorText : theme.tabInactiveText))
                .opacity(isHovering || isSelected ? 1 : 0)
                .accessibilityLabel("Close \(document.fileName)")
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(width: 168, height: 32)
        .background(Color(nsColor: isSelected ? theme.tabActiveBackground : theme.tabStripBackground))
        .overlay(alignment: .top) {
            if isSelected {
                Rectangle()
                    .fill(Color(nsColor: theme.syntax.headingMajor))
                    .frame(height: 2)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { isHovering = $0 }
        .help(document.url?.path ?? "Untitled")
    }
}
