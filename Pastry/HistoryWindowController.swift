import AppKit
import SwiftUI

/// Answers ⌘W itself. SwiftUI adds File › Close only once a menu has been
/// opened, and until then the shortcut would do nothing.
private final class HistoryWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if super.performKeyEquivalent(with: event) { return true }
        let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
        guard modifiers == .command, event.charactersIgnoringModifiers?.lowercased() == "w" else { return false }
        performClose(nil)
        return true
    }
}

/// The window with the history, and the Dock icon that comes and goes with it.
///
/// An `NSWindow` of Pastry's own rather than a SwiftUI `Window` scene, as for
/// the settings: `openWindow` can only be reached from a view that already
/// exists, and Pastry starts without one.
@MainActor
final class HistoryWindowController: NSObject, NSWindowDelegate, NSMenuItemValidation {
    /// Only while it is open. Kept any longer, it would go on following the
    /// history, and hold the text it shows.
    private(set) var window: NSWindow?
    /// Also while it is minimised or hidden: it is still there to go back to.
    var isOpen: Bool { window != nil }

    private let model: HistoryModel
    private let setActivationPolicy: (NSApplication.ActivationPolicy) -> Void

    init(
        model: HistoryModel,
        setActivationPolicy: @escaping (NSApplication.ActivationPolicy) -> Void = {
            NSApp.setActivationPolicy($0)
        }
    ) {
        self.model = model
        self.setActivationPolicy = setActivationPolicy
        super.init()
    }

    func show() {
        if !isOpen {
            window = makeWindow()
            model.selectNewest()
            // Before the window, or it opens without a menu bar.
            setActivationPolicy(.regular)
        }
        // Ignoring other apps, because Pastry is still an agent app when it
        // is asked for this; see `PreferencesWindowController.show()`.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let content = NSHostingController(rootView: HistoryView(model: model))
        // The toolbar, the search field and the title are declared in the
        // view; without this they would stay there.
        content.sceneBridgingOptions = [.toolbars, .title]

        let window = HistoryWindow(
            contentRect: .zero,
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.contentViewController = content
        window.setContentSize(NSSize(width: 900, height: 560))
        window.toolbarStyle = .unified
        window.tabbingMode = .disallowed
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.center()
        // Not under tests, which would leave their frame in the settings.
        if !AppEnvironment.isRunningTests { window.setFrameAutosaveName("PastryHistory") }
        window.delegate = self
        return window
    }

    // MARK: - NSWindowDelegate

    func windowDidBecomeKey(_ notification: Notification) { model.isWindowKey = true }

    func windowDidResignKey(_ notification: Notification) { model.isWindowKey = false }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        model.finishEditing()
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        model.isWindowKey = false
        // Or every copy from now on would be searched for nothing.
        model.query = ""
        let wasActive = NSApp.isActive
        setActivationPolicy(.accessory)

        // Giving up the Dock icon gives up the front as well, and would leave
        // an open Settings window behind whatever is there.
        let closing = notification.object as? NSWindow
        if wasActive, let other = NSApp.windows.first(where: {
            $0 !== closing && $0.isVisible && $0.styleMask.contains(.titled)
        }) {
            NSApp.activate(ignoringOtherApps: true)
            other.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: - ⌘C

    /// Edit › Copy, when nothing in the window has answered it: the list has
    /// the focus, and what is selected there is a clipping. In the text and
    /// in the search field it copies the selected text, as anywhere.
    @objc func copy(_ sender: Any?) {
        model.putOnClipboard()
    }

    func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        menuItem.action != #selector(copy(_:)) || model.actionableClip != nil
    }

    // MARK: - Unsaved changes

    func askAboutDraft() -> HistoryModel.LeavingDraft {
        // Quitting from the menu bar can bring this up behind other windows.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)

        let alert = NSAlert()
        alert.messageText = Strings.historyUnsavedTitle.text
        alert.informativeText = Strings.historyUnsavedMessage.text
        func addButton(_ title: Strings, _ answer: HistoryModel.LeavingDraft) -> NSButton {
            let button = alert.addButton(withTitle: title.text)
            button.tag = answer.rawValue
            return button
        }
        if model.canSave { _ = addButton(.historySave, .save) }
        addButton(.historyDiscard, .discard).hasDestructiveAction = true
        addButton(.historyCancel, .stay).keyEquivalent = "\u{1b}"
        return HistoryModel.LeavingDraft(rawValue: alert.runModal().rawValue) ?? .stay
    }
}
