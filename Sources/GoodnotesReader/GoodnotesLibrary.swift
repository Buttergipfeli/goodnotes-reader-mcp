import Foundation

enum GoodnotesError: LocalizedError {
    case notebookNotFound(String)

    var errorDescription: String? {
        switch self {
        case .notebookNotFound(let id): "No notebook with id \(id). Use list_notebooks or search_notes to find ids."
        }
    }
}

struct GoodnotesLibrary {
    static let maxPagesPerRead = 50
    static let defaultPagesPerRead = 20
    static let maxOutputCharacters = 120_000

    let folder: URL

    func listNotebooks(nameContains: String?, folderContains: String?, limit: Int, offset: Int) throws -> String {
        let projection = try openProjection()
        let tree = try FolderTree(projection)
        let protectedIds = try passwordProtectedIds(projection)
        let pageCounts = try projection.rows(
            "SELECT document_id, COUNT(*) AS page_count FROM pages WHERE IFNULL(deleted, 0) = 0 GROUP BY document_id"
        ).reduce(into: [String: Int]()) { counts, row in
            if let id = row.string("document_id") { counts[id] = row.int("page_count") }
        }

        var sql = "SELECT id, name, updated_at FROM documents WHERE IFNULL(deleted, 0) = 0"
        var arguments: [SQLiteArgument] = []
        if let nameContains, !nameContains.isEmpty {
            let filter = Self.textFilter("name", matching: nameContains)
            sql += " AND \(filter.sql)"
            arguments += filter.arguments
        }
        sql += " ORDER BY updated_at DESC"

        let notebooks = try projection.rows(sql, arguments).compactMap { row -> String? in
            guard let id = row.string("id") else { return nil }
            let path = tree.path(of: id)
            if let folderContains, !folderContains.isEmpty, !path.localizedCaseInsensitiveContains(folderContains) {
                return nil
            }
            let lock = protectedIds.contains(id) ? " [password protected, content hidden]" : ""
            return "- \(row.string("name") ?? "Untitled")\(lock)\n  id: \(id)\n  folder: \(path.isEmpty ? "/" : path)\n  pages: \(pageCounts[id] ?? 0), updated: \(Self.format(row.double("updated_at")))"
        }

        let page = notebooks.dropFirst(offset).prefix(limit)
        guard !page.isEmpty else {
            return notebooks.isEmpty ? "No notebooks found." : "No notebooks at offset \(offset), there are \(notebooks.count)."
        }
        var output = "Notebooks \(offset + 1)-\(offset + page.count) of \(notebooks.count), most recently updated first:\n\n"
        output += page.joined(separator: "\n")
        if offset + page.count < notebooks.count {
            output += "\n\nMore notebooks available: call again with offset \(offset + page.count)."
        }
        return output
    }

    func listFolders() throws -> String {
        let projection = try openProjection()
        let tree = try FolderTree(projection)
        let documentIds = try projection.rows("SELECT id FROM documents WHERE IFNULL(deleted, 0) = 0").compactMap { $0.string("id") }
        let notebookCounts = documentIds.reduce(into: [String: Int]()) { counts, id in
            if let parent = tree.parents[id] { counts[parent, default: 0] += 1 }
        }
        let lines = tree.names.keys
            .map { id in (path: tree.path(of: id, includingSelf: true), count: notebookCounts[id] ?? 0) }
            .sorted { $0.path.localizedStandardCompare($1.path) == .orderedAscending }
            .map { "- \($0.path) (\($0.count) notebooks)" }
        return lines.isEmpty ? "No folders found." : "Folders:\n" + lines.joined(separator: "\n")
    }

    func search(query: String, limit: Int) throws -> String {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return "The query is empty." }
        let fullText = try openFullText()
        let projection = try openProjection()
        let visibleIds = try Set(projection.rows("SELECT id FROM documents WHERE IFNULL(deleted, 0) = 0").compactMap { $0.string("id") })
            .subtracting(passwordProtectedIds(projection))
        let pageFilter = "IFNULL(m.is_page_deleted, 0) = 0 AND IFNULL(m.is_doc_deleted, 0) = 0"

        let sources: [(kind: String, database: SQLiteDatabase, select: String, column: String)] = [
            ("notebook title", fullText, "SELECT document_id, NULL AS page_id, name AS text FROM document_meta WHERE IFNULL(is_deleted, 0) = 0", "name"),
            ("handwriting", fullText, "SELECT m.document_id, a.page_id, a.text FROM annotation_text_content a JOIN page_meta m ON m.page_id = a.page_id WHERE \(pageFilter)", "a.text"),
            ("typed text", fullText, "SELECT m.document_id, t.page_id, t.text FROM textbox_text_content t JOIN page_meta m ON m.page_id = t.page_id WHERE \(pageFilter)", "t.text"),
            ("outline", fullText, "SELECT m.document_id, o.page_id, o.text FROM outline_text_content o JOIN page_meta m ON m.page_id = o.page_id WHERE IFNULL(o.deleted, 0) = 0 AND \(pageFilter)", "o.text"),
            ("pdf text", fullText, "SELECT m.document_id, m.page_id, p.text FROM pdf_text_content p JOIN page_meta m ON m.pdf_text_id = p.text_id WHERE \(pageFilter)", "p.text"),
            ("audio transcript", projection, "SELECT documentId AS document_id, NULL AS page_id, text FROM transcription WHERE 1", "text"),
        ]

        var hits: [(kind: String, documentId: String, pageId: String?, text: String)] = []
        for source in sources where hits.count < limit {
            let filters = words.map { Self.textFilter(source.column, matching: $0) }
            let sql = source.select + filters.map { " AND \($0.sql)" }.joined() + " GROUP BY 1, 2 LIMIT ? OFFSET ?"
            let arguments = filters.flatMap(\.arguments)
            var offset = 0
            while hits.count < limit {
                let rows = try source.database.rows(sql, arguments + [.integer(limit), .integer(offset)])
                for row in rows where hits.count < limit {
                    guard let documentId = row.string("document_id"), visibleIds.contains(documentId) else { continue }
                    let text = row.string("text") ?? ""
                    hits.append((source.kind, documentId, row.string("page_id"), source.kind == "handwriting" ? Self.bestRecognitionCandidates(text) : text))
                }
                guard rows.count == limit else { break }
                offset += limit
            }
        }
        guard !hits.isEmpty else { return "No matches for \"\(query)\"." }

        let tree = try FolderTree(projection)
        var pageNumbers: [String: [String: Int]] = [:]
        var names: [String: String] = [:]
        var output = "\(hits.count) matches for \"\(query)\":\n"
        for (index, hit) in hits.enumerated() {
            if names[hit.documentId] == nil {
                names[hit.documentId] = try projection.rows("SELECT name FROM documents WHERE id = ?", [.text(hit.documentId)]).first?.string("name") ?? "Untitled"
            }
            var location = ""
            if let pageId = hit.pageId {
                if pageNumbers[hit.documentId] == nil {
                    let ids = try orderedPageIds(of: hit.documentId, in: projection)
                    pageNumbers[hit.documentId] = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1, $0 + 1) })
                }
                location = pageNumbers[hit.documentId]?[pageId].map { ", page \($0)" } ?? ""
            }
            let path = tree.path(of: hit.documentId)
            output += "\n\(index + 1). [\(hit.kind)] \(names[hit.documentId] ?? "Untitled")\(location)\n"
            output += "   notebook_id: \(hit.documentId), folder: \(path.isEmpty ? "/" : path)\n"
            output += "   \(Self.snippet(of: hit.text, around: words[0]))\n"
        }
        return output
    }

    func readNotebook(id: String, startPage: Int, endPage: Int?) throws -> String {
        let projection = try openProjection()
        guard let notebook = try projection.rows(
            "SELECT name, updated_at FROM documents WHERE id = ? AND IFNULL(deleted, 0) = 0", [.text(id)]
        ).first else { throw GoodnotesError.notebookNotFound(id) }
        let name = notebook.string("name") ?? "Untitled"
        guard try !passwordProtectedIds(projection).contains(id) else {
            return "\"\(name)\" is password protected in Goodnotes. Its content is not shared."
        }

        let pageIds = try orderedPageIds(of: id, in: projection)
        let first = max(1, startPage)
        let path = try FolderTree(projection).path(of: id)
        var output = "# \(name)\nfolder: \(path.isEmpty ? "/" : path), pages: \(pageIds.count), updated: \(Self.format(notebook.double("updated_at")))\n"
        guard first <= pageIds.count else { return output + "\nNo pages in the requested range." }
        let last = min(endPage ?? first + Self.defaultPagesPerRead - 1, pageIds.count, first + Self.maxPagesPerRead - 1)
        guard first <= last else { return output + "\nNo pages in the requested range." }

        let fullText = try openFullText()
        var length = output.count
        for number in first...last {
            let pageId = pageIds[number - 1]
            var page = "\n## Page \(number)\n"
            page += try section("Outline", fullText, "SELECT text FROM outline_text_content WHERE page_id = ? AND IFNULL(deleted, 0) = 0 ORDER BY text_id", pageId)
            page += try section("Handwriting", fullText, "SELECT text FROM annotation_text_content WHERE page_id = ? ORDER BY priority, text_id", pageId, transform: Self.bestRecognitionCandidates)
            page += try section("Typed text", fullText, "SELECT text FROM textbox_text_content WHERE page_id = ? ORDER BY text_id", pageId)
            page += try section("PDF text", fullText, "SELECT p.text FROM page_meta m JOIN pdf_text_content p ON p.text_id = m.pdf_text_id WHERE m.page_id = ?", pageId)
            if !page.contains("###") { page += "(no recognized text)\n" }

            if length + page.count > Self.maxOutputCharacters {
                guard number == first else {
                    return output + "\nOutput truncated. Continue with start_page \(number)."
                }
                output += page.prefix(Self.maxOutputCharacters - length) + "\n[Page \(number) is too long and was cut off here.]\n"
                return number < pageIds.count ? output + "\nContinue with start_page \(number + 1)." : output
            }
            output += page
            length += page.count
        }
        if last < pageIds.count {
            output += "\nMore pages available: continue with start_page \(last + 1)."
        }
        return output
    }

    private func section(
        _ title: String,
        _ database: SQLiteDatabase,
        _ sql: String,
        _ pageId: String,
        transform: (String) -> String = { $0 }
    ) throws -> String {
        var seen = Set<String>()
        let texts = try database.rows(sql, [.text(pageId)])
            .compactMap { $0.string("text").map(transform)?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        return texts.isEmpty ? "" : "### \(title)\n" + texts.joined(separator: "\n") + "\n"
    }

    private func orderedPageIds(of documentId: String, in projection: SQLiteDatabase) throws -> [String] {
        try projection.rows(
            "SELECT id FROM pages WHERE document_id = ? AND IFNULL(deleted, 0) = 0 ORDER BY position",
            [.text(documentId)]
        ).compactMap { $0.string("id") }
    }

    private func passwordProtectedIds(_ projection: SQLiteDatabase) throws -> Set<String> {
        var ids = Set(try openFullText().rows("SELECT document_id FROM document_meta WHERE password_protected = 1").compactMap { $0.string("document_id") })
        let columns = try projection.rows("PRAGMA table_info(documents)").compactMap { $0.string("name") }
        if columns.contains("passwordProtected") {
            ids.formUnion(try projection.rows("SELECT id FROM documents WHERE passwordProtected = 1").compactMap { $0.string("id") })
        }
        return ids
    }

    private func openProjection() throws -> SQLiteDatabase {
        try SQLiteDatabase(url: folder.appendingPathComponent("projection.sqlite"))
    }

    private func openFullText() throws -> SQLiteDatabase {
        try SQLiteDatabase(url: folder.appendingPathComponent("fts.sqlite"))
    }

    static func textFilter(_ column: String, matching word: String) -> (sql: String, arguments: [SQLiteArgument]) {
        let prefilter = "\(column) GLOB ?"
        guard word.contains(where: { !$0.isASCII }) else { return (prefilter, [.text(globPattern(word))]) }
        return ("\(prefilter) AND contains_text(\(column), ?)", [.text(globPattern(word)), .text(word)])
    }

    static func globPattern(_ word: String) -> String {
        var pattern = "*"
        for character in word {
            let lower = character.lowercased(), upper = character.uppercased()
            if "*?[".contains(character) {
                pattern += "[\(character)]"
            } else if lower.count != 1 || upper.count != 1 {
                if pattern.last != "*" { pattern += "*" }
            } else if lower == upper {
                pattern.append(character)
            } else {
                pattern += "[\(upper)\(lower)]"
            }
        }
        return pattern.last == "*" ? pattern : pattern + "*"
    }

    static func bestRecognitionCandidates(_ text: String) -> String {
        text.split(separator: "\u{2722}", omittingEmptySubsequences: false)
            .map { $0.split(separator: "\u{250B}", maxSplits: 1, omittingEmptySubsequences: false).first ?? "" }
            .joined()
    }

    static func snippet(of text: String, around query: String, radius: Int = 100) -> String {
        let flat = text.split(whereSeparator: \.isNewline).joined(separator: " ")
        guard let match = flat.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) else {
            return String(flat.prefix(radius * 2))
        }
        let start = flat.index(match.lowerBound, offsetBy: -radius, limitedBy: flat.startIndex) ?? flat.startIndex
        let end = flat.index(match.upperBound, offsetBy: radius, limitedBy: flat.endIndex) ?? flat.endIndex
        return (start > flat.startIndex ? "…" : "") + flat[start..<end] + (end < flat.endIndex ? "…" : "")
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    static func format(_ timestamp: Double?) -> String {
        guard let timestamp, timestamp > 0 else { return "unknown" }
        let date = switch timestamp {
        case 1e11...: Date(timeIntervalSince1970: timestamp / 1000)
        case 1e9...: Date(timeIntervalSince1970: timestamp)
        default: Date(timeIntervalSinceReferenceDate: timestamp)
        }
        return dateFormatter.string(from: date)
    }
}

private struct FolderTree {
    let names: [String: String]
    let parents: [String: String]

    init(_ projection: SQLiteDatabase) throws {
        names = try projection.rows("SELECT id, name FROM folders WHERE IFNULL(deleted, 0) = 0")
            .reduce(into: [:]) { names, row in
                if let id = row.string("id") { names[id] = row.string("name") ?? "Untitled" }
            }
        parents = try projection.rows("SELECT item_id, parent_folder_id FROM folder_to_folder_items WHERE IFNULL(deleted, 0) = 0")
            .reduce(into: [:]) { parents, row in
                if let id = row.string("item_id"), let parent = row.string("parent_folder_id") { parents[id] = parent }
            }
    }

    func path(of itemId: String, includingSelf: Bool = false) -> String {
        var components: [String] = []
        var visited = Set<String>()
        var current = includingSelf ? itemId : parents[itemId]
        while let id = current, let name = names[id], visited.insert(id).inserted {
            components.append(name)
            current = parents[id]
        }
        return components.reversed().joined(separator: " / ")
    }
}
