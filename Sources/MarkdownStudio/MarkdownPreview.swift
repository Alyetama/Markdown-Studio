import SwiftUI
import AppKit

private enum TaskState: Sendable { case none, open, done }

private enum ColumnAlignment: Sendable {
    case leading, center, trailing
}

/// HTML in a README centres its logo and tagline, so blocks carry the alignment they were given.
enum BlockAlignment: Sendable {
    case leading, center

    var horizontal: HorizontalAlignment { self == .center ? .center : .leading }
    var frame: Alignment { self == .center ? .center : .leading }
    var text: TextAlignment { self == .center ? .center : .leading }
}

struct InlineImage: Sendable, Identifiable {
    let id: Int
    let alt: String
    let source: String
    /// `<picture>` offers a dark-mode variant; the view picks whichever matches.
    var darkSource: String?
    var width: Double?
}

private enum MarkdownBlock: Sendable {
    case heading(level: Int, text: String, anchor: String, alignment: BlockAlignment = .leading)
    case paragraph(String, alignment: BlockAlignment = .leading)
    case quote(String)
    case listItem(text: String, marker: String, indent: Int, task: TaskState)
    case code(language: String, text: String, spans: [CodeSpan])
    case table(headers: [String], alignments: [ColumnAlignment], rows: [[String]])
    case images([InlineImage], alignment: BlockAlignment = .leading)
    case rule
}

private struct RenderedBlock: Identifiable, Sendable {
    let id: Int
    let content: MarkdownBlock
}

struct MarkdownPreview: View {
    let source: String
    /// The document's own folder, so `docs/demo.gif` resolves the way it would on GitHub.
    var baseURL: URL?
    @State private var blocks: [RenderedBlock] = []
    @State private var scrollProxy: ScrollViewProxy?
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @AppStorage("previewFontSize") private var fontSize = 16.0
    @AppStorage("previewWidth") private var previewWidth = 760.0
    @AppStorage("previewDelay") private var previewDelay = 120.0

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                documentStack
                .frame(maxWidth: previewWidth, alignment: .leading)
                .padding(.horizontal, 34)
                .padding(.vertical, 30)
                // Fill the pane so the background reaches the window edge, and keep the
                // reading column centred instead of letting the scroll view hug its content.
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .environment(\.openURL, OpenURLAction { url in
                handleLink(url) ? .handled : .systemAction
            })
            .onAppear { scrollProxy = proxy }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: theme.editorBackground))
        .task(id: source) {
            // Coalesce rapid edits and keep Markdown parsing off the UI thread.
            if !blocks.isEmpty {
                try? await Task.sleep(for: .milliseconds(previewDelay))
            }
            guard !Task.isCancelled else { return }
            let input = source
            let parsed = await Task.detached(priority: .userInitiated) {
                parseMarkdown(input).enumerated().map { RenderedBlock(id: $0.offset, content: $0.element) }
            }.value
            guard !Task.isCancelled else { return }
            blocks = parsed
        }
    }

    /// Anchors a `#section` link can reach in this document.
    private var anchors: Set<String> {
        Set(blocks.compactMap { block in
            if case let .heading(_, _, anchor, _) = block.content { anchor } else { nil }
        })
    }

    /// Sends a same-document `#section` link to its heading. Returns false for every other link
    /// so the caller opens it the usual way. A fragment with no path and no scheme is the only
    /// shape that means "this file".
    private func handleLink(_ url: URL) -> Bool {
        guard url.scheme == nil, url.path.isEmpty,
              let fragment = url.fragment(percentEncoded: false)?.lowercased() else {
            return false
        }
        // A link to a heading that does not exist stays put rather than asking the shell to
        // open "#nowhere", which it cannot do.
        guard anchors.contains(fragment), let proxy = scrollProxy else { return true }
        withAnimation(.easeOut(duration: 0.25)) {
            proxy.scrollTo(fragment, anchor: .top)
        }
        return true
    }

    /// Past this many blocks, laying the whole document out costs more than the steadier
    /// scrolling is worth, and re-laying it out on every edit would make typing lag.
    private var eagerBlockLimit: Int { 800 }

    /// A lazy stack only measures the blocks it has realized, so the content height keeps growing
    /// as you scroll and the scroller thumb jumps to match — the flicker. Laying every block out
    /// up front fixes the height. Very long documents keep the lazy path and trade some scroller
    /// drift for a preview that stays responsive while typing.
    @ViewBuilder
    private var documentStack: some View {
        if blocks.count <= eagerBlockLimit {
            VStack(alignment: .leading, spacing: 13) {
                ForEach(blocks) { block in
                    blockView(block.content)
                }
            }
        } else {
            LazyVStack(alignment: .leading, spacing: 13) {
                ForEach(blocks) { block in
                    blockView(block.content)
                }
            }
        }
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case let .heading(level, text, anchor, alignment):
            VStack(alignment: alignment.horizontal, spacing: 7) {
                inlineText(text)
                    .font(.system(size: max(18, 34 - CGFloat(level * 4)), weight: level < 3 ? .bold : .semibold))
                    .multilineTextAlignment(alignment.text)
                    .frame(maxWidth: .infinity, alignment: alignment.frame)
                    .textSelection(.enabled)
                if level <= 2 { Divider() }
            }
            .padding(.top, level == 1 ? 4 : 8)
            // What a same-document link scrolls to.
            .id(anchor)
        case let .paragraph(text, alignment):
            if markdownContainsLink(text), alignment == .leading {
                RichText(markdown: text, font: .systemFont(ofSize: fontSize),
                         color: theme.editorText, lineSpacing: 5,
                         linkColor: theme.syntax.link, onLink: handleLink)
                    // Forces a finite width proposal, so the text wraps in the reading column.
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                inlineText(text).font(.system(size: fontSize)).lineSpacing(5)
                    .multilineTextAlignment(alignment.text)
                    .frame(maxWidth: .infinity, alignment: alignment.frame)
                    .textSelection(.enabled)
            }
        case let .quote(text):
            HStack(alignment: .top, spacing: 13) {
                RoundedRectangle(cornerRadius: 2).fill(Color.accentColor.opacity(0.65)).frame(width: 4)
                if markdownContainsLink(text) {
                    RichText(markdown: text,
                             font: NSFontManager.shared.convert(.systemFont(ofSize: fontSize),
                                                                toHaveTrait: .italicFontMask),
                             color: .secondaryLabelColor, lineSpacing: 4,
                             linkColor: theme.syntax.link, onLink: handleLink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 5)
                } else {
                    inlineText(text).font(.system(size: fontSize)).italic().foregroundStyle(.secondary)
                        .lineSpacing(4).textSelection(.enabled).padding(.vertical, 5)
                }
            }
        case let .listItem(text, marker, indent, task):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                listMarker(marker, task: task)
                    .frame(minWidth: 20, alignment: .trailing)
                if markdownContainsLink(text), task != .done {
                    RichText(markdown: text, font: .systemFont(ofSize: fontSize),
                             color: theme.editorText,
                             linkColor: theme.syntax.link, onLink: handleLink)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // An NSView has no text baseline of its own, so the bullet would sit
                        // above the first line without this.
                        .alignmentGuide(.firstTextBaseline) { _ in
                            NSFont.systemFont(ofSize: fontSize).ascender
                        }
                } else {
                    (task == .done ? inlineText(text).strikethrough().foregroundStyle(.secondary) : inlineText(text))
                        .font(.system(size: fontSize))
                        .textSelection(.enabled)
                }
            }
            .padding(.leading, CGFloat(indent) * 20)
        case let .code(language, text, spans):
            CodeBlockView(language: language, text: text, spans: spans, theme: theme)
        case let .table(headers, alignments, rows):
            TableBlockView(headers: headers, alignments: alignments, rows: rows, fontSize: fontSize)
        case let .images(images, alignment):
            ImageRowView(images: images, baseURL: baseURL)
                .frame(maxWidth: .infinity, alignment: alignment.frame)
        case .rule:
            Divider().padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private func listMarker(_ marker: String, task: TaskState) -> some View {
        switch task {
        case .none:
            Text(marker).foregroundStyle(.secondary).monospacedDigit()
        case .open:
            Image(systemName: "square").foregroundStyle(.secondary)
                .font(.system(size: max(11, fontSize - 3)))
        case .done:
            Image(systemName: "checkmark.square.fill").foregroundStyle(.tint)
                .font(.system(size: max(11, fontSize - 3)))
        }
    }
}

/// Renders inline Markdown (bold, italic, code, links, strikethrough) as styled Text.
private func inlineText(_ value: String) -> Text {
    let parsed = (try? AttributedString(markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
        ?? AttributedString(value)
    return Text(parsed)
}

// MARK: - Block views

private struct CodeBlockView: View {
    let language: String
    let text: String
    let spans: [CodeSpan]
    let theme: AppTheme
    @State private var copied = false

    /// Colors are applied here rather than at parse time so switching themes recolors existing
    /// code without reparsing the document.
    private var highlighted: AttributedString {
        let plain = theme.editorText
        var result = AttributedString()
        for span in spans {
            var piece = AttributedString(span.text)
            piece.foregroundColor = Color(nsColor: theme.syntax.color(for: span.kind, plain: plain))
            result += piece
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(language.isEmpty ? "code" : language)
                    .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                Spacer()
                Button(action: copy) {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .foregroundStyle(copied ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                .accessibilityLabel("Copy code")
            }
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Color(nsColor: .separatorColor).opacity(0.18))
            Divider()
            ScrollView(.horizontal) {
                // Sized to the code itself, not to the viewport: a viewport-wide frame around
                // wider text leaves the scroll view showing the middle of the line with the
                // start of the command hidden off to the left.
                Text(highlighted).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                    .padding(13)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.45)))
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}

private struct TableBlockView: View {
    let headers: [String]
    let alignments: [ColumnAlignment]
    let rows: [[String]]
    let fontSize: Double

    var body: some View {
        ScrollView(.horizontal) {
            Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    ForEach(headers.indices, id: \.self) { column in
                        cell(headers[column], column: column)
                            .fontWeight(.semibold)
                            .background(Color(nsColor: .controlBackgroundColor))
                    }
                }
                Divider()
                ForEach(rows.indices, id: \.self) { rowIndex in
                    GridRow {
                        ForEach(headers.indices, id: \.self) { column in
                            cell(rows[rowIndex][column], column: column)
                                .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color(nsColor: .controlBackgroundColor).opacity(0.55))
                        }
                    }
                }
            }
            // Size to the columns so the border tracks the table instead of the pane,
            // and stripe each cell so a row reads as one continuous band.
            .fixedSize(horizontal: true, vertical: false)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.6)))
            .padding(1)
        }
    }

    private func alignment(_ column: Int) -> Alignment {
        switch column < alignments.count ? alignments[column] : .leading {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func cell(_ text: String, column: Int) -> some View {
        inlineText(text)
            .font(.system(size: max(11, fontSize - 1)))
            .padding(.horizontal, 12).padding(.vertical, 7)
            .frame(maxWidth: .infinity, alignment: alignment(column))
    }
}

/// Images on one line, so a row of README badges stays a row.
private struct ImageRowView: View {
    let images: [InlineImage]
    let baseURL: URL?

    var body: some View {
        if images.count == 1, let single = images.first {
            MarkdownImageView(image: single, baseURL: baseURL)
        } else {
            // Badges wrap instead of overflowing once the row runs out of width.
            FlowLayout(spacing: 6) {
                ForEach(images) { image in
                    MarkdownImageView(image: image, baseURL: baseURL)
                }
            }
        }
    }
}

private struct MarkdownImageView: View {
    let image: InlineImage
    let baseURL: URL?
    @Environment(\.colorScheme) private var colorScheme
    @State private var loaded: NSImage?
    @State private var didFail = false

    /// `<picture>` supplies a dark variant; pick it when the preview is dark, as a browser would.
    private var chosenSource: String {
        if colorScheme == .dark, let dark = image.darkSource { return dark }
        return image.source
    }

    var body: some View {
        Group {
            if let loaded {
                // No caption: alt text is a fallback for when the image is missing, and a
                // Markdown host does not print it under one that loaded.
                VStack(alignment: .leading, spacing: 6) {
                    // NSImageView rather than SwiftUI's Image: it animates GIFs, which Image
                    // renders as a single still frame.
                    AnimatedImageView(image: loaded)
                        .aspectRatio(loaded.size.width / max(loaded.size.height, 1), contentMode: .fit)
                        // An HTML width attribute wins, the way it does in a browser.
                        .frame(maxWidth: image.width ?? loaded.size.width, maxHeight: 460)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else if didFail {
                placeholder
            } else {
                ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(20)
            }
        }
        .task(id: resolved) {
            await load()
        }
    }

    private var resolved: URL? { resolveImageURL(chosenSource, baseURL: baseURL) }

    private func load() async {
        guard let url = resolved else {
            didFail = true
            return
        }
        // Serving a cached image synchronously keeps a scrolled-away image from reloading, and
        // therefore from resizing, when it comes back into view.
        if let cached = ImageCache.shared.image(for: url) {
            loaded = cached
            return
        }
        didFail = false
        if url.isFileURL {
            // NSImage is not Sendable, so the bytes cross the boundary and the image is built here.
            let path = url.path
            let data = await Task.detached(priority: .userInitiated) {
                FileManager.default.contents(atPath: path)
            }.value
            guard let data, let value = NSImage(data: data) else {
                didFail = true
                return
            }
            ImageCache.shared.store(value, for: url)
            loaded = value
        } else {
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let value = NSImage(data: data) else {
                didFail = true
                return
            }
            ImageCache.shared.store(value, for: url)
            loaded = value
        }
    }

    private var placeholder: some View {
        HStack(spacing: 10) {
            Image(systemName: "photo").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(image.alt.isEmpty ? "Image" : image.alt).font(.callout)
                Text(image.source).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(11)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.45)))
    }
}

/// Decoded images, kept so scrolling past one and back does not re-read and re-measure it.
final class ImageCache: @unchecked Sendable {
    static let shared = ImageCache()
    private let storage = NSCache<NSURL, NSImage>()

    private init() { storage.countLimit = 80 }

    func image(for url: URL) -> NSImage? { storage.object(forKey: url as NSURL) }
    func store(_ image: NSImage, for url: URL) { storage.setObject(image, forKey: url as NSURL) }
}

/// Resolves a Markdown image reference the way a Markdown host does: absolute URLs as given,
/// everything else relative to the document's own folder.
func resolveImageURL(_ source: String, baseURL: URL?) -> URL? {
    if let url = URL(string: source), let scheme = url.scheme?.lowercased() {
        switch scheme {
        case "http", "https", "file": return url
        // Anything else (data:, javascript:, …) is not something to fetch here.
        default: return nil
        }
    }
    let path = source.removingPercentEncoding ?? source
    if path.hasPrefix("/") { return URL(filePath: path) }
    if path.hasPrefix("~") { return URL(filePath: (path as NSString).expandingTildeInPath) }
    // An unsaved document has no folder to resolve against.
    guard let baseURL else { return nil }
    return URL(filePath: path, relativeTo: baseURL).standardizedFileURL
}

private struct AnimatedImageView: NSViewRepresentable {
    let image: NSImage

    func makeNSView(context: Context) -> NSImageView {
        let view = NSImageView()
        view.imageScaling = .scaleProportionallyUpOrDown
        view.animates = true
        view.image = image
        // Let SwiftUI decide the size instead of the image's natural dimensions.
        view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        view.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        view.setContentHuggingPriority(.defaultLow, for: .horizontal)
        view.setContentHuggingPriority(.defaultLow, for: .vertical)
        return view
    }

    func updateNSView(_ nsView: NSImageView, context: Context) {
        if nsView.image !== image { nsView.image = image }
        nsView.animates = true
    }
}

/// Wraps items onto the next line when the row is full — badge rows are usually too wide.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews: subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: min(width, proposal.width ?? width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews: subviews, width: bounds.width) {
            var x = bounds.minX
            for item in row.items {
                let size = subviews[item].sizeThatFits(.unspecified)
                subviews[item].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var items: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = []
        var current = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = current.items.isEmpty ? size.width : current.width + spacing + size.width
            if needed > width, !current.items.isEmpty {
                rows.append(current)
                current = Row()
            }
            current.width = current.items.isEmpty ? size.width : current.width + spacing + size.width
            current.height = max(current.height, size.height)
            current.items.append(index)
        }
        if !current.items.isEmpty { rows.append(current) }
        return rows
    }
}

// MARK: - Parser

private func parseMarkdown(_ source: String) -> [MarkdownBlock] {
    var blocks: [MarkdownBlock] = []
    var paragraph: [String] = []
    var quote: [String] = []
    var codeLines: [String] = []
    var codeLanguage = ""
    var inCode = false
    var orderedCounters: [Int: Int] = [:]
    var anchorCounts: [String: Int] = [:]

    func flushParagraph() {
        guard !paragraph.isEmpty else { return }
        blocks.append(.paragraph(paragraph.joined(separator: " ")))
        paragraph.removeAll()
    }

    func flushQuote() {
        guard !quote.isEmpty else { return }
        var parts: [String] = []
        var current: [String] = []
        for line in quote {
            if line.isEmpty {
                if !current.isEmpty { parts.append(current.joined(separator: " ")); current.removeAll() }
            } else {
                current.append(line)
            }
        }
        if !current.isEmpty { parts.append(current.joined(separator: " ")) }
        blocks.append(.quote(parts.joined(separator: "\n\n")))
        quote.removeAll()
    }

    func flushText() {
        flushParagraph()
        flushQuote()
    }

    let lines = source.components(separatedBy: .newlines)
    var index = 0

    // Skip YAML front matter so metadata doesn't render as a rule plus stray text.
    if lines.first?.trimmingCharacters(in: .whitespaces) == "---",
       let end = lines.dropFirst().firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }) {
        index = end + 1
    }

    while index < lines.count {
        let raw = lines[index]
        index += 1
        let trimmed = raw.trimmingCharacters(in: .whitespaces)

        if inCode {
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                appendCode(&blocks, language: codeLanguage, lines: codeLines)
                codeLines.removeAll()
                inCode = false
            } else {
                codeLines.append(raw)
            }
            continue
        }

        if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
            flushText()
            orderedCounters.removeAll()
            codeLanguage = trimmed.drop(while: { $0 == "`" || $0 == "~" }).trimmingCharacters(in: .whitespaces)
            inCode = true
            continue
        }

        if trimmed.isEmpty {
            flushText()
            orderedCounters.removeAll()
            continue
        }

        // Table: a row containing "|" followed by a separator row made of -, :, |.
        if trimmed.contains("|"), index < lines.count, isTableSeparator(lines[index]) {
            flushText()
            orderedCounters.removeAll()
            let headers = splitTableRow(trimmed)
            let alignments = tableAlignments(lines[index], count: headers.count)
            index += 1
            var rows: [[String]] = []
            while index < lines.count {
                let rowLine = lines[index].trimmingCharacters(in: .whitespaces)
                guard !rowLine.isEmpty, rowLine.contains("|") else { break }
                var cells = splitTableRow(rowLine)
                if cells.count < headers.count {
                    cells.append(contentsOf: Array(repeating: "", count: headers.count - cells.count))
                }
                rows.append(Array(cells.prefix(headers.count)))
                index += 1
            }
            blocks.append(.table(headers: headers, alignments: alignments, rows: rows))
            continue
        }

        // A raw HTML block runs until the next blank line, the same boundary a Markdown host uses.
        if trimmed.hasPrefix("<"), isHTMLBlockStart(trimmed) {
            flushText()
            orderedCounters.removeAll()
            var html = [raw]
            while index < lines.count, !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
                html.append(lines[index])
                index += 1
            }
            blocks.append(contentsOf: htmlBlocks(html.joined(separator: "\n")) { text in
                let base = headingAnchor(text)
                let seen = anchorCounts[base, default: 0]
                anchorCounts[base] = seen + 1
                return seen == 0 ? base : "\(base)-\(seen)"
            })
            continue
        }

        if trimmed.hasPrefix(">") {
            flushParagraph()
            orderedCounters.removeAll()
            quote.append(String(trimmed.dropFirst().drop(while: { $0 == " " })))
            continue
        }
        flushQuote()

        if trimmed.range(of: #"^(-{3,}|\*{3,}|_{3,})$"#, options: .regularExpression) != nil {
            flushText()
            orderedCounters.removeAll()
            blocks.append(.rule)
            continue
        }

        let hashes = trimmed.prefix(while: { $0 == "#" }).count
        if hashes > 0, hashes <= 6, trimmed.dropFirst(hashes).first == " " {
            flushText()
            orderedCounters.removeAll()
            let text = String(trimmed.dropFirst(hashes + 1))
                .replacingOccurrences(of: #"\s+#+\s*$"#, with: "", options: .regularExpression)
            // Repeated headings get -1, -2 suffixes, the way GitHub disambiguates them.
            let base = headingAnchor(text)
            let seen = anchorCounts[base, default: 0]
            anchorCounts[base] = seen + 1
            blocks.append(.heading(level: hashes, text: text,
                                   anchor: seen == 0 ? base : "\(base)-\(seen)"))
            continue
        }

        if let images = imagesOnlyLine(trimmed) {
            flushText()
            orderedCounters.removeAll()
            blocks.append(.images(images))
            continue
        }

        if let item = parseListItem(raw, counters: &orderedCounters) {
            flushText()
            blocks.append(item)
            continue
        }

        orderedCounters.removeAll()
        paragraph.append(trimmed)
    }

    flushText()
    if inCode, !codeLines.isEmpty {
        appendCode(&blocks, language: codeLanguage, lines: codeLines)
    }
    return blocks
}

/// Images and nothing else on a line, so a README badge row renders as images rather than text.
/// Each may be wrapped in a link, which is how badges normally appear.
private func imagesOnlyLine(_ line: String) -> [InlineImage]? {
    let pattern = /^\s*(?:\[\s*)?!\[([^\]]*)\]\(\s*([^)\s]+)(?:\s+"[^"]*")?\s*\)(?:\s*\]\([^)]*\))?\s*/
    var rest = Substring(line)
    var images: [InlineImage] = []
    while let match = rest.prefixMatch(of: pattern) {
        images.append(InlineImage(id: images.count, alt: String(match.1), source: String(match.2)))
        rest = rest[match.range.upperBound...]
    }
    guard rest.isEmpty, !images.isEmpty else { return nil }
    return images
}

// MARK: - Inline HTML

/// Markdown allows raw HTML, and READMEs lean on it for the one thing Markdown cannot express:
/// centring. This handles the subset that shows up in practice — headings, paragraphs, images,
/// `<picture>` with a dark variant, and inline emphasis — and drops the rest rather than
/// printing tags at the reader.
private let htmlBlockTags = "h1|h2|h3|h4|h5|h6|p|div|picture|img|center|figure|blockquote|details|summary|section|span|a|br"

func isHTMLBlockStart(_ line: String) -> Bool {
    line.range(of: "^</?(\(htmlBlockTags))([\\s/>]|$)",
               options: [.regularExpression, .caseInsensitive]) != nil
}

/// Rewrites the inline tags that have a Markdown equivalent, so the existing renderer styles them.
func htmlInlineToMarkdown(_ html: String) -> String {
    var text = html
    let replacements: [(String, String)] = [
        ("<br\\s*/?>", "\n"),
        ("</?(strong|b)>", "**"),
        ("</?(em|i)>", "*"),
        ("</?code>", "`"),
        ("</?(del|s|strike)>", "~~"),
    ]
    for (pattern, markdown) in replacements {
        text = text.replacingOccurrences(of: pattern, with: markdown,
                                         options: [.regularExpression, .caseInsensitive])
    }
    text = text.replacingOccurrences(of: "<a[^>]*href=[\"']([^\"']*)[\"'][^>]*>(.*?)</a>",
                                     with: "[$2]($1)",
                                     options: [.regularExpression, .caseInsensitive])
    // Anything left is a tag this app does not render; showing it raw would be worse than
    // dropping it, which is what a Markdown host does too.
    text = text.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
    for (entity, character) in [("&amp;", "&"), ("&lt;", "<"), ("&gt;", ">"),
                                ("&quot;", "\""), ("&#39;", "'"), ("&nbsp;", " ")] {
        text = text.replacingOccurrences(of: entity, with: character)
    }
    return text.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private func attribute(_ name: String, in tag: String) -> String? {
    guard let match = tag.range(of: "\(name)\\s*=\\s*[\"']([^\"']*)[\"']",
                                options: [.regularExpression, .caseInsensitive]) else { return nil }
    let text = String(tag[match])
    guard let value = text.range(of: "[\"']([^\"']*)[\"']", options: .regularExpression) else { return nil }
    return String(text[value]).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
}

/// Turns one raw HTML block into the blocks the preview already knows how to draw.
private func htmlBlocks(_ html: String, anchorFor: (String) -> String) -> [MarkdownBlock] {
    let alignment: BlockAlignment = html.range(of: "align\\s*=\\s*[\"']center[\"']",
                                               options: [.regularExpression, .caseInsensitive]) != nil
        ? .center : .leading
    var blocks: [MarkdownBlock] = []
    var images: [InlineImage] = []

    // <picture> first, so its dark variant is paired with the right <img>.
    var remaining = html
    while let pictureRange = remaining.range(of: "<picture[^>]*>.*?</picture>",
                                             options: [.regularExpression, .caseInsensitive]) {
        let picture = String(remaining[pictureRange])
        var darkSource: String?
        if let sourceRange = picture.range(of: "<source[^>]*prefers-color-scheme:\\s*dark[^>]*>",
                                           options: [.regularExpression, .caseInsensitive]) {
            darkSource = attribute("srcset", in: String(picture[sourceRange]))
        }
        if let imgRange = picture.range(of: "<img[^>]*>", options: [.regularExpression, .caseInsensitive]) {
            let img = String(picture[imgRange])
            if let source = attribute("src", in: img) {
                images.append(InlineImage(id: images.count, alt: attribute("alt", in: img) ?? "",
                                          source: source, darkSource: darkSource,
                                          width: attribute("width", in: img).flatMap(Double.init)))
            }
        }
        remaining.replaceSubrange(pictureRange, with: "")
    }
    while let imgRange = remaining.range(of: "<img[^>]*>", options: [.regularExpression, .caseInsensitive]) {
        let img = String(remaining[imgRange])
        if let source = attribute("src", in: img) {
            images.append(InlineImage(id: images.count, alt: attribute("alt", in: img) ?? "",
                                      source: source, darkSource: nil,
                                      width: attribute("width", in: img).flatMap(Double.init)))
        }
        remaining.replaceSubrange(imgRange, with: "")
    }
    if !images.isEmpty {
        blocks.append(.images(images, alignment: alignment))
    }

    // Headings keep their level so they stay in the document outline and can be linked to.
    var text = remaining
    while let headingRange = text.range(of: "<h([1-6])[^>]*>.*?</h[1-6]>",
                                        options: [.regularExpression, .caseInsensitive]) {
        let heading = String(text[headingRange])
        let level = Int(heading.dropFirst(2).prefix(1)) ?? 1
        let content = htmlInlineToMarkdown(heading)
        if !content.isEmpty {
            blocks.append(.heading(level: level, text: content, anchor: anchorFor(content),
                                   alignment: alignment))
        }
        text.replaceSubrange(headingRange, with: "")
    }

    let leftover = htmlInlineToMarkdown(text)
    if !leftover.isEmpty {
        blocks.append(.paragraph(leftover, alignment: alignment))
    }
    return blocks
}

/// Turns heading text into the anchor a `#section` link points at, following the rules GitHub
/// uses so links written for a README resolve to the same place here: inline formatting is
/// dropped, letters are lowercased, spaces become hyphens, and other punctuation is discarded.
func headingAnchor(_ text: String) -> String {
    var stripped = text.replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "$1",
                                             options: .regularExpression)
    stripped = stripped.replacingOccurrences(of: #"[*`~]"#, with: "", options: .regularExpression)
    // Only underscores acting as emphasis delimiters go; the ones inside snake_case names are
    // part of the word and GitHub keeps them in the anchor.
    stripped = stripped.replacingOccurrences(of: #"(?<![\p{L}\p{N}_])_+|_+(?![\p{L}\p{N}_])"#,
                                             with: "", options: .regularExpression)

    var anchor = ""
    for character in stripped.lowercased() {
        if character.isLetter || character.isNumber || character == "_" {
            anchor.append(character)
        } else if character == " " || character == "-" {
            anchor.append("-")
        }
    }
    // A heading of nothing but punctuation still needs something to scroll to.
    return anchor.isEmpty ? "section" : anchor
}

/// Tokenizes as part of parsing, which already runs off the main thread, so scrolling and typing
/// never wait on it.
private func appendCode(_ blocks: inout [MarkdownBlock], language: String, lines: [String]) {
    let text = lines.joined(separator: "\n")
    blocks.append(.code(language: language, text: text, spans: highlightCode(text, language: language)))
}

private func parseListItem(_ raw: String, counters: inout [Int: Int]) -> MarkdownBlock? {
    guard let match = raw.wholeMatch(of: /^([ \t]*)([-*+]|\d{1,9}[.)])[ \t]+(.*)$/) else { return nil }
    let indentText = match.1.replacingOccurrences(of: "\t", with: "    ")
    let indent = min(indentText.count / 2, 8)
    let markerToken = String(match.2)
    var text = String(match.3)

    // A shallower item restarts numbering for anything nested beneath it.
    for key in counters.keys where key > indent {
        counters.removeValue(forKey: key)
    }

    var task = TaskState.none
    if text.hasPrefix("[ ] ") {
        task = .open
        text = String(text.dropFirst(4))
    } else if text.lowercased().hasPrefix("[x] ") {
        task = .done
        text = String(text.dropFirst(4))
    }

    if let first = markerToken.first, first.isNumber {
        let literal = Int(markerToken.dropLast()) ?? 1
        let number = counters[indent].map { $0 + 1 } ?? literal
        counters[indent] = number
        return .listItem(text: text, marker: "\(number).", indent: indent, task: task)
    }
    counters.removeValue(forKey: indent)
    let bullets = ["•", "◦", "▪"]
    return .listItem(text: text, marker: bullets[min(indent, bullets.count - 1)], indent: indent, task: task)
}

private func isTableSeparator(_ line: String) -> Bool {
    let trimmed = line.trimmingCharacters(in: .whitespaces)
    guard trimmed.contains("-"), trimmed.contains("|") else { return false }
    return trimmed.allSatisfy { "-:| \t".contains($0) }
}

private func splitTableRow(_ line: String) -> [String] {
    var row = line.trimmingCharacters(in: .whitespaces)
    if row.hasPrefix("|") { row.removeFirst() }
    if row.hasSuffix("|") { row.removeLast() }
    return row.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
}

private func tableAlignments(_ line: String, count: Int) -> [ColumnAlignment] {
    var alignments = splitTableRow(line).map { cell -> ColumnAlignment in
        let left = cell.hasPrefix(":")
        let right = cell.hasSuffix(":")
        if left && right { return .center }
        if right { return .trailing }
        return .leading
    }
    if alignments.count < count {
        alignments.append(contentsOf: Array(repeating: .leading, count: count - alignments.count))
    }
    return Array(alignments.prefix(count))
}
