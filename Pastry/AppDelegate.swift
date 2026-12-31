import AppIntents
import AppKit

/// Owns the menu-bar status item and the clipboard capture pipeline.
///
/// The status item is AppKit rather than SwiftUI's `MenuBarExtra` by choice: a
/// search field inside a menu needs a custom-view `NSMenuItem`, which
/// `MenuBarExtra(.menu)` cannot express, and the search field arrives in a
/// later feature. See the design spec under docs/superpowers/specs/.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private(set) var statusItem: NSStatusItem?
    /// Retained here because NSMenu's delegate and NSMenuItem's target are both
    /// weak, so nothing else keeps the menu's controller alive.
    private var statusMenu: StatusMenu?
    let store = ClipStore()
    let historyModel: HistoryModel
    private let clippingActions: ClippingActions
    private let historyWindow: HistoryWindowController
    private var clipboardCorrection: ClipboardCorrection?
    private let history = HistoryDatabase()
    /// Nothing reads this; it is here to own the monitor. The poll task holds
    /// it weakly and gives up the loop the moment it is gone, so a strong
    /// reference has to live somewhere. The paster's write closure captures
    /// it too, which is a second owner rather than a reason to drop this one.
    private var monitor: ClipboardMonitor?
    private(set) var paster: Paster?
    private var bezel: BezelController?
    private var hotKey: HotKey?
    private(set) var preferences: Preferences?
    private var preferencesWindow: PreferencesWindowController?
    /// Settings first: closing the history looks for another window to bring
    /// to the front.
    private(set) lazy var quitQuestion = QuitQuestion(windows: { [weak self] in
        [self?.preferencesWindow?.window, self?.historyWindow.window].compactMap(\.self)
    })
    /// Whatever was active when the menu opened, so focus can go back to it.
    private var previousApp: NSRunningApplication?
    /// The same thing as a process, for the paste to compare against, and
    /// kept separately because `menuDidClose` clears `previousApp`.
    ///
    /// Deliberately not cleared: whether AppKit closes the menu before or
    /// after it dispatches the row's action is not documented, and two
    /// independent reports say the close comes first. Nothing here depends
    /// on the answer — `menuWillOpen` sets this, and the menu's own callback
    /// is what reads it.
    private var appBeforeTheMenu: pid_t?
    /// Whether the history window was hidden, with ⌘H, when the menu opened.
    private var wasWindowHidden = false
    /// True between cancelling the menu and the reopen we asked for.
    private var isReopeningMenu = false

    override init() {
        historyModel = HistoryModel(store: store)
        historyWindow = HistoryWindowController(model: historyModel)
        let clippingActions = ClippingActions(store: store)
        self.clippingActions = clippingActions
        super.init()
        // Here, because macOS can start Pastry only to run an action.
        AppDependencyManager.shared.add(dependency: clippingActions)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !AppEnvironment.isRunningTests else { return }
        let preferences = installPreferences()
        restoreHistory()
        startMonitoring()
        installStatusItem(displayCount: preferences.displayCount)
        installBezel()
        connectHistoryWindow()
    }

    /// Pastry is already running and has been opened again, or its Dock icon
    /// has been clicked. There is only one window that can be meant.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        historyWindow.show()
        return false
    }

    /// Reads the settings and keeps the rest of the app in step with them.
    ///
    /// First, because the history is trimmed to the remember count as it is
    /// restored and the menu is built with the display count.
    private func installPreferences() -> Preferences {
        let preferences = Preferences(loginItem: SystemLoginItem())
        preferences.applyDefaultLoginItemOnce()
        store.rememberCount = preferences.rememberCount

        // Reads self.preferences back rather than capturing the local: the
        // closure is owned by the object it would capture, so holding it
        // strongly here would be a cycle.
        preferences.onChange = { [weak self] in self?.applyPreferences() }

        self.preferences = preferences
        preferencesWindow = PreferencesWindowController(preferences: preferences) { [weak self] in
            await self?.monitor?.write($0)
        }
        return preferences
    }

    /// Pushes the settings into the parts of the app that hold copies.
    ///
    /// Pushed rather than pulled so neither the store nor the menu has to
    /// know that Preferences exists. Lowering Remember discards the oldest
    /// clippings, which ClipStore announces like any other change, so they
    /// leave the disk as well.
    private func applyPreferences() {
        guard let preferences else { return }
        store.rememberCount = preferences.rememberCount
        statusMenu?.displayCount = preferences.displayCount

        // onChange carries no payload, so this also runs for every tick of a
        // stepper in the General tab. registerHotKey is idempotent and
        // returns early when the combination is already the registered one,
        // so no Carbon call happens for a change that was not about it.
        if registerHotKey(preferences.hotKey) {
            // Clears a warning from a registration that has since started
            // working — one refused at launch is retried by any later
            // settings change, and may well take.
            preferences.reportHotKeyRegistered()
        } else {
            preferences.reportHotKeyRefused()
        }
    }

    /// - Parameter tab: the one to show, or nil for the one shown last.
    func showPreferences(_ tab: PreferencesTabs.Tab? = nil) {
        preferencesWindow?.show(tab)
    }

    private func installStatusItem(displayCount: Int) {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let image = MenuBarIcon.image() {
            item.button?.image = image
        } else {
            // A status item with neither image nor title draws zero width. For
            // an agent app that would look exactly like a failed launch, with
            // no way left to quit it, so fall back to something visible.
            item.button?.title = "Pastry"
        }
        let statusMenu = StatusMenu(store: store, displayCount: displayCount) { [weak self] clip in
            // From the menu, Pastry has been activated and is frontmost
            // itself, so the application the user came from is the one
            // `menuWillOpen` noted.
            guard let self else { return }
            choose(clip, into: appBeforeTheMenu)
        }
        statusMenu.onWillOpen = { [weak self] in self?.menuWillOpen() }
        statusMenu.onDidClose = { [weak self] in self?.menuDidClose() }
        statusMenu.onOpenHistory = { [weak self] in self?.historyWindow.show() }
        statusMenu.onOpenPreferences = { [weak self] in self?.showPreferences() }
        statusMenu.onPasteAll = { [weak self] in self?.pasteAll() }
        statusMenu.onExportAll = { [weak self] in
            guard let self else { return }
            AllClippings.export(store.clips)
        }
        statusMenu.onClearAll = { [weak self] in self?.history.eraseAll() }
        item.menu = statusMenu.menu
        self.statusMenu = statusMenu
        statusItem = item
    }

    private func restoreHistory() {
        store.load(history.load())
        store.onChange = { [weak self] in
            guard let self else { return }
            history.save(store.clips)
            historyModel.historyChanged()
        }
        clippingActions.historyRestored()
        Log.clipboard.info("restored \(self.store.count) clips from disk")
    }

    private func connectHistoryWindow() {
        historyModel.askAboutDraft = { [weak self] in self?.historyWindow.askAboutDraft() ?? .stay }
        historyModel.onPutOnClipboard = { [weak self] clip in
            self?.choose(clip, into: nil, typing: false)
        }
        historyModel.onEdited = { [weak self] old, new in
            self?.clipboardCorrection?.replace(old, with: new)
        }
    }

    /// How long quitting waits for the clipboard, which can be waiting for
    /// another application that does not answer.
    private static let clipboardCorrectionLimit: Duration = .seconds(4)

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard historyModel.finishEditing() else { return .terminateCancel }
        guard let correction = clipboardCorrection?.latest else { return .terminateNow }

        // Usually done long ago. If not, the text that was edited out would
        // stay on the clipboard for good.
        Task {
            await wait(for: correction, atMost: Self.clipboardCorrectionLimit)
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Every change has been saved already. This is for one that failed.
        history.save(store.clips)
    }

    private func startMonitoring() {
        let monitor = ClipboardMonitor(source: SystemClipboard()) { [weak self] clip in
            self?.record(clip)
        }
        monitor.onContents = { [weak self] in self?.historyModel.clipboardText = $0 }
        monitor.start()
        self.monitor = monitor
        // Writes go through the monitor so the clip Pastry puts on the
        // pasteboard is not captured straight back as a new one — which also
        // spares the next poll reading the whole thing back. Captured
        // strongly: this delegate owns both for the process lifetime, so there
        // is no cycle, and a nil monitor would mean pasting stale text.
        let paster = Paster(
            write: { text in await monitor.write(text) },
            // Weak, because the delegate owns the preferences and the paster
            // alike; defaulting to true means a paste never silently stops
            // working if the preferences have gone away.
            pastesImmediately: { [weak self] in self?.preferences?.pastesImmediately ?? true },
            isWindowOpen: { [weak self] in self?.historyWindow.isOpen ?? false }
        )
        self.paster = paster
        clipboardCorrection = ClipboardCorrection(paster: paster, monitor: monitor)
    }

    /// How long to let activation settle before putting the menu back up.
    private static let activationDelay: Duration = .milliseconds(200)

    /// Makes the menu's search field usable.
    ///
    /// A status menu tracks without activating an `LSUIElement` application,
    /// so nothing inside it can become first responder and the search field
    /// never sees a keystroke. The only way through is to cancel the menu,
    /// activate, and put it back up — which is what Flycut does.
    ///
    /// Deliberately consults no "are we active yet" signal, because none of
    /// them report the activation. Measured at the moment the reopen fires and
    /// the search field goes on to work: `NSApp.isActive` is false and
    /// `NSWorkspace.frontmostApplication` is still the other application.
    /// Guarding on either therefore breaks the normal case — `isActive` was
    /// tried twice, once spinning at 50% CPU and once leaving the click dead.
    /// The latch below is the only thing that distinguishes the two openings.
    ///
    /// The cost of having no signal: switching applications during the delay
    /// still reopens the menu, over whatever is frontmost by then. Rare, and
    /// recoverable by pressing Escape.
    private func menuWillOpen() {
        if isReopeningMenu {
            // This is the reopen we asked for; the field can take focus now.
            isReopeningMenu = false
            afterActivationDelay { $0.statusMenu?.focusSearchField() }
            return
        }

        isReopeningMenu = true
        wasWindowHidden = historyWindow.isOpen && NSApp.isHidden
        previousApp = NSWorkspace.shared.frontmostApplication
        appBeforeTheMenu = previousApp?.processIdentifier
        // Activating would close the menu anyway, so close it deliberately.
        statusMenu?.menu.cancelTracking()
        // Must ignore other apps: the cooperative NSApp.activate() does not
        // activate an agent app at all.
        NSApp.activate(ignoringOtherApps: true)

        afterActivationDelay { delegate in
            // An opening that already happened consumes the latch, so a second
            // click inside the window cannot be followed by a stray reopen
            // that toggles the menu shut again.
            guard delegate.isReopeningMenu, let button = delegate.statusItem?.button else {
                return
            }
            // Reopened by clicking the status button, which shows the menu
            // already attached to it. Flycut reopened by replaying the
            // original mouse event, which stopped working on macOS 27
            // (upstream 8a24014); its replacement, popUpStatusItemMenu:, has
            // been deprecated since 10.14 in favour of the menu property —
            // which is exactly what this goes through. Verified by hand.
            button.performClick(nil)
        }
    }

    private func menuDidClose() {
        // Cancelling for the reopen may deliver this; the dance is still in
        // progress, so leave the remembered application alone. Without this,
        // the reopen would race a counter-activation and the field would come
        // up unfocused with no way back to the app the user came from.
        guard !isReopeningMenu else { return }
        // Plain activate: unlike NSApplication's, NSRunningApplication's
        // ignoringOtherApps option is a documented no-op since macOS 14.
        // Pastry is frontmost here anyway, so yielding is uncontested.
        previousApp?.activate()
        previousApp = nil

        // Opening the menu activated Pastry, which uncovers its window. Later,
        // because the chosen row may be about to open one, and that stays.
        guard wasWindowHidden else { return }
        wasWindowHidden = false
        afterActivationDelay { _ in
            if !NSApp.isActive { NSApp.hide(nil) }
        }
    }

    private func afterActivationDelay(_ body: @escaping @MainActor (AppDelegate) -> Void) {
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: Self.activationDelay)
            guard let self else { return }
            body(self)
        }
    }

    private func installBezel() {
        // One value for the combination, shared by the registration and by
        // the bezel, which has to know which key walks the history and which
        // modifiers releasing ends the interaction.
        let combination = preferences?.hotKey ?? .commandShiftV

        let bezel = BezelController(
            store: store,
            hotKey: combination,
            paste: { [weak self] clip in
                // The bezel takes key status without activating Pastry, so
                // the application in front is still the one the user came
                // from and there is nothing to remember.
                guard let self else { return }
                choose(clip, into: NSWorkspace.shared.frontmostApplication?.processIdentifier)
            },
            openPreferences: { [weak self] in self?.showPreferences() }
        )
        self.bezel = bezel

        if registerHotKey(combination) {
            preferences?.reportHotKeyRegistered()
        } else {
            // The menu still works, so this is not fatal — but the Hotkeys
            // tab has to say so.
            Log.clipboard.error("could not register the hotkey")
            preferences?.reportHotKeyRefused()
        }
    }

    /// Makes the registration match `combination`, releasing whatever was
    /// registered before it.
    ///
    /// Idempotent, and the only thing that decides whether work is needed:
    /// `HotKey` records what it registered, so this asks the registration
    /// rather than some other object's copy of the answer.
    ///
    /// The new one is registered *first*. Carbon is the only thing that knows
    /// whether another application already owns a combination, and releasing
    /// the old one first would mean a refusal left Pastry with no hotkey at
    /// all. Two different combinations never collide — which the guard above
    /// guarantees — so both can be live for the instant in between.
    ///
    /// - Returns: whether the combination is registered when this returns.
    private func registerHotKey(_ combination: HotKeyCombination) -> Bool {
        guard combination != hotKey?.combination else { return true }
        guard let replacement = HotKey(combination: combination, onPress: { [weak self] in
            self?.hotKeyPressed()
        }) else {
            return false
        }
        hotKey?.unregister()
        hotKey = replacement
        bezel?.hotKey = combination
        return true
    }

    private func hotKeyPressed() {
        // A paste in flight sends ⌘V to whatever window is key once the focus
        // handoff has settled. Showing the bezel now would make it that
        // window, so the keystroke would walk its history instead of pasting
        // and the clip would go nowhere. Usually 0.2 s, the focus settle —
        // longer when the write had a clipping to read off the pasteboard
        // first.
        guard paster?.isPasting != true else { return }
        bezel?.hotKeyPressed()
    }

    /// Pastes a chosen clip into the application the user came from.
    ///
    /// The order it happens in, and why, is `ClipChoice.choose`.
    /// - Parameter target: the process the clip is meant for. Each path
    ///   knows its own answer and says so, rather than this inferring one:
    ///   inferring it meant reading `previousApp`, whose lifetime depends on
    ///   an AppKit ordering nothing here should rest on.
    /// - Parameter typing: false to only put the clip on the clipboard.
    private func choose(_ clip: Clip, into target: pid_t?, typing: Bool = true) {
        Task { [weak self] in
            guard let self, let paster else { return }
            let outcome = await ClipChoice.choose(
                clip, in: store, with: paster, into: target, typing: typing
            )
            Log.clipboard.info(
                "chose a clip of \(clip.text.utf8.count) bytes: \(outcome.rawValue, privacy: .public)"
            )
        }
    }

    /// Pastes the whole history into the application the user came from, as
    /// `choose(_:into:)` does a single clip.
    private func pasteAll() {
        let target = appBeforeTheMenu
        let count = store.count
        Task { [weak self] in
            guard let self, let paster else { return }
            let outcome = await AllClippings.paste(from: store, with: paster, into: target)
            Log.clipboard.info("pasted all \(count) clippings: \(outcome.rawValue, privacy: .public)")
        }
    }

    private func record(_ clip: Clip) {
        store.add(clip)
        // Size and source app only. Clip text is the user's clipboard and
        // never goes to the unified log, which other processes can read.
        // utf8.count is O(1); String.count would walk every grapheme of a
        // multi-megabyte clip on the main actor just to log a number.
        Log.clipboard.info(
            "captured \(clip.text.utf8.count) bytes from \(clip.appName ?? "an unknown app", privacy: .public); history now \(self.store.count)"
        )
    }
}
