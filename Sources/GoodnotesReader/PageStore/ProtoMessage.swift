import CoreGraphics
import Foundation

struct ProtoMessage {
    enum Value {
        case varint(UInt64)
        case fixed32(UInt32)
        case fixed64(UInt64)
        case bytes([UInt8])
    }

    let fields: [(number: Int, value: Value)]

    init(_ bytes: [UInt8]) throws {
        var reader = try ByteReader(bytes)
        var fields: [(number: Int, value: Value)] = []
        while !reader.isAtEnd {
            let tag = try reader.varint()
            guard let number = Int(exactly: tag >> 3), number > 0 else { throw PageStoreError.corrupt("field number") }
            switch tag & 7 {
            case 0: fields.append((number, .varint(try reader.varint())))
            case 1: fields.append((number, .fixed64(try reader.integer(UInt64.self))))
            case 2: fields.append((number, .bytes(Array(try reader.lengthPrefixed()))))
            case 5: fields.append((number, .fixed32(try reader.integer(UInt32.self))))
            case let type: throw PageStoreError.corrupt("wire type \(type)")
            }
        }
        self.fields = fields
    }

    func bytes(_ number: Int) -> [UInt8]? {
        guard case .bytes(let bytes)? = last(number) else { return nil }
        return bytes
    }

    func string(_ number: Int) -> String? {
        bytes(number).map { String(decoding: $0, as: UTF8.self) }
    }

    func int(_ number: Int) -> Int? {
        guard case .varint(let value)? = last(number) else { return nil }
        return Int(truncatingIfNeeded: value)
    }

    func float(_ number: Int) throws -> CGFloat? {
        guard case .fixed32(let bits)? = last(number) else { return nil }
        return try Self.coordinate(Float(bitPattern: bits))
    }

    func message(_ path: Int...) throws -> ProtoMessage? {
        var current: ProtoMessage? = self
        for number in path {
            guard let bytes = current?.bytes(number) else { return nil }
            current = try ProtoMessage(bytes)
        }
        return current
    }

    func messages(_ number: Int) throws -> [ProtoMessage] {
        try fields.compactMap { field in
            guard field.number == number, case .bytes(let bytes) = field.value else { return nil }
            return try ProtoMessage(bytes)
        }
    }

    static func coordinate(_ value: Float) throws -> CGFloat {
        guard value.magnitude <= 1_000_000 else { throw PageStoreError.corrupt("coordinate") }
        return CGFloat(value)
    }

    private func last(_ number: Int) -> Value? {
        fields.last { $0.number == number }?.value
    }
}
