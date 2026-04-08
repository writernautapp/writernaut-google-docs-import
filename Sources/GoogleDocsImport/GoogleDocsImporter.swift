import Foundation
import WriternautKit

/// Imports a publicly shared Google Doc into a Book structure.
///
/// The importer fetches the document as Markdown via the Google Docs
/// export endpoint, then parses the heading structure and scene breaks
/// into chapters and scenes.
///
/// Google Docs Markdown export format:
/// - `# **Chapter Title**` for headings (all H1 level)
/// - `\---` for scene/section breaks within chapters
/// - Paragraph text with Google Docs-specific backslash escaping
public enum GoogleDocsImporter {

    // MARK: - Types

    public struct ImportResult: Sendable {
        public let book: Book
        public let warnings: [String]
    }

    public enum ImportError: LocalizedError {
        case invalidURL
        case noDocumentID
        case fetchFailed(Int)
        case networkError(Error)
        case emptyDocument

        public var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Not a valid Google Docs URL"
            case .noDocumentID:
                return "Could not extract a document ID from the URL"
            case let .fetchFailed(status):
                return "Google Docs returned HTTP \(status). Is the document shared publicly?"
            case let .networkError(error):
                return "Network error: \(error.localizedDescription)"
            case .emptyDocument:
                return "The document is empty"
            }
        }
    }

    // MARK: - Public API

    /// Extracts the Google Docs document ID from a sharing URL.
    ///
    /// Handles these URL formats:
    /// - `https://docs.google.com/document/d/{ID}/edit`
    /// - `https://docs.google.com/document/d/{ID}/edit?usp=sharing&...`
    /// - `https://docs.google.com/document/d/{ID}`
    public static func extractDocumentID(from urlString: String) -> String? {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              let host = url.host,
              host.hasSuffix("docs.google.com") else {
            return nil
        }

        let components = url.pathComponents
        guard let dIndex = components.firstIndex(of: "d"),
              dIndex + 1 < components.count else {
            return nil
        }

        let docID = components[dIndex + 1]
        guard !docID.isEmpty else { return nil }
        return docID
    }

    /// Imports a public Google Doc from its sharing URL.
    public static func importFromURL(_ urlString: String) async throws -> ImportResult {
        guard let docID = extractDocumentID(from: urlString) else {
            throw ImportError.noDocumentID
        }

        let markdown = try await fetchMarkdown(documentID: docID)
        return parseGoogleDocsMarkdown(markdown)
    }

    // MARK: - Fetch

    static func fetchMarkdown(documentID: String) async throws -> String {
        guard let url = URL(
            string: "https://docs.google.com/document/d/\(documentID)/export?format=md"
        ) else {
            throw ImportError.invalidURL
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(from: url)
        } catch {
            throw ImportError.networkError(error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw ImportError.fetchFailed(0)
        }
        guard http.statusCode == 200 else {
            throw ImportError.fetchFailed(http.statusCode)
        }

        guard let markdown = String(data: data, encoding: .utf8),
              !markdown.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ImportError.emptyDocument
        }

        return markdown
    }

    // MARK: - Parse

    /// Parses Google Docs Markdown export into a Book.
    ///
    /// Google Docs exports all headings at H1 level (`# **Title**`)
    /// and uses `\---` for scene/section breaks. This parser splits
    /// on those markers to build chapters and scenes.
    public static func parseGoogleDocsMarkdown(_ markdown: String) -> ImportResult {
        var warnings: [String] = []
        let lines = markdown.components(separatedBy: "\n")

        // Split into chapter sections by heading lines
        var chapterSections: [(title: String, lines: [String])] = []
        var currentTitle: String?
        var currentLines: [String] = []

        for line in lines {
            if let title = parseChapterHeading(line) {
                if let prevTitle = currentTitle {
                    chapterSections.append((prevTitle, currentLines))
                }
                currentTitle = title
                currentLines = []
            } else {
                currentLines.append(line)
            }
        }
        if let lastTitle = currentTitle {
            chapterSections.append((lastTitle, currentLines))
        }

        // No headings found: treat the whole document as one chapter
        if chapterSections.isEmpty {
            warnings.append("No headings found. Imported as a single chapter.")
            let content = cleanContent(lines.joined(separator: "\n"))
            var chapter = Chapter(title: "Chapter 1")
            chapter.scenes = content.isEmpty
                ? [Scene(title: "Scene 1")]
                : [Scene(title: "Scene 1", content: content)]
            return ImportResult(
                book: Book(title: "Imported Book", chapters: [chapter]),
                warnings: warnings
            )
        }

        let chapters = chapterSections.map { section -> Chapter in
            var chapter = Chapter(title: section.title)
            chapter.scenes = splitScenes(from: section.lines)
            return chapter
        }

        return ImportResult(
            book: Book(title: "Imported Book", chapters: chapters),
            warnings: warnings
        )
    }

    // MARK: - Private Helpers

    /// Extracts a chapter title from a Markdown heading line.
    ///
    /// Matches `# Title`, `# **Title**`, `## Title`, `## **Title**`.
    /// Returns nil for H3 or deeper (those stay as content).
    private static func parseChapterHeading(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)

        let headingPrefix: String
        if trimmed.hasPrefix("### ") {
            return nil
        } else if trimmed.hasPrefix("## ") {
            headingPrefix = "## "
        } else if trimmed.hasPrefix("# ") {
            headingPrefix = "# "
        } else {
            return nil
        }

        var title = String(trimmed.dropFirst(headingPrefix.count))
            .trimmingCharacters(in: .whitespaces)

        // Strip bold markers: **Title** -> Title
        if title.hasPrefix("**"), title.hasSuffix("**"), title.count > 4 {
            title = String(title.dropFirst(2).dropLast(2))
        }

        return title.trimmingCharacters(in: .whitespaces)
    }

    /// Splits chapter content into scenes on `\---` or `---` break lines.
    private static func splitScenes(from lines: [String]) -> [Scene] {
        var scenes: [Scene] = []
        var currentLines: [String] = []
        var sceneNumber = 1

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed == "\\---" || trimmed == "---" {
                let content = cleanContent(currentLines.joined(separator: "\n"))
                if !content.isEmpty {
                    scenes.append(Scene(title: "Scene \(sceneNumber)", content: content))
                    sceneNumber += 1
                }
                currentLines = []
            } else {
                currentLines.append(line)
            }
        }

        // Flush last scene
        let content = cleanContent(currentLines.joined(separator: "\n"))
        if !content.isEmpty {
            scenes.append(Scene(title: "Scene \(sceneNumber)", content: content))
        }

        if scenes.isEmpty {
            scenes.append(Scene(title: "Scene 1"))
        }

        return scenes
    }

    /// Cleans up Google Docs Markdown artifacts.
    private static func cleanContent(_ content: String) -> String {
        var result = content

        // Remove trailing two-space soft breaks (Google Docs artifact)
        result = result.replacingOccurrences(
            of: #"  +\n"#, with: "\n", options: .regularExpression
        )

        // Unescape Google Docs backslash escaping
        result = result.replacingOccurrences(of: "\\!", with: "!")
        result = result.replacingOccurrences(of: "\\#", with: "#")
        result = result.replacingOccurrences(of: "\\&", with: "&")

        // Collapse 3+ newlines to double newline
        result = result.replacingOccurrences(
            of: #"\n{3,}"#, with: "\n\n", options: .regularExpression
        )

        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
