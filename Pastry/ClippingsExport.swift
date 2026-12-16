import AppKit
import UniformTypeIdentifiers

/// All Clippings → Export…: saves the joined history to a text file the user
/// picks.
///
/// The save panel is what grants the App Store build, which is sandboxed,
/// access to the file: `com.apple.security.files.user-selected.read-write`
/// in `Pastry-AppStore.entitlements` lets it write where the user chose,
/// and nowhere else.
@MainActor
enum ClippingsExport {
    static func save(_ text: String) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Strings.exportFileName.text + ".txt"

        // The menu activated Pastry to open, but an agent app gives that up
        // as soon as anything else is clicked, and a panel behind every
        // other window would look like the menu item did nothing.
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        do {
            try write(text, to: url)
        } catch {
            // The one failure the user has to hear about: the file they asked
            // for is not there. The system's own wording names the reason —
            // a full disk, a read-only volume — in their language.
            Log.clipboard.error("could not export the clippings: \(error.localizedDescription, privacy: .public)")
            NSAlert(error: error).runModal()
        }
    }

    /// UTF-8, the encoding every editor opens a `.txt` in without asking.
    /// Atomic, so a failure part-way leaves any file already there whole.
    /// Internal for the tests.
    static func write(_ text: String, to url: URL) throws {
        try Data(text.utf8).write(to: url, options: .atomic)
    }
}
