import Foundation

/// The executable is both the app and the `pastry` command: with a command as its first argument it answers
/// in the terminal, otherwise it is the app.
@main
enum Launcher {
    @MainActor static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        // The script sets this, so that `pastry -v` doesn't start the app.
        let isScripted = ProcessInfo.processInfo.environment["PASTRY_COMMAND"] != nil
        guard isScripted || isCommand(arguments) else {
            PastryApp.main()
            return
        }
        // Through a symbolic link, the executable doesn't belong to any app.
        guard Bundle.main.bundleIdentifier != nil else {
            Terminal.standard.printError("Link to Pastry.app/Contents/Resources/pastry instead of the executable.")
            exit(EX_USAGE)
        }
        // Without this, writing to a closed pipe would end the process.
        signal(SIGPIPE, SIG_IGN)
        let command = Task { await CommandRunner.run(arguments) }
        Interruption.cancels(command)
        Task { exit(await command.value) }
        dispatchMain()
    }

    /// Options with a single dash, such as `-AppleLanguages`, come from macOS and Xcode and are for the app. All else
    /// is for the command, so a mistyped word doesn't start a second Pastry.
    nonisolated static func isCommand(_ arguments: [String]) -> Bool {
        guard let first = arguments.first else { return false }
        return !first.hasPrefix("-") || first.hasPrefix("--") || first == "-h"
    }
}
