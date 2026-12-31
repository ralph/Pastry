import Foundation
import Testing
@testable import Pastry

/// The command against real files in a temporary directory, with its output
/// going to files as well.
@Suite("CommandRunner")
@MainActor
final class CommandRunnerTests {
    private let directory = URL.temporaryDirectory.appending(path: "PastryTests-\(UUID().uuidString)/Pastry")

    deinit {
        try? FileManager.default.removeItem(at: directory.deletingLastPathComponent())
    }

    private var url: URL { directory.appending(path: "history.sqlite") }

    private struct Outcome {
        let code: Int32
        let output: String
        let errors: String

        func json() throws -> [String: Any] {
            try #require(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
        }
    }

    private func store(_ clips: [Clip]) {
        let database = HistoryDatabase(url: url)
        _ = database.load()
        #expect(database.save(clips))
    }

    private func run(_ arguments: String..., allowed: Bool = true, interactive: Bool = false) async throws -> Outcome {
        try await run(arguments, allowed: allowed, interactive: interactive)
    }

    private func run(_ arguments: [String], allowed: Bool = true, interactive: Bool = false) async throws -> Outcome {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        func file(_ name: String) throws -> (URL, FileHandle) {
            let url = directory.appending(path: name)
            try Data().write(to: url)
            return (url, try FileHandle(forWritingTo: url))
        }
        let access = CommandLineAccess(url: directory.appending(path: "access"))
        access.setAllowed(allowed)
        let (output, outputHandle) = try file("output")
        let (errors, errorHandle) = try file("errors")
        let code = await CommandRunner.run(
            arguments, reader: HistoryReader(url: url, access: access),
            terminal: Terminal(output: outputHandle, errors: errorHandle, isInteractive: interactive)
        )
        try outputHandle.close()
        try errorHandle.close()
        return Outcome(
            code: code, output: String(decoding: try Data(contentsOf: output), as: UTF8.self),
            errors: String(decoding: try Data(contentsOf: errors), as: UTF8.self)
        )
    }

    // MARK: - Arguments

    @Test("understands its arguments", arguments: [
        ([], .help), (["--help"], .help), (["list", "-h"], .help), (["help"], .help), (["--version"], .version),
        (["list"], .list(limit: 20)), (["list", "--json", "--limit", "5"], .list(limit: 5)), (["list", "--limit=5"], .list(limit: 5)),
        (["search", "a", "b"], .search(ClipSearch("a b")!, limit: 20)), (["search", "--limit", "3", "--", "--help"], .search(ClipSearch("--help")!, limit: 3)),
        (["show", "3"], .show(.number(3))),
        (["show", "E621E1F8-C36C-495A-93FC-0C247A3E6E5F"], .show(.id(UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!))),
    ] as [([String], CommandRunner.Command)])
    func understands(arguments: [String], command: CommandRunner.Command) throws {
        #expect(try CommandRunner.command(arguments) == command)
    }

    @Test("refuses wrong usage", arguments: [
        ["typo"], ["-v"], [""], ["list", "word"], ["list", "--limit"], ["list", "--limit", "0"], ["list", "--limit", "x"],
        ["list", "--limit="], ["list", "--wrong"], ["search"], ["search", " "], ["show"], ["show", "0"], ["show", "-1"],
        ["show", "first"], ["show", "1", "2"], ["show", "1", "--limit", "2"],
    ])
    func refuses(arguments: [String]) {
        #expect(throws: CommandRunner.UsageError.self) { try CommandRunner.command(arguments) }
    }

    @Test("wrong usage ends with 64, in the form that was asked for")
    func wrongUsage() async throws {
        let text = try await run("typo")
        #expect(text.code == 64)
        #expect(text.output.isEmpty)
        #expect(text.errors == "pastry: Unknown command “typo”. See pastry --help.\n")
        let json = try await run("typo", "--json")
        #expect(json.code == 64)
        #expect(try json.json()["error"] as? String == "Unknown command “typo”.")
    }

    // MARK: - Access

    @Test("reads nothing until the user allows it", arguments: [["list"], ["search", "secret"], ["show", "1"]])
    func accessIsOff(arguments: [String]) async throws {
        store([.fixture("a secret")])
        let text = try await run(arguments, allowed: false)
        #expect(text.code == 1)
        #expect(text.output.isEmpty)
        #expect(text.errors.contains("Settings… › Command Line Tool"))
        let json = try await run(arguments + ["--json"], allowed: false)
        #expect(json.code == 1)
        #expect(json.errors.isEmpty)
        #expect(try json.json().keys.sorted() == ["error", "schema"])
        #expect(json.output.contains("Settings… › Command Line Tool"))
        #expect(try await run("--help", allowed: false).code == 0)
        #expect(try await run("--version", allowed: false).code == 0)
    }

    @Test("the switch in the settings is what the command goes by")
    func switchInTheSettings() async throws {
        store([.fixture("text")])
        let access = CommandLineAccess(url: directory.appending(path: "access"))
        let preferences = Preferences(defaults: makeTestDefaults(), loginItem: FakeLoginItem(), commandLineAccess: access)
        let reader = HistoryReader(url: url, access: access)
        #expect(!preferences.allowsCommandLine)
        #expect(throws: HistoryReader.Failure.accessIsOff) { try reader.newest(5) }

        preferences.allowsCommandLine = true
        #expect(preferences.allowsCommandLine)
        #expect(try reader.newest(5).total == 1)
        #expect(Preferences(defaults: makeTestDefaults(), loginItem: FakeLoginItem(), commandLineAccess: access).allowsCommandLine)

        preferences.allowsCommandLine = false
        #expect(throws: HistoryReader.Failure.accessIsOff) { try reader.newest(5) }
    }

    @Test("the switch stays off if it cannot be stored")
    func switchThatFails() {
        let access = CommandLineAccess(url: URL(filePath: "/dev/null/access"))
        let preferences = Preferences(defaults: makeTestDefaults(), loginItem: FakeLoginItem(), commandLineAccess: access)
        preferences.allowsCommandLine = true
        #expect(!preferences.allowsCommandLine)
    }

    // MARK: - Reading

    @Test("lists the newest first, with their numbers")
    func lists() async throws {
        store((1...12).map { .fixture("clipping \($0)\nmore", app: $0 == 2 ? nil : "Safari") })
        let lines = try await run("list", "--limit", "10").output.split(separator: "\n")
        #expect(lines.count == 10)
        // In the time zone of whoever runs this.
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH:mm"
        #expect(lines[0].hasPrefix(" 1  \(format.string(from: Date(timeIntervalSince1970: 0)))  "))
        #expect(lines[0].hasSuffix("  Safari            clipping 1 more"))
        #expect(lines[1].contains("  –                 clipping 2 more"))
        #expect(lines[9].hasPrefix("10  "))
        #expect(try await run("list", "--limit", "10", interactive: true).output.hasSuffix("10 of 12. See more with --limit.\n"))
    }

    @Test("lists as JSON, without the whole texts")
    func listsAsJSON() async throws {
        let long = String(repeating: "x", count: 5_000)
        store([.fixture(long), .fixture("two", app: nil, at: 60)])
        let json = try await run("list", "--limit", "1", "--json").json()
        #expect(json["schema"] as? Int == 1)
        #expect(json["total"] as? Int == 2)
        let clippings = try #require(json["clippings"] as? [[String: Any]])
        #expect(clippings.count == 1)
        #expect(clippings[0]["bytes"] as? Int == 5_000)
        #expect((clippings[0]["preview"] as? String)?.count == 200)
        #expect(clippings[0]["id"] as? String == Clip.fixture(long).id.uuidString)
        #expect(clippings[0]["date"] as? String == "1970-01-01T00:00:00Z")
    }

    @Test("finds what the window finds, with the numbers of the whole history")
    func searches() async throws {
        store([.fixture("curl one", app: "Notes"), .fixture("other", app: "Terminal"), .fixture("a CURL two", app: "Terminal")])
        let found = try await run("search", "terminal", "curl")
        #expect(found.code == 0)
        #expect(found.output.hasPrefix("3  "))
        #expect(found.output.split(separator: "\n").count == 1)

        let nothing = try await run("search", "nowhere")
        #expect(nothing.code == 0)
        #expect(nothing.output.isEmpty)
    }

    @Test("shows the text as it is", arguments: ["no break", "a break\n", "\u{1b}[31mred\0end", "  Größe 👨‍👩‍👧\r\n"])
    func showsUnchanged(text: String) async throws {
        store([.fixture("newer"), .fixture(text)])
        let shown = try await run("show", "2")
        #expect(shown.code == 0)
        #expect(Data(shown.output.utf8) == Data(text.utf8))
        let byID = try await run("show", Clip.fixture(text).id.uuidString.lowercased(), "--json").json()
        let clipping = try #require(byID["clipping"] as? [String: Any])
        #expect(clipping["text"] as? String == text)
        #expect(clipping["number"] as? Int == 2)
        #expect(try await run("show", "2", interactive: true).output.hasSuffix("\n"))
    }

    @Test("a clipping cannot change the terminal of whoever looks at it", arguments: [
        ["list"], ["show", "1"], ["show", "1", "--json"], ["list", "--json"],
    ])
    func isHarmless(arguments: [String]) async throws {
        let text = "\u{1b}]52;c;eA==\u{7}\u{9b}2Jone\r\ntwo"
        store([.fixture(text, app: "\u{1b}[31mApp")])
        let output = try await run(arguments, interactive: true).output
        #expect(!output.unicodeScalars.contains { $0.properties.generalCategory == .control && $0 != "\n" })
        #expect(output.contains("two"))
        if arguments == ["show", "1"] { #expect(output == "]52;c;eA==2Jone\ntwo\n") }
        if arguments == ["show", "1", "--json"] {
            let json = try #require(try JSONSerialization.jsonObject(with: Data(output.utf8)) as? [String: Any])
            #expect((json["clipping"] as? [String: Any])?["text"] as? String == text)
        }
    }

    @Test("reads only the clippings it shows")
    func readsWhatItShows() async throws {
        store([.fixture("one"), .fixture("two"), .fixture("three")])
        let part = try HistoryDatabase.clips(in: url) { ids in
            #expect(ids == ["one", "two", "three"].map { Clip.fixture($0).id.uuidString })
            return 1..<2
        }
        #expect(part.clips.map(\.position) == [1])
        #expect(part.clips.map(\.clip) == [.fixture("two")])
        #expect(part.total == 3)
    }

    @Test("says that a clipping is not there")
    func missingClipping() async throws {
        store([.fixture("only")])
        let outcome = try await run("show", "2")
        #expect(outcome.code == 1)
        #expect(outcome.errors == "pastry: There is no such clipping.\n")
    }

    @Test("an empty or missing history is no failure")
    func emptyHistory() async throws {
        #expect(try await run("list").code == 0)
        #expect(!FileManager.default.fileExists(atPath: url.path(percentEncoded: false)), "the command creates nothing")
        store([])
        #expect(try await run("list", interactive: true).output == "No clippings.\n")
    }

    @Test("a history it cannot read is a failure, and stays as it is")
    func unreadableHistory() async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let damaged = Data(String(repeating: "not a database ", count: 100).utf8)
        try damaged.write(to: url)
        let outcome = try await run("list")
        #expect(outcome.code == 1)
        #expect(outcome.errors.contains("can't be read"))
        #expect(try Data(contentsOf: url) == damaged)
    }

    @Test("leaves a later version's history alone")
    func laterVersion() async throws {
        store([.fixture("text")])
        try SQLiteConnection(url: url).run("PRAGMA user_version = 99")
        #expect(try await run("list").code == 1)
    }

    @Test("reads while the app has the file open, and changes nothing")
    func readsBesideTheApp() async throws {
        let database = HistoryDatabase(url: url)
        _ = database.load()
        database.save([.fixture("first")])
        let before = try Data(contentsOf: url)
        #expect(try await run("show", "1").output == "first")
        #expect(try Data(contentsOf: url) == before)
        #expect(throws: SQLiteError.self) {
            try SQLiteConnection(url: url, isReadOnly: true).run("DELETE FROM clip")
        }
        #expect(database.save([.fixture("second"), .fixture("first")]))
        #expect(try await run("show", "1").output == "second")
    }
}
