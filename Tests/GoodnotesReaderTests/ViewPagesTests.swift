import CoreGraphics
import Foundation
import Testing
@testable import GoodnotesReader

struct ViewPagesTests {
    private func view(
        _ fixture: DrawnPageFixture,
        _ id: String = DrawnPageFixture.notebook,
        page: Int = 1,
        to end: Int? = nil,
        region: CGRect? = nil,
        annotations: Bool = true,
        maxBytes: Int = .max
    ) throws -> PageImages {
        try fixture.library.viewPages(id: id, startPage: page, endPage: end, region: region, showsAnnotations: annotations, format: .png, maxBytes: maxBytes)
    }

    @Test(arguments: [
        ("annotated-page-top.png", CGRect(x: 0, y: 0, width: 1, height: 0.575)),
        ("annotated-page-image.png", CGRect(x: 0.6, y: 0.8, width: 0.3, height: 0.12)),
    ])
    func rendersARecordedPageLikeTheOfficialExport(export: String, region: CGRect) throws {
        let fixture = try DrawnPageFixture(try DrawnPageFixture.recordedElements())
        let expected = try Bitmap(try DrawnPageFixture.resource(export), width: 784)
        let drawn = try view(fixture, region: region)

        #expect(drawn.hint.isEmpty)
        #expect(try Bitmap(drawn.images[0], width: 784).share(differingFrom: expected) < 0.003)
        #expect(try Bitmap(view(fixture, region: region, annotations: false).images[0], width: 784).share(differingFrom: expected) > 0.005)
    }

    @Test func fallsBackToTheOriginalPageWhenTheFormatIsUnknown() throws {
        let fixture = try DrawnPageFixture([Bytes.field(77, [UInt8]())])
        let view = try view(fixture)

        #expect(try Bitmap(view.images[0]).color(x: 0.005, y: 0.995) == [0, 0, 255])
        #expect(view.hint.contains("element type 77") && view.hint.contains("only the original page is shown"))
        #expect(view.hint.contains("installation_info") && view.hint.contains("\(MCPServer.repository)/issues"))
        #expect(try self.view(fixture, annotations: false).hint.isEmpty)

        try FileManager.default.removeItem(at: fixture.store.directory)
        #expect(try self.view(fixture).hint.contains("only the original page is shown"))
    }

    @Test func drawsWhatItKnowsAndCountsTheRest() throws {
        let known = try #require(try DrawnPageFixture.recordedElements().first)
        let hint = try view(try DrawnPageFixture([known, Bytes.field(77, [UInt8]())])).hint

        #expect(hint.contains("1 of 2 annotations could not be drawn"))
    }

    @Test func noticesHandwritingWithoutStrokes() throws {
        #expect(try view(try DrawnPageFixture([]), page: 5).hint.contains("annotations are missing"))
        #expect(try view(try DrawnPageFixture([]), page: 6).hint.contains("annotations are missing"))
    }

    @Test func explainsMissingFilesWithoutBlamingTheFormat() throws {
        let fixture = try DrawnPageFixture([])
        let missing = try view(fixture, page: 3), escaping = try view(fixture, page: 4)

        #expect(missing.hint.contains("not stored on this Mac") && !missing.hint.contains("issues"))
        #expect(escaping.hint.contains("not stored on this Mac"))
        try FileManager.default.removeItem(at: fixture.attachments.appendingPathComponent("image-file"))
        #expect(try view(try DrawnPageFixture(DrawnPageFixture.recordedElements())).hint.isEmpty)
    }

    @Test func reportsUnreadableFiles() throws {
        let fixture = try DrawnPageFixture(try DrawnPageFixture.recordedElements())
        try Data("no pdf".utf8).write(to: fixture.attachments.appendingPathComponent("paper-file"))
        try Data("no image".utf8).write(to: fixture.attachments.appendingPathComponent("image-file"))
        let hint = try view(fixture).hint

        #expect(hint.contains("damaged or locked") && hint.contains("Inserted images missing: 1."))
    }

    @Test func reportsMissingInsertedImages() throws {
        let fixture = try DrawnPageFixture(try DrawnPageFixture.recordedElements())
        try FileManager.default.removeItem(at: fixture.attachments.appendingPathComponent("image-file"))

        #expect(try view(fixture).hint.contains("Inserted images missing: 1."))
    }

    @Test func erasesInkButKeepsThePaper() throws {
        let area = Bytes.field(1, Bytes.field(1, Float(5)) + Bytes.field(2, Float(5))) + Bytes.field(2, Bytes.field(1, Float(40)) + Bytes.field(2, Float(40)))
        let red = Bytes.field(1, Float(1)) + Bytes.field(4, Float(1))
        let ink = Bytes.field(9, Bytes.field(3, Bytes.field(1, Bytes.field(1, 1))) + Bytes.field(4, Bytes.field(3, area)) + Bytes.field(7, red))
        let archive = StrokeArchive.make("v" + StrokeArchive.outline, [StrokeArchive.shorts([]), StrokeArchive.floats([]), StrokeArchive.floats([])] + StrokeArchive.square(numbering: 0))
        let eraser = Bytes.field(10, Bytes.field(2, archive) + Bytes.field(3, Bytes.field(1, Bytes.field(1, 2))))
        let image = { (elements: [[UInt8]]) in
            let renderer = PageRenderer(pageSize: CGSize(width: 20, height: 20), background: nil, elements: try elements.compactMap(PageElement.init), images: [:])
            return try Bitmap(try #require(renderer.image(of: nil)?.encoded(as: .png)))
        }

        #expect(try image([ink]).color(x: 0.25, y: 0.25) == [255, 0, 0])
        #expect(try image([ink, eraser]).color(x: 0.25, y: 0.25) == [255, 255, 255])
        #expect(try image([ink, eraser]).color(x: 0.75, y: 0.75) == [255, 0, 0])
    }

    @Test func shrinksJPEGsToTheBudget() throws {
        let fixture = try DrawnPageFixture(try DrawnPageFixture.recordedElements())
        let image = { (budget: Int) in
            try fixture.library.viewPages(id: DrawnPageFixture.notebook, startPage: 1, endPage: nil, region: nil, showsAnnotations: true, format: .jpeg, maxBytes: budget).images[0].count
        }

        #expect(try image(.max) > image(100_000))
    }

    @Test func limitsPagesPerCallByCountAndSize() throws {
        let fixture = try DrawnPageFixture([])

        let all = try view(fixture, to: 6, annotations: false)
        #expect(all.images.count == GoodnotesLibrary.maxPagesPerView && all.hint.contains("Continue with start_page 5."))
        let small = try view(fixture, to: 6, annotations: false, maxBytes: 1)
        #expect(small.images.count == 1 && small.hint.contains("Continue with start_page 2."))
        #expect(try view(fixture, page: 6, to: .max).images.count == 1)
    }

    @Test func rejectsPagesAndRegionsOutsideTheNotebook() throws {
        let fixture = try DrawnPageFixture([])

        #expect(throws: GoodnotesError.self) { try view(fixture, page: 7) }
        #expect(throws: GoodnotesError.self) { try view(fixture, page: .max, to: .max) }
        #expect(throws: GoodnotesError.self) { try view(fixture, region: CGRect(x: 2, y: 0, width: 1, height: 1)) }
        #expect(throws: GoodnotesError.self) { try view(fixture, region: .zero) }
        #expect(throws: GoodnotesError.self) { try view(fixture, region: .null) }
        #expect(throws: GoodnotesError.self) { try view(fixture, region: CGRect(x: 0, y: 0, width: Double.nan, height: 1)) }
        #expect(throws: GoodnotesError.self) { try view(fixture, region: CGRect(x: Double.nan, y: 0, width: 1, height: 1)) }
    }

    @Test func usesThePaperSizeWhenThePageSizeIsUnusable() throws {
        let image = try Bitmap(try view(try DrawnPageFixture([]), page: 2).images[0])

        #expect(image.height == 1568 && image.width == 1109)
    }

    @Test func protectsHiddenNotebooks() throws {
        let fixture = try DrawnPageFixture([])
        var library = fixture.library

        #expect(throws: GoodnotesError.self) { try view(fixture, DrawnPageFixture.trashedNotebook) }
        #expect(throws: GoodnotesError.self) { try view(fixture, DrawnPageFixture.protectedNotebook) }
        #expect(try view(fixture, DrawnPageFixture.sharedNotebook).introduction.hasPrefix("WARNING: someone else shared"))
        library.includeShared = false
        #expect(throws: GoodnotesError.self) {
            try library.viewPages(id: DrawnPageFixture.sharedNotebook, startPage: 1, endPage: nil, region: nil, showsAnnotations: true, format: .png)
        }
    }

    @Test func hidesNotebooksInsideTrashedFoldersEverywhere() throws {
        let fixture = try DrawnPageFixture([])
        let library = fixture.library

        #expect(try !library.listNotebooks(nameContains: nil, folderContains: nil, limit: 50, offset: 0).contains("Forgotten"))
        #expect(try library.listFolders() == "No folders found.")
        #expect(try library.search(query: "forgotten", limit: 20) == "No matches for \"forgotten\".")
        #expect(throws: GoodnotesError.self) { try library.readNotebook(id: DrawnPageFixture.trashedNotebook, startPage: 1, endPage: nil) }
    }

    @Test func needsAccessToTheWholeFolder() throws {
        let fixture = try DrawnPageFixture([])
        let library = GoodnotesLibrary(folder: fixture.databases)

        #expect(throws: GoodnotesError.self) {
            try library.viewPages(id: DrawnPageFixture.notebook, startPage: 1, endPage: nil, region: nil, showsAnnotations: true, format: .png)
        }
        #expect(try library.readNotebook(id: DrawnPageFixture.notebook, startPage: 1, endPage: nil).contains("view_pages"))
    }

    @Test func returnsImagesOverMCP() throws {
        let fixture = try DrawnPageFixture([])
        let call = ["jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": [
            "name": "view_pages",
            "arguments": ["notebook_id": DrawnPageFixture.notebook, "end_page": 2, "annotations": false, "region": ["x": 0, "y": 0.5, "width": 1, "height": 0.5]],
        ]] as [String: Any]
        let response = try #require(MCPServer.handle(try JSONSerialization.data(withJSONObject: call), library: fixture.library))
        let result = try #require((try JSONSerialization.jsonObject(with: response) as? [String: Any])?["result"] as? [String: Any])
        let content = try #require(result["content"] as? [[String: Any]])

        #expect(content.map { $0["type"] as? String } == ["text", "image", "image"])
        #expect((content[0]["text"] as? String)?.contains("Pages 1-2 of 6, original without annotations") == true)
        #expect(content[1]["mimeType"] as? String == "image/jpeg")
        let image = try Bitmap(try #require(Data(base64Encoded: content[1]["data"] as? String ?? "")))
        #expect(image.width == 1568)
    }
}
