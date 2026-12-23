import SQLite3
import Testing
@testable import GoodnotesReader

struct SQLiteDatabaseTests {
    let fixture: GoodnotesFixture
    let database: SQLiteDatabase

    init() throws {
        fixture = try GoodnotesFixture()
        database = try SQLiteDatabase(url: fixture.folder.appendingPathComponent("projection.sqlite"))
    }

    @Test func bindsArgumentsAndReadsTypedColumns() throws {
        let row = try #require(try database.rows(
            "SELECT name, updated_at, deleted, NULL AS empty_value FROM documents WHERE id = ? AND deleted = ?",
            [.text(GoodnotesFixture.algebra), .integer(0)]
        ).first)

        #expect(row.string("name") == "Linear Algebra")
        #expect(row.double("updated_at") == 1_766_300_000)
        #expect(row.int("deleted") == 0)
        #expect(row.string("empty_value") == nil)
        #expect(row.string("missing_column") == nil)
    }

    @Test func ignoresNumbersThatDoNotFitAnInteger() throws {
        let row = try #require(try database.rows("SELECT 1e30 AS huge, 2.6 AS fraction").first)

        #expect(row.int("huge") == nil && row.int("fraction") == 3)
    }

    @Test func refusesWrites() {
        #expect(throws: SQLiteError.self) {
            try database.rows("CREATE TABLE intruder (id INTEGER)")
        }
    }

    @Test func reportsInvalidSQL() {
        #expect(throws: SQLiteError.self) {
            try database.rows("SELECT * FROM no_such_table")
        }
    }

    @Test func keepsOneConsistentStateWhileGoodnotesSaves() throws {
        let url = fixture.folder.appendingPathComponent("wal.sqlite")
        try GoodnotesFixture.write(url, "PRAGMA journal_mode = WAL; CREATE TABLE notes (id INTEGER); INSERT INTO notes VALUES (1);")
        let count = { (database: SQLiteDatabase) in try database.rows("SELECT id FROM notes").count }
        let database = try SQLiteDatabase(url: url)

        #expect(try count(database) == 1)
        try GoodnotesFixture.write(url, "INSERT INTO notes VALUES (2)")
        #expect(try count(database) == 1)
        #expect(try count(try SQLiteDatabase(url: url)) == 2)
    }

    @Test func neverKeepsGoodnotesFromSaving() throws {
        let url = fixture.folder.appendingPathComponent("fts.sqlite")
        let database = try SQLiteDatabase(url: url)

        _ = try database.rows("SELECT * FROM document_meta")
        try GoodnotesFixture.write(url, "CREATE TABLE saved (id INTEGER)")
        #expect(try database.rows("SELECT * FROM saved").isEmpty)
    }

    @Test func asksToTryAgainWhileGoodnotesHasLockedItsData() throws {
        let url = fixture.folder.appendingPathComponent("fts.sqlite")
        var goodnotes: OpaquePointer?
        defer { sqlite3_close(goodnotes) }
        #expect(sqlite3_open(url.path, &goodnotes) == SQLITE_OK && sqlite3_exec(goodnotes, "BEGIN EXCLUSIVE", nil, nil, nil) == SQLITE_OK)

        let error = #expect(throws: GoodnotesError.self) { try SQLiteDatabase(url: url, busyTimeout: 0) }
        #expect(error?.localizedDescription.contains("Try again") == true)
        sqlite3_exec(goodnotes, "COMMIT", nil, nil, nil)
        #expect(try !SQLiteDatabase(url: url, busyTimeout: 0).rows("SELECT * FROM document_meta").isEmpty)
    }

    @Test func failsForMissingFiles() {
        #expect(throws: SQLiteError.self) {
            try SQLiteDatabase(url: fixture.folder.appendingPathComponent("missing.sqlite"))
        }
    }
}
