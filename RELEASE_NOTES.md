Markdown Studio v1.0.1 adds drag-and-drop opening for `.md` and `.markdown` files, introduces the One Dark theme, and simplifies the home page.

## What's new

- Drop Markdown files onto the home page or an editor window to open them.
- Choose the new One Dark theme in Settings → Appearance.
- Enjoy a cleaner home page with fewer distractions.

## First launch

Markdown Studio is not signed with an Apple Developer ID, so macOS may block it the first time you open it.

1. In Finder, right-click (or Control-click) **Markdown Studio.app**, choose **Open**, then click **Open**.
2. If that option is blocked on newer macOS versions, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** for Markdown Studio.
3. If needed, use this Terminal fallback:

   ```sh
   xattr -dr com.apple.quarantine "/Applications/Markdown Studio.app"
   ```
