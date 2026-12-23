import CoreGraphics
import Foundation

struct StrokeGeometry {
    let outline: CGPath
    let line: CGPath
    let width: CGFloat
    let dash: [CGFloat]
    let opacity: CGFloat
    let decodedSize: Int

    private static let outlineLayout = "A(v)A(u)A(u)A(v)A(v)A(u)A(u)A(u)A(u)A(v)"
    private static let lineLayout = "A(v)A(S(uu))A(S(uuuu))"
    private static let pencilLayout = "A(v)A(S(uuuuu))A(S(uuuuuuuuuuu))A(S(uu))A(v)A(S(uu))A(S(uuuu))A(u)"
    private static let pencilWidthFactor: CGFloat = 1.3
    private static let pencilOpacity: ClosedRange<CGFloat> = 0.15...1

    init(_ compressed: [UInt8], shape: CGPath?) throws {
        let decoded = try LZ4.decodeFrame(compressed)
        decodedSize = decoded.count
        var archive = try Archive(decoded)
        let layout = archive.layout
        let penWidth = layout.hasPrefix("vu") ? try archive.float() : 0
        width = layout == "vu" + Self.pencilLayout ? penWidth * Self.pencilWidthFactor : penWidth
        switch layout {
        case "v" + Self.outlineLayout, "vu" + Self.outlineLayout:
            line = try Self.centerline(&archive, isMixed: layout.hasPrefix("vu"))
            outline = try Self.outline(&archive)
            (dash, opacity) = ([], 1)
        case "vu" + Self.lineLayout, "vu" + Self.lineLayout + "vA(f)":
            let path = try Self.line(&archive)
            guard let line = path.isEmpty ? shape : path else { throw PageStoreError.unsupported("stroke without geometry") }
            self.line = line
            outline = CGMutablePath()
            dash = layout.hasSuffix("vA(f)") ? try archive.dashes() : []
            opacity = 1
        case "vu" + Self.pencilLayout:
            let (path, force) = try Self.pencil(&archive)
            line = path
            outline = CGMutablePath()
            (dash, opacity) = ([], min(max(force / 3, Self.pencilOpacity.lowerBound), Self.pencilOpacity.upperBound))
        default:
            throw PageStoreError.unsupported("stroke layout \(layout.count <= 80 && layout.allSatisfy("vuASfi()".contains) ? layout : "unreadable")")
        }
    }

    private static func centerline(_ archive: inout Archive, isMixed: Bool) throws -> CGPath {
        let commands = try archive.shorts()
        var moves = Cursor(try archive.floats())
        var curves = Cursor(try archive.floats())
        let path = CGMutablePath()
        guard isMixed else { return path }
        for command in commands {
            switch command {
            case 0:
                path.move(to: try moves.point())
            case 1:
                try requireCurrentPoint(path)
                let control = try curves.point()
                path.addQuadCurve(to: try curves.point(), control: control)
            case 2: try moves.skip(3)
            case 3: try curves.skip(6)
            case 6: try moves.skip(4)
            case 7: try curves.skip(9)
            default: throw PageStoreError.unsupported("centerline command \(command)")
            }
        }
        return path
    }

    private static func outline(_ archive: inout Archive) throws -> CGPath {
        let commandCounts = try archive.shorts()
        let commandValues = try archive.shorts()
        let numbering = commandValues.first ?? 0
        var commands = Cursor(commandValues)
        var moves = Cursor(try archive.floats())
        var lines = Cursor(try archive.floats())
        var curves = Cursor(try archive.floats())
        var arcs = Cursor(try archive.floats())
        var directions = Cursor(try archive.shorts())

        let path = CGMutablePath()
        for count in commandCounts {
            for _ in 0..<count {
                switch try commands.pop() &- numbering {
                case 0:
                    path.move(to: try moves.point())
                case 1:
                    try requireCurrentPoint(path)
                    path.addLine(to: try lines.point())
                case 2:
                    try requireCurrentPoint(path)
                    let first = try curves.point(), second = try curves.point()
                    path.addCurve(to: try curves.point(), control1: first, control2: second)
                case 3:
                    let center = try arcs.point(), radius = try arcs.next()
                    try path.addArc(center, CGSize(width: radius, height: radius), from: arcs.next(), to: arcs.next(), clockwise: directions.pop() != 0)
                case 6:
                    let center = try arcs.point(), radii = CGSize(width: try arcs.next(), height: try arcs.next())
                    let start = try arcs.next(), end = try arcs.next(), rotation = try arcs.next()
                    try path.addArc(center, radii, from: start, to: end, rotation: rotation, clockwise: directions.pop() != 0)
                case let command:
                    throw PageStoreError.unsupported("outline command \(command)")
                }
            }
            if !path.isEmpty { path.closeSubpath() }
        }
        return path
    }

    private static func line(_ archive: inout Archive) throws -> CGPath {
        let commands = try archive.shorts()
        var moves = Cursor(try archive.floats(perElement: 2))
        var curves = Cursor(try archive.floats(perElement: 4))
        let path = CGMutablePath()
        for command in commands {
            switch command {
            case 0:
                path.move(to: try moves.point())
            case 1:
                try requireCurrentPoint(path)
                let control = try curves.point()
                path.addQuadCurve(to: try curves.point(), control: control)
            default:
                throw PageStoreError.unsupported("line command \(command)")
            }
        }
        return path
    }

    private static func pencil(_ archive: inout Archive) throws -> (path: CGPath, force: CGFloat) {
        let commands = try archive.shorts()
        var moves = Cursor(try archive.floats(perElement: 5))
        var curves = Cursor(try archive.floats(perElement: 11))
        let path = CGMutablePath()
        var forces: [CGFloat] = []
        for command in commands {
            switch command {
            case 0:
                path.move(to: try moves.point())
                forces.append(try moves.next())
                try moves.skip(2)
            case 1:
                try requireCurrentPoint(path)
                try curves.skip(1)
                let control = try curves.point()
                try curves.skip(3)
                path.addQuadCurve(to: try curves.point(), control: control)
                forces.append(try curves.next())
                try curves.skip(2)
            default:
                throw PageStoreError.unsupported("pencil command \(command)")
            }
        }
        return (path, forces.isEmpty ? 0 : forces.reduce(0, +) / CGFloat(forces.count))
    }

    private static func requireCurrentPoint(_ path: CGPath) throws {
        guard !path.isEmpty else { throw PageStoreError.corrupt("path start") }
    }
}

private extension CGMutablePath {
    func addArc(_ center: CGPoint, _ radii: CGSize, from start: CGFloat, to end: CGFloat, rotation: CGFloat = 0, clockwise: Bool) throws {
        guard radii.width >= 0, radii.height >= 0, abs(end - start) <= 2.01 * .pi, max(abs(start), abs(end)) <= 8 * .pi else {
            throw PageStoreError.corrupt("arc")
        }
        guard radii.width > 0, radii.height > 0 else {
            if isEmpty { move(to: center) } else { addLine(to: center) }
            return
        }
        addArc(
            center: .zero,
            radius: 1,
            startAngle: start,
            endAngle: end,
            clockwise: clockwise,
            transform: CGAffineTransform(translationX: center.x, y: center.y).rotated(by: rotation).scaledBy(x: radii.width, y: radii.height)
        )
    }
}

private struct Cursor<Element> {
    private let elements: [Element]
    private var position = 0

    init(_ elements: [Element]) {
        self.elements = elements
    }

    mutating func pop() throws -> Element {
        guard position < elements.count else { throw PageStoreError.corrupt("path data") }
        defer { position += 1 }
        return elements[position]
    }

    mutating func skip(_ count: Int) throws {
        for _ in 0..<count { _ = try pop() }
    }
}

private extension Cursor where Element == Float {
    mutating func next() throws -> CGFloat {
        try ProtoMessage.coordinate(try pop())
    }

    mutating func point() throws -> CGPoint {
        CGPoint(x: try next(), y: try next())
    }
}

private struct Archive {
    let layout: String
    private var reader: ByteReader

    init(_ bytes: [UInt8]) throws {
        reader = try ByteReader(bytes)
        guard Array(try reader.take(4)) == Array("tpl".utf8) + [0] else { throw PageStoreError.unsupported("stroke archive") }
        _ = try reader.integer(UInt32.self)
        var layout: [UInt8] = []
        while case let byte = try reader.byte(), byte != 0 { layout.append(byte) }
        self.layout = String(decoding: layout, as: UTF8.self)
        _ = try reader.integer(UInt16.self)
    }

    mutating func short() throws -> UInt16 {
        try reader.integer(UInt16.self)
    }

    mutating func float() throws -> CGFloat {
        try ProtoMessage.coordinate(Float(bitPattern: try reader.integer(UInt32.self)))
    }

    mutating func shorts() throws -> [UInt16] {
        try (0..<count(elementSize: 2)).map { _ in try short() }
    }

    mutating func floats(perElement: Int = 1) throws -> [Float] {
        try (0..<count(elementSize: 4 * perElement) * perElement).map { _ in Float(bitPattern: try reader.integer(UInt32.self)) }
    }

    mutating func dashes() throws -> [CGFloat] {
        _ = try reader.integer(UInt16.self)
        return try (0..<count(elementSize: 8)).map { _ in
            let bits = try reader.integer(UInt64.self)
            return try ProtoMessage.coordinate(bits >> 32 == 0 ? Float(bitPattern: UInt32(bits)) : Float(Double(bitPattern: bits)))
        }
    }

    private mutating func count(elementSize: Int) throws -> Int {
        let count = Int(try reader.integer(UInt32.self))
        guard count <= (reader.end - reader.offset) / elementSize else { throw PageStoreError.corrupt("array length") }
        return count
    }
}
