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

    @Test func failsForMissingFiles() {
        #expect(throws: SQLiteError.self) {
            try SQLiteDatabase(url: fixture.folder.appendingPathComponent("missing.sqlite"))
        }
    }
}
