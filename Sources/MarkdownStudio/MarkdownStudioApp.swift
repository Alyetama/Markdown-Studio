import SwiftUI
import UniformTypeIdentifiers

let starterMarkdown = """
# Welcome to Markdown Studio

Write on the left and see your document rendered instantly on the right.

## Quick start

- Use **bold**, *italic*, ~~strikethrough~~, and `inline code`
- Add [links](https://www.markdownguide.org) with ⌘K
- Nest lists by indenting two spaces:
  - Ordered and unordered both work
  - Drag the divider to resize either pane
- [x] Track work with task lists
- [ ] Ship something today

## Tables

| Action | Shortcut |
| --- | :-: |
| Bold / Italic | ⌘B · ⌘I |
| Inline code | ⌘E |
| Editor · Split · Preview | ⌘1 · ⌘2 · ⌘3 |

> Your work uses standard Markdown files, so it stays portable.

```swift
let message = "Hello, Markdown!"
print(message)
```
"""

extension UTType {
    static let markdownDocument = UTType(importedAs: "net.daringfireball.markdown")
}

struct MarkdownDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.markdownDocument, .plainText] }
    static var writableContentTypes: [UTType] { [.markdownDocument] }

    var text: String

    init(text: String = "") { self.text = text }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents,
              let value = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        text = value
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

@main
struct MarkdownStudioApp: App {
    var body: some Scene {
        WindowGroup("Markdown Studio", id: "home") {
            HomeView()
        }
        .windowResizability(.contentSize)

        DocumentGroup(newDocument: MarkdownDocument(text: starterMarkdown)) { file in
            EditorView(document: file.$document)
        }
        .defaultSize(width: 1120, height: 740)
        .commands {
            FormatCommands()
            ViewModeCommands()
        }
        Settings { SettingsView() }
    }

}

struct FormatCommands: Commands {
    var body: some Commands {
        CommandMenu("Format") {
            Button("Bold") { post(.bold) }
                .keyboardShortcut("b", modifiers: [.command])
            Button("Italic") { post(.italic) }
                .keyboardShortcut("i", modifiers: [.command])
            Button("Strikethrough") { post(.strikethrough) }
                .keyboardShortcut("x", modifiers: [.command, .shift])
            Button("Inline Code") { post(.code) }
                .keyboardShortcut("e", modifiers: [.command])
            Divider()
            Button("Insert Link") { post(.link) }
                .keyboardShortcut("k", modifiers: [.command])
        }
    }

    private func post(_ action: MarkdownFormatAction) {
        NotificationCenter.default.post(name: .applyMarkdownFormat, object: action.rawValue)
    }
}

struct ViewModeCommands: Commands {
    @FocusedBinding(\.workspaceMode) private var mode

    var body: some Commands {
        CommandGroup(before: .toolbar) {
            Button("Editor Only") { mode = .editor }
                .keyboardShortcut("1", modifiers: [.command])
                .disabled(mode == nil)
            Button("Split View") { mode = .split }
                .keyboardShortcut("2", modifiers: [.command])
                .disabled(mode == nil)
            Button("Preview Only") { mode = .preview }
                .keyboardShortcut("3", modifiers: [.command])
                .disabled(mode == nil)
            Divider()
        }
    }
}
