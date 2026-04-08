import SwiftUI
import WriternautKit

#if canImport(AppKit)
import AppKit
#endif

/// Imports a publicly shared Google Doc into the current book.
///
/// The user copies a Google Docs sharing link, then runs "Import from
/// Google Docs" from the Plugins menu. The plugin fetches the document
/// as Markdown, parses chapters and scenes, and replaces the book content.
public struct GoogleDocsImportPlugin: BookPlugin {
    public let id = "com.writernaut.google-docs-import"
    public let name = "Google Docs Import"
    public let description = "Import a public Google Doc as chapters and scenes."
    public let systemImage = "doc.text.below.ecg"
    public let category = PluginCategory.integration

    public init() {}

    @MainActor
    public func activate(context: PluginContext) {
        context.registerCommand(PluginCommand(
            id: "com.writernaut.google-docs-import.import",
            title: "Import from Google Docs",
            systemImage: "square.and.arrow.down"
        ) { pluginContext in
            guard let urlString = clipboardString(),
                  GoogleDocsImporter.extractDocumentID(from: urlString) != nil else {
                pluginContext.showWarning(
                    "No Google Docs URL",
                    message: "Copy a Google Docs sharing link, then run this command again."
                )
                return .none
            }

            let result = try await GoogleDocsImporter.importFromURL(urlString)

            pluginContext.mutateBook { book in
                book.title = result.book.title
                book.author = result.book.author
                book.chapters = result.book.chapters
            }

            let chapters = result.book.chapters.count
            let scenes = result.book.sceneCount
            var message = "Imported \(chapters) chapter\(chapters == 1 ? "" : "s") with \(scenes) scene\(scenes == 1 ? "" : "s")."
            if !result.warnings.isEmpty {
                message += "\n" + result.warnings.joined(separator: "\n")
            }
            pluginContext.showNotice(message)

            return .none
        })
    }

    @MainActor
    public func deactivate() {}
}

// MARK: - Clipboard

@MainActor
private func clipboardString() -> String? {
    #if canImport(AppKit)
    return NSPasteboard.general.string(forType: .string)
    #else
    return nil
    #endif
}
