import Testing
@testable import GoodnotesReader

struct CommandLineInterfaceTests {
    @Test func separatesPositionalArgumentsAndOptions() {
        let parsed = CommandLineInterface.parse(["linear", "algebra", "--limit", "5", "--from=2"])

        #expect(parsed.positional == ["linear", "algebra"])
        #expect(parsed.options == ["limit": "5", "from": "2"])
    }

    @Test func handlesOptionWithoutValue() {
        let parsed = CommandLineInterface.parse(["--limit"])

        #expect(parsed.positional.isEmpty)
        #expect(parsed.options == ["limit": ""])
    }

    @Test func answersHelpAndRejectsUnknownCommandsWithoutFolderAccess() {
        #expect(CommandLineInterface.run(["--help"]) == 0)
        #expect(CommandLineInterface.run(["delete"]) == 64)
        #expect(CommandLineInterface.run(["shared", "maybe"]) == 64)
        #expect(CommandLineInterface.run(["shared", "on", "off"]) == 64)
    }

    @Test func writesTextAndImages() throws {
        let fixture = try DrawnPageFixture([])
        let output = { (command: String, arguments: [String]) in try CommandLineInterface.output(of: command, arguments, library: fixture.library) }

        #expect(String(decoding: try output("notebooks", ["--name", "drawn"]), as: UTF8.self).contains("id: DOC-DRAWN"))
        #expect(String(decoding: try output("read", [DrawnPageFixture.notebook, "--to=1"]), as: UTF8.self).contains("## Page 1"))
        let image = try Bitmap(try output("page", [DrawnPageFixture.notebook, "1", "--annotations", "off", "--region", "0,0.5,1,0.5"]))
        #expect(image.width == 1568 && image.height < 1568)
    }

    @Test(arguments: [
        ["search"], ["read"], ["read", "a", "b"], ["page", DrawnPageFixture.notebook], ["page", DrawnPageFixture.notebook, "one"],
        ["page", DrawnPageFixture.notebook, "1", "--annotations", "false"], ["page", DrawnPageFixture.notebook, "1", "--region"],
        ["page", DrawnPageFixture.notebook, "1", "--region", "0,0,1"], ["page", DrawnPageFixture.notebook, "1", "--region", "a,0,1,1"],
        ["page", DrawnPageFixture.notebook, "1", "--region", "a,0,0,1,1"], ["page", DrawnPageFixture.notebook, "1", "--region", "nan,0,1,1"],
    ])
    func explainsWrongUsage(arguments: [String]) throws {
        let fixture = try DrawnPageFixture([])
        let error = #expect(throws: (any Error).self) {
            try CommandLineInterface.output(of: arguments[0], Array(arguments.dropFirst()), library: fixture.library)
        }

        #expect(error?.localizedDescription == CommandLineInterface.usage)
    }

    @Test(arguments: [
        (nil as Int?, 20),
        (0, 1),
        (500, 100),
        (42, 42),
        (Int.max, 100),
        (Int.min, 1),
    ])
    func clampsIntegers(value: Int?, expected: Int) {
        #expect(Limits.clamp(value, default: 20, to: 1...100) == expected)
    }
}
