import AppKit
import UniformTypeIdentifiers

/// All Clippings: the whole history at once, pasted or saved to a file.
///
/// One home for the feature, so the format, the paste and the export are
/// read and changed together, and the parts that are not AppKit can be
/// tested.
@MainActor
enum AllClippings {
    /// Every clipping's text in the order it was copied, oldest first, one
    /// per line.
    ///
    /// By date rather than by position: choosing a clipping moves it to the
    /// top of the history without making it newer — `ClipStore.moveToTop(_:)`
    /// keeps its date — so the list is the order things were last used, not
    /// copied. Reversed before sorting so that clippings with the same date
    /// keep the history's own order, oldest first; the sort is stable.
    ///
    /// The whole history rather than the rows the menu shows: the submenu
    /// says all, and the display count only limits how many fit in a menu.
    nonisolated static func text(of clips: [Clip]) -> String {
        clips.reversed().sorted { $0.date < $1.date }.map(\.text).joined(separator: "\n")
    }

    /// Pastes the whole history, as one text, into `target`.
    ///
    /// Straight to the paster rather than through `ClipChoice`: the text is
    /// no clipping of the history, so there is nothing to promote. Nor does
    /// it become one, because the paste's own write is never captured — a
    /// history that grew a copy of itself on every use would double each
    /// time.
    static func paste(from store: ClipStore, with paster: Paster, into target: pid_t?) async -> PasteOutcome {
        await paster.paste(text(of: store.clips), into: target)
    }

    /// Asks where to save, then writes the clippings there.
    ///
    /// The save panel is also what lets the sandboxed App Store build write
    /// the file: `com.apple.security.files.user-selected.read-write` covers
    /// the one file the user picked, and nothing else.
    static func export(_ clips: [Clip]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = Strings.exportFileName.text + ".txt"

        // The menu activated Pastry to open, but an agent app gives that up
        // as soon as anything else is clicked, and a panel behind every other
        // window would look like the menu item did nothing.
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        Task {
            do {
                try await write(clips, to: url)
            } catch {
                // The code only: the error's description names the file and
                // its folder, and the log is readable by every process on the
                // Mac. The alert shows the user the whole of it.
                let error = error as NSError
                Log.clipboard.error(
                    "could not export the clippings: \(error.domain, privacy: .public) \(error.code)"
                )
                NSAlert(error: error).runModal()
            }
        }
    }

    private static let writes = DispatchQueue(label: "de.rvdh.Pastry.export")

    /// UTF-8, the encoding every editor opens a `.txt` in without asking;
    /// atomic, so a failure part-way leaves any file already there whole.
    ///
    /// On a queue of Pastry's own, for the reason `SystemClipboard.string()`
    /// reads on one: a write to a slow volume blocks its thread, and on the
    /// main actor that would stop the clipboard being watched while it ran.
    /// Internal for the tests.
    static func write(_ clips: [Clip], to url: URL) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            writes.async {
                continuation.resume(with: Result {
                    try Data(text(of: clips).utf8).write(to: url, options: .atomic)
                })
            }
        }
    }
}
