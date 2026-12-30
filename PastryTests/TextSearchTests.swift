import Foundation
import Testing
@testable import Pastry

/// The rule is that `TextSearch` agrees with Foundation, so that is what these
/// ask, over texts chosen for the places where the short way has to give up.
@Suite("Text search")
struct TextSearchTests {
    private static let terms = [
        "e", "E", "fox", "FOX", "caf", "cafe", "café", "x", " ", "a b", "[]", "@", "`", "k", "ss", "fi", "\n", "\r", "é",
    ]
    private static let texts = [
        "", "e", "The quick brown fox", "THE FOX", "foxfo", "fofox", "a\nb", "a\r\nb", "a b", "{}", "[]", "@`",
        // An accent joins the letter before it, wherever the match ends.
        "cafe\u{301}", "cafe\u{301} cafe", "café", "CAFÉ", "e\u{301}", "fox\u{301}", "plain first, then é",
        // Letters outside ASCII that fold into it.
        "\u{212A}", "Straße", "ſſ", "\u{FB01}n", "\u{FF46}ox",
    ]

    @Test("agrees with Foundation ignoring case", arguments: terms, texts)
    func agreesIgnoringCase(term: String, text: String) {
        #expect(TextSearch(term, .ignoringCase).matches(text) == text.localizedCaseInsensitiveContains(term))
    }

    @Test("agrees with Foundation ignoring case and accents", arguments: terms, texts)
    func agreesStandard(term: String, text: String) {
        #expect(TextSearch(term, .standard).matches(text) == text.localizedStandardContains(term))
    }

    /// Text can reach the history from a text view, not stored as UTF-8.
    @Test("finds a term in bridged text")
    func bridgedText() {
        let text = NSMutableString(string: "The quick brown fox") as String
        #expect(TextSearch("FOX", .ignoringCase).matches(text))
        #expect(!TextSearch("dog", .ignoringCase).matches(text))
    }
}
