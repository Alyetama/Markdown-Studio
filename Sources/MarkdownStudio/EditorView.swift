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

private struct WorkspaceModeKey: FocusedValueKey {
    typealias Value = Binding<WorkspaceMode>
}

extension FocusedValues {
    var workspaceMode: Binding<WorkspaceMode>? {
        get { self[WorkspaceModeKey.self] }
        set { self[WorkspaceModeKey.self] = newValue }
    }
}

enum MarkdownFormatAction: String {
    case bold, italic, strikethrough, code, link
}

/// Reaches the `NSWindow` hosting a SwiftUI view once it exists.
struct WindowConfigurator: NSViewRepresentable {
    let configure: (NSWindow) -> Void

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        apply(to: view)
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        apply(to: nsView)
    }

    private func apply(to view: NSView) {
        // The window isn't attached while the view is being made, so wait a turn for it.
        DispatchQueue.main.async {
            guard let window = view.window else { return }
            configure(window)
        }
    }
}


extension Notification.Name {
    static let applyMarkdownFormat = Notification.Name("applyMarkdownFormat")
}

struct EditorView: View {
    @ObservedObject var document: OpenDocument
    @Environment(\.openSettings) private var openSettings
    @State private var mode: WorkspaceMode = .split
    @State private var wordCount = 0
    @State private var characterCount = 0
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @AppStorage("showStatistics") private var showStatistics = true

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }
    private var readingMinutes: Int { max(1, Int((Double(wordCount) / 220).rounded(.up))) }

    var body: some View {
        Group {
            switch mode {
            case .editor:
                SourceEditor(text: $document.text)
            case .preview:
                MarkdownPreview(source: document.text, baseURL: document.url?.deletingLastPathComponent())
            case .split:
                HSplitView {
                    SourceEditor(text: $document.text)
                        .frame(minWidth: 320)
                    MarkdownPreview(source: document.text, baseURL: document.url?.deletingLastPathComponent())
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
                    if wordCount > 0 {
                        Text("~\(readingMinutes) min read")
                    }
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
                .labelStyle(.iconOnly)
                // Sized to the three glyphs rather than a fixed width, which left most of the
                // control empty.
                .fixedSize()
            }
            ToolbarItem(placement: .primaryAction) {
                Button { openSettings() } label: {
                    Label("Settings", systemImage: "gearshape")
                }
                .help("Settings (⌘,)")
            }
        }
        .focusedSceneValue(\.workspaceMode, $mode)
        .task(id: document.text) {
            try? await Task.sleep(for: .milliseconds(180))
            guard !Task.isCancelled else { return }
            let input = document.text
            let counts = await Task.detached(priority: .utility) {
                (input.split { $0.isWhitespace }.count, input.count)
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
        scrollView.hasHorizontalScroller = !wrapLines
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = true
        scrollView.backgroundColor = theme.editorBackground

        // An explicit TextKit 1 stack with contiguous layout, because a plain NSTextView() gets
        // TextKit 2, which lays out only the viewport and reports an estimated document height.
        // That estimate is corrected as you scroll, so the scroller thumb keeps resizing — the
        // flicker. Measured on 4,000 lines: the estimate reads 63,017pt against a true 136,017pt.
        // Laying out up front costs ~60ms at 5,000 lines and ~250ms at 20,000, paid once on open
        // rather than continuously while scrolling.
        let storage = NSTextStorage()
        let layoutManager = NSLayoutManager()
        layoutManager.allowsNonContiguousLayout = false
        storage.addLayoutManager(layoutManager)
        let container = NSTextContainer(size: NSSize(
            width: wrapLines ? scrollView.contentSize.width : CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        ))
        container.widthTracksTextView = wrapLines
        layoutManager.addTextContainer(container)

        let textView = NSTextView(frame: .zero, textContainer: container)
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

        scrollView.documentView = textView
        // Settle the height before the first draw so the scroller starts at its true size.
        layoutManager.ensureLayout(for: container)
        let coordinator = context.coordinator
        coordinator.textView = textView
        coordinator.theme = theme
        coordinator.fontSize = fontSize
        coordinator.lineSpacing = lineSpacing
        coordinator.scheduleHighlight(immediately: true)
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        guard let textView = scrollView.documentView as? NSTextView else { return }
        let coordinator = context.coordinator
        coordinator.parentText = $text

        var needsHighlight = false
        if coordinator.theme != theme {
            coordinator.theme = theme
            scrollView.backgroundColor = theme.editorBackground
            textView.backgroundColor = theme.editorBackground
            textView.textColor = theme.editorText
            needsHighlight = true
        }
        if coordinator.fontSize != fontSize {
            coordinator.fontSize = fontSize
            textView.font = .monospacedSystemFont(ofSize: fontSize, weight: .regular)
            needsHighlight = true
        }
        if coordinator.lineSpacing != lineSpacing {
            coordinator.lineSpacing = lineSpacing
            needsHighlight = true
        }
        if textView.isContinuousSpellCheckingEnabled != spellCheck {
            textView.isContinuousSpellCheckingEnabled = spellCheck
        }
        if textView.isAutomaticQuoteSubstitutionEnabled != smartPunctuation {
            textView.isAutomaticQuoteSubstitutionEnabled = smartPunctuation
            textView.isAutomaticDashSubstitutionEnabled = smartPunctuation
        }
        if textView.textContainer?.widthTracksTextView != wrapLines {
            textView.isHorizontallyResizable = !wrapLines
            textView.textContainer?.widthTracksTextView = wrapLines
            scrollView.hasHorizontalScroller = !wrapLines
            textView.textContainer?.containerSize = NSSize(
                width: wrapLines ? scrollView.contentSize.width : CGFloat.greatestFiniteMagnitude,
                height: CGFloat.greatestFiniteMagnitude
            )
        }
        if textView.string != text {
            let selection = textView.selectedRanges
            textView.string = text
            let limit = (text as NSString).length
            textView.selectedRanges = selection.compactMap { value in
                let range = value.rangeValue
                let location = min(range.location, limit)
                let length = min(range.length, limit - location)
                return NSValue(range: NSRange(location: location, length: length))
            }
            needsHighlight = true
        }
        if needsHighlight {
            coordinator.scheduleHighlight()
        }
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var parentText: Binding<String>
        weak var textView: NSTextView?
        var theme = AppTheme.system
        var fontSize = 14.0
        var lineSpacing = 4.0
        private var highlightWork: DispatchWorkItem?

        init(text: Binding<String>) {
            parentText = text
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(handleFormat(_:)),
                                                   name: .applyMarkdownFormat, object: nil)
        }

        deinit {
            NotificationCenter.default.removeObserver(self)
        }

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

        // MARK: Formatting commands

        @objc private func handleFormat(_ notification: Notification) {
            guard let raw = notification.object as? String,
                  let action = MarkdownFormatAction(rawValue: raw),
                  let textView,
                  textView.window?.isKeyWindow == true else { return }
            switch action {
            case .bold: toggleWrap("**", placeholder: "bold text", in: textView)
            case .italic: toggleWrap("*", placeholder: "italic text", in: textView)
            case .strikethrough: toggleWrap("~~", placeholder: "strikethrough", in: textView)
            case .code: toggleWrap("`", placeholder: "code", in: textView)
            case .link: insertLink(in: textView)
            }
        }

        private func toggleWrap(_ marker: String, placeholder: String, in textView: NSTextView) {
            let range = textView.selectedRange()
            let source = textView.string as NSString
            let markerLength = (marker as NSString).length
            if range.length > 0 {
                let selected = source.substring(with: range)
                let isWrapped = selected.hasPrefix(marker) && selected.hasSuffix(marker)
                    && (selected as NSString).length >= markerLength * 2
                let replacement = isWrapped
                    ? String(selected.dropFirst(marker.count).dropLast(marker.count))
                    : marker + selected + marker
                replace(range, with: replacement, in: textView)
                textView.setSelectedRange(NSRange(location: range.location, length: (replacement as NSString).length))
            } else {
                replace(range, with: marker + placeholder + marker, in: textView)
                textView.setSelectedRange(NSRange(location: range.location + markerLength,
                                                  length: (placeholder as NSString).length))
            }
        }

        private func insertLink(in textView: NSTextView) {
            let range = textView.selectedRange()
            let source = textView.string as NSString
            let url = "https://"
            if range.length > 0 {
                let selected = source.substring(with: range)
                replace(range, with: "[\(selected)](\(url))", in: textView)
                textView.setSelectedRange(NSRange(location: range.location + (selected as NSString).length + 3,
                                                  length: (url as NSString).length))
            } else {
                let placeholder = "link text"
                replace(range, with: "[\(placeholder)](\(url))", in: textView)
                textView.setSelectedRange(NSRange(location: range.location + 1,
                                                  length: (placeholder as NSString).length))
            }
        }

        private func replace(_ range: NSRange, with string: String, in textView: NSTextView) {
            guard textView.shouldChangeText(in: range, replacementString: string) else { return }
            textView.textStorage?.replaceCharacters(in: range, with: string)
            textView.didChangeText()
            textView.scrollRangeToVisible(textView.selectedRange())
        }

        // MARK: Syntax highlighting

        // Compiled once; recompiling on every pass was the hottest part of the old highlighter.
        private static let headingRx = rx(#"(?m)^(#{1,6})\s+.*$"#)
        private static let listMarkerRx = rx(#"(?m)^\s*(>|[-*+] |\d+[.)] )"#)
        private static let taskBoxRx = rx(#"(?m)^\s*[-*+] (\[[ xX]\])"#)
        private static let quoteLineRx = rx(#"(?m)^\s*>.*$"#)
        private static let linkRx = rx(#"\[([^\]]*)\]\(([^)]*)\)"#)
        private static let inlineCodeRx = rx(#"`[^`\n]+`"#)
        private static let boldRx = rx(#"(\*\*|__)(?=\S)(.+?)(?<=\S)\1"#)
        // Each delimiter must stand alone, or `**bold**` matches as italic and steals its color.
        private static let italicRx = rx(#"(?<!\*)\*(?!\*)(?=\S)(.+?)(?<=\S)(?<!\*)\*(?!\*)|(?<!_)_(?!_)(?=\S)(.+?)(?<=\S)(?<!_)_(?!_)"#)
        private static let strikeRx = rx(#"~~(?=\S)(.+?)(?<=\S)~~"#)
        private static let ruleLineRx = rx(#"(?m)^\s*(-{3,}|\*{3,}|_{3,})\s*$"#)
        private static let punctuationRx = rx(#"(?m)^#{1,6}(?=\s)|[*_~]{1,2}|[\[\]()`|]"#)
        private static let fencedCodeRx = rx(#"(?s)```.*?```"#)

        private static func rx(_ pattern: String) -> NSRegularExpression {
            try! NSRegularExpression(pattern: pattern)
        }

        private func applyHighlighting() {
            guard let textView, let storage = textView.textStorage else { return }
            // Rewriting attributes mid-composition breaks IME input; try again shortly.
            if textView.hasMarkedText() {
                scheduleHighlight()
                return
            }
            let source = textView.string as NSString
            let all = NSRange(location: 0, length: source.length)
            guard all.length > 0 else { return }

            let base = NSFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
            let palette = theme.syntax
            let paragraph = NSMutableParagraphStyle()
            paragraph.lineSpacing = lineSpacing
            let baseAttributes: [NSAttributedString.Key: Any] = [
                .font: base,
                .foregroundColor: theme.editorText,
                .paragraphStyle: paragraph,
            ]

            storage.beginEditing()
            storage.setAttributes(baseAttributes, range: all)

            add(Self.headingRx, source, storage) { match in
                let level = match.range(at: 1).length
                return [.font: NSFont.monospacedSystemFont(ofSize: max(fontSize + 1, fontSize + 7 - CGFloat(level)), weight: .bold),
                        .foregroundColor: level <= 2 ? palette.headingMajor : palette.headingMinor]
            }
            add(Self.listMarkerRx, source, storage) { _ in
                [.foregroundColor: palette.listMarker,
                 .font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .semibold)]
            }
            add(Self.taskBoxRx, source, storage, capture: 1) { _ in
                [.foregroundColor: palette.task]
            }
            add(Self.quoteLineRx, source, storage) { _ in
                [.foregroundColor: palette.quote]
            }
            add(Self.linkRx, source, storage, capture: 1) { _ in
                [.foregroundColor: palette.link,
                 .underlineStyle: NSUnderlineStyle.single.rawValue]
            }
            add(Self.linkRx, source, storage, capture: 2) { _ in
                [.foregroundColor: palette.linkURL]
            }
            add(Self.inlineCodeRx, source, storage) { _ in
                [.foregroundColor: palette.code]
            }
            add(Self.boldRx, source, storage) { _ in
                [.font: NSFont.monospacedSystemFont(ofSize: fontSize, weight: .bold),
                 .foregroundColor: palette.bold]
            }
            add(Self.italicRx, source, storage) { _ in
                [.font: NSFontManager.shared.convert(base, toHaveTrait: .italicFontMask),
                 .foregroundColor: palette.italic]
            }
            add(Self.strikeRx, source, storage) { _ in
                [.strikethroughStyle: NSUnderlineStyle.single.rawValue,
                 .foregroundColor: palette.muted]
            }
            add(Self.ruleLineRx, source, storage) { _ in
                [.foregroundColor: palette.muted]
            }
            // Color Markdown punctuation without changing the content it encloses.
            add(Self.punctuationRx, source, storage) { _ in
                [.foregroundColor: palette.punctuation]
            }
            // Fenced code wins over inline Markdown styling.
            add(Self.fencedCodeRx, source, storage) { _ in
                [.foregroundColor: palette.code, .font: base,
                 .strikethroughStyle: 0, .underlineStyle: 0]
            }
            storage.endEditing()
            textView.typingAttributes = baseAttributes
        }

        private func add(
            _ regex: NSRegularExpression,
            _ source: NSString,
            _ storage: NSTextStorage,
            capture: Int = 0,
            attributes: (NSTextCheckingResult) -> [NSAttributedString.Key: Any]
        ) {
            let range = NSRange(location: 0, length: source.length)
            regex.enumerateMatches(in: source as String, range: range) { match, _, _ in
                guard let match else { return }
                let target = match.range(at: capture)
                guard target.location != NSNotFound else { return }
                storage.addAttributes(attributes(match), range: target)
            }
        }
    }
}
