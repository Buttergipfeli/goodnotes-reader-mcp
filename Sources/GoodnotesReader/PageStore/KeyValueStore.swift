import Foundation

struct KeyValueStore {
    private struct TableFile {
        let number: UInt64
        let smallest: [UInt8]
        let largest: [UInt8]
    }

    private static let maxAttempts = 10

    let directory: URL
    var contents: (URL) throws -> Data = { try Data(contentsOf: $0, options: $0.pathExtension == "sst" ? .alwaysMapped : []) }

    func values(withPrefix prefix: String) throws -> [String: [UInt8]] {
        for _ in 1..<Self.maxAttempts {
            do {
                return try read(prefix: Array(prefix.utf8))
            } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
                continue
            }
        }
        return try read(prefix: Array(prefix.utf8))
    }

    private func read(prefix: [UInt8]) throws -> [String: [UInt8]] {
        let logs = try logNumbers()
        let (tables, oldestLog) = try liveFiles()
        var latest: [[UInt8]: StoreRecord] = [:]
        func merge(_ records: [StoreRecord]) {
            for record in records where record.sequence >= latest[record.key]?.sequence ?? 0 {
                latest[record.key] = record
            }
        }

        for table in tables where !table.largest.lexicographicallyPrecedes(prefix)
            && (table.smallest.starts(with: prefix) || table.smallest.lexicographicallyPrecedes(prefix)) {
            merge(try SortedTable(contents(file(table.number, "sst"))).records(withPrefix: prefix))
        }
        for log in logs where log >= oldestLog {
            for batch in try LogFile.records(in: contents(file(log, "log"))) {
                merge(try Self.writes(in: batch, prefix: prefix))
            }
        }
        return latest.values.reduce(into: [:]) { values, record in
            if record.kind == .value { values[String(decoding: record.key, as: UTF8.self)] = record.value }
        }
    }

    private func file(_ number: UInt64, _ pathExtension: String) -> URL {
        directory.appendingPathComponent(String(format: "%06llu.\(pathExtension)", number))
    }

    private func logNumbers() throws -> [UInt64] {
        try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".log") }
            .compactMap { UInt64($0.dropLast(4)) }
            .sorted()
    }

    private func liveFiles() throws -> (tables: [TableFile], oldestLog: UInt64) {
        let current = String(decoding: try contents(directory.appendingPathComponent("CURRENT")), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard current.hasPrefix("MANIFEST-"), !current.contains("/") else { throw PageStoreError.unsupported("manifest name") }
        var tables: [UInt64: TableFile] = [:]
        var oldestLog: UInt64 = 0
        for edit in try LogFile.records(in: contents(directory.appendingPathComponent(current))) {
            try Self.apply(edit, to: &tables, oldestLog: &oldestLog)
        }
        return (Array(tables.values), oldestLog)
    }

    private static func apply(_ edit: [UInt8], to liveTables: inout [UInt64: TableFile], oldestLog liveLog: inout UInt64) throws {
        var reader = try ByteReader(edit)
        var tables = liveTables
        var oldestLog = liveLog
        while !reader.isAtEnd {
            switch try reader.varint() {
            case 2:
                oldestLog = try reader.varint()
            case 1, 201:
                _ = try reader.lengthPrefixed()
            case 200:
                guard try reader.varint() == 0 else { return }
            case 3, 4, 9, 10, 203, 300:
                _ = try reader.varint()
            case 5:
                _ = try reader.varint()
                _ = try reader.lengthPrefixed()
            case 6:
                _ = try reader.varint()
                tables[try reader.varint()] = nil
            case 100:
                let table = try tableFile(&reader)
                _ = (try reader.varint(), try reader.varint())
                tables[table.number] = table
            case 103:
                let table = try tableFile(&reader)
                _ = (try reader.varint(), try reader.varint())
                while try reader.varint() != 1 { _ = try reader.lengthPrefixed() }
                tables[table.number] = table
            case let tag where tag & (1 << 13) != 0:
                _ = try reader.lengthPrefixed()
            case let tag:
                throw PageStoreError.unsupported("manifest entry \(tag)")
            }
        }
        (liveTables, liveLog) = (tables, oldestLog)
    }

    private static func tableFile(_ reader: inout ByteReader) throws -> TableFile {
        _ = try reader.varint()
        let number = try reader.varint()
        _ = try reader.varint()
        let smallest = SortedTable.userKey(Array(try reader.lengthPrefixed()))
        let largest = SortedTable.userKey(Array(try reader.lengthPrefixed()))
        return TableFile(number: number, smallest: smallest, largest: largest)
    }

    private static func writes(in batch: [UInt8], prefix: [UInt8]) throws -> [StoreRecord] {
        var reader = try ByteReader(batch)
        var sequence = try reader.integer(UInt64.self)
        _ = try reader.integer(UInt32.self)
        var records: [StoreRecord] = []
        while !reader.isAtEnd {
            let type = try reader.byte()
            switch type {
            case 0, 1, 7:
                let key = try reader.lengthPrefixed()
                let value = type == 1 ? try reader.lengthPrefixed() : []
                if key.starts(with: prefix) {
                    records.append(StoreRecord(key: Array(key), sequence: sequence, kind: try SortedTable.kind(type), value: Array(value)))
                }
                sequence &+= 1
            case 3:
                _ = try reader.lengthPrefixed()
            case 13:
                break
            default:
                throw PageStoreError.unsupported("log entry \(type)")
            }
        }
        return records
    }
}

enum LogFile {
    private static let blockSize = 32768
    private static let headerSize = 7

    static func records(in data: Data) throws -> [[UInt8]] {
        let bytes = [UInt8](data)
        var records: [[UInt8]] = []
        var pending: [UInt8] = []
        var offset = 0
        while offset + headerSize <= bytes.count {
            let left = blockSize - offset % blockSize
            guard left >= headerSize else {
                offset += left
                continue
            }
            var reader = try ByteReader(bytes, from: offset)
            let checksum = try reader.integer(UInt32.self)
            let length = Int(try reader.integer(UInt16.self))
            let type = try reader.byte()
            if type == 0, length == 0 {
                offset += left
                continue
            }
            guard (1...4).contains(type) else { throw PageStoreError.unsupported("log record \(type)") }
            let start = offset + headerSize
            guard start + length <= bytes.count, CRC32C.masked(bytes[offset + 6..<start + length]) == checksum else { break }
            let payload = bytes[start..<start + length]
            offset = start + length
            switch type {
            case 1:
                records.append(Array(payload))
            case 2:
                pending = Array(payload)
            case 3:
                pending += payload
            default:
                records.append(pending + payload)
                pending = []
            }
        }
        return records
    }
}

enum CRC32C {
    private static let table: [UInt32] = (0..<256).map { index in
        (0..<8).reduce(UInt32(index)) { crc, _ in crc & 1 == 1 ? crc >> 1 ^ 0x82F6_3B78 : crc >> 1 }
    }

    static func masked(_ bytes: ArraySlice<UInt8>) -> UInt32 {
        let crc = ~bytes.reduce(~UInt32(0)) { crc, byte in crc >> 8 ^ table[Int((crc ^ UInt32(byte)) & 0xFF)] }
        return (crc >> 15 | crc << 17) &+ 0xA282_EAD8
    }
}
