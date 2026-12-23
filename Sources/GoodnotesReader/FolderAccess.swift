import AppKit

final class FolderAccess {
    enum Scope: String {
        case full
        case textOnly = "text-only"
    }

    static let requiredFiles = ["projection.sqlite", "fts.sqlite"]
    private static let bookmarkKey = "databasesBookmark"
    private static let home = String(cString: getpwuid(getuid()).pointee.pw_dir)
    private static let goodnotesContainer = URL(fileURLWithPath: home + "/Library/Containers/com.goodnotesapp.x")
    private static let defaultDirectory = goodnotesContainer.appendingPathComponent("Data")

    static var isGoodnotesInstalled: Bool {
        FileManager.default.fileExists(atPath: goodnotesContainer.path)
    }

    static func revoke() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    private(set) var grantedFolder: URL?

    var databasesFolder: URL? {
        grantedFolder.map(Self.databases(in:))
    }

    var dataFolder: URL? {
        scope == .full ? grantedFolder : nil
    }

    var scope: Scope? {
        grantedFolder.map { Self.databases(in: $0) == $0 ? .textOnly : .full }
    }

    func restore() -> Bool {
        guard let data = UserDefaults.standard.data(forKey: Self.bookmarkKey) else { return false }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ), url.startAccessingSecurityScopedResource() else { return false }
        guard Self.containsDatabases(url) else {
            url.stopAccessingSecurityScopedResource()
            return false
        }
        if isStale { Self.storeBookmark(for: url) }
        replaceFolder(with: url)
        return true
    }

    @MainActor
    func choose() -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = Self.defaultDirectory
        panel.message = "Click \"Grant Read Access\" to let your AI tools read your Goodnotes notes, including PDFs and images. Read-only, limited to this folder."
        panel.prompt = "Grant Read Access"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        guard Self.databases(in: url) != url, Self.containsDatabases(url) else {
            let alert = NSAlert()
            alert.messageText = "This is not the Goodnotes folder"
            alert.informativeText = "Please choose this folder:\n\(Self.defaultDirectory.path)"
            alert.runModal()
            return choose()
        }
        Self.storeBookmark(for: url)
        _ = url.startAccessingSecurityScopedResource()
        replaceFolder(with: url)
        return true
    }

    private func replaceFolder(with url: URL) {
        grantedFolder?.stopAccessingSecurityScopedResource()
        grantedFolder = url
    }

    private static func databases(in folder: URL) -> URL {
        let nested = folder.appendingPathComponent("Library/Databases")
        return FileManager.default.fileExists(atPath: nested.appendingPathComponent(requiredFiles[0]).path) ? nested : folder
    }

    private static func containsDatabases(_ url: URL) -> Bool {
        let folder = databases(in: url)
        return requiredFiles.allSatisfy { FileManager.default.isReadableFile(atPath: folder.appendingPathComponent($0).path) }
    }

    private static func storeBookmark(for url: URL) {
        guard let data = try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }
}
