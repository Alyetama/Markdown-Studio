import SwiftUI
import AppKit
import UniformTypeIdentifiers

/// One open file, or an untitled buffer that has never been written to disk.
@MainActor
final class OpenDocument: Identifiable, ObservableObject {
    let id = UUID()
    @Published var url: URL?
    @Published var isDirty = false
    @Published var text: String {
        didSet { isDirty = text != savedText }
    }

    private var savedText: String

    init(url: URL?, text: String) {
        self.url = url
        self.text = text
        self.savedText = text
    }

    var displayName: String { url?.deletingPathExtension().lastPathComponent ?? "Untitled" }
    var fileName: String { url?.lastPathComponent ?? "Untitled" }

    func markSaved() {
        savedText = text
        isDirty = false
    }

    /// Restored text differs from disk on purpose — it is the unsaved work being handed back.
    func markRestored(savedText: String) {
        self.savedText = savedText
        isDirty = text != savedText
    }
}

enum CloseOutcome { case closed, cancelled }

/// Owns every open document. This app manages documents itself rather than using SwiftUI's
/// `DocumentGroup`, because that opens one window per file and the only way to group those
/// windows is AppKit's tab bar — which draws its own pills and puts close buttons on the left,
/// with no public API for either. Doing it here is what allows a themed strip.
@MainActor
final class WorkspaceModel: ObservableObject {
    static let shared = WorkspaceModel()

    @Published var documents: [OpenDocument] = []
    @Published var selectedID: OpenDocument.ID?

    var selected: OpenDocument? { documents.first { $0.id == selectedID } }
    var hasUnsavedWork: Bool { documents.contains { $0.isDirty } }

    // MARK: Opening

    func newDocument() {
        let document = OpenDocument(url: nil, text: starterMarkdown)
        documents.append(document)
        selectedID = document.id
    }

    @discardableResult
    func open(_ url: URL) -> Error? {
        // Opening a file that is already in a tab should just show that tab.
        if let existing = documents.first(where: { $0.url == url }) {
            selectedID = existing.id
            return nil
        }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let document = OpenDocument(url: url, text: text)
            documents.append(document)
            selectedID = document.id
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            return nil
        } catch {
            return error
        }
    }

    func chooseAndOpen() -> Error? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.markdownDocument, .plainText]
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return nil }
        for url in panel.urls {
            if let error = open(url) { return error }
        }
        return nil
    }

    // MARK: Saving

    @discardableResult
    func save(_ document: OpenDocument) -> Error? {
        guard let url = document.url else { return saveAs(document) }
        do {
            try document.text.write(to: url, atomically: true, encoding: .utf8)
            document.markSaved()
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            return nil
        } catch {
            return error
        }
    }

    @discardableResult
    func saveAs(_ document: OpenDocument) -> Error? {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.markdownDocument]
        panel.nameFieldStringValue = document.url?.lastPathComponent ?? "Untitled.md"
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        do {
            try document.text.write(to: url, atomically: true, encoding: .utf8)
            document.url = url
            document.markSaved()
            NSDocumentController.shared.noteNewRecentDocumentURL(url)
            return nil
        } catch {
            return error
        }
    }

    // MARK: Closing

    /// Closing a tab throws work away, so unsaved changes get the usual three-way prompt.
    @discardableResult
    func requestClose(_ document: OpenDocument) -> CloseOutcome {
        guard document.isDirty else {
            remove(document)
            return .closed
        }
        selectedID = document.id

        let alert = NSAlert()
        alert.messageText = "Do you want to save the changes made to “\(document.fileName)”?"
        alert.informativeText = "Your changes will be lost if you don’t save them."
        alert.addButton(withTitle: "Save")
        alert.addButton(withTitle: "Don’t Save")
        alert.addButton(withTitle: "Cancel")

        switch alert.runModal() {
        case .alertFirstButtonReturn:
            if save(document) != nil { return .cancelled }
            remove(document)
            return .closed
        case .alertSecondButtonReturn:
            remove(document)
            return .closed
        default:
            return .cancelled
        }
    }

    private func remove(_ document: OpenDocument) {
        guard let index = documents.firstIndex(where: { $0.id == document.id }) else { return }
        documents.remove(at: index)
        guard selectedID == document.id else { return }
        // Select the neighbour that slid into this slot, else the one before it.
        selectedID = documents.indices.contains(index)
            ? documents[index].id
            : documents.last?.id
    }
}

// MARK: - Session

private struct SessionDocument: Codable {
    var path: String?
    var text: String
    var savedText: String
}

private struct Session: Codable {
    var documents: [SessionDocument]
    var selected: Int?
}

extension WorkspaceModel {
    private static var sessionURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Markdown Studio", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appending(path: "session.json")
    }

    /// Keeps the open tabs only when something is unsaved. A session where everything was saved
    /// leaves nothing behind, so the next launch starts at the home screen.
    func persistSession() {
        guard hasUnsavedWork else {
            try? FileManager.default.removeItem(at: Self.sessionURL)
            return
        }
        let entries = documents.map { document -> SessionDocument in
            // Remember what was on disk too, so a restored tab still knows it is unsaved.
            let onDisk = document.url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            return SessionDocument(path: document.url?.path, text: document.text,
                                   savedText: document.isDirty ? (onDisk ?? "") : document.text)
        }
        let session = Session(documents: entries,
                              selected: documents.firstIndex { $0.id == selectedID })
        guard let data = try? JSONEncoder().encode(session) else { return }
        try? data.write(to: Self.sessionURL, options: .atomic)
    }

    func restoreSession() {
        let url = Self.sessionURL
        guard let data = try? Data(contentsOf: url),
              let session = try? JSONDecoder().decode(Session.self, from: data) else { return }
        try? FileManager.default.removeItem(at: url)

        for entry in session.documents {
            let document = OpenDocument(url: entry.path.map { URL(filePath: $0) }, text: entry.text)
            document.markRestored(savedText: entry.savedText)
            documents.append(document)
        }
        if let index = session.selected, documents.indices.contains(index) {
            selectedID = documents[index].id
        } else {
            selectedID = documents.first?.id
        }
    }
}
