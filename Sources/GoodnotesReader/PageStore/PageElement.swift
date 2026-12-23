import CoreGraphics
import Foundation

struct PageElement {
    enum Content {
        case stroke(StrokeGeometry, color: CGColor, isHighlighter: Bool)
        case fill(CGPath, color: CGColor)
        case eraser(StrokeGeometry)
        case image(attachmentId: String, frame: RotatedFrame)
        case text(TextBox)
    }

    struct Order: Comparable {
        let counter: Int
        let actor: Int
        let position: Int

        init(_ clock: ProtoMessage?) {
            counter = clock?.int(1) ?? 0
            actor = clock?.int(2) ?? 0
            position = clock?.int(3) ?? 0
        }

        static func < (left: Order, right: Order) -> Bool {
            (left.counter, left.actor, left.position) < (right.counter, right.actor, right.position)
        }
    }

    struct RotatedFrame {
        let center: CGPoint
        let size: CGSize
        let angle: CGFloat

        init(_ message: ProtoMessage) throws {
            center = try message.message(1)?.point() ?? .zero
            size = try message.message(2)?.size() ?? .zero
            angle = try message.float(3) ?? 0
        }

        var bounds: CGRect {
            CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
        }

        var transform: CGAffineTransform {
            CGAffineTransform(translationX: center.x, y: center.y).rotated(by: angle)
        }
    }

    let order: Order
    let content: Content
    let offset: CGPoint

    var decodedSize: Int {
        switch content {
        case .stroke(let geometry, _, _), .eraser(let geometry): geometry.decodedSize
        case .text(let box): box.text.length * RichText.bytesPerCharacter
        case .fill, .image: 0
        }
    }

    var attachmentId: String? {
        if case .image(let attachmentId, _) = content { attachmentId } else { nil }
    }

    var isEraser: Bool {
        if case .eraser = content { true } else { false }
    }

    var isInk: Bool {
        switch content {
        case .stroke, .fill, .eraser: true
        case .image, .text: false
        }
    }

    init?(_ bytes: [UInt8]) throws {
        guard let (kind, value) = try ProtoMessage(bytes).fields.first, case .bytes(let body) = value else {
            throw PageStoreError.corrupt("element")
        }
        let message = try ProtoMessage(body)
        switch kind {
        case 1:
            guard let attachmentId = message.string(4), let frame = try message.message(3) else { throw PageStoreError.corrupt("image") }
            content = .image(attachmentId: attachmentId, frame: try RotatedFrame(frame))
            order = Order(try message.message(5, 1))
            offset = .zero
        case 3:
            guard let frame = try message.message(3) else { throw PageStoreError.corrupt("ellipse") }
            content = .fill(try Self.ellipse(frame), color: try message.message(4).color())
            order = Order(try message.message(5, 1))
            offset = .zero
        case 4:
            content = .fill(try Self.path(message.messages(4)), color: try message.message(6).color())
            order = Order(try message.message(3, 1))
            offset = try message.message(5)?.point() ?? .zero
        case 7:
            guard let geometry = message.bytes(2) else { throw PageStoreError.corrupt("stroke") }
            content = .stroke(try StrokeGeometry(geometry, shape: message.message(9).flatMap(Self.shape)), color: try message.message(4).color(), isHighlighter: message.int(5) == 1)
            order = Order(try message.message(7, 1))
            offset = try message.message(6)?.point() ?? .zero
        case 8:
            content = .text(try TextBox(legacy: message))
            order = Order(try message.message(5, 1))
            offset = .zero
        case 9:
            guard let description = try message.message(4) else { return nil }
            guard let shape = try Self.shape(description) else { throw PageStoreError.unsupported("shape") }
            content = .fill(shape, color: try message.message(7).color())
            order = Order(try message.message(3, 1))
            offset = try message.message(6)?.point() ?? .zero
        case 10:
            guard let geometry = message.bytes(2) else { throw PageStoreError.corrupt("eraser") }
            let eraser = try StrokeGeometry(geometry, shape: nil)
            guard !eraser.outline.isEmpty else { throw PageStoreError.unsupported("eraser without outline") }
            content = .eraser(eraser)
            order = Order(try message.message(3, 1))
            offset = .zero
        case 20:
            content = .text(try TextBox(stickyNote: message))
            order = Order(try message.message(7, 1))
            offset = .zero
        case 21:
            content = .text(try TextBox(message))
            order = Order(try message.message(7, 1))
            offset = .zero
        default:
            throw PageStoreError.unsupported("element type \(kind)")
        }
    }

    private static func shape(_ message: ProtoMessage) throws -> CGPath? {
        if let corners = try message.message(1)?.messages(1).map({ try $0.point() }), let first = corners.first {
            let path = CGMutablePath()
            path.addLines(between: corners)
            if corners.count > 2, corners.last == first { path.closeSubpath() }
            return path
        }
        if let curve = try message.message(2), let start = try curve.message(1), let control = try curve.message(2), let end = try curve.message(3) {
            let path = CGMutablePath()
            path.move(to: try start.point())
            path.addQuadCurve(to: try end.point(), control: try control.point())
            return path
        }
        if let rectangle = try message.message(3) {
            let frame = try RotatedFrame(rectangle)
            var transform = frame.transform
            return CGPath(rect: frame.bounds, transform: &transform)
        }
        return try message.message(4).map(ellipse)
    }

    private static func ellipse(_ message: ProtoMessage) throws -> CGPath {
        let frame = try RotatedFrame(message)
        var transform = frame.transform
        let radii = frame.size
        return CGPath(
            ellipseIn: CGRect(x: -radii.width, y: -radii.height, width: 2 * radii.width, height: 2 * radii.height),
            transform: &transform
        )
    }

    private static func path(_ segments: [ProtoMessage]) throws -> CGPath {
        let path = CGMutablePath()
        for segment in segments {
            if let start = try segment.message(1, 1) {
                path.move(to: try start.point())
            } else if let curve = try segment.message(2), let control = try curve.message(1), let end = try curve.message(2), !path.isEmpty {
                path.addQuadCurve(to: try end.point(), control: try control.point())
            } else {
                throw PageStoreError.unsupported("path segment \(segment.fields.first?.number ?? 0)")
            }
        }
        return path
    }
}

extension ProtoMessage {
    func point() throws -> CGPoint {
        CGPoint(x: try float(1) ?? 0, y: try float(2) ?? 0)
    }

    func size() throws -> CGSize {
        CGSize(width: try float(1) ?? 0, height: try float(2) ?? 0)
    }
}

extension ProtoMessage? {
    func color() throws -> CGColor {
        CGColor(
            srgbRed: try self?.float(1) ?? 0,
            green: try self?.float(2) ?? 0,
            blue: try self?.float(3) ?? 0,
            alpha: try self?.float(4) ?? 0
        )
    }
}
