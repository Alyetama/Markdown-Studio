Markdown Studio v1.1.0 upgrades the preview to render tables, task lists, nested lists, and images, adds formatting shortcuts, and makes the editor faster on large documents.

## What's new

- Preview now renders GitHub-style tables with column alignment, task-list checkboxes, nested and correctly numbered ordered lists, remote images, and multi-line block quotes.
- Code blocks in the preview show their language and include a one-click Copy button.
- YAML front matter is skipped instead of rendering as stray text.
- Format menu with ⌘B bold, ⌘I italic, ⇧⌘X strikethrough, ⌘E inline code, and ⌘K link — all apply at the cursor and wrap the current selection.
- Switch Editor, Split, and Preview modes with ⌘1, ⌘2, and ⌘3.
- Headings, bold, and italic now render with real font weight in the editor's syntax highlighting.
- Faster keystroke handling: highlight patterns are compiled once and view updates only touch what changed.
- Status bar adds an estimated reading time.
- Drag-and-drop also accepts `.mdown`, `.mkd`, `.mkdn`, and plain-text files.

## First launch

Markdown Studio is not signed with an Apple Developer ID, so macOS may block it the first time you open it.

1. In Finder, right-click (or Control-click) **Markdown Studio.app**, choose **Open**, then click **Open**.
2. If that option is blocked on newer macOS versions, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** for Markdown Studio.
3. If needed, use this Terminal fallback:

   ```sh
   /usr/bin/xattr -dr com.apple.quarantine "/Applications/Markdown Studio.app"
   ```
