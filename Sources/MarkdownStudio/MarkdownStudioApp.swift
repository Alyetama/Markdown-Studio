import SwiftUI
import UniformTypeIdentifiers

let starterMarkdown = """
# Welcome to Markdown Studio

Write on the left and see your document rendered instantly on the right.

## Quick start

- Use **bold**, *italic*, and `inline code`
- Add [links](https://www.markdownguide.org)
- Drag the divider to resize either pane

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
            CommandGroup(after: .textEditing) {
                Divider()
                Button("Insert Link") { NotificationCenter.default.post(name: .insertMarkdownLink, object: nil) }
                    .keyboardShortcut("k", modifiers: [.command])
            }
        }
        Settings { SettingsView() }
    }

}

extension Notification.Name {
    static let insertMarkdownLink = Notification.Name("insertMarkdownLink")
}
