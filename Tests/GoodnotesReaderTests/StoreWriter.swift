import Compression
import Foundation
@testable import GoodnotesReader

struct StoreWriter {
    struct Entry {
        let key: String
        let value: [UInt8]?
        let sequence: UInt64

        init(_ key: String, _ value: [UInt8]?, sequence: UInt64) {
            self.key = key
            self.value = value
            self.sequence = sequence
        }

        var internalKey: [UInt8] {
            Array(key.utf8) + Bytes.integer(sequence << 8 | (value == nil ? 0 : 1))
        }
    }

    let directory: URL

    init(_ directory: URL) throws {
        self.directory = directory
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    func write(tables: [UInt64: [Entry]] = [:], obsoleteTables: [UInt64: [Entry]] = [:], log: [Entry] = []) throws {
        for (number, entries) in tables.merging(obsoleteTables, uniquingKeysWith: { first, _ in first }) {
            try Data(Self.table(entries)).write(to: file(number, "sst"))
        }
        var edit = Bytes.varint(2) + Bytes.varint(50)
        for (number, entries) in tables.merging(obsoleteTables, uniquingKeysWith: { first, _ in first }) {
            let sorted = entries.sorted { $0.key < $1.key }
            edit += Bytes.varint(103) + Bytes.varint(6) + Bytes.varint(number) + Bytes.varint(1)
            edit += Bytes.prefixed(sorted.first?.internalKey ?? []) + Bytes.prefixed(sorted.last?.internalKey ?? [])
            edit += Bytes.varint(0) + Bytes.varint(0) + Bytes.varint(5) + Bytes.prefixed([1]) + Bytes.varint(1)
        }
        for number in obsoleteTables.keys { edit += Bytes.varint(6) + Bytes.varint(6) + Bytes.varint(number) }
        try Data(Self.log([edit])).write(to: directory.appendingPathComponent("MANIFEST-000007"))
        try Data("MANIFEST-000007\n".utf8).write(to: directory.appendingPathComponent("CURRENT"))
        try Data(Self.log(log.map(Self.batch))).write(to: file(51, "log"))
    }

    func file(_ number: UInt64, _ pathExtension: String) -> URL {
        directory.appendingPathComponent(String(format: "%06llu.\(pathExtension)", number))
    }

    static func log(_ records: [[UInt8]]) -> [UInt8] {
        var output: [UInt8] = []
        for record in records {
            var rest = record[...]
            var isFirst = true
            repeat {
                var left = 32768 - output.count % 32768
                if left < 7 {
                    output += [UInt8](repeating: 0, count: left)
                    left = 32768
                }
                let part = rest.prefix(left - 7)
                rest = rest.dropFirst(part.count)
                let type: UInt8 = isFirst ? (rest.isEmpty ? 1 : 2) : (rest.isEmpty ? 4 : 3)
                output += Bytes.integer(CRC32C.masked(([type] + part)[...])) + Bytes.integer(UInt16(part.count)) + [type] + part
                isFirst = false
            } while !rest.isEmpty
        }
        return output
    }

    static func table(_ entries: [Entry], entriesPerBlock: Int = 3, version: UInt32 = 7) -> [UInt8] {
        let entries = entries.sorted { ($0.key, $1.sequence) < ($1.key, $0.sequence) }
        var file: [UInt8] = []
        func append(_ block: [UInt8], isCompressed: Bool = false) -> (offset: Int, size: Int) {
            let body = isCompressed ? Bytes.varint(UInt64(block.count)) + compress(block, COMPRESSION_LZ4_RAW) : block
            defer { file += body + [isCompressed ? 4 : 0, 0, 0, 0, 0] }
            return (file.count, body.count)
        }

        var index: [(key: [UInt8], handle: (offset: Int, size: Int))] = []
        for start in stride(from: 0, to: entries.count, by: entriesPerBlock) {
            let part = entries[start..<min(start + entriesPerBlock, entries.count)]
            let handle = append(block(part.map { ($0.internalKey, $0.value ?? []) }), isCompressed: start / entriesPerBlock % 2 == 1)
            index.append((Array(part.last!.key.utf8), handle))
        }
        let indexHandle = append(indexBlock(index))
        let propertiesHandle = append(block([
            (Array("rocksdb.block.based.table.index.type".utf8), [0, 0, 0, 0]),
            (Array("rocksdb.index.key.is.user.key".utf8), [1]),
            (Array("rocksdb.index.value.is.delta.encoded".utf8), [1]),
        ]))
        let handles = [("rocksdb.index", indexHandle), ("rocksdb.properties", propertiesHandle)]
        let meta = append(block(handles.map {
            (Array($0.0.utf8), Bytes.varint(UInt64($0.1.offset)) + Bytes.varint(UInt64($0.1.size)))
        }))
        file += [4, 0x3E, 0, 0x7A, 0] + [UInt8](repeating: 0, count: 8) + Bytes.integer(UInt32(meta.size))
        file += [UInt8](repeating: 0, count: 24) + Bytes.integer(version) + [0xF7, 0xCF, 0xF4, 0x85, 0xB7, 0x41, 0xE2, 0x88]
        return file
    }

    static func compress(_ bytes: [UInt8], _ algorithm: compression_algorithm) -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: bytes.count * 2 + 1024) { buffer, count in
            count = compression_encode_buffer(buffer.baseAddress!, buffer.count, bytes, bytes.count, nil, algorithm)
        }
    }

    private static func batch(_ entry: Entry) -> [UInt8] {
        Bytes.integer(entry.sequence) + Bytes.integer(UInt32(1))
            + [entry.value == nil ? 0 : 1] + Bytes.prefixed(Array(entry.key.utf8)) + (entry.value.map(Bytes.prefixed) ?? [])
    }

    private static func block(_ entries: [(key: [UInt8], value: [UInt8])]) -> [UInt8] {
        var output: [UInt8] = []
        var previous: [UInt8] = []
        for (key, value) in entries {
            let shared = zip(previous, key).prefix { $0 == $1 }.count
            output += Bytes.varint(UInt64(shared)) + Bytes.varint(UInt64(key.count - shared)) + Bytes.varint(UInt64(value.count))
            output += key.dropFirst(shared) + value
            previous = key
        }
        return output + Bytes.integer(UInt32(0)) + Bytes.integer(UInt32(1))
    }

    private static func indexBlock(_ entries: [(key: [UInt8], handle: (offset: Int, size: Int))]) -> [UInt8] {
        var output: [UInt8] = []
        var restarts: [UInt32] = []
        for (position, entry) in entries.enumerated() {
            let isRestart = position % 4 == 0
            if isRestart { restarts.append(UInt32(output.count)) }
            let shared = isRestart ? 0 : zip(entries[position - 1].key, entry.key).prefix { $0 == $1 }.count
            output += Bytes.varint(UInt64(shared)) + Bytes.varint(UInt64(entry.key.count - shared)) + entry.key.dropFirst(shared)
            if shared == 0 {
                output += Bytes.varint(UInt64(entry.handle.offset)) + Bytes.varint(UInt64(entry.handle.size))
            } else {
                let delta = entry.handle.size - entries[position - 1].handle.size
                output += Bytes.varint(UInt64(bitPattern: Int64(delta << 1 ^ delta >> 63)))
            }
        }
        return output + restarts.flatMap(Bytes.integer) + Bytes.integer(UInt32(restarts.count))
    }
}

enum Bytes {
    static func varint(_ value: UInt64) -> [UInt8] {
        value < 0x80 ? [UInt8(value)] : [UInt8(value & 0x7F) | 0x80] + varint(value >> 7)
    }

    static func integer<T: FixedWidthInteger>(_ value: T) -> [UInt8] {
        withUnsafeBytes(of: value.littleEndian) { Array($0) }
    }

    static func prefixed(_ bytes: [UInt8]) -> [UInt8] {
        varint(UInt64(bytes.count)) + bytes
    }

    static func field(_ number: UInt64, _ value: Int) -> [UInt8] {
        varint(number << 3) + varint(UInt64(bitPattern: Int64(value)))
    }

    static func field(_ number: UInt64, _ value: Float) -> [UInt8] {
        varint(number << 3 | 5) + integer(value.bitPattern)
    }

    static func field(_ number: UInt64, _ value: [UInt8]) -> [UInt8] {
        varint(number << 3 | 2) + prefixed(value)
    }

    static func field(_ number: UInt64, _ value: String) -> [UInt8] {
        field(number, Array(value.utf8))
    }
}
