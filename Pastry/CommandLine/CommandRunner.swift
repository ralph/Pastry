import Foundation

/// The commands: only the arguments, the output and the exit codes. What they read comes from `HistoryReader`.
@MainActor enum CommandRunner {
    nonisolated struct UsageError: Error, Equatable { let message: String }

    // The JSON is an interface for scripts and agents: raise `schema` before changing or removing a key.
    nonisolated static let schema = 1

    /// A clipping in a list. Not the whole text, which can be megabytes: that is what `show` is for.
    nonisolated struct Summary: Encodable {
        let number: Int
        let id: String
        let app: String?
        let date: Date
        let preview: String
        let bytes: Int
    }

    nonisolated struct ListReport: Encodable {
        let schema = CommandRunner.schema
        /// How many there are without the limit.
        let total: Int
        let clippings: [Summary]
    }

    nonisolated struct Clipping: Encodable {
        let number: Int
        let id: String
        let app: String?
        let date: Date
        let text: String
    }

    nonisolated struct ShowReport: Encodable {
        let schema = CommandRunner.schema
        let clipping: Clipping
    }

    /// Printed instead of a report if there is none.
    nonisolated struct ErrorReport: Encodable {
        let schema = CommandRunner.schema
        let error: String
    }

    nonisolated static let defaultLimit = 20

    nonisolated static let help = """
    Read the clipboard history that Pastry keeps. Never changes it.

    Usage:
      pastry list [--limit <n>] [--json]            The newest clippings.
      pastry search <word>... [--limit <n>] [--json]
                                                    Those with all the words in the text or the app's name.
      pastry show <number|id> [--json]              The whole text of a clipping.
      pastry --help | --version

    1 is the newest clipping. The numbers shift with every copy; the ids in the JSON stay.
    To copy a clipping again: pastry show 3 | pbcopy
    Texts are unchanged in the JSON, and when show writes to a file or a program. In a terminal window,
    control characters are left out.

    Options:
      --limit <n>  Show at most this many. Default: \(defaultLimit).
      --json       Print one JSON object instead of text.
      --           What follows is no option: pastry search -- --force

    Access is off until the user turns it on in Pastry: Settings… › Command Line Tool.

    Exit codes:
      0    worked, also if a search finds nothing
      1    failed: access is off, no such clipping, or the history can't be read
      64   wrong usage
      130  cancelled
    """

    enum Command: Equatable {
        case help, version
        case list(limit: Int)
        case search(ClipSearch, limit: Int)
        case show(HistoryReader.Reference)
    }

    /// Returns the exit code.
    static func run(
        _ arguments: [String], reader: HistoryReader = HistoryReader(), terminal: Terminal = .standard
    ) async -> Int32 {
        let isJSON = options(of: arguments).contains("--json")
        do {
            switch try command(arguments) {
            case .help:
                terminal.print(help)
                return EXIT_SUCCESS
            case .version:
                let info = Bundle.main.infoDictionary
                terminal.print("pastry \(info?["CFBundleShortVersionString"] ?? "") (\(info?["CFBundleVersion"] ?? ""))")
                return EXIT_SUCCESS
            case .list(let limit):
                return print(try reader.newest(limit), isJSON: isJSON, to: terminal)
            case .search(let search, let limit):
                return print(try await reader.entries(matching: search, limit: limit), isJSON: isJSON, to: terminal)
            case .show(let reference):
                return print(try reader.entry(reference), isJSON: isJSON, to: terminal)
            }
        } catch {
            let usage = error as? UsageError
            let message = usage?.message ?? words(for: error)
            if isJSON {
                terminal.print(json: ErrorReport(error: message))
            } else {
                terminal.printError(usage == nil ? message : "\(message) See pastry --help.")
            }
            return usage == nil ? EXIT_FAILURE : EX_USAGE
        }
    }

    private static func words(for error: any Error) -> String {
        switch error as? HistoryReader.Failure {
        case .accessIsOff:
            "Access to the clipboard history is off. The user can turn it on in Pastry: Settings… › Command Line Tool."
        case .notFound: "There is no such clipping."
        case .unreadable, nil: "The history can't be read. Opening Pastry may help."
        }
    }

    // MARK: - Arguments

    /// What stands before `--`.
    private static func options(of arguments: [String]) -> ArraySlice<String> {
        arguments.prefix { $0 != "--" }
    }

    static func command(_ arguments: [String]) throws -> Command {
        let options = options(of: arguments)
        if options.contains("--help") || options.contains("-h") || arguments.first == "help" { return .help }

        guard let name = arguments.first else { return .help }
        switch name {
        case "--version": return .version
        case "list", "search", "show": break
        default: throw UsageError(message: "Unknown command “\(name)”.")
        }

        var words: [String] = []
        var limit: Int?
        var rest = arguments.dropFirst()
        while let argument = rest.popFirst() {
            switch argument {
            case "--":
                words += rest
                rest = []
            case "--json": break
            case "--limit": limit = try self.limit(rest.popFirst())
            case _ where argument.hasPrefix("--limit="): limit = try self.limit(String(argument.dropFirst("--limit=".count)))
            case _ where argument.hasPrefix("-"): throw UsageError(message: "Unknown option “\(argument)”.")
            default: words.append(argument)
            }
        }

        switch name {
        case "list":
            guard words.isEmpty else { throw UsageError(message: "list takes no words. Did you mean search?") }
            return .list(limit: limit ?? defaultLimit)
        case "search":
            guard let search = ClipSearch(words.joined(separator: " ")) else {
                throw UsageError(message: "Name at least one word.")
            }
            return .search(search, limit: limit ?? defaultLimit)
        default:
            guard limit == nil else { throw UsageError(message: "show takes no --limit.") }
            guard words.count == 1 else { throw UsageError(message: "Name one clipping, by its number or id.") }
            if let number = Int(words[0]), number > 0 { return .show(.number(number)) }
            if let id = UUID(uuidString: words[0]) { return .show(.id(id)) }
            throw UsageError(message: "“\(words[0])” is neither a number nor an id.")
        }
    }

    private static func limit(_ value: String?) throws -> Int {
        guard let limit = value.flatMap({ Int($0) }), limit > 0 else {
            throw UsageError(message: "--limit needs a number from 1.")
        }
        return limit
    }

    // MARK: - Output

    private static func print(_ excerpt: HistoryReader.Excerpt, isJSON: Bool, to terminal: Terminal) -> Int32 {
        let entries = excerpt.entries
        if isJSON {
            let clippings = entries.map { entry in
                Summary(
                    number: entry.number, id: entry.clip.id.uuidString, app: entry.clip.appName, date: entry.clip.date,
                    preview: entry.clip.singleLine(limit: 200), bytes: entry.clip.text.utf8.count
                )
            }
            return terminal.print(json: ListReport(total: excerpt.total, clippings: clippings)) ? EXIT_SUCCESS : 130
        }

        // The numbers rise, so the last is the widest.
        let width = String(entries.last?.number ?? 0).count
        for entry in entries {
            guard terminal.print(line(for: entry, numberWidth: width)) else { return 130 }
        }
        if terminal.isInteractive {
            if entries.isEmpty {
                terminal.print("No clippings.")
            } else if entries.count < excerpt.total {
                terminal.print("\(entries.count) of \(excerpt.total). See more with --limit.")
            }
        }
        return EXIT_SUCCESS
    }

    private static func print(_ entry: HistoryReader.Entry, isJSON: Bool, to terminal: Terminal) -> Int32 {
        let clip = entry.clip
        if isJSON {
            let clipping = Clipping(
                number: entry.number, id: clip.id.uuidString, app: clip.appName, date: clip.date, text: clip.text
            )
            return terminal.print(json: ShowReport(clipping: clipping)) ? EXIT_SUCCESS : 130
        }
        // As it is, so that `| pbcopy` gives back the same text.
        guard terminal.isInteractive else { return terminal.write(clip.text) ? EXIT_SUCCESS : 130 }
        let text = harmless(clip.text, keeping: ["\n", "\t"])
        // Or the prompt would follow it.
        return terminal.write(text.hasSuffix("\n") ? text : text + "\n") ? EXIT_SUCCESS : 130
    }

    static func line(for entry: HistoryReader.Entry, numberWidth: Int) -> String {
        let number = String(entry.number)
        let app = printable(entry.clip.appName ?? "–", limit: 16)
        return [
            String(repeating: " ", count: max(0, numberWidth - number.count)) + number,
            entry.clip.date.formatted(dateFormat),
            app + String(repeating: " ", count: max(0, 16 - app.count)),
            printable(entry.clip.text, limit: 80),
        ].joined(separator: "  ")
    }

    /// In the user's time zone, but not in their language: the same for every script.
    private static let dateFormat = Date.VerbatimFormatStyle(
        format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits) \(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased)):\(minute: .twoDigits)",
        timeZone: .current, calendar: Calendar(identifier: .gregorian)
    )

    /// On one line.
    private static func printable(_ text: String, limit: Int) -> String {
        harmless(text.singleLine(limit: limit))
    }

    /// Without control characters: a clipping can hold sequences that change the terminal, or its clipboard.
    private static func harmless(_ text: String, keeping kept: Set<Unicode.Scalar> = []) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter {
            $0.properties.generalCategory != .control || kept.contains($0)
        }))
    }
}
