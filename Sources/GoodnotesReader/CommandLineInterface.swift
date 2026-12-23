import Foundation

enum CommandLineInterface {
    static let usage = """
    Usage:
      GoodnotesReader notebooks [--name TEXT] [--folder TEXT] [--limit N] [--offset N]
      GoodnotesReader folders
      GoodnotesReader search QUERY [--limit N]
      GoodnotesReader read NOTEBOOK_ID [--from PAGE] [--to PAGE]
      GoodnotesReader mcp       (MCP server over stdio)
      GoodnotesReader revoke    (forget the folder access)
    """

    static func run(_ arguments: [String]) -> Int32 {
        guard let command = arguments.first else {
            print(usage)
            return 0
        }
        switch command {
        case "mcp":
            return MCPServer.run()
        case "revoke":
            FolderAccess.revoke()
            return 0
        default:
            break
        }
        let (positional, options) = parse(Array(arguments.dropFirst()))

        let folderAccess = FolderAccess()
        guard folderAccess.restore(), let folder = folderAccess.currentFolder else {
            fail("No access to the Goodnotes folder. Open GoodnotesReader.app once and choose the Goodnotes Databases folder.")
            return 2
        }
        let library = GoodnotesLibrary(folder: folder)

        do {
            switch command {
            case "notebooks":
                print(try library.listNotebooks(
                    nameContains: options["name"],
                    folderContains: options["folder"],
                    limit: integer(options["limit"], default: 50, in: 1...200),
                    offset: integer(options["offset"], default: 0, in: 0...Int.max)
                ))
            case "folders":
                print(try library.listFolders())
            case "search":
                guard let query = positional.first, !query.isEmpty else {
                    fail(usage)
                    return 64
                }
                print(try library.search(query: query, limit: integer(options["limit"], default: 20, in: 1...100)))
            case "read":
                guard let id = positional.first else {
                    fail(usage)
                    return 64
                }
                let start = integer(options["from"], default: 1, in: 1...Int.max)
                let end = integer(options["to"], default: start + 19, in: 1...Int.max)
                print(try library.readNotebook(id: id, startPage: start, endPage: end))
            default:
                fail(usage)
                return 64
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
            if argument.hasPrefix("--") {
                options[String(argument.dropFirst(2))] = iterator.next()
            } else {
                positional.append(argument)
            }
        }
        return (positional, options)
    }

    static func integer(_ value: String?, default fallback: Int, in range: ClosedRange<Int>) -> Int {
        min(max(value.flatMap(Int.init) ?? fallback, range.lowerBound), range.upperBound)
    }

    private static func fail(_ message: String) {
        FileHandle.standardError.write(Data((message + "\n").utf8))
    }
}
