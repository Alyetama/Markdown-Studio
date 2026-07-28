Markdown Studio v1.2.0 opens files as tabs in one window, renders the HTML that READMEs rely on, highlights code in the preview across about 45 languages, and fixes the scroll-bar flicker in long documents.

## Tabs

- Open any number of files as tabs in a single window instead of one window per file.
- The tab strip follows the active theme, and each tab's close button sits on the right.
- Unsaved tabs show a dot until you hover them; closing one asks before discarding work.
- Save with ⌘S, Save As with ⇧⌘S, and close a tab with ⌘W.

## Preview

- Fenced code blocks are syntax highlighted in roughly 45 languages, including YAML, JSON, TOML, diff, Dockerfile, Makefile, Terraform, GraphQL, and the usual application languages. Keys, tags, attributes, and diff lines are colored, not just keywords.
- Images render, including local paths relative to the document, animated GIFs, and README badge rows.
- Raw HTML is rendered rather than printed: headings, paragraphs, images, `<picture>` with a dark-mode variant, `align="center"`, and inline emphasis.
- Links to a heading in the same file (`[Install](#install)`) scroll to that heading, using the same anchor rules as GitHub.
- Hovering a link shows the pointing hand.
- Tables render with column alignment; task lists, nested lists, and correctly numbered ordered lists all work.

## Editor and window

- Scrolling a long document no longer makes the scroll bar flicker: the document is laid out up front so its height stops changing as you scroll.
- Themes now drive syntax colors too, so Dracula and One Dark use their own published palettes instead of the macOS system colors.
- A Settings button sits in the toolbar, and the view-mode picker no longer stretches across the window.
- Launching returns to the home screen after a clean quit, and restores your tabs when something was left unsaved.

## First launch

Markdown Studio is not signed with an Apple Developer ID, so macOS may block it the first time you open it.

1. In Finder, right-click (or Control-click) **Markdown Studio.app**, choose **Open**, then click **Open**.
2. If that option is blocked on newer macOS versions, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** for Markdown Studio.
3. If needed, use this Terminal fallback:

   ```sh
   /usr/bin/xattr -dr com.apple.quarantine "/Applications/Markdown Studio.app"
   ```
