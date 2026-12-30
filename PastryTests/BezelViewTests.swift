import Testing
@testable import Pastry

@Suite("Bezel view")
@MainActor
struct BezelViewTests {
    @Test("splits a text into the lines it is drawn as", arguments: [
        ("", [""]),
        ("one", ["one"]),
        ("a\nb", ["a", "b"]),
        ("a\r\nb\rc", ["a", "b", "c"]),
        ("\n\na\n", ["", "", "a", ""]),
        ("a\r\n\r\nb", ["a", "", "b"]),
    ])
    func lines(text: String, expected: [String]) {
        #expect(BezelView.lines(of: text).map(String.init) == expected)
    }
}
