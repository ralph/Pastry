import AppKit
import SwiftUI

/// The window with the history, and the Dock icon that comes and goes with it.
///
/// An `NSWindow` of Pastry's own rather than a SwiftUI `Window` scene, as for
/// the settings: `openWindow` can only be reached from a view that already
/// exists, and Pastry starts without one.
@MainActor
final class HistoryWindowController: NSObject, NSWindowDelegate, NSMenuItemValidation {
    private(set) var window: NSWindow?
    /// Also while it is minimised or hidden: it is still there to go back to.
    private(set) var isOpen = false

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
        let window = self.window ?? makeWindow()
        self.window = window

        if !isOpen {
            isOpen = true
            model.selectNewest()
            // Before the window, or it opens without a menu bar.
            setActivationPolicy(.regular)
        }
        // Ignoring other apps, because Pastry is still an agent app when it
        // is asked for this; see `PreferencesWindowController.show()`.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func makeWindow() -> NSWindow {
        let content = NSHostingController(rootView: HistoryView(model: model))
        // The toolbar, the search field and the title are declared in the
        // view; without this they would stay there.
        content.sceneBridgingOptions = [.toolbars, .title]

        let window = NSWindow(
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
        // It is opened again from the menu, with everything still in place.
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
        isOpen = false
        setActivationPolicy(.accessory)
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

    func askAboutDraft(canSave: Bool) -> HistoryModel.LeavingDraft {
        // Quitting from the menu bar can bring this up behind other windows.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)

        let alert = NSAlert()
        alert.messageText = Strings.historyUnsavedTitle.text
        alert.informativeText = Strings.historyUnsavedMessage.text
        var answers: [HistoryModel.LeavingDraft] = []
        if canSave {
            alert.addButton(withTitle: Strings.historySave.text)
            answers.append(.save)
        }
        alert.addButton(withTitle: Strings.historyDiscard.text).hasDestructiveAction = true
        answers.append(.discard)
        alert.addButton(withTitle: Strings.historyCancel.text).keyEquivalent = "\u{1b}"
        answers.append(.stay)

        let index = alert.runModal().rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        return answers.indices.contains(index) ? answers[index] : .stay
    }
}
