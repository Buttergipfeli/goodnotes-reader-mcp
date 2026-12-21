import Foundation

enum MCPServer {
    private static let supportedProtocolVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    private static let readOnly: [String: Any] = ["readOnlyHint": true, "openWorldHint": false]

    private static let tools: [[String: Any]] = [
        [
            "name": "search_notes",
            "description": "Search Goodnotes notebook titles, recognized handwriting, typed text, outlines, PDF text and audio transcripts. All words must occur. Returns notebook ids, page numbers and snippets.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "query": ["type": "string"],
                    "limit": ["type": "integer", "minimum": 1, "maximum": 100, "default": 20],
                ],
                "required": ["query"],
            ],
            "annotations": readOnly,
        ],
        [
            "name": "read_notebook",
            "description": "Read a Goodnotes notebook page by page: outline titles, handwriting (Goodnotes' own recognition, may contain errors), typed text and PDF text. At most \(GoodnotesLibrary.maxPagesPerRead) pages per call.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "notebook_id": ["type": "string"],
                    "start_page": ["type": "integer", "minimum": 1, "default": 1],
                    "end_page": ["type": "integer", "minimum": 1, "description": "Inclusive. Defaults to start_page + 19."],
                ],
                "required": ["notebook_id"],
            ],
            "annotations": readOnly,
        ],
        [
            "name": "list_notebooks",
            "description": "List Goodnotes notebooks with id, folder, page count and last update, most recently updated first.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "name_contains": ["type": "string"],
                    "folder_contains": ["type": "string"],
                    "limit": ["type": "integer", "minimum": 1, "maximum": 200, "default": 50],
                    "offset": ["type": "integer", "minimum": 0, "default": 0],
                ],
            ],
            "annotations": readOnly,
        ],
        [
            "name": "list_folders",
            "description": "List all Goodnotes folders as paths with the number of notebooks directly inside.",
            "inputSchema": ["type": "object", "properties": [String: Any]()],
            "annotations": readOnly,
        ],
    ]

    static func run() -> Int32 {
        let folderAccess = FolderAccess()
        let library = folderAccess.restore() ? folderAccess.currentFolder.map(GoodnotesLibrary.init) : nil
        while let line = readLine(strippingNewline: true) {
            guard let response = handle(Data(line.utf8), library: library) else { continue }
            FileHandle.standardOutput.write(response + Data("\n".utf8))
        }
        return 0
    }

    private static func handle(_ body: Data, library: GoodnotesLibrary?) -> Data? {
        guard let message = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return encode(error(id: NSNull(), code: -32700, message: "Parse error"))
        }
        guard let method = message["method"] as? String, let id = message["id"], !(id is NSNull) else {
            return nil
        }
        let params = message["params"] as? [String: Any] ?? [:]
        switch method {
        case "initialize": return encode(result(id: id, initialize(params)))
        case "ping": return encode(result(id: id, [:]))
        case "tools/list": return encode(result(id: id, ["tools": tools]))
        case "tools/call": return encode(result(id: id, callTool(params, library: library)))
        default: return encode(error(id: id, code: -32601, message: "Method not found: \(method)"))
        }
    }

    private static func initialize(_ params: [String: Any]) -> [String: Any] {
        let requested = params["protocolVersion"] as? String ?? ""
        return [
            "protocolVersion": supportedProtocolVersions.contains(requested) ? requested : supportedProtocolVersions[0],
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": "goodnotes-reader", "version": "0.2.0"],
            "instructions": "Read-only access to the user's Goodnotes notebooks on this Mac. Use search_notes or list_notebooks to find a notebook id, then read_notebook for the pages you need. Handwriting is Goodnotes' own recognition and can contain errors: interpret it from context.",
        ]
    }

    private static func callTool(_ params: [String: Any], library: GoodnotesLibrary?) -> [String: Any] {
        let name = params["name"] as? String ?? ""
        let arguments = params["arguments"] as? [String: Any] ?? [:]
        guard let library else {
            return toolResult("No access to the Goodnotes folder. Ask the user to open ~/Applications/GoodnotesReader.app once and click \"Grant Read Access\", then restart Claude Code.", isError: true)
        }
        do {
            switch name {
            case "search_notes":
                guard let query = arguments["query"] as? String else {
                    return toolResult("query is required.", isError: true)
                }
                return toolResult(try library.search(query: query, limit: integer(arguments["limit"], default: 20, in: 1...100)))
            case "read_notebook":
                guard let id = arguments["notebook_id"] as? String else {
                    return toolResult("notebook_id is required.", isError: true)
                }
                let start = integer(arguments["start_page"], default: 1, in: 1...Int.max)
                let end = integer(arguments["end_page"], default: start + 19, in: 1...Int.max)
                return toolResult(try library.readNotebook(id: id, startPage: start, endPage: end))
            case "list_notebooks":
                return toolResult(try library.listNotebooks(
                    nameContains: arguments["name_contains"] as? String,
                    folderContains: arguments["folder_contains"] as? String,
                    limit: integer(arguments["limit"], default: 50, in: 1...200),
                    offset: integer(arguments["offset"], default: 0, in: 0...Int.max)
                ))
            case "list_folders":
                return toolResult(try library.listFolders())
            default:
                return toolResult("Unknown tool: \(name)", isError: true)
            }
        } catch {
            return toolResult(error.localizedDescription, isError: true)
        }
    }

    private static func toolResult(_ text: String, isError: Bool = false) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    private static func result(id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func error(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    private static func encode(_ object: [String: Any]) -> Data? {
        try? JSONSerialization.data(withJSONObject: object)
    }

    private static func integer(_ value: Any?, default fallback: Int, in range: ClosedRange<Int>) -> Int {
        let number = (value as? NSNumber)?.intValue ?? (value as? String).flatMap(Int.init) ?? fallback
        return min(max(number, range.lowerBound), range.upperBound)
    }
}
