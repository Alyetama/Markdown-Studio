import SwiftUI
import AppKit

private enum TaskState: Sendable { case none, open, done }

private enum ColumnAlignment: Sendable {
    case leading, center, trailing

    var horizontal: HorizontalAlignment {
        switch self {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }
}

private enum MarkdownBlock: Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case quote(String)
    case listItem(text: String, marker: String, indent: Int, task: TaskState)
    case code(language: String, text: String)
    case table(headers: [String], alignments: [ColumnAlignment], rows: [[String]])
    case image(alt: String, url: String)
    case rule
}

private struct RenderedBlock: Identifiable, Sendable {
    let id: Int
    let content: MarkdownBlock
}

struct MarkdownPreview: View {
    let source: String
    @State private var blocks: [RenderedBlock] = []
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @AppStorage("previewFontSize") private var fontSize = 16.0
    @AppStorage("previewWidth") private var previewWidth = 760.0
    @AppStorage("previewDelay") private var previewDelay = 120.0

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 13) {
                ForEach(blocks) { block in
                    blockView(block.content)
                }
            }
            .frame(maxWidth: previewWidth, alignment: .leading)
            .padding(.horizontal, 34)
            .padding(.vertical, 30)
        }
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

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case let .heading(level, text):
            VStack(alignment: .leading, spacing: 7) {
                inlineText(text)
                    .font(.system(size: max(18, 34 - CGFloat(level * 4)), weight: level < 3 ? .bold : .semibold))
                    .textSelection(.enabled)
                if level <= 2 { Divider() }
            }
            .padding(.top, level == 1 ? 4 : 8)
        case let .paragraph(text):
            inlineText(text).font(.system(size: fontSize)).lineSpacing(5).textSelection(.enabled)
        case let .quote(text):
            HStack(alignment: .top, spacing: 13) {
                RoundedRectangle(cornerRadius: 2).fill(Color.accentColor.opacity(0.65)).frame(width: 4)
                inlineText(text).font(.system(size: fontSize)).italic().foregroundStyle(.secondary)
                    .lineSpacing(4).textSelection(.enabled).padding(.vertical, 5)
            }
        case let .listItem(text, marker, indent, task):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                listMarker(marker, task: task)
                    .frame(minWidth: 20, alignment: .trailing)
                (task == .done ? inlineText(text).strikethrough().foregroundStyle(.secondary) : inlineText(text))
                    .font(.system(size: fontSize))
                    .textSelection(.enabled)
            }
            .padding(.leading, CGFloat(indent) * 20)
        case let .code(language, text):
            CodeBlockView(language: language, text: text)
        case let .table(headers, alignments, rows):
            TableBlockView(headers: headers, alignments: alignments, rows: rows, fontSize: fontSize)
        case let .image(alt, url):
            ImageBlockView(alt: alt, url: url)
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
    @State private var copied = false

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
                Text(text).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                    .padding(13).frame(maxWidth: .infinity, alignment: .leading)
            }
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
                        cell(headers[column])
                            .fontWeight(.semibold)
                            .gridColumnAlignment(alignment(column))
                    }
                }
                .background(Color(nsColor: .controlBackgroundColor))
                Divider()
                ForEach(rows.indices, id: \.self) { rowIndex in
                    GridRow {
                        ForEach(headers.indices, id: \.self) { column in
                            cell(rows[rowIndex][column])
                        }
                    }
                    .background(rowIndex.isMultiple(of: 2) ? Color.clear : Color(nsColor: .controlBackgroundColor).opacity(0.55))
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.6)))
    }

    private func alignment(_ column: Int) -> HorizontalAlignment {
        column < alignments.count ? alignments[column].horizontal : .leading
    }

    private func cell(_ text: String) -> some View {
        inlineText(text)
            .font(.system(size: max(11, fontSize - 1)))
            .padding(.horizontal, 12).padding(.vertical, 7)
    }
}

private struct ImageBlockView: View {
    let alt: String
    let url: String

    var body: some View {
        if let remote = URL(string: url), remote.scheme == "https" || remote.scheme == "http" {
            VStack(alignment: .leading, spacing: 6) {
                AsyncImage(url: remote) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        placeholder
                    default:
                        ProgressView().frame(maxWidth: .infinity).padding(28)
                    }
                }
                .frame(maxHeight: 460)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                if !alt.isEmpty {
                    Text(alt).font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        HStack(spacing: 10) {
            Image(systemName: "photo").foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(alt.isEmpty ? "Image" : alt).font(.callout)
                Text(url).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(11)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.45)))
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
                blocks.append(.code(language: codeLanguage, text: codeLines.joined(separator: "\n")))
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
            blocks.append(.heading(level: hashes, text: text))
            continue
        }

        if let match = trimmed.wholeMatch(of: /!\[([^\]]*)\]\(\s*([^)\s]+)(?:\s+"[^"]*")?\s*\)/) {
            flushText()
            orderedCounters.removeAll()
            blocks.append(.image(alt: String(match.1), url: String(match.2)))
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
        blocks.append(.code(language: codeLanguage, text: codeLines.joined(separator: "\n")))
    }
    return blocks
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
