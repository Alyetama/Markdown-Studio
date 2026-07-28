import SwiftUI
import AppKit

/// True when the Markdown contains an inline link, which is the only reason to reach for the
/// AppKit text view instead of SwiftUI's cheaper `Text`.
func markdownContainsLink(_ markdown: String) -> Bool {
    markdown.range(of: #"\[[^\]]*\]\([^)]*\)"#, options: .regularExpression) != nil
        // A bare URL is turned into a link when the Markdown is parsed, so it needs the same
        // treatment as an explicit one.
        || markdown.range(of: #"https?://[^\s)]+"#, options: .regularExpression) != nil
}

/// Inline Markdown drawn by AppKit rather than SwiftUI.
///
/// SwiftUI's `Text` has no way to vary the cursor across a single string, so a link inside a
/// sentence keeps whatever cursor the surrounding text has. `NSTextView` tracks link ranges
/// itself and shows the pointing hand over them, which is the behaviour every other Mac app has.
/// Only link-bearing text takes this path; everything else stays on `Text`.
struct RichText: NSViewRepresentable {
    let markdown: String
    let font: NSFont
    let color: NSColor
    var lineSpacing: CGFloat = 0
    let linkColor: NSColor
    /// Returns true when the link was handled here, false to let the system open it.
    let onLink: (URL) -> Bool

    func makeCoordinator() -> Coordinator { Coordinator(onLink: onLink) }

    func makeNSView(context: Context) -> NSTextView {
        // TextKit 1, so the height can be measured directly for `sizeThatFits`.
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        layout.allowsNonContiguousLayout = false
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        // SwiftUI's Text has no inset, so neither can this, or link text would sit off by a few
        // points from the paragraphs around it.
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)

        let textView = NSTextView(frame: .zero, textContainer: container)
        textView.delegate = context.coordinator
        textView.isEditable = false
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.isVerticallyResizable = false
        textView.isHorizontallyResizable = false
        textView.linkTextAttributes = [
            .foregroundColor: linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            // AppKit swaps in the pointing hand over these ranges by itself.
            .cursor: NSCursor.pointingHand,
        ]
        textView.textStorage?.setAttributedString(attributedText)
        return textView
    }

    func updateNSView(_ textView: NSTextView, context: Context) {
        context.coordinator.onLink = onLink
        textView.linkTextAttributes = [
            .foregroundColor: linkColor,
            .underlineStyle: NSUnderlineStyle.single.rawValue,
            .cursor: NSCursor.pointingHand,
        ]
        let updated = attributedText
        if textView.textStorage?.isEqual(to: updated) == false {
            textView.textStorage?.setAttributedString(updated)
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
        // SwiftUI probes with an unspecified or infinite width first. Answering with the text's
        // own unwrapped width there makes the paragraph overflow the reading column, so an
        // unbounded proposal falls back to a column-sized width instead.
        let proposed = proposal.width ?? .infinity
        let width = (proposed.isFinite && proposed > 0) ? proposed : Self.fallbackWidth
        // Measured on a throwaway layout rather than the live one: this runs for probe widths
        // too, and resizing the real container here would leave it wrapping at a width the view
        // never actually gets, spilling text past the column.
        let height = measuredTextHeight(attributedText, width: width)
        return CGSize(width: width, height: height)
    }

    /// Only used when SwiftUI asks for a size without proposing a width; the real width arrives
    /// on the next pass, once the reading column has constrained it.
    private static let fallbackWidth: CGFloat = 600

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var onLink: (URL) -> Bool

        init(onLink: @escaping (URL) -> Bool) { self.onLink = onLink }

        func textView(_ textView: NSTextView, clickedOnLink link: Any, at charIndex: Int) -> Bool {
            let url: URL? = (link as? URL) ?? (link as? String).flatMap { URL(string: $0) }
            guard let url else { return false }
            // Returning false hands the link back to AppKit, which opens it the usual way.
            return onLink(url)
        }
    }

    private var attributedText: NSAttributedString {
        markdownAttributedString(markdown, font: font, color: color, lineSpacing: lineSpacing)
    }

}

/// Resolves Markdown's presentation intents into real fonts. `AttributedString(markdown:)` records
/// that a run is bold or italic but leaves the font to the renderer, and AppKit will not do that
/// for us, so every run's traits are applied here.
func markdownAttributedString(_ markdown: String, font: NSFont, color: NSColor,
                              lineSpacing: CGFloat = 0) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = lineSpacing

    let parsed = (try? AttributedString(
        markdown: markdown,
        options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
    )) ?? AttributedString(markdown)

    let result = NSMutableAttributedString()
    for run in parsed.runs {
        var runFont = font
        var attributes: [NSAttributedString.Key: Any] = [
            .foregroundColor: color,
            .paragraphStyle: paragraph,
        ]

        if let intent = run.inlinePresentationIntent {
            if intent.contains(.stronglyEmphasized) {
                runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .boldFontMask)
            }
            if intent.contains(.emphasized) {
                runFont = NSFontManager.shared.convert(runFont, toHaveTrait: .italicFontMask)
            }
            if intent.contains(.strikethrough) {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if intent.contains(.code) {
                runFont = .monospacedSystemFont(ofSize: font.pointSize * 0.95, weight: .regular)
            }
        }
        attributes[.font] = runFont
        if let link = run.link {
            attributes[.link] = link
        }
        result.append(NSAttributedString(string: String(parsed[run.range].characters),
                                         attributes: attributes))
    }
    return result
}

/// Height the text needs at a given width. Shared with `sizeThatFits` so the measurement the
/// preview lays out against is the same one that can be tested.
func measuredTextHeight(_ attributed: NSAttributedString, width: CGFloat) -> CGFloat {
    guard width > 0, attributed.length > 0 else { return 0 }
    let storage = NSTextStorage(attributedString: attributed)
    let layout = NSLayoutManager()
    layout.allowsNonContiguousLayout = false
    storage.addLayoutManager(layout)
    let container = NSTextContainer(size: NSSize(width: width, height: CGFloat.greatestFiniteMagnitude))
    container.lineFragmentPadding = 0
    layout.addTextContainer(container)
    layout.ensureLayout(for: container)
    return ceil(layout.usedRect(for: container).height)
}
