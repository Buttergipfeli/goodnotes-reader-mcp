import AppKit

struct TextBox {
    let text: NSAttributedString
    let origin: CGPoint
    let size: CGSize
    let sizesToFit: Bool
    let inset: CGPoint
    let scale: CGFloat
    let angle: CGFloat
    let background: CGColor
    let border: CGColor
    let borderWidth: CGFloat
    let cornerRadius: CGFloat
    let author: NSAttributedString?

    private static let defaultMaxWidth: CGFloat = 600
    private static let stickyNoteInset: CGFloat = 8
    private static let stickyNoteCornerRadius: CGFloat = 6
    private static let authorFontSize: CGFloat = 12
    private static let maxAuthorLength = 60

    init(_ message: ProtoMessage) throws {
        guard let body = try message.message(32), let encoded = try body.message(1)?.bytes(2) else {
            throw PageStoreError.corrupt("text box")
        }
        let insets = try body.message(10)
        try self.init(
            message,
            text: try RichText.decode(encoded, style: try body.message(5, 1)),
            inset: CGPoint(x: try insets?.float(1) ?? 0, y: try insets?.float(2) ?? 0),
            background: try message.message(30, 1, 1).color(),
            border: try message.message(31, 3, 1).color(),
            borderWidth: try message.message(31)?.float(1) ?? 0
        )
    }

    init(stickyNote message: ProtoMessage) throws {
        let style = try message.message(31, 5, 1)
        let text = try message.message(31, 1)?.bytes(2).map { try RichText.decode($0, style: style) }
        try self.init(
            message,
            text: text ?? NSAttributedString(),
            inset: CGPoint(x: Self.stickyNoteInset, y: Self.stickyNoteInset),
            background: try message.message(30).color(),
            cornerRadius: Self.stickyNoteCornerRadius,
            author: message.string(33).map { NSAttributedString(string: String($0.prefix(Self.maxAuthorLength)), attributes: [
                .font: RichText.font(named: nil, size: Self.authorFontSize),
                .foregroundColor: NSColor.black.withAlphaComponent(0.7),
            ]) }
        )
    }

    init(legacy message: ProtoMessage) throws {
        guard let source = message.bytes(6), source.count <= RichText.maxSourceSize, let frame = try message.message(3) ?? message.message(2) else {
            throw PageStoreError.corrupt("text box")
        }
        guard let text = NSAttributedString(rtf: Data(source), documentAttributes: nil) else {
            throw PageStoreError.unsupported("rich text")
        }
        self.text = text
        origin = try frame.message(1)?.point() ?? .zero
        size = try frame.message(2)?.size() ?? .zero
        angle = try frame.float(3) ?? 0
        sizesToFit = false
        inset = .zero
        scale = 1
        background = try message.message(7).color()
        border = .clear
        borderWidth = 0
        cornerRadius = 0
        author = nil
    }

    private init(
        _ message: ProtoMessage,
        text: NSAttributedString,
        inset: CGPoint,
        background: CGColor,
        border: CGColor = .clear,
        borderWidth: CGFloat = 0,
        cornerRadius: CGFloat = 0,
        author: NSAttributedString? = nil
    ) throws {
        let placement = try message.message(20)
        let fixedSize = try message.message(21, 2)?.size()
        self.text = text
        origin = try placement?.message(1)?.point() ?? .zero
        angle = try placement?.float(2) ?? 0
        scale = try placement?.float(3) ?? 1
        size = try fixedSize ?? CGSize(width: message.message(21, 3)?.float(2) ?? Self.defaultMaxWidth, height: 0)
        sizesToFit = fixedSize == nil
        self.inset = inset
        self.background = background
        self.border = border
        self.borderWidth = borderWidth
        self.cornerRadius = cornerRadius
        self.author = author
    }

    func draw(in context: CGContext) {
        context.translateBy(x: origin.x, y: origin.y)
        context.rotate(by: angle)
        context.scaleBy(x: scale, y: scale)

        let storage = NSTextStorage(attributedString: text)
        let layout = NSLayoutManager()
        let container = NSTextContainer(size: CGSize(width: max(1, size.width - 2 * inset.x), height: .greatestFiniteMagnitude))
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        storage.addLayoutManager(layout)
        if sizesToFit { container.size.width = max(1, Self.naturalWidth(of: layout, in: container)) }
        let glyphs = layout.glyphRange(for: container)
        let content = layout.usedRect(for: container)
        let frame = CGRect(
            x: 0,
            y: 0,
            width: container.size.width + 2 * inset.x,
            height: max(size.height, content.height + 2 * inset.y)
        )
        drawBox(frame, in: context)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        layout.drawBackground(forGlyphRange: glyphs, at: inset)
        layout.drawGlyphs(forGlyphRange: glyphs, at: inset)
        author?.draw(at: CGPoint(x: inset.x, y: frame.height - inset.y - Self.authorFontSize * 1.2))
        NSGraphicsContext.restoreGraphicsState()
    }

    private func drawBox(_ frame: CGRect, in context: CGContext) {
        let radius = min(cornerRadius, frame.width / 2, frame.height / 2)
        let path = CGPath(roundedRect: frame, cornerWidth: radius, cornerHeight: radius, transform: nil)
        context.addPath(path)
        context.setFillColor(background)
        context.fillPath()
        guard borderWidth > 0 else { return }
        context.addPath(path)
        context.setStrokeColor(border)
        context.setLineWidth(borderWidth)
        context.strokePath()
    }

    private static func naturalWidth(of layout: NSLayoutManager, in container: NSTextContainer) -> CGFloat {
        var width: CGFloat = 0
        layout.enumerateLineFragments(forGlyphRange: layout.glyphRange(for: container)) { _, used, _, _, _ in
            width = max(width, used.width)
        }
        return width.rounded(.up)
    }
}

enum RichText {
    static let bytesPerCharacter = 100
    static let maxSourceSize = 1 << 20
    private static let maxSpans = 10_000
    private static let unset: CGFloat = -404
    private static let boldWeight = -30
    private static let defaultFontSize: CGFloat = 24
    private static let fontSizes: ClosedRange<CGFloat> = 1...1000
    private static let listIndent: CGFloat = 28

    private enum ListStyle {
        case none, bullet, number
    }

    static func decode(_ encoded: [UInt8], style: ProtoMessage?) throws -> NSAttributedString {
        let text = NSMutableAttributedString()
        var startsParagraph = true
        var number = 0
        guard try LZ4.frameSize(encoded) <= maxSourceSize else { throw PageStoreError.corrupt("text size") }
        let spans = try ProtoMessage(try LZ4.decodeFrame(encoded)).messages(1)
        guard spans.count <= maxSpans else { throw PageStoreError.corrupt("text size") }
        for span in spans {
            guard let string = span.string(1), !string.isEmpty else { continue }
            let paragraph = try span.message(3)
            let list = try listStyle(of: paragraph)
            var attributes = try attributes(of: try span.message(2), style: style)
            attributes[.paragraphStyle] = paragraphStyle(paragraph, list: list)

            for line in string.split(separator: "\n", omittingEmptySubsequences: false).enumerated() {
                if line.offset > 0 {
                    text.append(NSAttributedString(string: "\n", attributes: attributes))
                    startsParagraph = true
                }
                guard !line.element.isEmpty else { continue }
                if startsParagraph {
                    number = list == .number ? number + 1 : 0
                    text.append(NSAttributedString(string: marker(list, number: number), attributes: attributes.filter {
                        ![.underlineStyle, .strikethroughStyle, .backgroundColor].contains($0.key)
                    }))
                    startsParagraph = false
                }
                text.append(NSAttributedString(string: String(line.element), attributes: attributes))
            }
        }
        return text
    }

    static func font(named name: String?, size: CGFloat) -> NSFont {
        let size = min(max(size, fontSizes.lowerBound), fontSizes.upperBound)
        return name.flatMap { NSFont(name: $0, size: size) } ?? NSFont(name: "Helvetica Neue", size: size) ?? .systemFont(ofSize: size)
    }

    private static func marker(_ list: ListStyle, number: Int) -> String {
        switch list {
        case .none: ""
        case .bullet: "\t•\t"
        case .number: "\(number).\t"
        }
    }

    private static func listStyle(of paragraph: ProtoMessage?) throws -> ListStyle {
        guard let list = try paragraph?.message(3) else { return .none }
        switch list.int(1) ?? 0 {
        case 0: return .bullet
        case 1...: return .number
        default: return .none
        }
    }

    private static func paragraphStyle(_ paragraph: ProtoMessage?, list: ListStyle) -> NSParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.alignment = [1: .left, 2: .center, 3: .right, 4: .justified][paragraph?.int(4) ?? 0] ?? .natural
        guard list != .none else { return style }
        style.headIndent = listIndent
        let bullet = NSTextTab(textAlignment: .center, location: listIndent / 2)
        style.tabStops = (list == .bullet ? [bullet] : []) + [NSTextTab(textAlignment: .left, location: listIndent)]
        return style
    }

    private static func attributes(of run: ProtoMessage?, style: ProtoMessage?) throws -> [NSAttributedString.Key: Any] {
        let size = try [run?.float(40), style?.float(40)].compactMap { $0 }.first { $0 != unset } ?? defaultFontSize
        var font = font(named: run?.string(30) ?? style?.string(30), size: size)
        if run?.int(60) == boldWeight { font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask) }
        if run?.int(50) == 1 { font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask) }

        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        let color = try run?.message(3) ?? style?.message(3)
        attributes[.foregroundColor] = try color.map { NSColor(cgColor: try Optional($0).color()) } ?? .black
        if run?.int(1) == 1 { attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if run?.int(2) == 1 || run?.bytes(4) != nil { attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if let highlight = try run?.message(5) { attributes[.backgroundColor] = NSColor(cgColor: try Optional(highlight).color()) }
        return attributes
    }
}
