import SwiftUI
import AppKit
import UniformTypeIdentifiers

enum WorkspaceMode: String, CaseIterable, Identifiable {
    case editor = "Editor"
    case split = "Split"
    case preview = "Preview"
    var id: Self { self }
    var icon: String {
        switch self {
        case .editor: "square.and.pencil"
        case .split: "rectangle.split.2x1"
        case .preview: "doc.richtext"
        }
    }
}

struct EditorView: View {
    @Binding var document: MarkdownDocument
    @Environment(\.openDocument) private var openDocument
    @State private var mode: WorkspaceMode = .split
    @State private var wordCount = 0
    @State private var characterCount = 0
    @State private var openError: String?
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @AppStorage("showStatistics") private var showStatistics = true

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        Group {
            switch mode {
            case .editor:
                SourceEditor(text: $document.text)
            case .preview:
                MarkdownPreview(source: document.text)
            case .split:
                HSplitView {
                    SourceEditor(text: $document.text)
                        .frame(minWidth: 320)
                    MarkdownPreview(source: document.text)
                        .frame(minWidth: 320)
                }
            }
        }
        .background(Color(nsColor: .textBackgroundColor))
        .safeAreaInset(edge: .bottom) {
            if showStatistics {
                HStack(spacing: 14) {
                    Label("\(wordCount) words", systemImage: "text.word.spacing")
                    Text("\(characterCount) characters")
                    Spacer()
                    Text("Markdown")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 12)
                .frame(height: 27)
                .background(.bar)
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("View", selection: $mode) {
                    ForEach(WorkspaceMode.allCases) { item in
                        Label(item.rawValue, systemImage: item.icon).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 270)
            }
        }
        .frame(minWidth: 760, minHeight: 520)
        .preferredColorScheme(theme.colorScheme)
        .markdownFileDropTarget { url in
            Task {
                do {
                    try await openDocument(at: url)
                    NSDocumentController.shared.noteNewRecentDocumentURL(url)
                } catch {
                    openError = error.localizedDescription
                }
            }
        }
        .alert("Couldn’t Open Document", isPresented: Binding(get: { openError != nil }, set: { if !$0 { openError = nil } })) {
            Button("OK", role: .cancel) { openError = nil }
        } message: {
            Text(openError ?? "Unknown error")
        }
        .task(id: document.text) {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let input = document.text
            let counts = await Task.detached(priority: .utility) {
                (input.split { $0.isWhitespace || $0.isNewline }.count, input.count)
            }.value
            guard !Task.isCancelled else { return }
            (wordCount, characterCount) = counts
        }
    }
}

struct SourceEditor: View {
    @Binding var text: String
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @AppStorage("editorFontSize") private var fontSize = 14.0
    @AppStorage("editorLineSpacing") private var lineSpacing = 4.0
    @AppStorage("spellCheck") private var spellCheck = true
    @AppStorage("smartPunctuation") private var smartPunctuation = false
    @AppStorage("wrapLines") private var wrapLines = true

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        MarkdownTextView(text: $text, theme: theme, fontSize: fontSize, lineSpacing: lineSpacing,
                         spellCheck: spellCheck, smartPunctuation: smartPunctuation, wrapLines: wrapLines)
            .background(Color(nsColor: theme.editorBackground))
            .onReceive(NotificationCenter.default.publisher(for: .insertMarkdownLink)) { _ in
                text += text.hasSuffix("\n") || text.isEmpty ? "[link text](https://)" : " [link text](https://)"
            }
    }
}

private struct MarkdownTextView: NSViewRepresentable {
    @Binding var text: String
    let theme: AppTheme
    let fontSize: Double
    let lineSpacing: Double
    let spellCheck: Bool
    let smartPunctuation: Bool
    let wrapLines: Bool

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = theme.editorBackground

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isAutomaticQuoteSubstitutionEnabled = smartPunctuation
        textView.isAutomaticDashSubstitutionEnabled = smartPunctuation
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = spellCheck
        textView.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = theme.editorText
        textView.insertionPointColor = .controlAccentColor
        textView.backgroundColor = theme.editorBackground
        textView.textContainerInset = NSSize(width: 16, height: 14)
        textView.minSize = NSSize(width: 0, height: 0)
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = !wrapLines
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = wrapLines
        textView.textContainer?.containerSize = NSSize(width: wrapLines ? scrollView.contentSize.width : CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        scrollView.hasHorizontalScroller = !wrapLines

        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        textView.defaultParagraphStyle = paragraph
        scrollView.documentView = textView
        context.coordinator.textView = textView
        context.coordinator.scheduleHighlight(immediately: true)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        context.coordinator.parentText = $text
        scrollView.backgroundColor = theme.editorBackground
        scrollView.hasHorizontalScroller = !wrapLines
        textView.backgroundColor = theme.editorBackground
        textView.textColor = theme.editorText
        textView.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
        textView.isContinuousSpellCheckingEnabled = spellCheck
        textView.isAutomaticQuoteSubstitutionEnabled = smartPunctuation
        textView.isAutomaticDashSubstitutionEnabled = smartPunctuation
        textView.isHorizontallyResizable = !wrapLines
        textView.textContainer?.widthTracksTextView = wrapLines
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineSpacing = lineSpacing
        textView.defaultParagraphStyle = paragraph
        context.coordinator.fontSize = fontSize
        if textView.string != text {
            let selection = textView.selectedRanges
            textView.string = text
            textView.selectedRanges = selection.compactMap { value in
                let range = value.rangeValue
                return NSValue(range: NSRange(location: min(range.location, text.utf16.count), length: 0))
            }
            context.coordinator.scheduleHighlight()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parentText: Binding<String>
        weak var textView: NSTextView?
        var fontSize = 14.0
        private var highlightWork: DispatchWorkItem?

        init(text: Binding<String>) { parentText = text }

        func textDidChange(_ notification: Notification) {
            guard let textView else { return }
            parentText.wrappedValue = textView.string
            scheduleHighlight()
        }

        func scheduleHighlight(immediately: Bool = false) {
            highlightWork?.cancel()
            let work = DispatchWorkItem { [weak self] in self?.applyHighlighting() }
            highlightWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + (immediately ? 0 : 0.09), execute: work)
        }

        private func applyHighlighting() {
            guard let textView, let layout = textView.layoutManager else { return }
            let source = textView.string as NSString
            let all = NSRange(location: 0, length: source.length)
            guard all.length > 0 else { return }

            for key in [NSAttributedString.Key.foregroundColor, .font, .underlineStyle] {
                layout.removeTemporaryAttribute(key, forCharacterRange: all)
            }

            let base = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            let secondary = NSColor.secondaryLabelColor

            add(#"(?m)^(#{1,6})\s+.*$"#, source, layout) { match in
                let level = match.range(at: 1).length
                return [.font: NSFont.monospacedSystemFont(ofSize: max(fontSize + 1, fontSize + 7 - CGFloat(level)), weight: .bold),
                        .foregroundColor: level <= 2 ? NSColor.systemPurple : NSColor.systemIndigo]
            }
            add(#"(?m)^\s*(>|[-*+] |\d+\. )"#, source, layout) { _ in
                [.foregroundColor: NSColor.systemYellow,
                 .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)]
            }
            add(#"(?m)^\s*>.*$"#, source, layout) { _ in
                [.foregroundColor: NSColor.systemGreen]
            }
            add(#"\[([^\]]+)\]\(([^)]+)\)"#, source, layout, capture: 1) { _ in
                [.foregroundColor: NSColor.systemBlue,
                 .underlineStyle: NSUnderlineStyle.single.rawValue]
            }
            add(#"\[([^\]]+)\]\(([^)]+)\)"#, source, layout, capture: 2) { _ in
                [.foregroundColor: secondary]
            }
            add(#"`[^`\n]+`"#, source, layout) { _ in
                [.foregroundColor: NSColor.systemOrange]
            }
            add(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#, source, layout) { _ in
                [.font: NSFontManager.shared.convert(base, toHaveTrait: .boldFontMask),
                 .foregroundColor: NSColor.systemBlue]
            }
            add(#"(?<!\*)\*(?=\S)(.+?)(?<=\S)\*(?!\*)|(?<!_)_(?=\S)(.+?)(?<=\S)_(?!_)"#, source, layout) { _ in
                [.font: NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask),
                 .foregroundColor: NSColor.systemTeal]
            }
            add(#"(?m)^\s*(---+|\*\*\*+)\s*$"#, source, layout) { _ in
                [.foregroundColor: secondary]
            }
            // Color Markdown punctuation without changing the content it encloses.
            add(#"(?m)^#{1,6}(?=\s)|[*_~]{1,2}|[\[\]()`]"#, source, layout) { _ in
                [.foregroundColor: NSColor.systemPink]
            }
            // Fenced code wins over inline Markdown styling.
            add(#"(?s)```.*?```"#, source, layout) { _ in
                [.foregroundColor: NSColor.systemOrange, .font: base]
            }
        }

        private func add(
            _ pattern: String,
            _ source: NSString,
            _ layout: NSLayoutManager,
            capture: Int = 0,
            attributes: (NSTextCheckingResult) -> [NSAttributedString.Key: Any]
        ) {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { return }
            let range = NSRange(location: 0, length: source.length)
            regex.enumerateMatches(in: source as String, range: range) { match, _, _ in
                guard let match else { return }
                let target = match.range(at: capture)
                guard target.location != NSNotFound else { return }
                layout.addTemporaryAttributes(attributes(match), forCharacterRange: target)
            }
        }
    }
}
