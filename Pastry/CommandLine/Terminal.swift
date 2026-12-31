import Foundation

/// Where a command writes.
nonisolated struct Terminal {
    let output: FileHandle
    let errors: FileHandle
    /// The output goes into a window, not into a file or another program.
    let isInteractive: Bool

    static let standard = Terminal(output: .standardOutput, errors: .standardError, isInteractive: isatty(STDOUT_FILENO) == 1)

    /// Returns false if nobody reads the output anymore, as after `| head -1`. `Launcher` ignores SIGPIPE for this.
    @discardableResult
    func print(_ line: String) -> Bool {
        write(line + "\n")
    }

    /// Without a line break. Returns false like `print(_:)`.
    @discardableResult
    func write(_ text: String) -> Bool {
        (try? output.write(contentsOf: Data(text.utf8))) != nil
    }

    func printError(_ line: String) {
        try? errors.write(contentsOf: Data("\(CommandLineTool.name): \(line)\n".utf8))
    }

    /// One line for programs, indented for people. Returns false like `print(_:)`.
    @discardableResult
    func print(json value: some Encodable) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        if isInteractive { encoder.outputFormatting.insert(.prettyPrinted) }
        guard let data = try? encoder.encode(value) else { return false }
        return print(String(decoding: data, as: UTF8.self))
    }
}

/// Ctrl-C, `kill` and a closed terminal window cancel the command's task instead of ending the process at once, so
/// the command can finish what it is writing.
@MainActor enum Interruption {
    private static var sources: [any DispatchSourceSignal] = []

    static func cancels(_ command: Task<Int32, Never>) {
        for number in [SIGINT, SIGTERM, SIGHUP] {
            signal(number, SIG_IGN)
            let source = DispatchSource.makeSignalSource(signal: number, queue: .main)
            source.setEventHandler { command.cancel() }
            source.resume()
            sources.append(source)
        }
    }
}
