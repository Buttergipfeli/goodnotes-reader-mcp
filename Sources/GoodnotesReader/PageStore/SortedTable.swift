import Foundation

struct StoreRecord {
    enum Kind { case value, deletion }

    let key: [UInt8]
    let sequence: UInt64
    let kind: Kind
    let value: [UInt8]
}

struct SortedTable {
    private struct BlockHandle {
        let offset: Int
        let size: Int

        init(offset: Int, size: Int) {
            self.offset = offset
            self.size = size
        }

        init(_ reader: inout ByteReader) throws {
            offset = try reader.length()
            size = try reader.length()
        }
    }

    private static let magic: [UInt8] = [0xF7, 0xCF, 0xF4, 0x85, 0xB7, 0x41, 0xE2, 0x88]
    private static let supportedVersions: ClosedRange<UInt32> = 6...7
    private static let footerSize = 53
    private static let trailerSize = 5
    private static let checksumFieldsSize = 13

    private let data: Data
    private let index: BlockHandle
    private let indexKeysAreUserKeys: Bool
    private let indexValuesAreDeltas: Bool

    init(url: URL) throws {
        data = try Data(contentsOf: url, options: .alwaysMapped)
        guard data.count > Self.footerSize else { throw PageStoreError.corrupt("table size") }
        var footer = try ByteReader([UInt8](data.suffix(Self.footerSize)), from: Self.checksumFieldsSize)
        let metaSize = Int(try footer.integer(UInt32.self))
        var tail = try ByteReader(footer.bytes, from: Self.footerSize - 12)
        let version = try tail.integer(UInt32.self)
        guard Array(try tail.take(8)) == Self.magic, Self.supportedVersions.contains(version) else {
            throw PageStoreError.unsupported("table version \(version)")
        }

        let metaHandle = BlockHandle(offset: data.count - Self.footerSize - Self.trailerSize - metaSize, size: metaSize)
        var handles: [String: BlockHandle] = [:]
        for (key, value) in try Self.entries(in: Self.block(metaHandle, in: data)) {
            var reader = try ByteReader(value)
            handles[String(decoding: key, as: UTF8.self)] = try? BlockHandle(&reader)
        }
        guard let index = handles["rocksdb.index"], let propertiesHandle = handles["rocksdb.properties"] else {
            throw PageStoreError.unsupported("table without index")
        }
        guard handles["rocksdb.range_del"] == nil else { throw PageStoreError.unsupported("range deletions") }

        var properties: [String: [UInt8]] = [:]
        for (key, value) in try Self.entries(in: Self.block(propertiesHandle, in: data)) {
            properties[String(decoding: key, as: UTF8.self)] = value
        }
        guard properties["rocksdb.block.based.table.index.type"].map({ $0.allSatisfy { $0 == 0 } }) ?? true else {
            throw PageStoreError.unsupported("index type")
        }
        self.index = index
        indexKeysAreUserKeys = properties["rocksdb.index.key.is.user.key"]?.first == 1
        indexValuesAreDeltas = properties["rocksdb.index.value.is.delta.encoded"]?.first == 1
    }

    func records(withPrefix prefix: [UInt8]) throws -> [StoreRecord] {
        var records: [StoreRecord] = []
        for handle in try blocks(coveringPrefix: prefix) {
            for (key, value) in try Self.entries(in: Self.block(handle, in: data)) where key.starts(with: prefix) {
                records.append(try Self.record(internalKey: key, value: value))
            }
        }
        return records
    }

    static func userKey(_ internalKey: [UInt8]) -> [UInt8] {
        Array(internalKey.dropLast(8))
    }

    private static func record(internalKey: [UInt8], value: [UInt8]) throws -> StoreRecord {
        var reader = try ByteReader(internalKey, from: max(0, internalKey.count - 8))
        let tag = try reader.integer(UInt64.self)
        return StoreRecord(key: userKey(internalKey), sequence: tag >> 8, kind: try kind(UInt8(tag & 0xFF)), value: value)
    }

    static func kind(_ type: UInt8) throws -> StoreRecord.Kind {
        switch type {
        case 1: .value
        case 0, 7: .deletion
        default: throw PageStoreError.unsupported("record type \(type)")
        }
    }

    private func blocks(coveringPrefix prefix: [UInt8]) throws -> [BlockHandle] {
        let block = try Self.block(index, in: data)
        var reader = try ByteReader(block, to: try Self.entriesEnd(of: block))
        var key: [UInt8] = []
        var previous = BlockHandle(offset: 0, size: 0)
        var result: [BlockHandle] = []

        while !reader.isAtEnd {
            let shared = try reader.length(), unshared = try reader.length()
            if !indexValuesAreDeltas { _ = try reader.varint() }
            guard shared <= key.count else { throw PageStoreError.corrupt("index key") }
            key.replaceSubrange(shared..., with: try reader.take(unshared))

            if shared == 0 || !indexValuesAreDeltas {
                previous = try BlockHandle(&reader)
            } else {
                let encoded = try reader.varint()
                let delta = Int(bitPattern: UInt(encoded >> 1)) ^ -Int(encoded & 1)
                previous = BlockHandle(offset: previous.offset &+ previous.size &+ Self.trailerSize, size: previous.size &+ delta)
            }

            let lastKey = indexKeysAreUserKeys ? key : Self.userKey(key)
            guard !lastKey.lexicographicallyPrecedes(prefix) else { continue }
            result.append(previous)
            if !lastKey.starts(with: prefix) { break }
        }
        return result
    }

    private static func block(_ handle: BlockHandle, in data: Data) throws -> [UInt8] {
        let (bodyEnd, overflow) = handle.offset.addingReportingOverflow(handle.size)
        guard handle.offset >= 0, handle.size >= 0, !overflow, bodyEnd < data.count else {
            throw PageStoreError.corrupt("block position")
        }
        let body = [UInt8](data[data.startIndex + handle.offset..<data.startIndex + bodyEnd])
        switch data[data.startIndex + bodyEnd] {
        case 0:
            return body
        case 4:
            var reader = try ByteReader(body)
            let size = try reader.length()
            return try LZ4.decodeRaw(body[reader.offset...], size: size)
        case let type:
            throw PageStoreError.unsupported("block compression \(type)")
        }
    }

    private static func entriesEnd(of block: [UInt8]) throws -> Int {
        guard block.count >= 4 else { throw PageStoreError.corrupt("block") }
        var tail = try ByteReader(block, from: block.count - 4)
        let restartCount = Int(try tail.integer(UInt32.self))
        guard restartCount >> 31 == 0 else { throw PageStoreError.unsupported("hash index") }
        return block.count - 4 - 4 * restartCount
    }

    private static func entries(in block: [UInt8]) throws -> [(key: [UInt8], value: [UInt8])] {
        var reader = try ByteReader(block, to: try entriesEnd(of: block))
        var key: [UInt8] = []
        var entries: [(key: [UInt8], value: [UInt8])] = []
        while !reader.isAtEnd {
            let shared = try reader.length(), unshared = try reader.length(), valueLength = try reader.length()
            guard shared <= key.count else { throw PageStoreError.corrupt("block key") }
            key.replaceSubrange(shared..., with: try reader.take(unshared))
            entries.append((key, Array(try reader.take(valueLength))))
        }
        return entries
    }
}
