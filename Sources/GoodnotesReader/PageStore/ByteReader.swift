import Compression
import Foundation

enum PageStoreError: LocalizedError {
    case corrupt(String)
    case unsupported(String)

    var errorDescription: String? {
        switch self {
        case .corrupt(let detail): "Unreadable Goodnotes page data (\(detail))"
        case .unsupported(let detail): "Unknown Goodnotes page format (\(detail))"
        }
    }
}

struct ByteReader {
    let bytes: [UInt8]
    private(set) var offset: Int
    let end: Int

    init(_ bytes: [UInt8], from offset: Int = 0, to end: Int? = nil) throws {
        let end = end ?? bytes.count
        guard 0 <= offset, offset <= end, end <= bytes.count else { throw PageStoreError.corrupt("range") }
        self.bytes = bytes
        self.offset = offset
        self.end = end
    }

    var isAtEnd: Bool { offset >= end }

    mutating func byte() throws -> UInt8 {
        guard offset < end else { throw PageStoreError.corrupt("unexpected end") }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
        guard count >= 0, count <= end - offset else { throw PageStoreError.corrupt("unexpected end") }
        defer { offset += count }
        return bytes[offset..<offset + count]
    }

    mutating func varint() throws -> UInt64 {
        var result: UInt64 = 0
        for shift in stride(from: UInt64(0), to: 64, by: 7) {
            let next = try byte()
            result |= UInt64(next & 0x7F) << shift
            if next < 0x80 { return result }
        }
        throw PageStoreError.corrupt("varint")
    }

    mutating func length() throws -> Int {
        guard let value = Int(exactly: try varint()) else { throw PageStoreError.corrupt("length") }
        return value
    }

    mutating func lengthPrefixed() throws -> ArraySlice<UInt8> {
        try take(try length())
    }

    mutating func integer<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        try take(MemoryLayout<T>.size).reversed().reduce(0) { $0 << 8 | T($1) }
    }
}

enum LZ4 {
    static let maxBlockSize = 64 << 20
    static let maxFrameSize = 4 << 20

    static func decodeRaw(_ source: ArraySlice<UInt8>, size: Int) throws -> [UInt8] {
        guard size <= maxBlockSize else { throw PageStoreError.corrupt("block size") }
        return try decode(source, size: size, algorithm: COMPRESSION_LZ4_RAW)
    }

    static func decodeFrame(_ source: [UInt8]) throws -> [UInt8] {
        try decode(source[...], size: try frameSize(source), algorithm: COMPRESSION_LZ4)
    }

    static func frameSize(_ source: [UInt8]) throws -> Int {
        var reader = try ByteReader(source)
        var size = 0
        while true {
            switch Array(try reader.take(4)) {
            case Array("bv41".utf8):
                size += Int(try reader.integer(UInt32.self))
                _ = try reader.take(Int(try reader.integer(UInt32.self)))
            case Array("bv4-".utf8):
                let count = Int(try reader.integer(UInt32.self))
                size += count
                _ = try reader.take(count)
            case Array("bv4$".utf8):
                guard size <= maxFrameSize else { throw PageStoreError.corrupt("element size") }
                return size
            default:
                throw PageStoreError.unsupported("compression")
            }
        }
    }

    private static func decode(_ source: ArraySlice<UInt8>, size: Int, algorithm: compression_algorithm) throws -> [UInt8] {
        guard size > 0 else { return [] }
        let decoded = [UInt8](unsafeUninitializedCapacity: size) { buffer, count in
            count = source.withUnsafeBufferPointer {
                guard let input = $0.baseAddress, let output = buffer.baseAddress else { return 0 }
                return compression_decode_buffer(output, size, input, $0.count, nil, algorithm)
            }
        }
        guard decoded.count == size else { throw PageStoreError.corrupt("compressed block") }
        return decoded
    }
}
