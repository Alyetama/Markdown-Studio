import SwiftUI

private enum MarkdownBlock: Sendable {
    case heading(Int, String), paragraph(String), quote(String), list(String, Bool), code(String), rule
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
            inline(text).font(.system(size: max(18, 34 - CGFloat(level * 4)), weight: level < 3 ? .bold : .semibold))
                .padding(.top, level == 1 ? 4 : 8)
        case let .paragraph(text):
            inline(text).font(.system(size: fontSize)).lineSpacing(5).textSelection(.enabled)
        case let .quote(text):
            HStack(spacing: 13) {
                RoundedRectangle(cornerRadius: 2).fill(Color.accentColor.opacity(0.65)).frame(width: 4)
                inline(text).italic().foregroundStyle(.secondary).padding(.vertical, 5)
            }
        case let .list(text, ordered):
            HStack(alignment: .firstTextBaseline, spacing: 9) {
                Text(ordered ? "1." : "•").foregroundStyle(.secondary).frame(width: 20, alignment: .trailing)
                inline(text).font(.system(size: fontSize))
            }
        case let .code(text):
            ScrollView(.horizontal) {
                Text(text).font(.system(size: 13, design: .monospaced)).textSelection(.enabled)
                    .padding(15).frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.separator.opacity(0.45)))
        case .rule:
            Divider().padding(.vertical, 8)
        }
    }

    private func inline(_ value: String) -> Text {
        let parsed = (try? AttributedString(markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(value)
        return Text(parsed)
    }

}

private func parseMarkdown(_ source: String) -> [MarkdownBlock] {
    var blocks: [MarkdownBlock] = []
    var paragraph: [String] = []
    var code: [String] = []
    var inCode = false

    func flushParagraph() {
        if !paragraph.isEmpty {
            blocks.append(.paragraph(paragraph.joined(separator: " ")))
            paragraph.removeAll()
        }
    }

    for raw in source.components(separatedBy: .newlines) {
        if raw.trimmingCharacters(in: .whitespaces).hasPrefix("```") {
            if inCode { blocks.append(.code(code.joined(separator: "\n"))); code.removeAll() }
            else { flushParagraph() }
            inCode.toggle(); continue
        }
        if inCode { code.append(raw); continue }
        let line = raw.trimmingCharacters(in: .whitespaces)
        if line.isEmpty { flushParagraph(); continue }
        if line == "---" || line == "***" { flushParagraph(); blocks.append(.rule); continue }
        let hashes = line.prefix { $0 == "#" }.count
        if hashes > 0, hashes <= 6, line.dropFirst(hashes).first == " " {
            flushParagraph(); blocks.append(.heading(hashes, String(line.dropFirst(hashes + 1)))); continue
        }
        if line.hasPrefix("> ") { flushParagraph(); blocks.append(.quote(String(line.dropFirst(2)))); continue }
        if line.hasPrefix("- ") || line.hasPrefix("* ") { flushParagraph(); blocks.append(.list(String(line.dropFirst(2)), false)); continue }
        if let match = line.range(of: #"^\d+\.\s+"#, options: .regularExpression) {
            flushParagraph(); blocks.append(.list(String(line[match.upperBound...]), true)); continue
        }
        paragraph.append(line)
    }
    flushParagraph()
    if !code.isEmpty { blocks.append(.code(code.joined(separator: "\n"))) }
    return blocks
}
