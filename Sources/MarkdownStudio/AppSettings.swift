import SwiftUI
import AppKit

/// Colors for each role the Markdown highlighter paints. Themes supply their own set so
/// Dracula looks like Dracula rather than the macOS system palette on a dark background.
struct SyntaxPalette {
    let headingMajor: NSColor
    let headingMinor: NSColor
    let listMarker: NSColor
    let quote: NSColor
    let link: NSColor
    let linkURL: NSColor
    let code: NSColor
    let bold: NSColor
    let italic: NSColor
    let punctuation: NSColor
    let muted: NSColor
    let task: NSColor
    // Code inside fenced blocks, which needs its own colors: a theme's keyword color is not
    // the same as its Markdown heading color.
    let codeKeyword: NSColor
    let codeType: NSColor
    let codeString: NSColor
    let codeComment: NSColor
    let codeNumber: NSColor
    let codeFunction: NSColor
    /// Keys and attribute names, markup tags, and the two sides of a diff.
    let codeProperty: NSColor
    let codeTag: NSColor
    let codeAdded: NSColor
    let codeRemoved: NSColor

    func color(for kind: CodeTokenKind, plain: NSColor) -> NSColor {
        switch kind {
        case .plain: plain
        case .keyword: codeKeyword
        case .type: codeType
        case .string: codeString
        case .comment: codeComment
        case .number: codeNumber
        case .function: codeFunction
        case .property: codeProperty
        case .tag: codeTag
        case .diffAdded: codeAdded
        case .diffRemoved: codeRemoved
        }
    }
}

private func srgb(_ value: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((value >> 16) & 0xFF) / 255,
            green: CGFloat((value >> 8) & 0xFF) / 255,
            blue: CGFloat(value & 0xFF) / 255,
            alpha: 1)
}

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case midnight = "Midnight"
    case graphite = "Graphite"
    case dracula = "Dracula"
    case oneDark = "One Dark"

    var id: Self { self }
    var colorScheme: ColorScheme? { self == .system ? nil : .dark }
    var swatches: [Color] {
        [Color(nsColor: editorBackground), Color(nsColor: syntax.headingMajor),
         Color(nsColor: syntax.link), Color(nsColor: syntax.code)]
    }
    var editorBackground: NSColor {
        switch self {
        case .system: .textBackgroundColor
        case .midnight: srgb(0x090E1A)
        case .graphite: srgb(0x131415)
        case .dracula: srgb(0x282A36)
        case .oneDark: srgb(0x282C34)
        }
    }
    var editorText: NSColor {
        switch self {
        case .system: .textColor
        case .midnight: srgb(0xDBE4F0)
        case .graphite: srgb(0xE3E3E3)
        case .dracula: srgb(0xF8F8F2)
        case .oneDark: srgb(0xABB2BF)
        }
    }

    /// Strip behind the tabs — a shade back from the editor so the active tab reads as
    /// continuous with the document under it.
    var tabStripBackground: NSColor {
        switch self {
        case .system: .windowBackgroundColor
        default: editorBackground.blended(withFraction: 0.4, of: .black) ?? editorBackground
        }
    }

    var tabActiveBackground: NSColor {
        switch self {
        case .system: .textBackgroundColor
        default: editorBackground
        }
    }

    var tabInactiveText: NSColor {
        switch self {
        case .system: .secondaryLabelColor
        default: syntax.muted
        }
    }

    var syntax: SyntaxPalette {
        switch self {
        case .system:
            // Dynamic system colors so the default theme tracks light and dark mode.
            SyntaxPalette(headingMajor: .systemPurple, headingMinor: .systemIndigo,
                          listMarker: .systemYellow, quote: .systemGreen,
                          link: .systemBlue, linkURL: .secondaryLabelColor,
                          code: .systemOrange, bold: .systemBlue, italic: .systemTeal,
                          punctuation: .systemPink, muted: .secondaryLabelColor, task: .systemTeal,
                          codeKeyword: .systemPink, codeType: .systemTeal,
                          codeString: .systemRed, codeComment: .systemGreen,
                          codeNumber: .systemBlue, codeFunction: .systemIndigo,
                          codeProperty: .systemTeal, codeTag: .systemPink,
                          codeAdded: .systemGreen, codeRemoved: .systemRed)
        case .midnight:
            SyntaxPalette(headingMajor: srgb(0xC4B5FD), headingMinor: srgb(0x7DD3FC),
                          listMarker: srgb(0xFCD34D), quote: srgb(0x6EE7B7),
                          link: srgb(0x38BDF8), linkURL: srgb(0x64748B),
                          code: srgb(0xFDBA74), bold: srgb(0x7DD3FC), italic: srgb(0x5EEAD4),
                          punctuation: srgb(0xF472B6), muted: srgb(0x64748B), task: srgb(0x5EEAD4),
                          codeKeyword: srgb(0xC4B5FD), codeType: srgb(0x7DD3FC),
                          codeString: srgb(0x6EE7B7), codeComment: srgb(0x64748B),
                          codeNumber: srgb(0xFDBA74), codeFunction: srgb(0x38BDF8),
                          codeProperty: srgb(0x7DD3FC), codeTag: srgb(0xF472B6),
                          codeAdded: srgb(0x6EE7B7), codeRemoved: srgb(0xFCA5A5))
        case .graphite:
            // Graphite stays low-chroma on purpose; hierarchy comes from luminance.
            SyntaxPalette(headingMajor: srgb(0xC9C3D8), headingMinor: srgb(0xB3BECD),
                          listMarker: srgb(0xCFC0A0), quote: srgb(0xA9C1A6),
                          link: srgb(0xA8C0D8), linkURL: srgb(0x7A7A7A),
                          code: srgb(0xD0B79E), bold: srgb(0xB6C6D6), italic: srgb(0xA8C4C0),
                          punctuation: srgb(0xB99AA6), muted: srgb(0x7A7A7A), task: srgb(0xA8C4C0),
                          codeKeyword: srgb(0xC9C3D8), codeType: srgb(0xB3BECD),
                          codeString: srgb(0xA9C1A6), codeComment: srgb(0x7A7A7A),
                          codeNumber: srgb(0xD0B79E), codeFunction: srgb(0xA8C0D8),
                          codeProperty: srgb(0xB3BECD), codeTag: srgb(0xB99AA6),
                          codeAdded: srgb(0xA9C1A6), codeRemoved: srgb(0xC9A0A0))
        case .dracula:
            // Official Dracula palette.
            SyntaxPalette(headingMajor: srgb(0xBD93F9), headingMinor: srgb(0xFF79C6),
                          listMarker: srgb(0xF1FA8C), quote: srgb(0x50FA7B),
                          link: srgb(0x8BE9FD), linkURL: srgb(0x6272A4),
                          code: srgb(0xFFB86C), bold: srgb(0x8BE9FD), italic: srgb(0xF1FA8C),
                          punctuation: srgb(0xFF79C6), muted: srgb(0x6272A4), task: srgb(0x50FA7B),
                          codeKeyword: srgb(0xFF79C6), codeType: srgb(0x8BE9FD),
                          codeString: srgb(0xF1FA8C), codeComment: srgb(0x6272A4),
                          codeNumber: srgb(0xBD93F9), codeFunction: srgb(0x50FA7B),
                          codeProperty: srgb(0x8BE9FD), codeTag: srgb(0xFF79C6),
                          codeAdded: srgb(0x50FA7B), codeRemoved: srgb(0xFF5555))
        case .oneDark:
            // Atom One Dark palette.
            SyntaxPalette(headingMajor: srgb(0xC678DD), headingMinor: srgb(0x61AFEF),
                          listMarker: srgb(0xE5C07B), quote: srgb(0x98C379),
                          link: srgb(0x61AFEF), linkURL: srgb(0x5C6370),
                          code: srgb(0xD19A66), bold: srgb(0x61AFEF), italic: srgb(0x56B6C2),
                          punctuation: srgb(0xE06C75), muted: srgb(0x5C6370), task: srgb(0x56B6C2),
                          codeKeyword: srgb(0xC678DD), codeType: srgb(0xE5C07B),
                          codeString: srgb(0x98C379), codeComment: srgb(0x5C6370),
                          codeNumber: srgb(0xD19A66), codeFunction: srgb(0x61AFEF),
                          codeProperty: srgb(0xE06C75), codeTag: srgb(0xE06C75),
                          codeAdded: srgb(0x98C379), codeRemoved: srgb(0xE06C75))
        }
    }
}

struct SettingsView: View {
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }

    var body: some View {
        TabView {
            AppearanceSettings().tabItem { Label("Appearance", systemImage: "paintpalette") }
            EditorSettings().tabItem { Label("Editor", systemImage: "text.cursor") }
            PreviewSettings().tabItem { Label("Preview", systemImage: "doc.richtext") }
        }
        .frame(width: 560, height: 430)
        .preferredColorScheme(theme.colorScheme)
    }
}

private struct AppearanceSettings: View {
    @AppStorage("theme") private var theme = AppTheme.system.rawValue

    var body: some View {
        Form {
            Section("Theme") {
                LazyVGrid(columns: [.init(.flexible()), .init(.flexible())], spacing: 12) {
                    ForEach(AppTheme.allCases) { item in
                        Button { theme = item.rawValue } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                HStack(spacing: 6) {
                                    ForEach(Array(item.swatches.enumerated()), id: \.offset) { _, color in
                                        Circle().fill(color).frame(width: 22, height: 22)
                                    }
                                    Spacer()
                                    if theme == item.rawValue { Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint) }
                                }
                                Text(item.rawValue).font(.headline).foregroundStyle(.primary)
                            }
                            .padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(theme == item.rawValue ? Color.accentColor : .clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .formStyle(.grouped).padding()
    }
}

private struct EditorSettings: View {
    @AppStorage("editorFontSize") private var fontSize = 14.0
    @AppStorage("editorLineSpacing") private var lineSpacing = 4.0
    @AppStorage("spellCheck") private var spellCheck = true
    @AppStorage("smartPunctuation") private var smartPunctuation = false
    @AppStorage("wrapLines") private var wrapLines = true

    var body: some View {
        Form {
            Section("Typography") {
                LabeledContent("Font size") { Slider(value: $fontSize, in: 11...24, step: 1).frame(width: 220); Text("\(Int(fontSize)) pt").monospacedDigit().frame(width: 42) }
                LabeledContent("Line spacing") { Slider(value: $lineSpacing, in: 0...12, step: 1).frame(width: 220); Text("\(Int(lineSpacing)) pt").monospacedDigit().frame(width: 42) }
            }
            Section("Writing") {
                Toggle("Check spelling while typing", isOn: $spellCheck)
                Toggle("Smart quotes and dashes", isOn: $smartPunctuation)
                Toggle("Wrap long lines", isOn: $wrapLines)
            }
        }
        .formStyle(.grouped).padding()
    }
}

private struct PreviewSettings: View {
    @AppStorage("previewFontSize") private var fontSize = 16.0
    @AppStorage("previewWidth") private var previewWidth = 760.0
    @AppStorage("previewDelay") private var previewDelay = 120.0
    @AppStorage("showStatistics") private var showStatistics = true

    var body: some View {
        Form {
            Section("Layout") {
                LabeledContent("Body text") { Slider(value: $fontSize, in: 13...22, step: 1).frame(width: 220); Text("\(Int(fontSize)) pt").monospacedDigit().frame(width: 42) }
                LabeledContent("Reading width") { Slider(value: $previewWidth, in: 520...1100, step: 20).frame(width: 220); Text("\(Int(previewWidth)) px").monospacedDigit().frame(width: 55) }
            }
            Section("Updates") {
                LabeledContent("Live preview delay") { Slider(value: $previewDelay, in: 0...500, step: 20).frame(width: 220); Text("\(Int(previewDelay)) ms").monospacedDigit().frame(width: 55) }
                Text("A short delay keeps typing responsive in large documents.").font(.caption).foregroundStyle(.secondary)
            }
            Section("Window") { Toggle("Show word and character counts", isOn: $showStatistics) }
        }
        .formStyle(.grouped).padding()
    }
}
