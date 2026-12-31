import Foundation
import Testing
@testable import Pastry

@Suite("Strings")
struct StringsTests {
    // MARK: - The catalog as source

    /// Read once for the whole suite. Swift Testing makes a fresh instance
    /// per test case, and the parameterized test below has 34 of them, so a
    /// stored property or a throwing initialiser would read the file 34 times
    /// over. A `Result` rather than `try!` so a failure to read it is
    /// reported as a test failure with its own error rather than a crash.
    private static let loaded = Result { try loadCatalog() }

    static func catalog() throws -> Catalog { try loaded.get() }

    /// Reads `Localizable.xcstrings` out of the repository.
    ///
    /// From source rather than from the built bundle, because compiling it
    /// throws away everything worth asserting: whether a translation is
    /// finished, its comment, and that the languages were ever meant to stay
    /// in step.
    ///
    /// Anchored on the directory holding `Pastry.xcodeproj` rather than on a
    /// count of levels above this file, so moving this file into a
    /// subdirectory — free, under the project's synchronized folder groups —
    /// does not turn into an unreadable path.
    static func loadCatalog() throws -> Catalog {
        var directory = URL(filePath: #filePath).deletingLastPathComponent()
        while directory.path != "/" {
            let project = directory.appending(path: "Pastry.xcodeproj")
            if FileManager.default.fileExists(atPath: project.path) {
                let url = directory.appending(path: "Pastry/Localizable.xcstrings")
                return try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: url))
            }
            directory = directory.deletingLastPathComponent()
        }
        throw CatalogNotFound()
    }

    struct CatalogNotFound: Error, CustomStringConvertible {
        var description: String {
            "no directory above \(#filePath) holds Pastry.xcodeproj"
        }
    }

    struct Catalog: Decodable {
        let sourceLanguage: String
        let strings: [String: Entry]

        /// The languages the catalog carries, derived rather than listed: a
        /// hardcoded list would only ever prove the languages somebody
        /// remembered to add to it, so a third language half-translated would
        /// pass every test in this file.
        var languages: Set<String> {
            Set(strings.values.flatMap(\.localizations.keys))
        }

        struct Entry: Decodable {
            let comment: String?
            let localizations: [String: Localization]
        }

        struct Localization: Decodable {
            let stringUnit: Unit?
            let variations: Variations?

            /// Every piece of text in this localization: the one string, or
            /// one per variation. Recurses, so a plural nested inside a device
            /// variation — which this catalog has none of yet — is collected
            /// rather than read as no text at all.
            var units: [Unit] {
                if let stringUnit { return [stringUnit] }
                return (variations?.all ?? []).flatMap(\.units)
            }
        }

        struct Variations: Decodable {
            let plural: [String: Localization]?
            let device: [String: Localization]?

            var all: [Localization] {
                Array((plural ?? [:]).values) + Array((device ?? [:]).values)
            }
        }

        struct Unit: Decodable {
            let state: String
            let value: String
        }
    }

    /// The languages the built app actually ships, which is the other half of
    /// the pair `languagesAgree` holds together.
    ///
    /// If this disagrees with the catalog straight after a language was
    /// *removed* from it, suspect the build before the code: an incremental
    /// build leaves the dropped `.lproj` behind in the product, and a clean
    /// one settles it.
    static var shippedLanguages: Set<String> {
        // Base is a storyboard-era placeholder, not a language.
        Set(Strings.bundle.localizations).subtracting(["Base"])
    }

    @Test("the catalog and the built app ship the same languages")
    func languagesAgree() throws {
        let catalog = try Self.catalog()
        #expect(catalog.languages == Self.shippedLanguages)
        #expect(catalog.languages.contains(catalog.sourceLanguage))
        // Guards against the derivation going empty and quietly making every
        // sweep below vacuous, and against the localization being dropped.
        #expect(catalog.languages.count > 1, "only \(catalog.languages) — the app is meant to be localized")
    }

    @Test("the catalog holds exactly the strings the code declares, in English")
    func catalogMatchesCode() throws {
        let catalog = try Self.catalog()
        #expect(catalog.sourceLanguage == "en")
        let declared = Set(Strings.allCases.map(\.rawValue))
        // Xcode reads the texts for Shortcuts from literals in the source, and
        // the key of an action's summary is always its English text.
        let present = Set(catalog.strings.keys.filter { !$0.hasPrefix("intent.") && !$0.contains("${") })
        #expect(
            declared.subtracting(present).sorted() == [],
            "declared in Strings but missing from the catalog"
        )
        #expect(
            present.subtracting(declared).sorted() == [],
            "in the catalog but unused — delete it or add the case"
        )
    }

    /// Only the state. Whether a string is *present* in a language is what
    /// `resolvesInEveryLanguage` proves from the compiled bundle, and a
    /// string left `needs_review` resolves perfectly well, so its state is
    /// the one thing only the source can answer.
    @Test("every translation is finished, not left needing review")
    func everyTranslationFinished() throws {
        let catalog = try Self.catalog()
        for (key, entry) in catalog.strings {
            for language in catalog.languages {
                let units = entry.localizations[language]?.units ?? []
                #expect(!units.isEmpty, "\(key) has no text in \(language)")
                for unit in units {
                    #expect(unit.state == "translated", "\(key) in \(language): \(unit.state)")
                }
            }
        }
    }

    @Test("every string is commented, so a translator knows where it lands")
    func everyStringCommented() throws {
        for (key, entry) in try Self.catalog().strings {
            #expect(entry.comment?.isEmpty == false, "\(key) has no comment")
        }
    }

    /// A translation that drops a placeholder does not fail to build; it
    /// shows the wrong thing, or crashes `String(format:)` on the argument it
    /// no longer has a slot for.
    ///
    /// Every plural form is checked on its own against the source, rather
    /// than all of them unioned into one set. Unioned, a German singular that
    /// lost its `%lld` passed as long as the plural kept it — and nothing
    /// else caught it, because the one test that formats a count formats it
    /// in whichever language the suite is running, so on an English machine
    /// the German singular was never looked at.
    ///
    /// Per form rather than form-for-form, because plural categories are not
    /// the same in every language: Polish has four where English has two, and
    /// each of the four has to carry the number.
    @Test("every form of a translation keeps the placeholders of its source")
    func placeholdersSurviveTranslation() throws {
        let catalog = try Self.catalog()
        for (key, entry) in catalog.strings {
            guard let source = entry.localizations[catalog.sourceLanguage] else { continue }
            let expected = Self.placeholders(in: source.units)
            // The source's own forms have to agree before they can be a yardstick.
            for unit in source.units {
                #expect(
                    Self.placeholders(in: [unit]) == expected,
                    "\(key) in \(catalog.sourceLanguage): its forms disagree on placeholders"
                )
            }
            for language in catalog.languages where language != catalog.sourceLanguage {
                guard let localization = entry.localizations[language] else { continue }
                for unit in localization.units {
                    #expect(
                        Self.placeholders(in: [unit]) == expected,
                        "\(key) in \(language): \(unit.value.debugDescription) lacks the placeholders of its \(catalog.sourceLanguage) source"
                    )
                }
            }
        }
    }

    /// Compiled once rather than per call: `placeholders(in:)` runs twice for
    /// every string in the catalog.
    private static let placeholderPattern = try! NSRegularExpression(
        pattern: "%(?:\\d+\\$)?[-+ #0]*\\d*(?:\\.\\d+)?(?:hh|h|ll|l|q|z|t|j)?[@dDiuUxXoOfFeEgGaAcCsSp%]"
    )

    /// The distinct `printf` specifiers across a set of units, as a sorted
    /// list. A set, not a sequence: a plural's forms repeat the same
    /// placeholder, and a translation may legitimately reorder positional
    /// ones.
    static func placeholders(in units: [Catalog.Unit]) -> [String] {
        var found: Set<String> = []
        for unit in units {
            let text = unit.value
            let range = NSRange(text.startIndex..., in: text)
            for match in placeholderPattern.matches(in: text, range: range) {
                guard let matched = Range(match.range, in: text) else { continue }
                found.insert(String(text[matched]))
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

    /// Driven off the built app's own languages rather than the catalog's, so
    /// this half needs no source tree — and so it reads the file nothing more
    /// than `languagesAgree` already requires.
    @Test("every string resolves in every language", arguments: Strings.allCases)
    func resolvesInEveryLanguage(string: Strings) throws {
        let languages = Self.shippedLanguages
        #expect(!languages.isEmpty, "the built app ships no localizations")
        for language in languages {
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
}
