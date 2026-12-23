import CoreGraphics
import Foundation
import ImageIO
@testable import GoodnotesReader

final class DrawnPageFixture {
    static let notebook = "DOC-DRAWN"
    static let trashedNotebook = "DOC-IN-TRASHED-FOLDER"
    static let protectedNotebook = "DOC-PROTECTED"
    static let sharedNotebook = "Shared-DRAWN"
    private static let pageId = "00000000-0000-0000-0000-0000000000FF"
    private static let group = "00000000-0000-0000-0000-000000000100"

    let dataFolder: URL
    let store: StoreWriter

    var library: GoodnotesLibrary {
        GoodnotesLibrary(folder: databases, dataFolder: dataFolder)
    }

    var databases: URL { dataFolder.appendingPathComponent("Library/Databases") }
    var attachments: URL { dataFolder.appendingPathComponent("Library/Attachments") }

    init(_ elements: [[UInt8]]) throws {
        dataFolder = FileManager.default.temporaryDirectory.appendingPathComponent("goodnotes-drawn-\(UUID().uuidString)")
        store = try StoreWriter(dataFolder.appendingPathComponent("Library/Databases/notes_main.db"))
        try FileManager.default.createDirectory(at: attachments, withIntermediateDirectories: true)
        try GoodnotesFixture.write(databases.appendingPathComponent("projection.sqlite"), Self.projection)
        try GoodnotesFixture.write(databases.appendingPathComponent("fts.sqlite"), Self.fullText)
        try Self.writePaper(to: attachments.appendingPathComponent("paper-file"))
        try Self.resource("inserted-image.png").write(to: attachments.appendingPathComponent("image-file"))
        try store.write(log: elements.enumerated().map {
            .init("\(Self.group).normal.\($0.offset).item", $0.element, sequence: UInt64($0.offset + 1))
        })
    }

    deinit {
        try? FileManager.default.removeItem(at: dataFolder)
    }

    static func recordedElements() throws -> [[UInt8]] {
        var reader = try ByteReader([UInt8](try resource("annotated-page.records")))
        var elements: [[UInt8]] = []
        while !reader.isAtEnd { elements.append(Array(try reader.take(Int(try reader.integer(UInt32.self))))) }
        return elements
    }

    static func resource(_ name: String) throws -> Data {
        try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("Fixtures/\(name)"))
    }

    private static func writePaper(to url: URL) throws {
        var box = CGRect(origin: .zero, size: CGSize(width: 841.89, height: 1190.55))
        guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
        for _ in 0..<6 {
            context.beginPDFPage(nil)
            context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 1, alpha: 1))
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 20))
            context.endPDFPage()
        }
        context.closePDF()
    }

    private static let projection = """
    CREATE TABLE documents (id TEXT PRIMARY KEY, name TEXT NOT NULL, updated_at DOUBLE NOT NULL, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE folder_to_folder_items (id TEXT PRIMARY KEY, parent_folder_id TEXT, item_id TEXT, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE pages (id TEXT PRIMARY KEY, document_id TEXT NOT NULL, template_id TEXT, position TEXT NOT NULL, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE templates (id TEXT PRIMARY KEY, attachment_id TEXT, page_number INTEGER, size_width DOUBLE, size_height DOUBLE);
    CREATE TABLE attachments (id TEXT PRIMARY KEY, path TEXT NOT NULL, document_id TEXT);
    CREATE TABLE transcription (id TEXT PRIMARY KEY, documentId TEXT NOT NULL, text TEXT NOT NULL);

    INSERT INTO folders VALUES ('F-BIN', 'Old course', 1), ('F-NESTED', 'Nested', 0);
    INSERT INTO folder_to_folder_items VALUES ('L1', 'F-BIN', 'F-NESTED', 0), ('L2', 'F-NESTED', 'DOC-IN-TRASHED-FOLDER', 0);
    INSERT INTO documents VALUES
        ('DOC-DRAWN', 'Drawn', 1766300000, 0),
        ('DOC-IN-TRASHED-FOLDER', 'Forgotten', 1766300000, 0),
        ('DOC-PROTECTED', 'Private', 1766300000, 0),
        ('Shared-DRAWN', 'From a colleague', 1766300000, 0);
    INSERT INTO attachments VALUES
        ('PAPER', 'paper-file', 'DOC-DRAWN'), ('A57A20E8-4245-4604-8186-6FAAB5E0C739', 'image-file', 'DOC-COPIED-FROM'),
        ('ESCAPE', '../Databases/fts.sqlite', 'DOC-DRAWN'), ('SHARED-PAPER', 'paper-file', 'Shared-DRAWN');
    INSERT INTO templates VALUES
        ('T1', 'PAPER', 1, 1543.465, 2182.675), ('T2', 'MISSING', 1, 1543.465, 2182.675),
        ('T3', 'ESCAPE', 1, 1543.465, 2182.675), ('T5', 'PAPER', 2, 0, 0), ('T4', 'SHARED-PAPER', 1, 1543.465, 2182.675);
    INSERT INTO pages VALUES
        ('00000000-0000-0000-0000-0000000000FF', 'DOC-DRAWN', 'T1', 'a', 0),
        ('00000000-0000-0000-0000-000000000200', 'DOC-DRAWN', 'T5', 'b', 0),
        ('00000000-0000-0000-0000-000000000300', 'DOC-DRAWN', 'T2', 'c', 0),
        ('00000000-0000-0000-0000-000000000400', 'DOC-DRAWN', 'T3', 'd', 0),
        ('00000000-0000-0000-0000-000000000500', 'DOC-DRAWN', 'T1', 'e', 0),
        ('00000000-0000-0000-0000-000000000600', 'DOC-DRAWN', 'T1', 'f', 0),
        ('00000000-0000-0000-0000-000000000700', 'DOC-IN-TRASHED-FOLDER', 'T1', 'a', 0),
        ('00000000-0000-0000-0000-000000000800', 'DOC-PROTECTED', 'T1', 'a', 0),
        ('00000000-0000-0000-0000-000000000900', 'Shared-DRAWN', 'T4', 'a', 0);
    INSERT INTO transcription VALUES ('T1', 'DOC-IN-TRASHED-FOLDER', 'forgotten recording');
    """

    private static let fullText = """
    CREATE TABLE document_meta (text_id INTEGER PRIMARY KEY, document_id TEXT UNIQUE, name TEXT, is_deleted BOOLEAN, password_protected BOOLEAN DEFAULT 0);
    CREATE TABLE page_meta (page_id TEXT PRIMARY KEY, document_id TEXT, pdf_text_id INTEGER, is_doc_deleted BOOLEAN, is_page_deleted BOOLEAN);
    CREATE TABLE annotation_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT, priority TEXT NOT NULL DEFAULT 'primary');
    CREATE TABLE textbox_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT);
    CREATE TABLE outline_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT, deleted BOOLEAN);
    CREATE TABLE pdf_text_content (text_id INTEGER PRIMARY KEY, text TEXT);
    INSERT INTO document_meta (document_id, name, is_deleted, password_protected) VALUES
        ('DOC-DRAWN', 'Drawn', 0, 0), ('DOC-IN-TRASHED-FOLDER', 'Forgotten', 0, 0), ('DOC-PROTECTED', 'Private', 0, 1);
    INSERT INTO annotation_text_content (page_id, text) VALUES ('00000000-0000-0000-0000-000000000500', 'handwriting that must have strokes');
    INSERT INTO textbox_text_content (page_id, text) VALUES ('00000000-0000-0000-0000-000000000600', 'typed text that must have a box');
    """
}

struct Bitmap {
    let width: Int
    let height: Int
    let pixels: [UInt8]

    init(_ data: Data, width: Int? = nil) throws {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let width = width ?? image.width
        let height = Int((Double(image.height) * Double(width) / Double(image.width)).rounded())
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes {
            let context = CGContext(
                data: $0.baseAddress, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.interpolationQuality = .high
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        (self.width, self.height, self.pixels) = (width, height, pixels)
    }

    func color(x: Double, y: Double) -> [Int] {
        let index = (Int(y * Double(height)) * width + Int(x * Double(width))) * 4
        return pixels[index..<index + 3].map(Int.init)
    }

    func share(differingFrom other: Bitmap, by threshold: Int = 60) -> Double {
        guard width == other.width, height == other.height else { return 1 }
        let count = pixels.withUnsafeBufferPointer { left in
            other.pixels.withUnsafeBufferPointer { right in
                stride(from: 0, to: left.count, by: 4).reduce(0) { count, index in
                    let difference = max(
                        abs(Int(left[index]) - Int(right[index])),
                        abs(Int(left[index + 1]) - Int(right[index + 1])),
                        abs(Int(left[index + 2]) - Int(right[index + 2]))
                    )
                    return difference > threshold ? count + 1 : count
                }
            }
        }
        return Double(count) / Double(width * height)
    }
}
