import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct HomeView: View {
    @Environment(\.newDocument) private var newDocument
    @Environment(\.openDocument) private var openDocument
    @Environment(\.openSettings) private var openSettings
    @AppStorage("theme") private var themeName = AppTheme.system.rawValue
    @State private var errorMessage: String?

    private var theme: AppTheme { AppTheme(rawValue: themeName) ?? .system }
    private var recentDocuments: [URL] { Array(NSDocumentController.shared.recentDocumentURLs.prefix(5)) }

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 24) {
                Image(nsImage: NSApplication.shared.applicationIconImage)
                    .resizable().frame(width: 92, height: 92)
                    .shadow(color: .black.opacity(0.25), radius: 16, y: 8)

                VStack(alignment: .leading, spacing: 7) {
                    Text("Markdown Studio").font(.system(size: 31, weight: .bold, design: .rounded))
                    Text("Write clearly. Preview instantly.").font(.title3).foregroundStyle(.secondary)
                }

                VStack(spacing: 11) {
                    Button(action: createDocument) {
                        Label("New Markdown Document", systemImage: "doc.badge.plus")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large).keyboardShortcut("n", modifiers: [.command])

                    Button(action: chooseDocument) {
                        Label("Open Existing File…", systemImage: "folder")
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 5)
                    }
                    .buttonStyle(.bordered).controlSize(.large).keyboardShortcut("o", modifiers: [.command])
                }

                Button { openSettings() } label: { Label("Customize Markdown Studio", systemImage: "slider.horizontal.3") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                Spacer()
            }
            .padding(46).frame(width: 410, alignment: .leading)
            .background(.ultraThinMaterial)

            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Recent Documents").font(.headline)
                    if recentDocuments.isEmpty {
                        ContentUnavailableView("No Recent Documents", systemImage: "clock.arrow.circlepath", description: Text("Files you open will appear here."))
                            .frame(maxWidth: .infinity, minHeight: 150)
                    } else {
                        ForEach(recentDocuments, id: \.self) { url in
                            Button { open(url) } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.text").font(.title2).foregroundStyle(.tint)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(url.deletingPathExtension().lastPathComponent).fontWeight(.medium).lineLimit(1)
                                        Text(url.deletingLastPathComponent().path).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                                }
                                .padding(10).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 9))
                        }
                    }
                }

                Spacer()
                HStack(spacing: 22) {
                    feature("Live Preview", "rectangle.split.2x1", .cyan)
                    feature("Syntax Colors", "paintbrush.pointed", .purple)
                    feature("Native Files", "externaldrive", .green)
                }
            }
            .padding(40).frame(width: 540)
            .background(
                LinearGradient(colors: [Color.accentColor.opacity(0.10), Color(nsColor: theme.editorBackground)], startPoint: .topLeading, endPoint: .bottomTrailing)
            )
        }
        .frame(width: 950, height: 600)
        .preferredColorScheme(theme.colorScheme)
        .alert("Couldn’t Open Document", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "Unknown error") }
    }

    private func feature(_ title: String, _ icon: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Image(systemName: icon).font(.title2).foregroundStyle(color)
            Text(title).font(.caption).fontWeight(.medium)
        }
    }

    private func createDocument() {
        let home = NSApp.keyWindow
        newDocument(MarkdownDocument(text: starterMarkdown))
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { home?.close() }
    }

    private func chooseDocument() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.markdownDocument, .plainText]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url { open(url) }
    }

    private func open(_ url: URL) {
        let home = NSApp.keyWindow
        Task {
            do {
                try await openDocument(at: url)
                NSDocumentController.shared.noteNewRecentDocumentURL(url)
                home?.close()
            } catch { errorMessage = error.localizedDescription }
        }
    }
}
