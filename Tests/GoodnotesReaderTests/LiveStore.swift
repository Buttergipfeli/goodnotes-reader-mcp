import Foundation
@testable import GoodnotesReader

final class LiveStore {
    let directory: URL
    private var tables: [UInt64: [StoreWriter.Entry]] = [:]
    private var unsaved: [StoreWriter.Entry] = []
    private var edits: [[UInt8]] = []
    private var sequence: UInt64 = 0
    private var lastFile: UInt64 = 10
    private var log: UInt64 = 10
    private var manifest = "MANIFEST-000001"

    init() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("live-store-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data().write(to: file(log, "log"))
        try replaceManifest()
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    static func key(_ number: Int) -> String { String(format: "note.%05d", number) }

    static func value(_ number: Int) -> [UInt8] { Bytes.integer(UInt32(number)) + [UInt8](repeating: UInt8(number % 251), count: number % 90) }

    func add(_ number: Int) throws {
        let written = StoreWriter.log(unsaved.map(StoreWriter.batch)).count
        sequence += 1
        unsaved.append(.init(Self.key(number), Self.value(number), sequence: sequence))
        try append(StoreWriter.log(unsaved.map(StoreWriter.batch)).dropFirst(written), to: file(log, "log"))
    }

    func flush() throws {
        guard !unsaved.isEmpty else { return }
        let (table, oldLog) = (nextFile(), log)
        log = nextFile()
        try Data().write(to: file(log, "log"))
        try Data(StoreWriter.table(unsaved)).write(to: file(table, "sst"))
        tables[table] = unsaved
        unsaved = []
        try commit(Bytes.varint(2) + Bytes.varint(log) + Self.added(table, tables[table]!))
        try FileManager.default.removeItem(at: file(oldLog, "log"))
    }

    func compact() throws {
        let old = tables
        let table = nextFile()
        let entries = old.values.flatMap { $0 }
        try Data(StoreWriter.table(entries)).write(to: file(table, "sst"))
        tables = [table: entries]
        try commit(old.keys.flatMap { Bytes.varint(6) + Bytes.varint(6) + Bytes.varint($0) } + Self.added(table, entries))
        for number in old.keys { try FileManager.default.removeItem(at: file(number, "sst")) }
    }

    func replaceManifest() throws {
        let old = manifest
        manifest = String(format: "MANIFEST-%06llu", nextFile())
        edits = [Bytes.varint(2) + Bytes.varint(log) + tables.flatMap { Self.added($0.key, $0.value) }]
        try Data(StoreWriter.log(edits)).write(to: directory.appendingPathComponent(manifest))
        try Data((manifest + "\n").utf8).write(to: directory.appendingPathComponent("CURRENT"), options: .atomic)
        try? FileManager.default.removeItem(at: directory.appendingPathComponent(old))
    }

    private func commit(_ edit: [UInt8]) throws {
        let written = StoreWriter.log(edits).count
        edits.append(edit)
        try append(StoreWriter.log(edits).dropFirst(written), to: directory.appendingPathComponent(manifest))
    }

    private func append(_ bytes: ArraySlice<UInt8>, to url: URL) throws {
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(bytes))
        try handle.close()
    }

    private func nextFile() -> UInt64 {
        lastFile += 1
        return lastFile
    }

    private func file(_ number: UInt64, _ pathExtension: String) -> URL {
        directory.appendingPathComponent(String(format: "%06llu.\(pathExtension)", number))
    }

    private static func added(_ number: UInt64, _ entries: [StoreWriter.Entry]) -> [UInt8] {
        let sorted = entries.sorted { $0.key < $1.key }
        return Bytes.varint(103) + Bytes.varint(6) + Bytes.varint(number) + Bytes.varint(1)
            + Bytes.prefixed(sorted.first?.internalKey ?? []) + Bytes.prefixed(sorted.last?.internalKey ?? [])
            + Bytes.varint(0) + Bytes.varint(0) + Bytes.varint(1)
    }
}
