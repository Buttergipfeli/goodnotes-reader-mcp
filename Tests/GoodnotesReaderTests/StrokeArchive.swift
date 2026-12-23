import Compression

enum StrokeArchive {
    static let outline = "A(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)"
    static let line = "vuA(v)A(S(uu))A(S(uuuu))"

    static func make(_ layout: String, _ parts: [[UInt8]]) -> [UInt8] {
        let body = Array("tpl".utf8) + [0] + Bytes.integer(UInt32(0)) + Array(layout.utf8) + [0] + Bytes.integer(UInt16(2)) + parts.joined()
        return StoreWriter.compress(body, COMPRESSION_LZ4)
    }

    static func shorts(_ values: [UInt16]) -> [UInt8] {
        Bytes.integer(UInt32(values.count)) + values.flatMap(Bytes.integer)
    }

    static func floats(_ values: [Float], perElement: Int = 1) -> [UInt8] {
        Bytes.integer(UInt32(values.count / perElement)) + values.flatMap { Bytes.integer($0.bitPattern) }
    }

    static func square(numbering: UInt16) -> [[UInt8]] {
        [shorts([5]), shorts([0, 1, 1, 2, 3].map { $0 + numbering }), floats([0, 0]), floats([10, 0, 10, 10]), floats([8, 10, 4, 10, 0, 10]),
         floats([0, 5, 5, .pi / 2, .pi * 1.5]), shorts([0])]
    }
}
