import Compression
import Foundation
import Testing
@testable import GoodnotesReader

struct PageStoreTests {
    private func withStore(_ body: (StoreWriter, KeyValueStore) throws -> Void) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("page-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        try body(try StoreWriter(folder), KeyValueStore(directory: folder))
    }

    @Test func readsOnlyThePrefixAcrossPlainAndCompressedBlocks() throws {
        try withStore { writer, store in
            let entries = (0..<40).map { StoreWriter.Entry(String(format: "page.%03d.item", $0), [UInt8](repeating: UInt8($0), count: 50 + $0), sequence: 1) }
            try writer.write(tables: [8: entries + [.init("other.1", [1], sequence: 1), .init("pagf", [2], sequence: 1)]])

            let all = try store.values(withPrefix: "page.")
            #expect(all.count == 40)
            #expect(all["page.017.item"] == [UInt8](repeating: 17, count: 67))
            #expect(try store.values(withPrefix: "page.01").count == 10)
            #expect(try store.values(withPrefix: "nothing").isEmpty)
        }
    }

    @Test func newestRecordWinsAndDeletionsHide() throws {
        try withStore { writer, store in
            try writer.write(
                tables: [8: [.init("a", [1], sequence: 1), .init("ab", [1], sequence: 2)], 9: [.init("a", [2], sequence: 5)]],
                log: [.init("ab", nil, sequence: 9), .init("ac", [3], sequence: 10)]
            )

            #expect(try store.values(withPrefix: "a") == ["a": [2], "ac": [3]])
        }
    }

    @Test func ignoresTablesRemovedFromTheManifest() throws {
        try withStore { writer, store in
            try writer.write(tables: [8: [.init("a", [1], sequence: 1)]], obsoleteTables: [9: [.init("a.deleted-long-ago", [2], sequence: 7)]])

            #expect(try store.values(withPrefix: "a") == ["a": [1]])
        }
    }

    @Test func skipsLogsThatWereAlreadyFlushedAndForeignColumnFamilies() throws {
        try withStore { writer, store in
            try writer.write(tables: [8: [.init("a", [1], sequence: 1)]], log: [.init("b", [2], sequence: 3)])
            try Data(StoreWriter.log([Bytes.integer(UInt64(9)) + Bytes.integer(UInt32(1)) + [1] + Bytes.prefixed(Array("b".utf8)) + Bytes.prefixed([9])])).write(to: writer.file(49, "log"))
            let manifest = writer.directory.appendingPathComponent("MANIFEST-000007")
            let foreignEdit = Bytes.varint(2) + Bytes.varint(99) + Bytes.varint(200) + Bytes.varint(3)
            try (Data(contentsOf: manifest) + Data(StoreWriter.log([foreignEdit]))).write(to: manifest)

            #expect(try store.values(withPrefix: "") == ["a": [1], "b": [2]])
        }
    }

    @Test func reportsUnknownTableVersionsAndMissingFiles() throws {
        try withStore { writer, store in
            try writer.write(tables: [8: [.init("a", [1], sequence: 1)]])
            try Data(StoreWriter.table([.init("a", [1], sequence: 1)], version: 9)).write(to: writer.file(8, "sst"))
            #expect(throws: PageStoreError.self) { try store.values(withPrefix: "a") }

            try FileManager.default.removeItem(at: writer.file(8, "sst"))
            #expect(throws: CocoaError.self) { try store.values(withPrefix: "a") }
        }
    }

    @Test func joinsLogRecordsAcrossBlocks() throws {
        let long = [UInt8](repeating: 7, count: 100_000)
        let log = StoreWriter.log([[1, 2, 3], long, [4]])

        #expect(try LogFile.records(in: Data(log)) == [[1, 2, 3], long, [4]])
    }

    @Test func roundTripsCompressedFrames() throws {
        let bytes = (0..<50_000).map { UInt8($0 % 251) }

        #expect(try LZ4.decodeFrame(StoreWriter.compress(bytes, COMPRESSION_LZ4)) == bytes)
    }

    @Test func readsProtobufFields() throws {
        let message = try ProtoMessage(Bytes.field(1, "text") + Bytes.field(2, -1) + Bytes.field(3, Bytes.field(1, Float(1.5))) + Bytes.field(3, Bytes.field(1, Float(2.5))))

        #expect(message.string(1) == "text")
        #expect(message.int(2) == -1)
        #expect(try message.message(3)?.float(1) == 2.5)
        #expect(try message.message(3, 1) == nil)
        #expect(try message.messages(3).map { try $0.float(1) } == [1.5, 2.5])
        #expect(message.int(9) == nil)
    }

    @Test(arguments: [
        ("CA306A88-56EA-5150-9B0D-5BE0F2775A90", "CA306A88-56EA-5150-9B0D-5BE0F2775A91"),
        ("00000000-0000-0000-0000-0000000000FF", "00000000-0000-0000-0000-000000000100"),
        ("FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF", "00000000-0000-0000-0000-000000000000"),
    ])
    func derivesTheAnnotationGroupFromThePage(page: String, group: String) {
        #expect(PageSource.groupId(ofPage: page) == group)
        #expect(PageSource.groupId(ofPage: "not a uuid") == nil)
    }
}
