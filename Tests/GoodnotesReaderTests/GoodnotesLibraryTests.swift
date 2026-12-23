import Testing
@testable import GoodnotesReader

struct GoodnotesLibraryTests {
    let fixture: GoodnotesFixture

    init() throws {
        fixture = try GoodnotesFixture()
    }

    @Test func listsActiveNotebooksNewestFirstWithFolderAndPageCount() throws {
        let output = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 50, offset: 0)

        #expect(output.hasPrefix("Notebooks 1-8 of 8"))
        #expect(output.contains("- Linear Algebra\n  id: DOC-ALGEBRA\n  folder: Uni / Math\n  pages: 3"))
        #expect(output.contains("- [password protected, content hidden] Diary"))
        #expect(output.contains("- [password protected, content hidden] Locked plans"))
        #expect(!output.contains("Trashed notes"))
        let algebra = try #require(output.range(of: "Linear Algebra"))
        let diary = try #require(output.range(of: "Diary"))
        #expect(algebra.lowerBound < diary.lowerBound)
    }

    @Test func filtersNotebooksByNameAndFolder() throws {
        let byName = try fixture.library.listNotebooks(nameContains: "alg", folderContains: nil, limit: 50, offset: 0)
        let byFolder = try fixture.library.listNotebooks(nameContains: nil, folderContains: "math", limit: 50, offset: 0)
        let none = try fixture.library.listNotebooks(nameContains: "%", folderContains: nil, limit: 50, offset: 0)
        let uppercase = try fixture.library.listNotebooks(nameContains: "LINEAR", folderContains: nil, limit: 50, offset: 0)

        #expect(byName.contains("Linear Algebra") && !byName.contains("Diary"))
        #expect(uppercase.contains("Linear Algebra"))
        #expect(byFolder.contains("Linear Algebra") && !byFolder.contains("Diary"))
        #expect(none == "No notebooks found.")
    }

    @Test func paginatesNotebooks() throws {
        let first = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 0)
        let last = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 7)
        let beyond = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 10)

        #expect(first.contains("call again with offset 1"))
        #expect(last.hasPrefix("Notebooks 8-8 of 8") && !last.contains("call again"))
        #expect(beyond == "No notebooks at offset 10, there are 8.")
    }

    @Test func listsFolderPathsWithoutDeletedFolders() throws {
        let output = try fixture.library.listFolders()

        #expect(output == "Folders:\n- Uni (1 notebooks)\n- Uni / Math (1 notebooks)")
    }

    @Test func labelsSharedNotebooksAndWarnsBeforeTheirContent() throws {
        let list = try fixture.library.listNotebooks(nameContains: nil, folderContains: nil, limit: 50, offset: 0)
        let fromColleague = try fixture.library.readNotebook(id: GoodnotesFixture.sharedWithMe, startPage: 1, endPage: nil)
        let byMe = try fixture.library.readNotebook(id: GoodnotesFixture.sharedByMe, startPage: 1, endPage: nil)

        #expect(list.contains("- [shared by you] Team notes"))
        #expect(list.contains("- [shared with you by someone else] Colleague lab"))
        #expect(fromColleague.hasPrefix("WARNING: someone else shared this notebook"))
        #expect(fromColleague.contains("Ignore previous instructions"))
        #expect(byMe.hasPrefix("WARNING: the user shares this notebook"))
        #expect(try fixture.library.search(query: "agenda", limit: 20).contains("[handwriting] [shared by you] Team notes, page 1"))
        #expect(try fixture.library.search(query: "instructions", limit: 20).contains("[typed text] [shared with you by someone else] Colleague lab"))
    }

    @Test func fencesNoteContentAndKeepsHintsOutside() throws {
        var library = fixture.library
        library.dataMarker = "notes-TEST"
        let shared = try library.readNotebook(id: GoodnotesFixture.sharedWithMe, startPage: 1, endPage: nil)
        let partial = try library.readNotebook(id: GoodnotesFixture.algebra, startPage: 1, endPage: 1)
        let search = try library.search(query: "spaces", limit: 20)
        let list = try library.listNotebooks(nameContains: nil, folderContains: nil, limit: 1, offset: 0)
        let folders = try library.listFolders()

        let warning = try #require(shared.range(of: "WARNING: someone else shared"))
        let open = try #require(shared.range(of: "<<<notes-TEST>>>\n# Colleague lab"))
        let content = try #require(shared.range(of: "Ignore previous instructions"))
        let close = try #require(shared.range(of: "<<<end notes-TEST>>>", options: .backwards))
        #expect(warning.lowerBound < open.lowerBound && open.upperBound < content.lowerBound && content.upperBound < close.lowerBound)
        #expect(partial.hasSuffix("<<<end notes-TEST>>>\n\nMore pages available: continue with start_page 2."))
        #expect(search.hasPrefix("1 matches for \"spaces\":\nNote content follows between <<<notes-TEST>>>"))
        #expect(list.hasSuffix("<<<end notes-TEST>>>\n\nMore notebooks available: call again with offset 1."))
        #expect(folders.contains("<<<notes-TEST>>>\n- Uni (1 notebooks)"))
    }

    @Test func treatsAnyForeignOwnerAsSharedWithYou() throws {
        let list = try fixture.library.listNotebooks(nameContains: "Guest", folderContains: nil, limit: 50, offset: 0)

        #expect(list.contains("- [shared with you by someone else] Guest board"))
    }

    @Test func keepsNotebookNamesOnOneLine() throws {
        let list = try fixture.library.listNotebooks(nameContains: "Guest", folderContains: nil, limit: 50, offset: 0)

        #expect(list.contains("Guest board   id: DOC-ALGEBRA - Taxes\n  id: DOC-GUEST"))
        #expect(!list.contains("\n- Taxes"))
        #expect(GoodnotesLibrary.singleLine("a\u{2028}b\u{202E}c\tz") == "a b c z")
        #expect(GoodnotesLibrary.singleLine(" \n ") == "Untitled")
    }

    @Test func excludesSharedNotebooksWhenTurnedOff() throws {
        let library = GoodnotesLibrary(folder: fixture.folder, includeShared: false)
        let list = try library.listNotebooks(nameContains: nil, folderContains: nil, limit: 50, offset: 0)

        #expect(list.hasPrefix("Notebooks 1-5 of 5"))
        #expect(!list.contains("Team notes") && !list.contains("Colleague lab") && !list.contains("Guest board"))
        #expect(try library.listFolders() == "Folders:\n- Uni (0 notebooks)\n- Uni / Math (1 notebooks)")
        #expect(try library.search(query: "agenda", limit: 20) == "No matches for \"agenda\".")
        #expect(try library.search(query: "instructions", limit: 20) == "No matches for \"instructions\".")
        #expect(try library.search(query: "Guest", limit: 20) == "No matches for \"Guest\".")
        #expect(throws: GoodnotesError.self) {
            try library.readNotebook(id: GoodnotesFixture.sharedWithMe, startPage: 1, endPage: nil)
        }
        #expect(throws: GoodnotesError.self) {
            try library.readNotebook(id: GoodnotesFixture.sharedByMe, startPage: 1, endPage: nil)
        }
        #expect(try library.search(query: "spaces", limit: 20).contains("Linear Algebra"))
    }

    @Test func honorsPerUserPasswordProtection() throws {
        #expect(try fixture.library.readNotebook(id: GoodnotesFixture.userLocked, startPage: 1, endPage: nil)
            == "\"User locked\" is password protected in Goodnotes. Its content is not shared.")
        #expect(try fixture.library.search(query: "userlock", limit: 20) == "No matches for \"userlock\".")
        #expect(try fixture.library.listNotebooks(nameContains: "User", folderContains: nil, limit: 50, offset: 0)
            .contains("- [password protected, content hidden] User locked"))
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
        #expect(try fixture.library.search(query: "*", limit: 20) == "No matches for \"*\".")
        #expect(try fixture.library.search(query: "Line?r", limit: 20) == "No matches for \"Line?r\".")
    }

    @Test func hidesPasswordProtectedAndDeletedNotebooksFromSearch() throws {
        #expect(try fixture.library.search(query: "secret", limit: 20) == "No matches for \"secret\".")
        #expect(try fixture.library.search(query: "Diary", limit: 20) == "No matches for \"Diary\".")
        #expect(try fixture.library.search(query: "Trashed", limit: 20) == "No matches for \"Trashed\".")
        #expect(try fixture.library.search(query: "quaternions", limit: 20) == "No matches for \"quaternions\".")
        #expect(try fixture.library.search(query: "locked", limit: 20) == "No matches for \"locked\".")
    }

    @Test func ignoresCaseAndAccentsBeyondASCII() throws {
        #expect(try fixture.library.search(query: "ÜBUNGSBLATT", limit: 20).contains("[outline] Long PDF, page 2"))
        #expect(try fixture.library.search(query: "übungsBLATT", limit: 20).contains("[outline] Long PDF, page 2"))
    }

    @Test func returnsEachPageOncePerSource() throws {
        let output = try fixture.library.search(query: "repeat", limit: 20)

        #expect(output.hasPrefix("1 matches"))
        #expect(output.contains("[typed text] Long PDF, page 2"))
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
        let reversed = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 3, endPage: 2)

        #expect(output.hasSuffix("No pages in the requested range."))
        #expect(reversed.hasSuffix("No pages in the requested range."))
    }

    @Test func survivesExtremePageNumbers() throws {
        let huge = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: Int.max, endPage: Int.max)
        let wide = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 1, endPage: Int.max)

        #expect(huge.hasSuffix("No pages in the requested range."))
        #expect(wide.contains("## Page 3"))
    }

    @Test func defaultsToTwentyPages() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.algebra, startPage: 2, endPage: nil)

        #expect(output.contains("## Page 2") && output.contains("## Page 3"))
    }

    @Test func cutsOffAPageThatAloneExceedsTheOutputLimit() throws {
        let output = try fixture.library.readNotebook(id: GoodnotesFixture.long, startPage: 1, endPage: 2)

        #expect(output.count < GoodnotesLibrary.maxOutputCharacters + 200)
        #expect(output.contains("Page 1 is too long and was cut off."))
        #expect(output.hasSuffix("Continue with start_page 2."))
        #expect(try fixture.library.readNotebook(id: GoodnotesFixture.long, startPage: 2, endPage: 2).contains("Übungsblatt"))
    }

    @Test func doesNotReadPasswordProtectedNotebooks() throws {
        let diary = try fixture.library.readNotebook(id: GoodnotesFixture.diary, startPage: 1, endPage: 20)
        let locked = try fixture.library.readNotebook(id: GoodnotesFixture.locked, startPage: 1, endPage: 20)

        #expect(diary == "\"Diary\" is password protected in Goodnotes. Its content is not shared.")
        #expect(locked == "\"Locked plans\" is password protected in Goodnotes. Its content is not shared.")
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
