# Markdown Studio

A native macOS Markdown editor with live preview, syntax highlighting, themes, and customizable editing options.

![Markdown Studio editor and live preview](docs/mockup.png)

## [Download for macOS](https://github.com/Alyetama/Markdown-Studio/releases/latest/download/Markdown-Studio.dmg)

Requires macOS 14 or later.

## Features

- Live side-by-side Markdown editing and preview
- Open several files as themed tabs in one window
- Preview renders tables, task lists, nested lists, images and animated GIFs, block quotes, and badge rows
- Syntax highlighting in fenced code blocks across ~45 languages, including YAML, JSON, TOML, diff, and Dockerfile
- Raw HTML support for the patterns READMEs use: centered logos, `<picture>` with a dark variant, and inline emphasis
- Same-file section links (`[Install](#install)`) jump to the heading, using GitHub's anchor rules
- Color syntax highlighting for Markdown source, with real bold and heading weights
- Formatting shortcuts: ⌘B bold, ⌘I italic, ⇧⌘X strikethrough, ⌘E inline code, ⌘K link
- Editor, split, and preview workspace modes (⌘1 / ⌘2 / ⌘3)
- System, Midnight, Graphite, Dracula, and One Dark themes, which drive editor *and* code colors
- Configurable typography, wrapping, spelling, and preview behavior
- Opens `.md`, `.markdown`, `.mdown`, `.mkd`, and `.mkdn` files, plus plain text

## Limitations

- Not signed or notarized with an Apple Developer ID, so the first launch needs the steps below.
- Raw HTML support covers the subset READMEs use — headings, paragraphs, images, `<picture>`, `align`, and inline emphasis. Other tags are dropped rather than shown as text.
- Code highlighting is a single-pass tokenizer, so it does not track nesting: a construct that mixes quoting rules can mislead it for the rest of a line. Fenced blocks with no language tag, or an unrecognized one, are left unhighlighted on purpose.
- Documents longer than about 800 blocks switch the preview to lazy layout, which trades a little scroll-bar drift for staying responsive while typing.

## First launch

Markdown Studio is not signed with an Apple Developer ID, so macOS may block it the first time you open it.

1. In Finder, right-click (or Control-click) **Markdown Studio.app**, choose **Open**, then click **Open**.
2. If that option is blocked on newer macOS versions, open **System Settings → Privacy & Security**, scroll down, and click **Open Anyway** for Markdown Studio.
3. If needed, use this Terminal fallback:

   ```sh
   /usr/bin/xattr -dr com.apple.quarantine "/Applications/Markdown Studio.app"
   ```

## Build from source

Install Xcode 16 or later, then run:

```sh
chmod +x build-app.sh
./build-app.sh
```

The ad-hoc-signed application bundle is created at `dist/Markdown Studio.app`.

## License

[MIT](LICENSE) © 2026 Alyetama
