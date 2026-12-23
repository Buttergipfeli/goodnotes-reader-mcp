import Foundation
import Testing
@testable import GoodnotesReader

struct TextFormattingTests {
    @Test(arguments: [
        ("Vector✢ ┋ ┋ ✢spaces┋spaccs", "Vector spaces"),
        ("one✢\n┋\n┋\n✢two", "one\ntwo"),
        ("plain text", "plain text"),
        ("", ""),
    ])
    func decodesBestRecognitionCandidates(raw: String, expected: String) {
        #expect(GoodnotesLibrary.bestRecognitionCandidates(raw) == expected)
    }

    @Test(arguments: [
        ("Ab1", "*[Aa][Bb]1*"),
        ("Übung", "*[Üü][Bb][Uu][Nn][Gg]*"),
        ("ß", "*"),
        ("a*?[]%_", "*[Aa][*][?][[]]%_*"),
    ])
    func buildsCaseInsensitiveGlobPrefilter(word: String, expected: String) {
        #expect(GoodnotesLibrary.globPattern(word) == expected)
    }

    @Test func cutsSnippetAroundMatchCaseAndDiacriticInsensitive() {
        let text = String(repeating: "x", count: 300) + " Übung " + String(repeating: "y", count: 300)

        let snippet = GoodnotesLibrary.snippet(of: text, around: "ubung", radius: 5)

        #expect(snippet == "…xxxx Übung yyyy…")
    }

    @Test func flattensLinesAndFallsBackToPrefix() {
        #expect(GoodnotesLibrary.snippet(of: "a\nb", around: "a") == "a b")
        #expect(GoodnotesLibrary.snippet(of: "abcdef", around: "zzz", radius: 1) == "ab")
    }

    @Test func interpretsAllTimestampEncodings() {
        let date = Date(timeIntervalSince1970: 1_766_300_000)

        let unixSeconds = GoodnotesLibrary.format(date.timeIntervalSince1970)
        #expect(GoodnotesLibrary.format(date.timeIntervalSince1970 * 1000) == unixSeconds)
        #expect(GoodnotesLibrary.format(date.timeIntervalSinceReferenceDate) == unixSeconds)
        #expect(unixSeconds.hasPrefix("2025-12-2"))
    }

    @Test func reportsMissingTimestamps() {
        #expect(GoodnotesLibrary.format(nil) == "unknown")
        #expect(GoodnotesLibrary.format(0) == "unknown")
    }
}
