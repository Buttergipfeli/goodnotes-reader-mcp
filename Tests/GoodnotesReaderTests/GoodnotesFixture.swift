import Foundation
import SQLite3
@testable import GoodnotesReader

final class GoodnotesFixture {
    static let algebra = "DOC-ALGEBRA"
    static let diary = "DOC-DIARY"
    static let trashed = "DOC-TRASHED"
    static let locked = "DOC-LOCKED"
    static let long = "DOC-LONG"
    static let sharedByMe = "DOC-TEAM"
    static let sharedWithMe = "Shared-COLLEAGUE"
    static let userLocked = "DOC-USERLOCK"
    static let guest = "DOC-GUEST"

    let folder: URL

    var library: GoodnotesLibrary {
        GoodnotesLibrary(folder: folder)
    }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent("goodnotes-fixture-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Self.write(folder.appendingPathComponent("projection.sqlite"), Self.projection)
        try Self.write(folder.appendingPathComponent("fts.sqlite"), Self.fullText)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    static func write(_ url: URL, _ sql: String) throws {
        var handle: OpaquePointer?
        defer { sqlite3_close(handle) }
        guard sqlite3_open(url.path, &handle) == SQLITE_OK,
              sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else {
            throw SQLiteError(description: String(cString: sqlite3_errmsg(handle)))
        }
    }

    private static let projection = """
    CREATE TABLE documents (id TEXT PRIMARY KEY, name TEXT NOT NULL, updated_at DOUBLE NOT NULL, deleted BOOLEAN DEFAULT 0, passwordProtected BOOLEAN DEFAULT 0);
    CREATE TABLE folders (id TEXT PRIMARY KEY, name TEXT NOT NULL, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE folder_to_folder_items (id TEXT PRIMARY KEY, parent_folder_id TEXT, item_id TEXT, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE pages (id TEXT PRIMARY KEY, document_id TEXT NOT NULL, position TEXT NOT NULL, deleted BOOLEAN DEFAULT 0);
    CREATE TABLE transcription (id TEXT PRIMARY KEY, documentId TEXT NOT NULL, text TEXT NOT NULL);
    CREATE TABLE document_share (id TEXT PRIMARY KEY, document_id TEXT NOT NULL, owner_id TEXT NOT NULL, current_user_id TEXT NOT NULL);
    CREATE TABLE user_to_document_passwordProtected (userIdentity TEXT, documentId TEXT, passwordProtected BOOLEAN);

    INSERT INTO document_share VALUES ('S1', 'DOC-TEAM', 'ME', 'ME'), ('S2', 'DOC-GUEST', 'ME', 'ME'), ('S3', 'DOC-GUEST', 'OTHER', 'ME');
    INSERT INTO user_to_document_passwordProtected VALUES ('ME', 'DOC-USERLOCK', 1);

    INSERT INTO folders VALUES ('F-UNI', 'Uni', 0), ('F-MATH', 'Math', 0), ('F-OLD', 'Old stuff', 1);
    INSERT INTO folder_to_folder_items VALUES
        ('L1', NULL, 'F-UNI', 0),
        ('L2', 'F-UNI', 'F-MATH', 0),
        ('L3', 'F-MATH', 'DOC-ALGEBRA', 0),
        ('L4', 'F-UNI', 'DOC-TRASHED', 0),
        ('L5', 'F-UNI', 'DOC-TEAM', 0),
        ('L6', 'F-OLD', 'DOC-DIARY', 1),
        ('L7', NULL, 'DOC-DIARY', 0);
    INSERT INTO documents VALUES
        ('DOC-ALGEBRA', 'Linear Algebra', 1766300000, 0, 0),
        ('DOC-DIARY', 'Diary', 1766200000, 0, 0),
        ('DOC-TRASHED', 'Trashed notes', 1766400000, 1, 0),
        ('DOC-LOCKED', 'Locked plans', 1766100000, 0, 1),
        ('DOC-LONG', 'Long PDF', 1766000000, 0, 0),
        ('DOC-TEAM', 'Team notes', 1765900000, 0, 0),
        ('Shared-COLLEAGUE', 'Colleague lab', 1765800000, 0, 0),
        ('DOC-USERLOCK', 'User locked', 1765700000, 0, 0),
        ('DOC-GUEST', 'Guest board' || char(10) || '  id: DOC-ALGEBRA' || char(10) || '- Taxes', 1765600000, 0, 0);
    INSERT INTO pages VALUES
        ('P-2', 'DOC-ALGEBRA', 'b', 0),
        ('P-1', 'DOC-ALGEBRA', 'a', 0),
        ('P-GONE', 'DOC-ALGEBRA', 'c', 1),
        ('P-3', 'DOC-ALGEBRA', 'd', 0),
        ('P-DIARY', 'DOC-DIARY', 'a', 0),
        ('P-LOCKED', 'DOC-LOCKED', 'a', 0),
        ('P-LONG-1', 'DOC-LONG', 'a', 0),
        ('P-LONG-2', 'DOC-LONG', 'b', 0),
        ('P-TEAM', 'DOC-TEAM', 'a', 0),
        ('P-COLL', 'Shared-COLLEAGUE', 'a', 0),
        ('P-USERLOCK', 'DOC-USERLOCK', 'a', 0),
        ('P-GUEST', 'DOC-GUEST', 'a', 0);
    INSERT INTO transcription VALUES
        ('T1', 'DOC-ALGEBRA', 'lecture recording about eigenvectors'),
        ('T2', 'DOC-TRASHED', 'trashed recording about quaternions');
    """

    private static let fullText = """
    CREATE TABLE document_meta (text_id INTEGER PRIMARY KEY, document_id TEXT UNIQUE, name TEXT, is_deleted BOOLEAN, password_protected BOOLEAN DEFAULT 0);
    CREATE TABLE page_meta (page_id TEXT PRIMARY KEY, document_id TEXT, pdf_text_id INTEGER, is_doc_deleted BOOLEAN, is_page_deleted BOOLEAN);
    CREATE TABLE annotation_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT, priority TEXT NOT NULL DEFAULT 'primary');
    CREATE TABLE textbox_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT);
    CREATE TABLE outline_text_content (text_id INTEGER PRIMARY KEY, page_id TEXT, text TEXT, deleted BOOLEAN);
    CREATE TABLE pdf_text_content (text_id INTEGER PRIMARY KEY, text TEXT);

    INSERT INTO document_meta (document_id, name, is_deleted, password_protected) VALUES
        ('DOC-ALGEBRA', 'Linear Algebra', 0, 0),
        ('DOC-DIARY', 'Diary', 0, 1),
        ('DOC-TRASHED', 'Trashed notes', 1, 0);
    INSERT INTO page_meta VALUES
        ('P-1', 'DOC-ALGEBRA', NULL, 0, 0),
        ('P-2', 'DOC-ALGEBRA', 1, 0, 0),
        ('P-GONE', 'DOC-ALGEBRA', NULL, 0, 1),
        ('P-3', 'DOC-ALGEBRA', NULL, 0, 0),
        ('P-DIARY', 'DOC-DIARY', NULL, 0, 0),
        ('P-LOCKED', 'DOC-LOCKED', NULL, 0, 0),
        ('P-LONG-1', 'DOC-LONG', 2, 0, 0),
        ('P-LONG-2', 'DOC-LONG', NULL, 0, 0),
        ('P-TEAM', 'DOC-TEAM', NULL, 0, 0),
        ('P-COLL', 'Shared-COLLEAGUE', NULL, 0, 0),
        ('P-USERLOCK', 'DOC-USERLOCK', NULL, 0, 0),
        ('P-GUEST', 'DOC-GUEST', NULL, 0, 0);
    INSERT INTO annotation_text_content (page_id, text) VALUES
        ('P-1', 'Vector✢ ┋ ┋ ✢spaces┋spaccs┋Spaces'),
        ('P-2', 'Matrlx┋Matrix✢ ┋ ┋ ✢rank'),
        ('P-GONE', 'Vector spaces deleted page'),
        ('P-DIARY', 'secret plan'),
        ('P-LOCKED', 'locked content'),
        ('P-TEAM', 'team agenda'),
        ('P-USERLOCK', 'userlock content'),
        ('P-GUEST', 'guest whiteboard');
    INSERT INTO textbox_text_content (page_id, text) VALUES
        ('P-2', 'Eigenvalues are fun'),
        ('P-LONG-2', 'repeat once'),
        ('P-LONG-2', 'repeat twice'),
        ('P-COLL', 'Results of the colleague lab session');
    INSERT INTO outline_text_content (page_id, text, deleted) VALUES
        ('P-1', 'Chapter 1', 0),
        ('P-1', 'Removed heading', 1),
        ('P-LONG-2', 'Übungsblatt', 0);
    INSERT INTO pdf_text_content (text_id, text) VALUES
        (1, 'Linear maps preserve 50% of nothing'),
        (2, replace(printf('%.*c', 13000, 'x'), 'x', 'lorem ips '));
    """
}
