import Foundation

/// The switch in the settings that lets the `pastry` command read the history.
///
/// A file beside the history, and not one of the app's settings: every
/// program can change those with `defaults write`, also the ones of a
/// sandboxed app. Here the switch is as well protected as what it guards.
@MainActor
struct CommandLineAccess {
    var url = HistoryDatabase.defaultURL.deletingLastPathComponent().appending(path: "command-line-access")

    var isAllowed: Bool { FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) }

    func setAllowed(_ isAllowed: Bool) {
        do {
            if isAllowed {
                try HistoryDatabase.createDirectory(for: url)
                try Data().write(to: url)
            } else if self.isAllowed {
                try FileManager.default.removeItem(at: url)
            }
        } catch {
            let error = error as NSError
            Log.clipboard.error(
                "could not change the command's access: \(error.domain, privacy: .public) \(error.code)"
            )
        }
    }
}
