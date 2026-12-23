import Foundation
import SQLite3
import Testing
@testable import GoodnotesReader

struct ConcurrencyTests {
    enum Change: CaseIterable {
        case add, flush, compact, replaceManifest, everything
    }

    @Test(arguments: Change.allCases, 0..<8)
    func readsCompleteStateWhenGoodnotesSavesInBetween(change: Change, step: Int) throws {
        let live = try LiveStore()
        for number in 0..<30 {
            try live.add(number)
            if number == 9 || number == 19 { try live.flush() }
        }
        var reads = 0
        var store = KeyValueStore(directory: live.directory)
        let contents = store.contents
        store.contents = { url in
            if reads == step { try Self.apply(change, to: live) }
            reads += 1
            return try contents(url)
        }

        let values = try store.values(withPrefix: "note.")
        #expect(values.count == 30 || values.count == 31)
        #expect(Self.firstGap(in: values) == nil)
        let wasAdded = reads > step && (change == .add || change == .everything)
        #expect(try KeyValueStore(directory: live.directory).values(withPrefix: "note.").count == (wasAdded ? 31 : 30))
    }

    @Test func readsCompleteStatesUnderConstantSaving() throws {
        let live = try LiveStore()
        let progress = Progress()
        let store = KeyValueStore(directory: live.directory)

        run(readers: 4, progress, write: {
            for number in 0..<600 {
                try live.add(number)
                progress.saved = number + 1
                if number % 10 == 9 { try live.flush() }
                if number % 50 == 49 { try live.compact() }
                if number % 100 == 99 { try live.replaceManifest() }
                usleep(300)
            }
        }, read: {
            let saved = progress.saved
            let values = try store.values(withPrefix: "note.")
            if values.count < saved { return "\(saved) notes were saved, only \(values.count) were read" }
            return Self.firstGap(in: values)
        })

        #expect(progress.problems.prefix(3) == [])
        #expect(progress.reads > 20)
        #expect(try store.values(withPrefix: "note.").count == 600)
    }

    @Test func readsConsistentRowsUnderConstantSaving() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("live-database-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("projection.sqlite")
        try GoodnotesFixture.write(url, "PRAGMA journal_mode = WAL; CREATE TABLE first (value INTEGER); CREATE TABLE second (value INTEGER); INSERT INTO first VALUES (0); INSERT INTO second VALUES (0);")
        var goodnotes: OpaquePointer?
        defer { sqlite3_close(goodnotes) }
        #expect(sqlite3_open(url.path, &goodnotes) == SQLITE_OK && sqlite3_exec(goodnotes, "SELECT value FROM first", nil, nil, nil) == SQLITE_OK)
        let progress = Progress()

        run(readers: 1, progress, write: {
            for number in 1...600 {
                guard sqlite3_exec(goodnotes, "BEGIN; UPDATE first SET value = \(number); UPDATE second SET value = \(number); COMMIT;", nil, nil, nil) == SQLITE_OK else {
                    throw SQLiteError(description: String(cString: sqlite3_errmsg(goodnotes)))
                }
                progress.saved = number
                usleep(300)
            }
        }, read: {
            let saved = progress.saved
            let database = try SQLiteDatabase(url: url)
            let first = try database.rows("SELECT value FROM first").first?.int("value") ?? -1
            usleep(500)
            let second = try database.rows("SELECT value FROM second").first?.int("value") ?? -1
            return first == second && first >= saved ? nil : "read \(first) and \(second) after \(saved) was saved"
        })

        #expect(progress.problems.prefix(3) == [])
        #expect(progress.reads > 20)
    }

    private static func apply(_ change: Change, to live: LiveStore) throws {
        switch change {
        case .add: try live.add(30)
        case .flush: try live.flush()
        case .compact: try live.compact()
        case .replaceManifest: try live.replaceManifest()
        case .everything:
            try live.add(30)
            try live.flush()
            try live.compact()
            try live.replaceManifest()
        }
    }

    private static func firstGap(in values: [String: [UInt8]]) -> String? {
        (0..<values.count).first { values[LiveStore.key($0)] != LiveStore.value($0) }.map { "note \($0) of \(values.count) is missing or wrong" }
    }

    private func run(readers: Int, _ progress: Progress, write: @escaping () throws -> Void, read: @escaping () throws -> String?) {
        let group = DispatchGroup()
        let start = { (body: @escaping () -> Void) in
            group.enter()
            Thread {
                body()
                group.leave()
            }.start()
        }
        for _ in 0..<readers {
            start {
                while !progress.isFinished {
                    do {
                        if let problem = try read() { progress.report(problem) }
                    } catch {
                        progress.report("\(error)")
                    }
                    progress.countRead()
                }
            }
        }
        start {
            do { try write() } catch { progress.report("\(error)") }
            progress.finish()
        }
        group.wait()
    }
}

private final class Progress: @unchecked Sendable {
    private let lock = NSLock()
    private var state = (saved: 0, reads: 0, isFinished: false, problems: [String]())

    var saved: Int {
        get { lock.withLock { state.saved } }
        set { lock.withLock { state.saved = newValue } }
    }
    var reads: Int { lock.withLock { state.reads } }
    var isFinished: Bool { lock.withLock { state.isFinished } }
    var problems: [String] { lock.withLock { state.problems } }

    func countRead() { lock.withLock { state.reads += 1 } }
    func finish() { lock.withLock { state.isFinished = true } }
    func report(_ problem: String) { lock.withLock { state.problems.append(problem) } }
}
