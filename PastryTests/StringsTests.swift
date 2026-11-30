import Foundation
import Testing
@testable import Pastry

@Suite("Strings")
struct StringsTests {
    /// The languages the app ships. Adding one here fails every test below
    /// until the catalog has it, which is the point.
    static let languages = ["en", "de"]

    // MARK: - The catalog as source

    /// Reads `Localizable.xcstrings` out of the repository.
    ///
    /// From source rather than from the built bundle, because compiling it
    /// throws away everything worth asserting: which language a string came
    /// from, whether its translation is finished, and that two languages were
    /// ever meant to stay in step. Located relative to this file, since that
    /// is the one path a test can always be sure of.
    static func loadCatalog() throws -> Catalog {
        let url = URL(filePath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Pastry/Localizable.xcstrings")
        return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
    }

    struct Catalog: Decodable {
        let sourceLanguage: String
        let strings: [String: Entry]

        struct Entry: Decodable {
            let comment: String?
            let localizations: [String: Localization]
        }

        struct Localization: Decodable {
            let stringUnit: Unit?
            let variations: Variations?

            /// Every piece of text in this localization: the one string, or
            /// one per plural form. Flattened so a test does not have to care
            /// which shape an entry took.
            var units: [Unit] {
                if let stringUnit { return [stringUnit] }
                return (variations?.plural ?? [:]).values.map(\.stringUnit)
            }
        }

        struct Variations: Decodable {
            let plural: [String: Plural]?
            struct Plural: Decodable { let stringUnit: Unit }
        }

        struct Unit: Decodable {
            let state: String
            let value: String
        }
    }

    @Test("the catalog holds exactly the strings the code declares")
    func catalogMatchesCode() throws {
        let catalog = try Self.loadCatalog()
        let declared = Set(Strings.allCases.map(\.rawValue))
        let present = Set(catalog.strings.keys)
        #expect(
            declared.subtracting(present).sorted() == [],
            "declared in Strings but missing from the catalog"
        )
        #expect(
            present.subtracting(declared).sorted() == [],
            "in the catalog but unused — delete it or add the case"
        )
    }

    @Test("English is the source language")
    func sourceLanguage() throws {
        #expect(try Self.loadCatalog().sourceLanguage == "en")
    }

    @Test("every string is finished in every language")
    func everyStringTranslated() throws {
        for (key, entry) in try Self.loadCatalog().strings {
            for language in Self.languages {
                guard let localization = entry.localizations[language] else {
                    Issue.record("\(key) has no \(language)")
                    continue
                }
                let units = localization.units
                #expect(!units.isEmpty, "\(key) has no text in \(language)")
                for unit in units {
                    #expect(unit.state == "translated", "\(key) in \(language): \(unit.state)")
                    #expect(!unit.value.isEmpty, "\(key) in \(language) is empty")
                }
            }
        }
    }

    @Test("every string is commented, so a translator knows where it lands")
    func everyStringCommented() throws {
        for (key, entry) in try Self.loadCatalog().strings {
            #expect(entry.comment?.isEmpty == false, "\(key) has no comment")
        }
    }

    /// A translation that drops a placeholder does not fail to build; it
    /// shows the wrong thing, or crashes `String(format:)` on the argument it
    /// no longer has a slot for.
    @Test("a translation keeps the placeholders of its source")
    func placeholdersSurviveTranslation() throws {
        for (key, entry) in try Self.loadCatalog().strings {
            guard let source = entry.localizations["en"] else { continue }
            let expected = Self.placeholders(in: source.units)
            for language in Self.languages where language != "en" {
                guard let localization = entry.localizations[language] else { continue }
                #expect(
                    Self.placeholders(in: localization.units) == expected,
                    "\(key) in \(language) does not have the placeholders of its English source"
                )
            }
        }
    }

    /// The distinct `printf` specifiers across a set of units, as a sorted
    /// list. A set, not a sequence: a plural's forms repeat the same
    /// placeholder, and a translation may legitimately reorder positional
    /// ones.
    static func placeholders(in units: [Catalog.Unit]) -> [String] {
        let pattern = "%(?:\\d+\\$)?[-+ #0]*\\d*(?:\\.\\d+)?(?:hh|h|ll|l|q|z|t|j)?[@dDiuUxXoOfFeEgGaAcCsSp%]"
        let regex = try! NSRegularExpression(pattern: pattern)
        var found: Set<String> = []
        for unit in units {
            let text = unit.value
            for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let range = Range(match.range, in: text) else { continue }
                found.insert(String(text[range]))
            }
        }
        return found.sorted()
    }

    // MARK: - The catalog as the app sees it

    /// One language's compiled strings, as a bundle of their own.
    ///
    /// Pinning the language is the whole point: the suite runs in whatever
    /// language the machine is set to, so looking a string up through
    /// `Strings.text` would only ever prove one of them is present.
    static func bundle(for language: String) throws -> Bundle {
        let path = try #require(
            Strings.bundle.path(forResource: language, ofType: "lproj"),
            "the built app has no \(language).lproj"
        )
        return try #require(Bundle(path: path))
    }

    @Test("every string resolves in every language", arguments: Strings.allCases)
    func resolvesInEveryLanguage(string: Strings) throws {
        for language in Self.languages {
            let resolved = try Self.bundle(for: language)
                .localizedString(forKey: string.rawValue, value: nil, table: Strings.table)
            // A lookup that misses hands back the key, which is how an
            // untranslated string reaches a user: as "settings.window.title".
            #expect(resolved != string.rawValue, "\(string.rawValue) is missing from \(language)")
            #expect(!resolved.isEmpty, "\(string.rawValue) is empty in \(language)")
        }
    }

    // MARK: - Resolution

    @Test("a count picks its own plural form")
    func countPicksAPluralForm() {
        let one = Strings.settingsClippingsValue.text(count: 1)
        let many = Strings.settingsClippingsValue.text(count: 2)
        #expect(one.contains("1"))
        #expect(many.contains("2"))
        // Compared with the numbers taken out, so this is about the words
        // around them rather than about 1 differing from 2 — and so it holds
        // in whichever language the suite happens to run in.
        #expect(
            one.replacingOccurrences(of: "1", with: "")
                != many.replacingOccurrences(of: "2", with: "")
        )
    }

    @Test("positional arguments land in the text")
    func positionalArgumentsLand() {
        let text = Strings.bezelPosition.text(3, 17)
        #expect(text.contains("3"))
        #expect(text.contains("17"))
        #expect(!text.contains("%"))
    }

    @Test("a plain string comes back with nothing left to fill in")
    func plainStringNeedsNoArguments() {
        #expect(!Strings.menuClearAll.text.isEmpty)
        #expect(!Strings.menuClearAll.text.contains("%"))
        #expect(Strings.menuClearAll.text != Strings.menuClearAll.rawValue)
    }
}
