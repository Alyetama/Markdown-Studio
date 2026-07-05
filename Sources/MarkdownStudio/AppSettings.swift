import SwiftUI
import AppKit

enum AppTheme: String, CaseIterable, Identifiable {
    case system = "System"
    case midnight = "Midnight"
    case graphite = "Graphite"
    case dracula = "Dracula"
    case oneDark = "One Dark"

    var id: Self { self }
    var colorScheme: ColorScheme? { self == .system ? nil : .dark }
    var swatches: [Color] {
        switch self {
        case .system: [.primary, .accentColor, Color(nsColor: .windowBackgroundColor)]
        case .midnight: [Color(red: 0.05, green: 0.08, blue: 0.15), .cyan, .indigo]
        case .graphite: [Color(red: 0.10, green: 0.11, blue: 0.12), .gray, .white]
        case .dracula: [Color(red: 0.16, green: 0.17, blue: 0.25), Color(red: 0.74, green: 0.58, blue: 0.98), Color(red: 0.31, green: 0.98, blue: 0.48)]
        case .oneDark: [Color(red: 0.157, green: 0.173, blue: 0.204), Color(red: 0.38, green: 0.68, blue: 0.94), Color(red: 0.78, green: 0.47, blue: 0.87), Color(red: 0.60, green: 0.76, blue: 0.47)]
        }
    }
    var editorBackground: NSColor {
        switch self {
        case .system: .textBackgroundColor
        case .midnight: NSColor(red: 0.035, green: 0.055, blue: 0.105, alpha: 1)
        case .graphite: NSColor(red: 0.075, green: 0.08, blue: 0.085, alpha: 1)
        case .dracula: NSColor(red: 0.157, green: 0.165, blue: 0.212, alpha: 1)
        case .oneDark: NSColor(red: 0.157, green: 0.173, blue: 0.204, alpha: 1)
        }
    }
    var editorText: NSColor {
        switch self {
        case .system: .textColor
        case .oneDark: NSColor(red: 0.67, green: 0.70, blue: 0.75, alpha: 1)
        default: NSColor(white: 0.91, alpha: 1)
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
