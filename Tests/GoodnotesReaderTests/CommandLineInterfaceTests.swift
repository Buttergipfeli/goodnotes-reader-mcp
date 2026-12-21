import Testing
@testable import GoodnotesReader

struct CommandLineInterfaceTests {
    @Test func separatesPositionalArgumentsAndOptions() {
        let parsed = CommandLineInterface.parse(["linear algebra", "--limit", "5", "--from", "2"])

        #expect(parsed.positional == ["linear algebra"])
        #expect(parsed.options == ["limit": "5", "from": "2"])
    }

    @Test func handlesOptionWithoutValue() {
        let parsed = CommandLineInterface.parse(["--limit"])

        #expect(parsed.positional.isEmpty)
        #expect(parsed.options.isEmpty)
    }

    @Test(arguments: [
        (nil as String?, 20),
        ("abc", 20),
        ("0", 1),
        ("500", 100),
        ("42", 42),
    ])
    func clampsIntegers(value: String?, expected: Int) {
        #expect(CommandLineInterface.integer(value, default: 20, in: 1...100) == expected)
    }
}
