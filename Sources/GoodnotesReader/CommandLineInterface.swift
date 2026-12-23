import CoreGraphics
import Foundation

enum CommandLineInterface {
    static let usage = """
    Usage:
      GoodnotesReader notebooks [--name TEXT] [--folder TEXT] [--limit N] [--offset N]
      GoodnotesReader folders
      GoodnotesReader search QUERY... [--limit N]
      GoodnotesReader read NOTEBOOK_ID [--from PAGE] [--to PAGE]
      GoodnotesReader page NOTEBOOK_ID PAGE [--annotations on|off] [--region X,Y,WIDTH,HEIGHT]   (PNG to stdout)
      GoodnotesReader access            (granted folder access: full, text-only or none)
      GoodnotesReader shared [on|off]   (read shared notebooks or exclude them, default on)
      GoodnotesReader mcp               (MCP server over stdio)
      GoodnotesReader revoke            (forget the folder access and settings)
    """
    private static let libraryCommands: Set = ["notebooks", "folders", "search", "read", "page"]

    private struct UsageError: LocalizedError {
        var errorDescription: String? { usage }
    }

    static func run(_ arguments: [String]) -> Int32 {
        let command = arguments.first ?? ""
        switch command {
        case "mcp":
            return MCPServer.run()
        case "revoke":
            FolderAccess.revoke()
            Settings.reset()
            return 0
        case "shared":
            return shared(Array(arguments.dropFirst()))
        case "access":
            return access()
        case "help", "-h", "--help":
            print(usage)
            return 0
        case _ where libraryCommands.contains(command):
            return query(command, Array(arguments.dropFirst()))
        default:
            log(usage)
            return 64
        }
    }

    private static func shared(_ arguments: [String]) -> Int32 {
        switch arguments {
        case []: break
        case ["on"]: Settings.includeShared = true
        case ["off"]: Settings.includeShared = false
        default:
            log(usage)
            return 64
        }
        print("Shared notebooks are \(Settings.includeShared ? "included" : "excluded").")
        return 0
    }

    private static func access() -> Int32 {
        let folderAccess = FolderAccess()
        guard folderAccess.restore(), let scope = folderAccess.scope else {
            print("none")
            return 2
        }
        print(scope.rawValue)
        return scope == .full ? 0 : 3
    }

    private static func query(_ command: String, _ arguments: [String]) -> Int32 {
        let folderAccess = FolderAccess()
        guard folderAccess.restore(), let folder = folderAccess.databasesFolder else {
            log("No access to the Goodnotes folder. Open GoodnotesReader.app once and grant read access.")
            return 2
        }
        let library = GoodnotesLibrary(folder: folder, includeShared: Settings.includeShared, dataFolder: folderAccess.dataFolder)
        do {
            FileHandle.standardOutput.write(try output(of: command, arguments, library: library))
            return 0
        } catch {
            log(error.localizedDescription)
            return error is UsageError ? 64 : 1
        }
    }

    static func output(of command: String, _ arguments: [String], library: GoodnotesLibrary) throws -> Data {
        let (positional, options) = parse(arguments)
        let number = { (key: String) in options[key].flatMap(Int.init) }
        switch command {
        case "notebooks":
            return text(try library.listNotebooks(
                nameContains: options["name"],
                folderContains: options["folder"],
                limit: Limits.clamp(number("limit"), default: 50, to: Limits.notebooks),
                offset: Limits.clamp(number("offset"), default: 0, to: Limits.offset)
            ))
        case "folders":
            return text(try library.listFolders())
        case "search" where !positional.isEmpty:
            let limit = Limits.clamp(number("limit"), default: 20, to: Limits.searchResults)
            return text(try library.search(query: positional.joined(separator: " "), limit: limit))
        case "read" where positional.count == 1:
            return text(try library.readNotebook(
                id: positional[0],
                startPage: Limits.clamp(number("from"), default: 1, to: Limits.page),
                endPage: number("to").map { Limits.clamp($0, default: 1, to: Limits.page) }
            ))
        case "page":
            return try page(positional, options, library: library)
        default:
            throw UsageError()
        }
    }

    private static func page(_ positional: [String], _ options: [String: String], library: GoodnotesLibrary) throws -> Data {
        guard positional.count == 2, let page = Int(positional[1]),
              let showsAnnotations = ["on": true, "off": false][options["annotations"] ?? "on"] else { throw UsageError() }
        let result = try library.viewPages(
            id: positional[0],
            startPage: Limits.clamp(page, default: 1, to: Limits.page),
            endPage: nil,
            region: try options["region"].map(region),
            showsAnnotations: showsAnnotations,
            format: .png
        )
        log(result.introduction)
        if !result.hint.isEmpty { log(result.hint) }
        return result.images.reduce(Data(), +)
    }

    static func parse(_ arguments: [String]) -> (positional: [String], options: [String: String]) {
        var positional: [String] = []
        var options: [String: String] = [:]
        var iterator = arguments.makeIterator()
        while let argument = iterator.next() {
            guard argument.hasPrefix("--") else {
                positional.append(argument)
                continue
            }
            let option = argument.dropFirst(2)
            if let separator = option.firstIndex(of: "=") {
                options[String(option[..<separator])] = String(option[option.index(after: separator)...])
            } else {
                options[String(option)] = iterator.next() ?? ""
            }
        }
        return (positional, options)
    }

    private static func region(_ text: String) throws -> CGRect {
        let values = text.split(separator: ",").map { Double($0) ?? .nan }
        guard values.count == 4, values.allSatisfy(\.isFinite) else { throw UsageError() }
        return CGRect(x: values[0], y: values[1], width: values[2], height: values[3])
    }

    private static func text(_ text: String) -> Data {
        Data((text + "\n").utf8)
    }

    private static func log(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}
