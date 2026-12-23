import AppKit
import Compression
import Testing
@testable import GoodnotesReader

struct PageElementTests {
    @Test func buildsOutlinesInBothCommandNumberings() throws {
        let plain = try StrokeGeometry(StrokeArchive.make("v" + StrokeArchive.outline, [StrokeArchive.shorts([0]), StrokeArchive.floats([]), StrokeArchive.floats([])] + StrokeArchive.square(numbering: 0)), shape: nil)
        let shifted = try StrokeGeometry(StrokeArchive.make("vu" + StrokeArchive.outline, [Bytes.integer(Float(-1).bitPattern), StrokeArchive.shorts([2, 3]), StrokeArchive.floats([1, 1, 1]), StrokeArchive.floats([1, 1, 1, 2, 2, 1])] + StrokeArchive.square(numbering: 2)), shape: nil)

        #expect(plain.outline.boundingBoxOfPath.insetBy(dx: -0.01, dy: -0.01).contains(CGRect(x: -5, y: 0, width: 15, height: 10)))
        #expect(plain.outline == shifted.outline)
        #expect(plain.outline.contains(CGPoint(x: 5, y: 5)))
        #expect(shifted.line.isEmpty)
    }

    @Test func keepsUntouchedPartsOfErasedShapesAsLines() throws {
        let geometry = try StrokeGeometry(StrokeArchive.make("vu" + StrokeArchive.outline, [
            Bytes.integer(Float(4).bitPattern), StrokeArchive.shorts([0, 1, 2, 3, 0, 1]), StrokeArchive.floats([0, 0, 9, 9, 9, 50, 0]), StrokeArchive.floats([5, 0, 10, 0, 9, 9, 9, 9, 9, 9, 55, 0, 60, 0]),
        ] + StrokeArchive.square(numbering: 2)), shape: nil)

        #expect(geometry.line.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 60, height: 0))
        #expect(geometry.width == 4)
        #expect(!geometry.outline.isEmpty)
    }

    @Test func readsDashedLinesAndFallsBackToTheRecognizedShape() throws {
        let dashes = Bytes.integer(UInt16(1)) + Bytes.integer(UInt32(2)) + Bytes.integer(UInt64(Float(3).bitPattern)) + Bytes.integer(Double(4.5).bitPattern)
        let empty = StrokeArchive.make(StrokeArchive.line + "vA(f)", [Bytes.integer(Float(2).bitPattern), StrokeArchive.shorts([]), StrokeArchive.floats([]), StrokeArchive.floats([]), dashes])
        let shape = CGPath(rect: CGRect(x: 1, y: 2, width: 3, height: 4), transform: nil)

        let geometry = try StrokeGeometry(empty, shape: shape)
        #expect(geometry.line == shape && geometry.dash == [3, 4.5] && geometry.width == 2)
        #expect(throws: PageStoreError.self) { try StrokeGeometry(empty, shape: nil) }
    }

    @Test func drawsPencilStrokesTranslucent() throws {
        let geometry = try StrokeGeometry(StrokeArchive.make("vuA(v)A(S(uuuuu))A(S(uuuuuuuuuuu))A(S(uu))A(v)A(S(uu))A(S(uuuu))A(u)", [
            Bytes.integer(Float(10).bitPattern), StrokeArchive.shorts([0, 1]), StrokeArchive.floats([0, 0, 0.6, 1, 0], perElement: 5),
            StrokeArchive.floats([.nan, 5, 5, 0.6, 1, 0, 10, 0, 0.6, 1, 0], perElement: 11),
        ]), shape: nil)

        #expect(geometry.line.currentPoint == CGPoint(x: 10, y: 0))
        #expect(geometry.width > 10 && geometry.opacity < 0.5)
    }

    @Test func neverRepeatsForeignTextInErrorMessages() {
        let error = #expect(throws: PageStoreError.self) { try StrokeGeometry(StrokeArchive.make("Text from a foreign file", []), shape: nil) }

        #expect(error?.localizedDescription.contains("foreign") == false)
    }

    @Test func ordersByClockThenActorThenPosition() throws {
        let order = { (counter: Int, actor: Int, position: Int) in
            PageElement.Order(try ProtoMessage(Bytes.field(1, counter) + Bytes.field(2, actor) + Bytes.field(3, position)))
        }

        #expect(try order(-2, 9, 0) < order(1, 5, 0))
        #expect(try order(1, 5, 0) < order(1, 5, 1))
        #expect(try order(1, 5, 7) < order(1, 6, 0))
        #expect(try PageElement.Order(nil) < order(1, 0, 0))
    }

    @Test func fillsEveryKindOfShape() throws {
        let point = { (x: Float, y: Float) in Bytes.field(1, x) + Bytes.field(2, y) }
        let shapes: [(kind: UInt64, body: [UInt8])] = [
            (1, Bytes.field(1, point(0, 0)) + Bytes.field(1, point(10, 0)) + Bytes.field(1, point(10, 10))),
            (3, Bytes.field(1, point(5, 5)) + Bytes.field(2, point(10, 10))),
            (4, Bytes.field(1, point(5, 5)) + Bytes.field(2, point(5, 5))),
        ]
        for (kind, body) in shapes {
            let element = try #require(try PageElement(Bytes.field(9, Bytes.field(4, Bytes.field(kind, body)) + Bytes.field(7, Bytes.field(4, Float(0.1))))))
            guard case .fill(let path, let color) = element.content else {
                Issue.record("expected a fill")
                continue
            }
            #expect(path.boundingBoxOfPath == CGRect(x: 0, y: 0, width: 10, height: 10))
            #expect(abs(color.alpha - 0.1) < 0.001)
        }
    }
}

struct RichTextTests {
    private func decode(_ spans: [(text: String, run: [UInt8], paragraph: [UInt8])]) throws -> NSAttributedString {
        let body = spans.flatMap { Bytes.field(1, Bytes.field(1, $0.text) + Bytes.field(2, $0.run) + Bytes.field(3, $0.paragraph)) }
        return try RichText.decode(StoreWriter.compress(body, COMPRESSION_LZ4), style: nil)
    }

    private func attributes(_ run: [UInt8], paragraph: [UInt8] = []) throws -> [NSAttributedString.Key: Any] {
        try decode([("x", run, paragraph)]).attributes(at: 0, effectiveRange: nil)
    }

    @Test func numbersListsAndRestartsAfterPlainText() throws {
        let number = Bytes.field(3, Bytes.field(1, 1)), bullet = Bytes.field(3, [UInt8]()), plain = Bytes.field(3, Bytes.field(1, -1))

        let text = try decode([("one\n", [], number), ("two", [], number), (" more\n", [], number), ("plain\n", [], plain), ("again\n", [], number), ("dot", [], bullet)])
        #expect(text.string == "1.\tone\n2.\ttwo more\nplain\n1.\tagain\n\t•\tdot")
    }

    @Test func appliesFontColorAndDecorations() throws {
        let red = Bytes.field(1, Float(1)) + Bytes.field(4, Float(1))
        let styled = try attributes(Bytes.field(1, 1) + Bytes.field(2, 1) + Bytes.field(3, red) + Bytes.field(5, red) + Bytes.field(30, "Georgia") + Bytes.field(40, Float(19)) + Bytes.field(50, 1) + Bytes.field(60, -30))
        let font = try #require(styled[.font] as? NSFont)

        #expect(font.familyName == "Georgia" && font.pointSize == 19)
        #expect(font.fontDescriptor.symbolicTraits.isSuperset(of: [.bold, .italic]))
        #expect(styled[.strikethroughStyle] != nil && styled[.underlineStyle] != nil && styled[.backgroundColor] != nil)
        #expect((styled[.foregroundColor] as? NSColor)?.redComponent == 1)
    }

    @Test func treatsTheUnsetMarkerAndUnknownFontsAsDefaults() throws {
        let font = try #require(try attributes(Bytes.field(40, Float(-404)) + Bytes.field(30, "No Such Font"))[.font] as? NSFont)

        #expect(font.familyName == "Helvetica Neue" && font.pointSize == 24)
        #expect(try attributes(Bytes.field(4, "https://example.com"))[.underlineStyle] != nil)
    }

    @Test(arguments: [(1, NSTextAlignment.left), (2, .center), (3, .right), (9, .natural)])
    func alignsParagraphs(value: Int, alignment: NSTextAlignment) throws {
        #expect((try attributes([], paragraph: Bytes.field(4, value))[.paragraphStyle] as? NSParagraphStyle)?.alignment == alignment)
    }
}
