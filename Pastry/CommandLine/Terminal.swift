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
        let text = String(decoding: data, as: UTF8.self)
        return print(isInteractive ? Self.escapingControls(text) : text)
    }

    /// JSON escapes the control characters below the space itself, but not these. Terminals obey some of them.
    private static func escapingControls(_ json: String) -> String {
        json.unicodeScalars.reduce(into: "") { result, scalar in
            if (0x7F...0x9F).contains(scalar.value) {
                result += "\\u00" + String(scalar.value, radix: 16)
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
    }
}
