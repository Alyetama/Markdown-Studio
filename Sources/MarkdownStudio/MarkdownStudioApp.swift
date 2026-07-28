import SwiftUI
import AppKit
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

/// Handles the parts of a document app that AppKit still owns: files opened from Finder, and
/// deciding what a launch should show.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Window state is this app's own business now; macOS restoring windows on top of a
        // restored session would double up.
        UserDefaults.standard.set(false, forKey: "NSQuitAlwaysKeepsWindows")
        MainActor.assumeIsolated { WorkspaceModel.shared.restoreSession() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        MainActor.assumeIsolated {
            for url in urls { WorkspaceModel.shared.open(url) }
        }
    }

    /// Launching plain should land on the home screen, not an empty document.
    func applicationShouldOpenUntitledFile(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    /// Quitting keeps unsaved work rather than interrogating about it; the next launch hands
    /// the tabs back exactly as they were. A session with nothing unsaved is not worth keeping.
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        MainActor.assumeIsolated { WorkspaceModel.shared.persistSession() }
        return .terminateNow
    }
}

@main
struct MarkdownStudioApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var workspace = WorkspaceModel.shared

    var body: some Scene {
        // A single window: documents are tabs inside it rather than windows of their own.
        Window("Markdown Studio", id: "main") {
            WorkspaceView()
                .environmentObject(workspace)
        }
        .defaultSize(width: 1120, height: 740)
        .commands {
            FileCommands(workspace: workspace)
            FormatCommands()
            ViewModeCommands()
        }
        Settings { SettingsView() }
    }
}

struct FileCommands: Commands {
    @ObservedObject var workspace: WorkspaceModel
    @State private var errorMessage: String?

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New") { workspace.newDocument() }
                .keyboardShortcut("n", modifiers: [.command])
            Button("Open…") { _ = workspace.chooseAndOpen() }
                .keyboardShortcut("o", modifiers: [.command])
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close Tab") {
                if let document = workspace.selected { workspace.requestClose(document) }
            }
            .keyboardShortcut("w", modifiers: [.command])
            .disabled(workspace.selected == nil)

            Divider()

            Button("Save") {
                if let document = workspace.selected { _ = workspace.save(document) }
            }
            .keyboardShortcut("s", modifiers: [.command])
            .disabled(workspace.selected == nil)

            Button("Save As…") {
                if let document = workspace.selected { _ = workspace.saveAs(document) }
            }
            .keyboardShortcut("s", modifiers: [.command, .shift])
            .disabled(workspace.selected == nil)
        }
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
