Markdown Studio v1.0.0 introduces a native macOS Markdown workspace with live preview, colorful syntax highlighting, multiple themes, persistent editor settings, and standard Markdown document support.

## First launch

Markdown Studio is not signed with an Apple Developer ID, so macOS may block it the first time you open it.

1. In Finder, right-click (or Control-click) **Markdown Studio.app**, choose **Open**, then click **Open**.
2. If that option is blocked on newer macOS versions, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** for Markdown Studio.
3. If needed, use this Terminal fallback:

   ```sh
   xattr -dr com.apple.quarantine "/Applications/Markdown Studio.app"
   ```
