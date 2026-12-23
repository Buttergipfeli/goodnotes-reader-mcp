import Foundation

enum CommandLineInterface {
    static let usage = """
    Usage:
      GoodnotesReader notebooks [--name TEXT] [--folder TEXT] [--limit N] [--offset N]
      GoodnotesReader folders
      GoodnotesReader search QUERY... [--limit N]
      GoodnotesReader read NOTEBOOK_ID [--from PAGE] [--to PAGE]
      GoodnotesReader shared [on|off]   (read shared notebooks or exclude them, default on)
      GoodnotesReader mcp               (MCP server over stdio)
      GoodnotesReader revoke            (forget the folder access and settings)
    """
    private static let libraryCommands: Set = ["notebooks", "folders", "search", "read"]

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
            guard arguments.count <= 2 else {
                fail(usage)
                return 64
            }
            switch arguments.dropFirst().first {
            case nil: break
            case "on": Settings.includeShared = true
            case "off": Settings.includeShared = false
            default:
                fail(usage)
                return 64
            }
            print("Shared notebooks are \(Settings.includeShared ? "included" : "excluded").")
            return 0
        case "help", "-h", "--help":
            print(usage)
            return 0
        case _ where !libraryCommands.contains(command):
            fail(usage)
            return 64
        default:
            break
        }
        let (positional, options) = parse(Array(arguments.dropFirst()))

        let folderAccess = FolderAccess()
        guard folderAccess.restore(), let folder = folderAccess.currentFolder else {
            fail("No access to the Goodnotes folder. Open GoodnotesReader.app once and choose the Goodnotes Databases folder.")
            return 2
        }
        let library = GoodnotesLibrary(folder: folder, includeShared: Settings.includeShared)

        do {
            switch command {
            case "notebooks":
                print(try library.listNotebooks(
                    nameContains: options["name"],
                    folderContains: options["folder"],
                    limit: Limits.clamp(options["limit"].flatMap(Int.init), default: 50, to: Limits.notebooks),
                    offset: Limits.clamp(options["offset"].flatMap(Int.init), default: 0, to: Limits.offset)
                ))
            case "folders":
                print(try library.listFolders())
            case "search":
                let query = positional.joined(separator: " ")
                guard !query.isEmpty else {
                    fail(usage)
                    return 64
                }
                print(try library.search(query: query, limit: Limits.clamp(options["limit"].flatMap(Int.init), default: 20, to: Limits.searchResults)))
            default:
                guard let id = positional.first else {
                    fail(usage)
                    return 64
                }
                print(try library.readNotebook(
                    id: id,
                    startPage: Limits.clamp(options["from"].flatMap(Int.init), default: 1, to: Limits.page),
                    endPage: options["to"].flatMap(Int.init).map { Limits.clamp($0, default: 1, to: Limits.page) }
                ))
            }
            return 0
        } catch {
            fail(error.localizedDescription)
            return 1
        }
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
                options[String(option)] = iterator.next()
            }
        }
        return (positional, options)
    }

    private static func fail(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}
