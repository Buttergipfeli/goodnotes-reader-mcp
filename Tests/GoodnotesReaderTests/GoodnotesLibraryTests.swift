import Testing
@testable import GoodnotesReader

struct GoodnotesLibraryTests {
    let fixture: GoodnotesFixture

    init() throws {
        fixture = try GoodnotesFixture()
    }

    @Test func listsActiveNotebooksNewestFirstWithFolderAndPageCount() throws {
        let output = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 50, offset: 0)

        #expect(output.hasPrefix("Notebooks 1-2 of 2"))
        #expect(output.contains("- Linear Algebra\n  id: DOC-ALGEBRA\n  folder: Uni / Math\n  pages: 3"))
        #expect(output.contains("- Diary [password protected, content hidden]"))
        #expect(!output.contains("Trashed notes"))
        let algebra = try #require(output.range(of: "Linear Algebra"))
        let diary = try #require(output.range(of: "Diary"))
        #expect(algebra.lowerBound < diary.lowerBound)
    }

    @Test func filtersNotebooksByNameAndFolder() throws {
        let byName = try fixture.library.listNotebooks(nameContains: "alg", folderContains: nil, limit: 50, offset: 0)
        let byFolder = try fixture.library.listNotebooks(nameContains: nil, folderContains: "math", limit: 50, offset: 0)
        let none = try fixture.library.listNotebooks(nameContains: "%", folderContains: nil, limit: 50, offset: 0)

        #expect(byName.contains("Linear Algebra") && !byName.contains("Diary"))
        #expect(byFolder.contains("Linear Algebra") && !byFolder.contains("Diary"))
        #expect(none == "No notebooks found.")
    }

    @Test func paginatesNotebooks() throws {
        let first = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 0)
        let second = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 1)

        #expect(first.contains("call again with offset 1"))
        #expect(second.hasPrefix("Notebooks 2-2 of 2") && !second.contains("call again"))
    }

    @Test func listsFolderPathsWithoutDeletedFolders() throws {
        let output = try fixture.library.listFolders()

        #expect(output == "Folders:\n- Uni (0 notebooks)\n- Uni / Math (1 notebooks)")
    }

    @Test func findsHandwritingAndDecodesBestCandidates() throws {
        let output = try fixture.library.search(query: "spaces", limit: 20)

        #expect(output.contains("[handwriting] Linear Algebra, page 1"))
        #expect(output.contains("Vector spaces"))
        #expect(!output.contains("spaccs"))
        #expect(!output.contains("deleted page"))
    }

    @Test func findsAlternativeRecognitionCandidates() throws {
        let output = try fixture.library.search(query: "Matrix", limit: 20)

        #expect(output.contains("[handwriting] Linear Algebra, page 2"))
    }

    @Test func searchesAllSources() throws {
        #expect(try fixture.library.search(query: "Eigenvalues", limit: 20).contains("[typed text] Linear Algebra, page 2"))
        #expect(try fixture.library.search(query: "Chapter", limit: 20).contains("[outline] Linear Algebra, page 1"))
        #expect(try fixture.library.search(query: "maps", limit: 20).contains("[pdf text] Linear Algebra, page 2"))
        #expect(try fixture.library.search(query: "eigenvectors", limit: 20).contains("[audio transcript] Linear Algebra"))
        #expect(try fixture.library.search(query: "linear algebra", limit: 20).contains("[notebook title] Linear Algebra"))
    }

    @Test func requiresAllWordsToMatch() throws {
        #expect(try fixture.library.search(query: "Vector spaces", limit: 20).contains("page 1"))
        #expect(try fixture.library.search(query: "Vector rank", limit: 20) == "No matches for \"Vector rank\".")
    }

    @Test func treatsWildcardsLiterally() throws {
        #expect(try fixture.library.search(query: "50%", limit: 20).contains("[pdf text]"))
        #expect(try fixture.library.search(query: "_", limit: 20) == "No matches for \"_\".")
    }

    @Test func hidesPasswordProtectedAndDeletedNotebooksFromSearch() throws {
        #expect(try fixture.library.search(query: "secret", limit: 20) == "No matches for \"secret\".")
        #expect(try fixture.library.search(query: "Diary", limit: 20) == "No matches for \"Diary\".")
        #expect(try fixture.library.search(query: "Trashed", limit: 20) == "No matches for \"Trashed\".")
    }

    @Test func limitsSearchResults() throws {
        let output = try fixture.library.search(query: "a", limit: 2)

        #expect(output.hasPrefix("2 matches"))
    }

    @Test func readsPagesInOrderWithoutDeletedPages() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 1, endPage: 20)

        #expect(output.hasPrefix("# Linear Algebra\nfolder: Uni / Math, pages: 3"))
        #expect(output.contains("## Page 1\n### Outline\nChapter 1\n### Handwriting\nVector spaces\n"))
        #expect(output.contains("## Page 2\n### Handwriting\nMatrlx rank\n### Typed text\nEigenvalues are fun\n### PDF text\nLinear maps"))
        #expect(output.contains("## Page 3\n(no recognized text)"))
        #expect(!output.contains("Removed heading"))
        #expect(!output.contains("deleted page"))
        #expect(!output.contains("More pages available"))
    }

    @Test func readsRequestedPageRange() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 2, endPage: 2)

        #expect(output.contains("## Page 2"))
        #expect(!output.contains("## Page 1") && !output.contains("## Page 3"))
        #expect(output.contains("continue with start_page 3"))
    }

    @Test func reportsEmptyRange() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 9, endPage: 12)

        #expect(output.hasSuffix("No pages in the requested range."))
    }

    @Test func doesNotReadPasswordProtectedNotebooks() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.diary, startPage: 1, endPage: 20)

        #expect(output == "\"Diary\" is password protected in Goodnotes. Its content is not shared.")
    }

    @Test func throwsForUnknownOrDeletedNotebooks() {
        #expect(throws: GoodnotesError.self) {
            try fixture.library.readNotebook(id: "missing", startPage: 1, endPage: 1)
        }
        #expect(throws: GoodnotesError.self) {
            try fixture.library.readNotebook(id: GoodnotesFixture.trashed, startPage: 1, endPage: 1)
        }
    }
}
