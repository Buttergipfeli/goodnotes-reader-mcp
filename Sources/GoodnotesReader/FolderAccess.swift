import AppKit

final class FolderAccess {
    static let requiredFiles = ["projection.sqlite", "fts.sqlite"]
    private static let bookmarkKey = "databasesBookmark"
    private static let home = String(cString: getpwuid(getuid()).pointee.pw_dir)
    private static let goodnotesContainer = URL(fileURLWithPath: home + "/Library/Containers/com.goodnotesapp.x")
    private static let defaultDirectory = goodnotesContainer.appendingPathComponent("Data/Library/Databases")

    static var isGoodnotesInstalled: Bool {
        FileManager.default.fileExists(atPath: goodnotesContainer.path)
    }

    static func revoke() {
        UserDefaults.standard.removeObject(forKey: bookmarkKey)
    }

    private(set) var currentFolder: URL?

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
        panel.message = "Click \"Grant Read Access\" to let Claude read your Goodnotes notes. Read-only, limited to this folder."
        panel.prompt = "Grant Read Access"
        guard panel.runModal() == .OK, let url = panel.url else { return false }
        guard Self.containsDatabases(url) else {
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
        currentFolder?.stopAccessingSecurityScopedResource()
        currentFolder = url
    }

    private static func containsDatabases(_ url: URL) -> Bool {
        requiredFiles.allSatisfy { FileManager.default.isReadableFile(atPath: url.appendingPathComponent($0).path) }
    }

    private static func storeBookmark(for url: URL) {
        let data = try? url.bookmarkData(
            options: [.withSecurityScope, .securityScopeAllowOnlyReadAccess],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        UserDefaults.standard.set(data, forKey: bookmarkKey)
    }
}
