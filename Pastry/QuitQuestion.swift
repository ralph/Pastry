import AppKit

/// ⌘Q in one of Pastry's windows, and Quit in the main menu.
///
/// With a window open Pastry looks like any other app, and ⌘Q is easily
/// pressed to get rid of the window. That would stop it remembering what is
/// copied, which nobody notices before something is missing. So it asks.
///
/// Only here: Quit in the menu under the scissors and in the Dock is meant,
/// and logging out must not be held up. Those go to `terminate(_:)` directly.
@MainActor
struct QuitQuestion {
    enum Answer: Int {
        case closeWindows = 1, quit, cancel
    }

    /// In the order they are to be closed.
    let windows: () -> [NSWindow]
    var ask: @MainActor () -> Answer = Self.showAlert
    var terminate: () -> Void = { NSApp.terminate(nil) }

    func quit() {
        // Another question is waiting for its answer.
        guard NSApp.modalWindow == nil else { return }
        let open = windows().filter { $0.isVisible || $0.isMiniaturized }
        guard !open.isEmpty else { return terminate() }
        switch ask() {
        case .closeWindows: open.forEach { $0.performClose(nil) }
        case .quit: terminate()
        case .cancel: break
        }
    }

    private static func showAlert() -> Answer {
        // A ⌘Q held down a little too long must not answer the question.
        let monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { $0.isARepeat ? nil : $0 }
        defer { monitor.map(NSEvent.removeMonitor) }
        return Answer(rawValue: makeAlert().runModal().rawValue) ?? .cancel
    }

    static func makeAlert() -> NSAlert {
        let alert = NSAlert()
        alert.messageText = Strings.quitTitle.text
        alert.informativeText = Strings.quitMessage.text
        alert.addButton(withTitle: Strings.quitCloseWindow.text).tag = Answer.closeWindows.rawValue
        // ⌘Q once more, for whoever does want to quit.
        let quit = alert.addButton(withTitle: Strings.menuQuit.text)
        quit.tag = Answer.quit.rawValue
        quit.keyEquivalent = "q"
        quit.keyEquivalentModifierMask = .command
        let cancel = alert.addButton(withTitle: Strings.historyCancel.text)
        cancel.tag = Answer.cancel.rawValue
        cancel.keyEquivalent = "\u{1b}"
        return alert
    }
}
