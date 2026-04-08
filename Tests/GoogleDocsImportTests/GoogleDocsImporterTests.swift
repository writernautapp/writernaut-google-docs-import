import Foundation
import Testing
@testable import GoogleDocsImport

struct GoogleDocsImporterTests {

    // MARK: - Document ID extraction

    @Test("Extracts document ID from standard edit URL")
    func extractIDFromEditURL() {
        let url = "https://docs.google.com/document/d/1PbqVUm-HnMxqmGOrHU2uH8136FM3DLu9/edit"
        #expect(GoogleDocsImporter.extractDocumentID(from: url) == "1PbqVUm-HnMxqmGOrHU2uH8136FM3DLu9")
    }

    @Test("Extracts document ID from sharing URL with query params")
    func extractIDFromSharingURL() {
        let url = "https://docs.google.com/document/d/1PbqVUm-HnMxqmGOrHU2uH8136FM3DLu9/edit?usp=sharing&ouid=116810534797011581438&rtpof=true&sd=true"
        #expect(GoogleDocsImporter.extractDocumentID(from: url) == "1PbqVUm-HnMxqmGOrHU2uH8136FM3DLu9")
    }

    @Test("Extracts document ID from URL without /edit")
    func extractIDFromBareURL() {
        let url = "https://docs.google.com/document/d/abc123_-xyz"
        #expect(GoogleDocsImporter.extractDocumentID(from: url) == "abc123_-xyz")
    }

    @Test("Returns nil for non-Google Docs URL")
    func rejectsNonGoogleURL() {
        #expect(GoogleDocsImporter.extractDocumentID(from: "https://example.com/doc/123") == nil)
    }

    @Test("Returns nil for empty string")
    func rejectsEmptyString() {
        #expect(GoogleDocsImporter.extractDocumentID(from: "") == nil)
    }

    @Test("Returns nil for malformed URL without /d/ path")
    func rejectsMissingDPath() {
        #expect(GoogleDocsImporter.extractDocumentID(from: "https://docs.google.com/document/edit") == nil)
    }

    @Test("Handles URL with trailing whitespace")
    func handlesTrailingWhitespace() {
        let url = "  https://docs.google.com/document/d/abc123/edit  \n"
        #expect(GoogleDocsImporter.extractDocumentID(from: url) == "abc123")
    }

    // MARK: - Markdown parsing

    @Test("Parses single chapter with scenes")
    func singleChapterWithScenes() {
        let markdown = """
        # **Off Course**

        First scene content.

        \\---

        Second scene content.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters.count == 1)
        #expect(result.book.chapters[0].title == "Off Course")
        #expect(result.book.chapters[0].scenes.count == 2)
        #expect(result.book.chapters[0].scenes[0].content == "First scene content.")
        #expect(result.book.chapters[0].scenes[1].content == "Second scene content.")
    }

    @Test("Parses multiple chapters")
    func multipleChapters() {
        let markdown = """
        # **Chapter One**

        Content of chapter one.

        # **Chapter Two**

        Content of chapter two.

        # **Chapter Three**

        Content of chapter three.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters.count == 3)
        #expect(result.book.chapters[0].title == "Chapter One")
        #expect(result.book.chapters[1].title == "Chapter Two")
        #expect(result.book.chapters[2].title == "Chapter Three")
    }

    @Test("Strips bold markers from titles")
    func stripsBoldFromTitles() {
        let markdown = "# **Bold Title**\n\nContent."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].title == "Bold Title")
    }

    @Test("Handles H1 without bold markers")
    func handlesPlainH1() {
        let markdown = "# Plain Title\n\nContent."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].title == "Plain Title")
    }

    @Test("Handles H2 as chapter heading")
    func handlesH2AsChapter() {
        let markdown = "## **Chapter Title**\n\nContent."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].title == "Chapter Title")
    }

    @Test("Preserves H3 in content, does not split on it")
    func preservesH3InContent() {
        let markdown = """
        # **Chapter**

        Intro paragraph.

        ### Subheading

        More content.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].scenes.count == 1)
        #expect(result.book.chapters[0].scenes[0].content.contains("### Subheading"))
    }

    @Test("No headings produces single chapter with warning")
    func noHeadingsProducesSingleChapter() {
        let markdown = "Just some text\nwith no headings."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters.count == 1)
        #expect(result.book.chapters[0].title == "Chapter 1")
        #expect(!result.warnings.isEmpty)
    }

    @Test("Scene numbers are sequential within a chapter")
    func sceneNumbersSequential() {
        let markdown = """
        # **Chapter**

        Scene one.

        \\---

        Scene two.

        \\---

        Scene three.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        let scenes = result.book.chapters[0].scenes
        #expect(scenes.count == 3)
        #expect(scenes[0].title == "Scene 1")
        #expect(scenes[1].title == "Scene 2")
        #expect(scenes[2].title == "Scene 3")
    }

    // MARK: - Content cleaning

    @Test("Unescapes Google Docs backslash escaping")
    func unescapesBackslashes() {
        let markdown = "# **Test**\n\nShe said \\!wow\\!\n\nEnd."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].scenes[0].content.contains("She said !wow!"))
    }

    @Test("Removes trailing two-space soft breaks")
    func removesTrailingSoftBreaks() {
        let markdown = "# **Test**\n\nLine one.  \nLine two."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        let content = result.book.chapters[0].scenes[0].content
        #expect(!content.contains("  \n"))
        #expect(content.contains("Line one.\nLine two."))
    }

    @Test("Collapses excessive blank lines")
    func collapsesExcessiveBlankLines() {
        let markdown = "# **Test**\n\nParagraph one.\n\n\n\n\nParagraph two."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        let content = result.book.chapters[0].scenes[0].content
        #expect(!content.contains("\n\n\n"))
    }

    @Test("Handles plain --- scene break (without backslash)")
    func handlesPlainSceneBreak() {
        let markdown = """
        # **Chapter**

        First scene.

        ---

        Second scene.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters[0].scenes.count == 2)
    }

    @Test("Empty document produces empty chapter")
    func emptyDocumentContent() {
        let markdown = "# **Empty Chapter**\n\n"
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.chapters.count == 1)
        #expect(result.book.chapters[0].scenes.count == 1)
        #expect(result.book.chapters[0].scenes[0].content.isEmpty)
    }

    @Test("Book title is 'Imported Book' for multi-chapter docs")
    func bookTitleForMultiChapter() {
        let markdown = "# **One**\n\nA.\n\n# **Two**\n\nB."
        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        #expect(result.book.title == "Imported Book")
    }

    // MARK: - Necronaut-shaped document

    @Test("Parses three-chapter document with scene breaks matching Necronaut structure")
    func necronautStructure() {
        let markdown = """
        # **Off Course**

        Shirley gulped down the tea.
        She hated the ship's rocking.

        \\---

        "I wonder what my instruments recorded."
        Her mind cleared.

        \\---

        The corridors were much like her room.

        \\---

        "Your fancy thing is broken." The captain said.

        # **Chief Engineer**

        Zack sighed.

        \\---

        The engines hummed.

        \\---

        The storm hit.

        # **Opened Eyes**

        She didn't know where she was.

        \\---

        Shirley remembered.
        """

        let result = GoogleDocsImporter.parseGoogleDocsMarkdown(markdown)
        let book = result.book

        #expect(book.chapters.count == 3)

        // Chapter 1: Off Course - 4 scenes
        #expect(book.chapters[0].title == "Off Course")
        #expect(book.chapters[0].scenes.count == 4)
        #expect(book.chapters[0].scenes[0].content.contains("gulped down the tea"))
        #expect(book.chapters[0].scenes[3].content.contains("Your fancy thing"))

        // Chapter 2: Chief Engineer - 3 scenes
        #expect(book.chapters[1].title == "Chief Engineer")
        #expect(book.chapters[1].scenes.count == 3)

        // Chapter 3: Opened Eyes - 2 scenes
        #expect(book.chapters[2].title == "Opened Eyes")
        #expect(book.chapters[2].scenes.count == 2)

        // Content should be cleaned (no trailing soft breaks)
        #expect(!book.chapters[0].scenes[0].content.contains("  \n"))

        // Warnings should be empty for well-structured doc
        #expect(result.warnings.isEmpty)
    }
}
