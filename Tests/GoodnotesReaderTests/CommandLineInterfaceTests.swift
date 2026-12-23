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
        #expect(parsed.options.isEmpty)
    }

    @Test func answersHelpAndRejectsUnknownCommandsWithoutFolderAccess() {
        #expect(CommandLineInterface.run(["--help"]) == 0)
        #expect(CommandLineInterface.run(["delete"]) == 64)
        #expect(CommandLineInterface.run(["shared", "maybe"]) == 64)
        #expect(CommandLineInterface.run(["shared", "on", "off"]) == 64)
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
